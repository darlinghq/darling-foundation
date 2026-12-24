// SPDX-License-Identifier: GPL-3.0-or-later
#include "mock.h"

NSString * const NSInvalidArgumentException = @"NSInvalidArgumentException";
NSString * const kCFGregorianCalendar = @"gregorian";

static void mock_die(const char *msg) { fprintf(stderr, "MOCK_ABORT: %s\n", msg); abort(); }

static id g_pool[4096];
static int g_pool_count = 0;
static int g_uameasfmt_opens = 0;
static int g_ulistfmt_opens = 0;
static int g_malloc_calls = 0;
static int g_malloc_live = 0;
static int g_overflow_once = 0;
static int32_t g_overflow_len = 150;
static int g_neg_len = 0;
static int g_parent_loop = 0;
static int g_parent_unterminated = 0;
static int g_parent_calls = 0;
static int g_fail_ures_open = 0;
static int g_fail_malloc_at = 0;
static int g_nil_locale = 0;
static char g_last_ures_loc[64];
static char g_last_unum_loc[64];
static int g_joined_called = 0;
static int g_diff_h = 0, g_diff_m = 0, g_diff_s = 0, g_diff_d = 0;
static int g_long_measure = 0;
static int g_raised = 0;

static void *mock_malloc(size_t sz) {
    g_malloc_calls++;
    if (g_fail_malloc_at > 0 && g_malloc_calls == g_fail_malloc_at) return NULL;
    void *p = (malloc)(sz);
    if (p) g_malloc_live++;
    return p;
}
static void mock_free(void *p) {
    if (p) { g_malloc_live--; (free)(p); }
}
static size_t mock_strlcpy(char *dst, const char *src, size_t size) {
    if (!src) mock_die("strlcpy(NULL)");
    size_t len = strlen(src);
    if (size > 0) {
        size_t n = len >= size ? size - 1 : len;
        memcpy(dst, src, n);
        dst[n] = '\0';
    }
    return len;
}
static void mock_drain_pool(void) {
    while (g_pool_count > 0) [g_pool[--g_pool_count] release];
}
static BOOL str_eq_u(id a, id b) {
    if (a == b) return YES;
    if (!a || !b) return NO;
    return strcmp([a UTF8String], [b UTF8String]) == 0;
}

@implementation NSObject
+ (id)alloc { return [self allocWithZone:NULL]; }
+ (id)allocWithZone:(NSZone *)zone {
    (void)zone;
    id o = class_createInstance(self, 0);
    if (o) ((NSObject *)o)->_rc = 1;
    return o;
}
+ (id)new { return [[self alloc] init]; }
+ (Class)class { return self; }
- (id)init { return self; }
- (id)retain { _rc++; return self; }
- (oneway void)release { if (--_rc <= 0) [self dealloc]; }
- (id)autorelease {
    if (g_pool_count >= 4096) mock_die("pool overflow");
    g_pool[g_pool_count++] = self;
    return self;
}
- (void)dealloc { object_dispose(self); }
- (Class)class { return isa; }
- (BOOL)isKindOfClass:(Class)cls {
    for (Class c = isa; c; c = class_getSuperclass(c)) if (c == cls) return YES;
    return NO;
}
- (id)copy { return [self retain]; }
@end

@implementation NSString
+ (id)stringWithCharacters:(const unichar *)chars length:(NSUInteger)len {
    NSString *s = [[[NSString alloc] init] autorelease];
    s->_len = len;
    s->_chars = (UChar *)(malloc)((len + 1) * sizeof(UChar));
    s->_utf8 = (char *)(malloc)(len + 1);
    for (NSUInteger i = 0; i < len; i++) {
        s->_chars[i] = chars[i];
        s->_utf8[i] = chars[i] < 128 ? (char)chars[i] : '?';
    }
    s->_chars[len] = 0;
    s->_utf8[len] = '\0';
    return s;
}
+ (id)stringWithUTF8String:(const char *)c {
    NSUInteger n = c ? strlen(c) : 0;
    UChar *u = (UChar *)(malloc)((n + 1) * sizeof(UChar));
    for (NSUInteger i = 0; i < n; i++) u[i] = (UChar)(unsigned char)c[i];
    NSString *r = [NSString stringWithCharacters:u length:n];
    (free)(u);
    return r;
}
- (void)dealloc { (free)(_chars); (free)(_utf8); [super dealloc]; }
- (NSUInteger)length { return _len; }
- (unichar)characterAtIndex:(NSUInteger)idx { return _chars[idx]; }
- (void)getCharacters:(unichar *)buf range:(NSRange)r { memcpy(buf, _chars + r.location, r.length * sizeof(UChar)); }
- (const char *)UTF8String { return _utf8 ? _utf8 : ""; }
- (BOOL)isEqualToString:(NSString *)other { return str_eq_u(self, other); }
@end

