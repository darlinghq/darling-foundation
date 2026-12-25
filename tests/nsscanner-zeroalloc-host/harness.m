/* SPDX-License-Identifier: GPL-3.0-or-later */
/* Host unit test harness for NSScanner zero-alloc cursor and overflow fixes. */
#include "mock.h"
#include "scanner_body.inc"

static int g_pass = 0;
static int g_fail = 0;

static void check(int cond, const char *name)
{
    if (cond)
    {
        g_pass++;
    }
    else
    {
        g_fail++;
        printf("FAIL: %s\n", name);
    }
}

@interface SubScanner : NSScanner {
@public
    NSString *_str;
    NSUInteger _loc;
}
- (id)initWithString:(NSString *)s;
@end

@implementation SubScanner
- (id)initWithString:(NSString *)s {
    if ((self = [super initWithString:s])) _str = [s retain];
    return self;
}
- (void)dealloc { [_str release]; [super dealloc]; }
- (NSString *)string { return _str; }
- (NSUInteger)scanLocation { return _loc; }
- (void)setScanLocation:(NSUInteger)p { g_set_loc_calls++; _loc = p; }
@end

static MockHeapString *make_repeated_tokens(int ntokens, const char *tok)
{
    size_t tlen = strlen(tok);
    size_t total = (size_t)ntokens * tlen;
    unichar *u = (unichar *)malloc(total * sizeof(unichar));
    for (int i = 0; i < ntokens; i++)
        for (size_t j = 0; j < tlen; j++)
            u[(size_t)i * tlen + j] = (unsigned char)tok[j];
    MockHeapString *s = [MockHeapString stringWithUnichars:u length:total];
    free(u);
    return s;
}

static MockHeapString *make_char_str(unichar ch, NSUInteger n)
{
    unichar *u = (unichar *)malloc(n * sizeof(unichar));
    for (NSUInteger i = 0; i < n; i++) u[i] = ch;
    MockHeapString *s = [MockHeapString stringWithUnichars:u length:n];
    free(u);
    return s;
}

static void test_hex(void)
{
    unsigned u = 0xdeadbeefu;
    unsigned long long ull = 0xdeadbeefULL;

    NSScanner *s = [NSScanner scannerWithString:@"  0x1aF "];
    reset_counters();
    check([s scanHexInt:&u] && u == 0x1afu && [s scanLocation] == 7, "scanHexInt basic");
    check(g_mallocs == 0 && g_live_mallocs == 0, "scanHexInt zero malloc");

    s = [NSScanner scannerWithString:@"0Xffffffff 100000000 0x 0xZ"];
    reset_counters();
    check([s scanHexInt:&u] && u == UINT_MAX && [s scanLocation] == 10, "scanHexInt UINT_MAX");
    check([s scanHexInt:&u] && u == UINT_MAX && [s scanLocation] == 20, "scanHexInt overflow clamp");
    u = 77u;
    check(![s scanHexInt:&u] && u == 77u && [s scanLocation] == 20, "scanHexInt bare 0x leaves loc");
    check([s scanString:@"0x " intoString:NULL], "advance past 0x");
    check(![s scanHexInt:&u] && u == 77u && [s scanLocation] == 24, "scanHexInt 0xZ leaves loc");
    check(g_mallocs == 0, "scanHexInt zero malloc batch");

    s = [NSScanner scannerWithString:@"0xffffffffffffffff 10000000000000000 0x0 0X 0xZ"];
    reset_counters();
    check([s scanHexLongLong:&ull] && ull == ULLONG_MAX && [s scanLocation] == 18, "scanHexLongLong max");
    check([s scanHexLongLong:&ull] && ull == ULLONG_MAX && [s scanLocation] == 36, "scanHexLongLong overflow");
    check([s scanHexLongLong:NULL] && [s scanLocation] == 40, "scanHexLongLong 0x0 NULL");
    ull = 88ULL;
    check(![s scanHexLongLong:&ull] && ull == 88ULL && [s scanLocation] == 40, "scanHexLongLong bare 0X leaves loc");
    check([s scanString:@"0X " intoString:NULL], "advance past 0X");
    check(![s scanHexLongLong:&ull] && ull == 88ULL && [s scanLocation] == 44, "scanHexLongLong 0xZ leaves loc");
    check(g_mallocs == 0, "scanHexLongLong zero malloc");

    s = [NSScanner scannerWithString:@"0x0"];
    check([s scanHexInt:NULL] && [s scanLocation] == 3, "scanHexInt 0x0 NULL");

    unichar arabic_zero[4] = { '0', 'x', 0x0660, '1' };
    MockHeapString *az = [MockHeapString stringWithUnichars:arabic_zero length:4];
    s = [NSScanner scannerWithString:az];
    u = 99u;
    check(![s scanHexInt:&u] && u == 99u && [s scanLocation] == 0, "scanHexInt rejects Arabic-Indic digit");
    [az release];
}

