/* SPDX-License-Identifier: GPL-3.0-or-later */
/* Mock Objective-C class implementations and decimal helpers for host testing src/NSScanner.m. */
@implementation NSObject
+ (id)alloc { return [self allocWithZone:NULL]; }
+ (id)allocWithZone:(NSZone *)zone {
    (void)zone;
    NSObject *o = (NSObject *)class_createInstance(self, 0);
    o->_rc = 1;
    return o;
}
+ (Class)class { return self; }
- (id)init { return self; }
- (id)retain { _rc++; return self; }
- (oneway void)release { if (--_rc <= 0) [self dealloc]; }
- (id)autorelease { return self; }
- (void)dealloc { object_dispose(self); }
- (id)copy { return [self retain]; }
- (BOOL)isEqual:(id)other {
    g_is_equal_calls++;
    return self == other;
}
@end

@implementation NSObject (MockUnrec)
- (void)doesNotRecognizeSelector:(SEL)cmd {
    (void)cmd;
    g_dead_messages++;
}
@end

@implementation NSException
+ (void)raise:(id)name format:(id)fmt, ... {
    (void)name;
    (void)fmt;
    g_exception_raises++;
}
@end

@implementation NSString
- (NSUInteger)length { return 0; }
- (unichar)characterAtIndex:(NSUInteger)index { (void)index; return 0; }
- (void)getCharacters:(unichar *)buf range:(NSRange)range { (void)buf; (void)range; }
- (NSString *)substringWithRange:(NSRange)range { (void)range; return nil; }
- (NSRange)rangeOfCharacterFromSet:(id)set options:(NSUInteger)opts range:(NSRange)range {
    (void)set; (void)opts; (void)range;
    return NSMakeRange(NSNotFound, 0);
}
- (NSRange)rangeOfString:(NSString *)str options:(NSUInteger)opts range:(NSRange)range {
    (void)str; (void)opts; (void)range;
    return NSMakeRange(NSNotFound, 0);
}
- (const char *)UTF8String { return ""; }
@end

static unichar mock_tolower(unichar ch)
{
    return (ch >= 'A' && ch <= 'Z') ? (unichar)(ch + ('a' - 'A')) : ch;
}

static NSRange mock_range_from_set(id self, NSUInteger len, id set, NSRange range)
{
    (void)len;
    NSCharacterSet *cs = (NSCharacterSet *)set;
    NSString *s = (NSString *)self;
    for (NSUInteger i = 0; i < range.length; i++) {
        if ([cs characterIsMember:[s characterAtIndex:range.location + i]])
            return NSMakeRange(range.location + i, 1);
    }
    return NSMakeRange(NSNotFound, 0);
}

static NSRange mock_range_of_string(id self, NSString *str, NSUInteger opts, NSRange range)
{
    NSString *s = (NSString *)self;
    NSUInteger n = [str length];
    if (n == 0 || n > range.length) return NSMakeRange(NSNotFound, 0);
    BOOL ci = (opts & NSCaseInsensitiveSearch) != 0;
    BOOL anchored = (opts & NSAnchoredSearch) != 0;
    NSUInteger limit = anchored ? 1 : (range.length - n + 1);
    for (NSUInteger i = 0; i < limit; i++) {
        BOOL match = YES;
        for (NSUInteger j = 0; j < n; j++) {
            unichar a = [s characterAtIndex:range.location + i + j];
            unichar b = [str characterAtIndex:j];
            if (ci) { a = mock_tolower(a); b = mock_tolower(b); }
            if (a != b) { match = NO; break; }
        }
        if (match) return NSMakeRange(range.location + i, n);
    }
    return NSMakeRange(NSNotFound, 0);
}

static BOOL mock_str_equal(id self, id other)
{
    if (self == other) return YES;
    if (!other) return NO;
    NSString *a = (NSString *)self;
    NSString *b = (NSString *)other;
    NSUInteger len = [a length];
    if (len != [b length]) return NO;
    for (NSUInteger i = 0; i < len; i++)
        if ([a characterAtIndex:i] != [b characterAtIndex:i]) return NO;
    return YES;
}