@implementation NSMutableString
+ (id)string {
    NSMutableString *s = [[[NSMutableString alloc] init] autorelease];
    s->_cap = 64;
    s->_chars = (UChar *)(malloc)(64 * sizeof(UChar));
    s->_utf8 = (char *)(malloc)(64);
    s->_utf8[0] = '\0';
    return s;
}
- (void)appendString:(NSString *)s {
    NSUInteger n = [s length];
    if (_len + n + 1 > _cap) {
        _cap = (_len + n + 1) * 2;
        _chars = (UChar *)(realloc)(_chars, _cap * sizeof(UChar));
        _utf8 = (char *)(realloc)(_utf8, _cap);
    }
    if (n > 0) [s getCharacters:_chars + _len range:NSMakeRange(0, n)];
    memcpy(_utf8 + _len, [s UTF8String], n);
    _len += n;
    _chars[_len] = 0;
    _utf8[_len] = '\0';
}
- (void)appendFormat:(NSString *)fmt, ... {
    va_list ap;
    va_start(ap, fmt);
    int ch = va_arg(ap, int);
    va_end(ap);
    char b[2] = { (char)ch, '\0' };
    [self appendString:[NSString stringWithUTF8String:b]];
}
@end

@implementation MockConstString
- (id)retain { return self; }
- (oneway void)release {}
- (id)autorelease { return self; }
- (NSUInteger)length { return _len; }
- (unichar)characterAtIndex:(NSUInteger)idx { return (unichar)(unsigned char)_bytes[idx]; }
- (void)getCharacters:(unichar *)buf range:(NSRange)r {
    for (NSUInteger i = 0; i < r.length; i++) buf[i] = (UChar)(unsigned char)_bytes[r.location + i];
}
- (const char *)UTF8String { return _bytes ? _bytes : ""; }
- (BOOL)isEqualToString:(NSString *)other { return str_eq_u((id)self, other); }
@end

@implementation NSArray
- (void)dealloc { for (NSUInteger i = 0; i < _count; i++) [_items[i] release]; [super dealloc]; }
- (NSUInteger)count { return _count; }
- (id)objectAtIndex:(NSUInteger)idx { return _items[idx]; }
- (NSString *)componentsJoinedByString:(NSString *)sep {
    (void)sep;
    g_joined_called++;
    NSMutableString *ms = [NSMutableString string];
    for (NSUInteger i = 0; i < _count; i++) [ms appendString:_items[i]];
    return ms;
}
@end

@implementation NSMutableArray
+ (id)array { return [[[NSMutableArray alloc] init] autorelease]; }
- (void)addObject:(id)obj { if (_count < 16) _items[_count++] = [obj retain]; }
@end

@implementation NSDate
+ (id)date { return [[[NSDate alloc] init] autorelease]; }
- (NSDate *)dateByAddingTimeInterval:(NSTimeInterval)ti { NSDate *d = [NSDate date]; d->_at = _at + ti; return d; }
- (NSTimeInterval)timeIntervalSinceDate:(NSDate *)other { return _at - (other ? other->_at : 0); }
- (NSComparisonResult)compare:(NSDate *)other { return _at < other->_at ? NSOrderedAscending : 0; }
@end