static void test_signed_and_unsigned(void)
{
    long long ll = 55;
    int iv = 55;
    unsigned long long ull = 777;

    NSScanner *s = [NSScanner scannerWithString:@"  +42 -42 -9223372036854775808 -9223372036854775809 9223372036854775807 9223372036854775808"];
    reset_counters();
    check([s scanLongLong:&ll] && ll == 42, "scanLongLong leading +");
    check([s scanLongLong:&ll] && ll == -42, "scanLongLong leading -");
    check([s scanLongLong:&ll] && ll == LLONG_MIN, "scanLongLong LLONG_MIN");
    check([s scanLongLong:&ll] && ll == LLONG_MIN, "scanLongLong LLONG_MIN-1 clamp");
    check([s scanLongLong:&ll] && ll == LLONG_MAX, "scanLongLong LLONG_MAX");
    check([s scanLongLong:&ll] && ll == LLONG_MAX, "scanLongLong LLONG_MAX+1 clamp");
    check(g_mallocs == 0, "scanLongLong zero malloc");

    s = [NSScanner scannerWithString:@"+"];
    ll = 123;
    check(![s scanLongLong:&ll] && ll == 123 && [s scanLocation] == 0, "scanLongLong bare + fails");
    s = [NSScanner scannerWithString:@"-"];
    check(![s scanLongLong:&ll] && ll == 123 && [s scanLocation] == 0, "scanLongLong bare - fails");
    s = [NSScanner scannerWithString:@"+-1"];
    check(![s scanInt:&iv] && iv == 55 && [s scanLocation] == 0, "scanInt +-1 fails");
    s = [NSScanner scannerWithString:@"+0 -0 123"];
    check([s scanInt:&iv] && iv == 0, "scanInt +0");
    check([s scanInt:&iv] && iv == 0, "scanInt -0");
    NSInteger nsi = 0;
    check([s scanInteger:&nsi] && nsi == 123, "scanInteger 123");
    s = [NSScanner scannerWithString:@"+"];
    check(![s scanUnsignedLongLong:&ull] && [s scanLocation] == 0, "scanULL bare + fails");
    s = [NSScanner scannerWithString:@"12"];
    check([s scanInt:NULL] && [s scanLocation] == 2, "scanInt NULL");
    [s setScanLocation:0];
    check([s scanLongLong:NULL] && [s scanLocation] == 2, "scanLongLong NULL");
    [s setScanLocation:0];
    check([s scanUnsignedLongLong:NULL] && [s scanLocation] == 2, "scanULL NULL");

    s = [NSScanner scannerWithString:@"  +7 -7 -2147483648 -2147483649 2147483647 2147483648 999999999999999999999999999"];
    reset_counters();
    check([s scanInt:&iv] && iv == 7, "scanInt leading +");
    check([s scanInt:&iv] && iv == -7, "scanInt leading -");
    check([s scanInt:&iv] && iv == INT_MIN, "scanInt INT_MIN");
    check([s scanInt:&iv] && iv == INT_MIN, "scanInt INT_MIN-1 clamp");
    check([s scanInt:&iv] && iv == INT_MAX, "scanInt INT_MAX");
    check([s scanInt:&iv] && iv == INT_MAX, "scanInt INT_MAX+1 clamp");
    check([s scanInt:&iv] && iv == INT_MAX && [s isAtEnd], "scanInt huge overflow consumes all digits");
    check(g_mallocs == 0, "scanInt zero malloc");

    unichar arabic_digits[2] = { 0x0661, 0x0662 };
    MockHeapString *ad = [MockHeapString stringWithUnichars:arabic_digits length:2];
    s = [NSScanner scannerWithString:ad];
    iv = 88;
    check(![s scanInt:&iv] && iv == 88 && [s scanLocation] == 0, "scanInt rejects Arabic-Indic digits");
    [ad release];

    s = [NSScanner scannerWithString:@"+5"];
    reset_counters();
    check([s scanUnsignedLongLong:&ull] && ull == 5 && [s scanLocation] == 2, "scanULL quirk +5");
    s = [NSScanner scannerWithString:@"-5"];
    ull = 777;
    check(![s scanUnsignedLongLong:&ull] && ull == 777 && [s scanLocation] == 0, "scanULL quirk -5 fails");
    s = [NSScanner scannerWithString:@"18446744073709551615"];
    check([s scanUnsignedLongLong:&ull] && ull == ULLONG_MAX && [s scanLocation] == 20, "scanULL max");
    s = [NSScanner scannerWithString:@"99999999999999999999999"];
    check([s scanUnsignedLongLong:&ull] && ull == ULLONG_MAX && [s scanLocation] == 23, "scanULL overflow consumes");
    check(g_mallocs == 0, "scanULL zero malloc");
}

