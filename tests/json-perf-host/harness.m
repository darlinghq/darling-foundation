/* SPDX-License-Identifier: GPL-3.0-or-later */
/* Host unit test harness for NSJSONSerialization buffered writer and reader leak/bug fixes. */
#include "mock.h"
#include "nsjson_body.inc"

static int g_pass = 0, g_fail = 0;
static void check(int cond, const char *name) {
    if (cond) g_pass++;
    else { g_fail++; printf("FAIL: %s\n", name); }
}

static NSData *utf8_data(const char *s) {
    return [NSData dataWithBytes:s length:strlen(s)];
}

static BOOL data_equals(NSData *d, const char *s) {
    size_t n = strlen(s);
    return d != nil && [d length] == n && memcmp([d bytes], s, n) == 0;
}

static void test_reader_bugs_and_leaks(void) {
    NSError *err = nil;

    /* Single-digit exponent 1e2 and negative exponent 5e-3 */
    id num = [NSJSONSerialization JSONObjectWithData:utf8_data("1e2") options:NSJSONReadingFragmentsAllowed error:&err];
    check(num != nil && fabs([(NSNumber *)num doubleValue] - 100.0) < 1e-9, "parseNumber 1e2 == 100");
    [num release];

    num = [NSJSONSerialization JSONObjectWithData:utf8_data("5e-3") options:NSJSONReadingFragmentsAllowed error:&err];
    check(num != nil && fabs([(NSNumber *)num doubleValue] - 0.005) < 1e-9, "parseNumber 5e-3 == 0.005");
    [num release];

    /* LLONG_MIN and ULLONG_MAX */
    num = [NSJSONSerialization JSONObjectWithData:utf8_data("-9223372036854775808") options:NSJSONReadingFragmentsAllowed error:&err];
    check(num != nil && [(NSNumber *)num longLongValue] == LLONG_MIN, "parseNumber LLONG_MIN");
    [num release];

    num = [NSJSONSerialization JSONObjectWithData:utf8_data("18446744073709551615") options:NSJSONReadingFragmentsAllowed error:&err];
    check(num != nil && [(NSNumber *)num unsignedLongLongValue] == ULLONG_MAX, "parseNumber ULLONG_MAX");
    [num release];

    /* Dictionary key leak check (<= 31 keys) */
    g_track_dict_keys = 1;
    g_dict_key_live = 0;
    id dict = [NSJSONSerialization JSONObjectWithData:utf8_data("{\"a\":1,\"b\":2,\"c\":true,\"d\":null}") options:0 error:&err];
    check(dict != nil && [(NSDictionary *)dict count] == 4, "parse dict 4 keys");
    [dict release];
    g_track_dict_keys = 0;
    check(g_dict_key_live == 0, "dictionary keys <= 31 not leaked");

    /* Small JSON parse uses zero mallocs */
    reset_counters();
    id small = [NSJSONSerialization JSONObjectWithData:utf8_data("{\"k\":\"hello\",\"n\":42}") options:0 error:&err];
    check(small != nil && g_mallocs == 0, "small JSON parse zero malloc");
    [small release];

    /* UTF-8 BOM (3 bytes) must not skip JSON bytes */
    uint8_t bom_json[] = { 0xEF, 0xBB, 0xBF, '[', '1', ',', '2', ']' };
    NSData *bomData = [NSData dataWithBytes:bom_json length:sizeof(bom_json)];
    id arr = [NSJSONSerialization JSONObjectWithData:bomData options:0 error:&err];
    check(arr != nil && [(NSArray *)arr count] == 2, "UTF-8 BOM parsed intact");
    [arr release];

    /* Invalid JSON: U+0130 in \u escape (truncated to '0' by char bug), non-string key, two trailing commas, invalid \u */
    uint8_t u0130[] = { '"', '\\', 'u', 0xC4, 0xB0, '0', '0', '0', '"' };
    err = nil;
    id badU = [NSJSONSerialization JSONObjectWithData:[NSData dataWithBytes:u0130 length:sizeof(u0130)]
                                              options:NSJSONReadingFragmentsAllowed error:&err];
    check(badU == nil && err != nil, "parseUnicode rejects U+0130");

    err = nil;
    id badKey = [NSJSONSerialization JSONObjectWithData:utf8_data("{1:2}") options:0 error:&err];
    check(badKey == nil && err != nil, "parseDictionary rejects non-string key");

    err = nil;
    id comma = [NSJSONSerialization JSONObjectWithData:utf8_data("[{\"a\":1,},]") options:0 error:&err];
    check([(NSArray *)comma count] == 1 && err == nil, "one trailing comma is accepted, as on macOS");
    [comma release];

    err = nil;
    id badArr = [NSJSONSerialization JSONObjectWithData:utf8_data("[1,,]") options:0 error:&err];
    check(badArr == nil && err != nil, "parseArray rejects two trailing commas");

    /* Surrogate pair escape right at stack capacity boundary (30 chars + pair) */
    id sp = [NSJSONSerialization JSONObjectWithData:utf8_data("\"012345678901234567890123456789\\uD83D\\uDE00\"")
                                            options:NSJSONReadingFragmentsAllowed error:&err];
    check(sp != nil && [(NSString *)sp length] == 32 && [(NSString *)sp characterAtIndex:30] == 0xD83D,
          "surrogate pair at capacity 30..31 intact");
    [sp release];

    /* Fragments and error handling */
    err = nil;
    id frag = [NSJSONSerialization JSONObjectWithData:utf8_data("\"x\"") options:0 error:&err];
    check(frag == nil && [err code] == NSPropertyListReadCorruptError, "fragment disallowed without option");

    /* Number overflow/exponent edge cases & invalid numbers */
    err = nil;
    check([NSJSONSerialization JSONObjectWithData:utf8_data("1e+400") options:NSJSONReadingFragmentsAllowed error:&err] == nil && err != nil,
          "parseNumber rejects 1e+400 overflow");
    num = [NSJSONSerialization JSONObjectWithData:utf8_data("1e-400") options:NSJSONReadingFragmentsAllowed error:&err];
    check(num != nil && [(NSNumber *)num doubleValue] == 0.0, "parseNumber 1e-400 underflows to 0.0");
    [num release];
    num = [NSJSONSerialization JSONObjectWithData:utf8_data("1234567890123456789012345") options:NSJSONReadingFragmentsAllowed error:&err];
    check(num != nil && fabs([(NSNumber *)num doubleValue] - 1.2345678901234568e24) < 1e12,
          "parseNumber 25-digit int uses double fallback");
    [num release];
    check([NSJSONSerialization JSONObjectWithData:utf8_data("01") options:0 error:&err] == nil, "rejects 01");
    check([NSJSONSerialization JSONObjectWithData:utf8_data("[1.]") options:0 error:&err] == nil, "rejects 1.");
    check([NSJSONSerialization JSONObjectWithData:utf8_data("[.5]") options:0 error:&err] == nil, "rejects .5");
    check([NSJSONSerialization JSONObjectWithData:utf8_data("[1e]") options:0 error:&err] == nil, "rejects 1e");
    check([NSJSONSerialization JSONObjectWithData:utf8_data("[1e+]") options:0 error:&err] == nil, "rejects 1e+");
    check([NSJSONSerialization JSONObjectWithData:utf8_data("[+1]") options:0 error:&err] == nil, "rejects +1");

    /* Unescaped control char rejected per RFC 8259 */
    err = nil;
    check([NSJSONSerialization JSONObjectWithData:utf8_data("[\"a\nb\"]") options:0 error:&err] == nil && err != nil,
          "parseString rejects raw newline");

    /* Embedded NUL + trailing garbage rejected */
    uint8_t nulTrail[] = { '[', '1', ']', 0, 'x' };
    err = nil;
    check([NSJSONSerialization JSONObjectWithData:[NSData dataWithBytes:nulTrail length:sizeof(nulTrail)] options:0 error:&err] == nil,
          "embedded NUL trailing garbage rejected");

    /* Dict > 31 keys (heap growth + zero leaked keys) */
    char bigDict[1024];
    int pos = 0;
    bigDict[pos++] = '{';
    for (int i = 0; i < 40; i++) {
        pos += snprintf(bigDict + pos, sizeof(bigDict) - (size_t)pos, "%s\"k%d\":%d", i ? "," : "", i, i);
    }
    bigDict[pos++] = '}'; bigDict[pos] = '\0';
    g_track_dict_keys = 1;
    g_dict_key_live = 0;
    id bd = [NSJSONSerialization JSONObjectWithData:utf8_data(bigDict) options:0 error:&err];
    check(bd != nil && [(NSDictionary *)bd count] == 40, "parse dict 40 keys");
    [bd release];
    g_track_dict_keys = 0;
    check(g_dict_key_live == 0, "dictionary keys > 31 not leaked");

    /* String > 128 chars (heap growth + initWithCharactersNoCopy) */
    char bigStr[210];
    bigStr[0] = '"';
    for (int i = 1; i <= 200; i++) bigStr[i] = 'z';
    bigStr[201] = '"'; bigStr[202] = '\0';
    id bs = [NSJSONSerialization JSONObjectWithData:utf8_data(bigStr) options:NSJSONReadingFragmentsAllowed error:&err];
    check(bs != nil && [(NSString *)bs length] == 200, "parseString > 128 chars heap growth");
    [bs release];

    /* UTF-16BE BOM */
    uint8_t utf16be[] = { 0xFE, 0xFF, 0, '[', 0, '1', 0, ',', 0, '2', 0, ']' };
    id u16b = [NSJSONSerialization JSONObjectWithData:[NSData dataWithBytes:utf16be length:sizeof(utf16be)] options:0 error:&err];
    check(u16b != nil && [(NSArray *)u16b count] == 2, "UTF-16BE BOM parses cleanly");
    [u16b release];
}

#include "harness-extra.inc"

int main(void) {
    setvbuf(stdout, NULL, _IONBF, 0);
    NSInvalidArgumentException = @"NSInvalidArgumentException";
    NSCocoaErrorDomain = @"NSCocoaErrorDomain";
    NSLocalizedDescriptionKey = @"NSLocalizedDescriptionKey";
    NSStreamDataWrittenToMemoryStreamKey = @"NSStreamDataWrittenToMemoryStreamKey";
    (void)[NSNull null];
    (void)[NSNumber numberWithBool:YES];
    (void)[NSNumber numberWithBool:NO];

    test_reader_bugs_and_leaks();
    test_writer_and_streams();
    test_depth_and_surrogates();

    check(g_live_mallocs == 0, "no leaked mallocs");
    check(g_dead_messages == 0, "no unrecognized selectors");
    printf("PASS=%d FAIL=%d mallocs=%ld live_mallocs=%ld dict_key_live=%ld dead_msgs=%ld\n",
           g_pass, g_fail, g_mallocs, g_live_mallocs, g_dict_key_live, g_dead_messages);
    return g_fail ? 1 : 0;
}