@implementation NSDateComponents
- (id)init {
    self = [super init];
    if (self) year = month = weekOfMonth = day = hour = minute = second = NSUndefinedDateComponent;
    return self;
}
- (NSInteger)year { return year; } - (void)setYear:(NSInteger)v { year = v; }
- (NSInteger)month { return month; } - (void)setMonth:(NSInteger)v { month = v; }
- (NSInteger)weekOfMonth { return weekOfMonth; } - (void)setWeekOfMonth:(NSInteger)v { weekOfMonth = v; }
- (NSInteger)day { return day; } - (void)setDay:(NSInteger)v { day = v; }
- (NSInteger)hour { return hour; } - (void)setHour:(NSInteger)v { hour = v; }
- (NSInteger)minute { return minute; } - (void)setMinute:(NSInteger)v { minute = v; }
- (NSInteger)second { return second; } - (void)setSecond:(NSInteger)v { second = v; }
- (id)calendar { return nil; }
@end

@implementation NSLocale
+ (id)currentLocale { return g_nil_locale ? nil : [[[NSLocale alloc] init] autorelease]; }
+ (id)localeWithLocaleIdentifier:(NSString *)ident { (void)ident; return [[[NSLocale alloc] init] autorelease]; }
- (NSString *)localeIdentifier { return g_nil_locale ? nil : @"en_US"; }
@end

@implementation NSCalendar
+ (id)autoupdatingCurrentCalendar { return [[[NSCalendar alloc] init] autorelease]; }
- (id)initWithCalendarIdentifier:(NSString *)ident { (void)ident; return self; }
- (id)copy { return [self retain]; }
- (NSLocale *)locale { return g_nil_locale ? nil : [NSLocale currentLocale]; }
- (void)setLocale:(NSLocale *)loc { (void)loc; }
- (NSDate *)dateByAddingComponents:(NSDateComponents *)c toDate:(NSDate *)d options:(NSUInteger)opts {
    (void)c; (void)opts;
    return d;
}
- (NSDateComponents *)components:(NSCalendarUnit)units fromDate:(NSDate *)a toDate:(NSDate *)b options:(NSUInteger)opts {
    (void)units; (void)a; (void)b; (void)opts;
    NSDateComponents *c = [[[NSDateComponents alloc] init] autorelease];
    c->year = c->month = c->weekOfMonth = 0;
    c->day = g_diff_d; c->hour = g_diff_h; c->minute = g_diff_m; c->second = g_diff_s;
    return c;
}
@end

@implementation NSException
+ (void)raise:(NSString *)name format:(NSString *)fmt, ... { (void)name; (void)fmt; g_raised++; }
@end