@implementation MockConstString
- (id)retain { return self; }
- (oneway void)release {}
- (id)autorelease { return self; }
- (id)copy { return self; }
- (NSUInteger)length { return c_len; }
- (unichar)characterAtIndex:(NSUInteger)index { return (unsigned char)c_string[index]; }
- (void)getCharacters:(unichar *)buf range:(NSRange)range {
    g_get_chars_calls++;
    g_get_chars_total += (long long)range.length;
    if (range.location + range.length > c_len) abort();
    for (NSUInteger i = 0; i < range.length; i++)
        buf[i] = (unsigned char)c_string[range.location + i];
}
- (NSString *)substringWithRange:(NSRange)range {
    unichar *tmp = (unichar *)malloc((range.length ? range.length : 1) * sizeof(unichar));
    [self getCharacters:tmp range:range];
    MockHeapString *sub = [MockHeapString stringWithUnichars:tmp length:range.length];
    free(tmp);
    return sub;
}
- (NSRange)rangeOfCharacterFromSet:(id)set options:(NSUInteger)opts range:(NSRange)range {
    (void)opts;
    return mock_range_from_set(self, c_len, set, range);
}
- (NSRange)rangeOfString:(NSString *)str options:(NSUInteger)opts range:(NSRange)range {
    return mock_range_of_string(self, str, opts, range);
}
- (BOOL)isEqual:(id)other { return mock_str_equal(self, other); }
- (const char *)UTF8String { return c_string ? c_string : ""; }
@end

@implementation MockHeapString
+ (MockHeapString *)stringWithUnichars:(const unichar *)chars length:(NSUInteger)len {
    MockHeapString *s = [MockHeapString alloc];
    s->_u = (unichar *)malloc((len ? len : 1) * sizeof(unichar));
    if (len) memcpy(s->_u, chars, len * sizeof(unichar));
    s->_ulen = len;
    return s;
}
- (void)dealloc {
    if (_u) free(_u);
    [super dealloc];
}
- (NSUInteger)length { return _ulen; }
- (unichar)characterAtIndex:(NSUInteger)index { return _u[index]; }
- (void)getCharacters:(unichar *)buf range:(NSRange)range {
    g_get_chars_calls++;
    g_get_chars_total += (long long)range.length;
    if (range.location + range.length > _ulen) abort();
    memcpy(buf, _u + range.location, range.length * sizeof(unichar));
}
- (NSString *)substringWithRange:(NSRange)range {
    unichar *tmp = (unichar *)malloc((range.length ? range.length : 1) * sizeof(unichar));
    [self getCharacters:tmp range:range];
    MockHeapString *sub = [MockHeapString stringWithUnichars:tmp length:range.length];
    free(tmp);
    return sub;
}
- (NSRange)rangeOfCharacterFromSet:(id)set options:(NSUInteger)opts range:(NSRange)range {
    (void)opts;
    return mock_range_from_set(self, _ulen, set, range);
}
- (NSRange)rangeOfString:(NSString *)str options:(NSUInteger)opts range:(NSRange)range {
    return mock_range_of_string(self, str, opts, range);
}
- (BOOL)isEqual:(id)other { return mock_str_equal(self, other); }
- (const char *)UTF8String { return ""; }
@end

static NSCharacterSet *g_ws_set = nil;
static NSCharacterSet *g_digit_set = nil;
static NSCharacterSet *g_letter_set = nil;