static void test_embedded_nul_and_oob_loc(void)
{
    unichar nul_chars[6] = { ' ', '\0', ' ', '4', '2', 'x' };
    MockHeapString *ns = [MockHeapString stringWithUnichars:nul_chars length:6];
    unichar skip_c[2] = { ' ', '\0' };
    MockHeapString *sks = [MockHeapString stringWithUnichars:skip_c length:2];
    NSCharacterSet *cs = [NSCharacterSet characterSetWithCharactersInString:sks];
    NSScanner *s = [NSScanner scannerWithString:ns];
    [s setCharactersToBeSkipped:cs];
    int v = 0;
    check([s scanInt:&v] && v == 42 && [s scanLocation] == 5, "scanInt skips embedded NUL");
    [s setScanLocation:0];
    NSDecimal d;
    memset(&d, 0, sizeof(d));
    check([s scanDecimal:&d] && decimal_to_double(&d) == 42.0 && [s scanLocation] == 5, "scanDecimal skips embedded NUL");
    [cs release];
    [sks release];
    [ns release];

    unichar tok_nul[6] = { '4', '2', '\0', '9', '9', ' ' };
    MockHeapString *tns = [MockHeapString stringWithUnichars:tok_nul length:6];
    s = [NSScanner scannerWithString:tns];
    check([s scanInt:&v] && v == 42 && [s scanLocation] == 2, "scanInt stops at embedded NUL in token");
    [tns release];

    unichar hex_nul[6] = { '0', 'x', '1', 'a', '\0', 'f' };
    MockHeapString *hns = [MockHeapString stringWithUnichars:hex_nul length:6];
    unsigned hv = 0;
    s = [NSScanner scannerWithString:hns];
    check([s scanHexInt:&hv] && hv == 0x1au && [s scanLocation] == 4, "scanHexInt stops at embedded NUL in token");
    [hns release];

    unichar dec_nul[6] = { '1', '.', '5', '\0', 'e', '2' };
    MockHeapString *dns = [MockHeapString stringWithUnichars:dec_nul length:6];
    NSDecimal dd;
    s = [NSScanner scannerWithString:dns];
    check([s scanDecimal:&dd] && fabs(decimal_to_double(&dd) - 1.5) < 1e-9 && [s scanLocation] == 3,
          "scanDecimal stops at embedded NUL in token");
    [dns release];

    SubScanner *sub = [[SubScanner alloc] initWithString:@"42"];
    sub->_loc = 99;
    int sv = 11;
    check(![sub scanInt:&sv] && sv == 11, "oob scanLocation scanInt returns NO");
    check(![sub scanHexInt:NULL], "oob scanLocation scanHexInt returns NO");
    check(![sub scanDecimal:NULL], "oob scanLocation scanDecimal returns NO");
    check([sub isAtEnd], "oob scanLocation isAtEnd returns YES");
    check(![sub scanString:@"42" intoString:NULL], "oob scanLocation scanString returns NO");
    [sub release];
}

#include "harness-decimal.inc"

int main(void)
{
    NSRangeException = @"NSRangeException";
    NSLocaleDecimalSeparator = @"NSLocaleDecimalSeparator";
    /* Warm up default skip set before resetting counters. */
    (void)[NSScanner scannerWithString:@""];
    reset_counters();

    test_hex();
    test_signed_and_unsigned();
    test_embedded_nul_and_oob_loc();
    test_chunk_boundaries_and_decimal();
    test_scaling_and_cleanup();

    check(g_live_mallocs == 0, "no leaked mallocs");
    check(g_exception_raises == 0, "no unexpected exceptions");
    check(g_dead_messages == 0, "no unrecognized selectors");
    printf("PASS=%d FAIL=%d mallocs=%ld live_mallocs=%ld get_chars_total=%lld dead_msgs=%ld\n",
           g_pass, g_fail, g_mallocs, g_live_mallocs, g_get_chars_total, g_dead_messages);
    return g_fail ? 1 : 0;
}