static int g_dummy_icu = 1;
static UResourceBundle *ures_open(const char *p, const char *loc, UErrorCode *err) {
    (void)p;
    if (loc) mock_strlcpy(g_last_ures_loc, loc, sizeof(g_last_ures_loc));
    else g_last_ures_loc[0] = '\0';
    if (g_fail_ures_open) { *err = U_MISSING_RESOURCE_ERROR; return NULL; }
    *err = 0;
    return (UResourceBundle *)&g_dummy_icu;
}
static UResourceBundle *ures_getByKey(UResourceBundle *b, const char *k, UResourceBundle *f, UErrorCode *err) { (void)b; (void)k; (void)f; *err = 0; return (UResourceBundle *)&g_dummy_icu; }
static const UChar *ures_getStringByKey(UResourceBundle *b, const char *k, int32_t *len, UErrorCode *err) {
    (void)b; (void)k;
    if (g_parent_loop || g_parent_unterminated) { *err = U_MISSING_RESOURCE_ERROR; *len = 0; return NULL; }
    static const UChar pat[] = { 'h', ':', 'm', 'm', ':', 's', 's' };
    *err = 0; *len = 7; return pat;
}
static void ures_close(UResourceBundle *b) { (void)b; }
static int32_t uloc_getParent(const char *loc, char *parent, int32_t cap, UErrorCode *err) {
    if ((g_parent_loop || g_parent_unterminated) && ++g_parent_calls > 16) mock_die("uloc_getParent infinite loop");
    if (g_parent_unterminated) { memset(parent, 'a', (size_t)cap); *err = -124; return cap; }
    *err = 0;
    if (g_parent_loop) { mock_strlcpy(parent, loc, (size_t)cap); return (int32_t)strlen(parent); }
    parent[0] = '\0'; return 0;
}
static UNumberFormat *unum_open(int s, const UChar *p, int32_t pl, const char *loc, void *pe, UErrorCode *err) {
    (void)s; (void)p; (void)pl; (void)pe;
    if (loc) mock_strlcpy(g_last_unum_loc, loc, sizeof(g_last_unum_loc));
    else g_last_unum_loc[0] = '\0';
    *err = 0;
    return (UNumberFormat *)&g_dummy_icu;
}
static void unum_setAttribute(UNumberFormat *f, int a, int32_t v) { (void)f; (void)a; (void)v; }
static int32_t unum_formatDouble(UNumberFormat *f, double v, UChar *buf, int32_t cap, void *pos, UErrorCode *err) {
    (void)f; (void)pos;
    if (g_neg_len) { *err = 0; return -1; }
    if (g_overflow_once) { g_overflow_once = 0; *err = U_BUFFER_OVERFLOW_ERROR; return g_overflow_len; }
    char tmp[64];
    int n = snprintf(tmp, sizeof(tmp), "%d", (int)v);
    if (n > cap) { *err = U_BUFFER_OVERFLOW_ERROR; return n; }
    for (int i = 0; i < n; i++) buf[i] = (UChar)tmp[i];
    *err = 0; return n;
}
static void unum_close(UNumberFormat *f) { (void)f; }
static UAMeasureFormat *uameasfmt_open(const char *loc, UAMeasureFormatWidth w, UNumberFormat *nf, UErrorCode *err) {
    (void)loc; (void)w; (void)nf; g_uameasfmt_opens++; *err = 0; return (UAMeasureFormat *)&g_dummy_icu;
}
static int32_t uameasfmt_format(UAMeasureFormat *f, double v, UAMeasureUnit u, UChar *buf, int32_t cap, UErrorCode *err) {
    (void)f; (void)u;
    int n = g_long_measure ? 270 : snprintf(NULL, 0, "%dd", (int)v);
    if (n > cap) { *err = U_BUFFER_OVERFLOW_ERROR; return n; }
    if (g_long_measure) { for (int i = 0; i < n; i++) buf[i] = 'x'; }
    else { char t[32]; snprintf(t, sizeof(t), "%dd", (int)v); for (int i = 0; i < n; i++) buf[i] = (UChar)t[i]; }
    *err = 0; return n;
}
static int32_t uameasfmt_formatMultiple(UAMeasureFormat *f, const UAMeasure *m, int32_t cnt, UChar *buf, int32_t cap, UErrorCode *err) {
    (void)f; (void)m; (void)cnt; (void)buf; (void)cap; *err = 0; return 0;
}
static void uameasfmt_close(UAMeasureFormat *f) { (void)f; }
static UListFormatter *ulistfmt_openForType(const char *loc, int t, UListFormatterWidth w, UErrorCode *err) {
    (void)loc; (void)t; (void)w; g_ulistfmt_opens++; *err = 0; return (UListFormatter *)&g_dummy_icu;
}
static int32_t ulistfmt_format(UListFormatter *f, const UChar *const *strs, const int32_t *lens, int32_t cnt, UChar *buf, int32_t cap, UErrorCode *err) {
    (void)f;
    int32_t total = 0;
    for (int32_t i = 0; i < cnt; i++) total += lens[i] + (i > 0 ? 1 : 0);
    if (total > cap) { *err = U_BUFFER_OVERFLOW_ERROR; return total; }
    int32_t off = 0;
    for (int32_t i = 0; i < cnt; i++) {
        if (i > 0) buf[off++] = ' ';
        memcpy(buf + off, strs[i], (size_t)lens[i] * sizeof(UChar));
        off += lens[i];
    }
    *err = 0; return off;
}
static void ulistfmt_close(UListFormatter *f) { (void)f; }