@implementation NSCharacterSet
+ (NSCharacterSet *)whitespaceAndNewlineCharacterSet {
    if (!g_ws_set) {
        g_ws_set = [NSCharacterSet alloc];
        g_ws_set->_kind = 1;
    }
    return g_ws_set;
}
+ (NSCharacterSet *)decimalDigitCharacterSet {
    if (!g_digit_set) {
        g_digit_set = [NSCharacterSet alloc];
        g_digit_set->_kind = 2;
    }
    return g_digit_set;
}
+ (NSCharacterSet *)letterCharacterSet {
    if (!g_letter_set) {
        g_letter_set = [NSCharacterSet alloc];
        g_letter_set->_kind = 3;
    }
    return g_letter_set;
}
+ (NSCharacterSet *)characterSetWithCharactersInString:(NSString *)s {
    NSCharacterSet *cs = [NSCharacterSet alloc];
    cs->_kind = 4;
    cs->_nchars = [s length];
    cs->_chars = (unichar *)malloc((cs->_nchars ? cs->_nchars : 1) * sizeof(unichar));
    for (NSUInteger i = 0; i < cs->_nchars; i++) cs->_chars[i] = [s characterAtIndex:i];
    return cs;
}
- (void)dealloc {
    if (_chars) free(_chars);
    [super dealloc];
}
- (NSCharacterSet *)invertedSet {
    g_inverted_set_calls++;
    NSCharacterSet *inv = [NSCharacterSet alloc];
    inv->_kind = _kind;
    inv->_inverted = !_inverted;
    inv->_nchars = _nchars;
    if (_nchars) {
        inv->_chars = (unichar *)malloc(_nchars * sizeof(unichar));
        memcpy(inv->_chars, _chars, _nchars * sizeof(unichar));
    }
    return inv;
}
- (BOOL)characterIsMember:(unichar)ch {
    BOOL m = NO;
    if (_kind == 1) {
        m = (ch == ' ' || ch == '\t' || ch == '\n' || ch == '\r');
    } else if (_kind == 2) {
        m = (ch >= '0' && ch <= '9') || (ch >= 0x0660 && ch <= 0x0669);
    } else if (_kind == 3) {
        m = (ch >= 'A' && ch <= 'Z') || (ch >= 'a' && ch <= 'z');
    } else if (_kind == 4) {
        for (NSUInteger i = 0; i < _nchars; i++) {
            if (_chars[i] == ch) { m = YES; break; }
        }
    }
    return _inverted ? !m : m;
}
@end

static NSLocale *g_cur_locale = nil;
@implementation NSLocale
+ (NSLocale *)currentLocale {
    if (!g_cur_locale) {
        g_cur_locale = [NSLocale alloc];
        g_cur_locale->_sep = @".";
    }
    return g_cur_locale;
}
+ (NSLocale *)localeWithDecimalSeparator:(id)sep {
    NSLocale *l = [NSLocale alloc];
    l->_sep = [sep retain];
    return l;
}
- (void)dealloc {
    [_sep release];
    [super dealloc];
}
- (id)objectForKey:(id)key {
    (void)key;
    return _sep;
}
@end

static double decimal_to_double(const NSDecimal *d)
{
    double v = 0.0;
    for (int i = (int)d->_length - 1; i >= 0; i--)
        v = v * 65536.0 + (double)d->_mantissa[i];
    double p = pow(10.0, (double)d->_exponent);
    v *= p;
    return d->_isNegative ? -v : v;
}

static unsigned __int128 decimal_to_u128(const NSDecimal *d)
{
    unsigned __int128 v = 0;
    for (int i = (int)d->_length - 1; i >= 0; i--)
        v = (v << 16) | d->_mantissa[i];
    return v;
}

static void u128_to_decimal(NSDecimal *d, unsigned __int128 v, int exp)
{
    memset(d, 0, sizeof(*d));
    int len = 0;
    while (v != 0 && len < 8) {
        d->_mantissa[len++] = (unsigned short)(v & 0xFFFFu);
        v >>= 16;
    }
    d->_length = (unsigned int)len;
    d->_exponent = exp;
}

static NSUInteger NSDecimalAdd(NSDecimal *result, const NSDecimal *l, const NSDecimal *r, NSRoundingMode mode)
{
    (void)mode;
    if (l->_length == 0) { *result = *r; return 0; }
    if (r->_length == 0) { *result = *l; return 0; }
    unsigned __int128 lv = decimal_to_u128(l);
    unsigned __int128 rv = decimal_to_u128(r);
    int le = l->_exponent;
    int re = r->_exponent;
    while (le > re) { lv *= 10; le--; }
    while (re > le) { rv *= 10; re--; }
    u128_to_decimal(result, lv + rv, le);
    return 0;
}

@implementation NSDecimalNumber
- (id)initWithDecimal:(NSDecimal)dcm {
    self = [super init];
    if (self) _dec = dcm;
    return self;
}
- (double)doubleValue { return decimal_to_double(&_dec); }
@end
