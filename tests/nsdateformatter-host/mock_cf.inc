// SPDX-License-Identifier: GPL-3.0-or-later
@implementation NSDate
+ (id)dateWithTimeIntervalSinceReferenceDate:(NSTimeInterval)t {
    NSDate *d = [[NSDate alloc] init];
    d->_t = t;
    return [d autorelease];
}
- (NSTimeInterval)timeIntervalSinceReferenceDate { return _t; }
- (id)dateWithCalendarFormat:(NSString *)fmt timeZone:(id)tz {
    (void)fmt; (void)tz;
    NSCalendarDate *cd = [[NSCalendarDate alloc] init];
    cd->_t = _t;
    return [cd autorelease];
}
- (BOOL)isEqual:(id)other {
    if (!other || ![other isKindOfClass:[NSDate class]]) return NO;
    return _t == ((NSDate *)other)->_t;
}
- (id)copyWithZone:(NSZone *)zone {
    (void)zone;
    NSDate *d = [[NSDate alloc] init];
    d->_t = _t;
    return d;
}
@end

@implementation NSCalendarDate
+ (id)dateWithString:(NSString *)s calendarFormat:(NSString *)fmt locale:(id)loc {
    (void)fmt; (void)loc;
    if (!s || [s length] == 0) return nil;
    return [NSDate dateWithTimeIntervalSinceReferenceDate:100.0];
}
+ (id)dateWithNaturalLanguageString:(NSString *)s locale:(id)loc {
    (void)s; (void)loc;
    return nil;
}
- (NSString *)descriptionWithCalendarFormat:(NSString *)fmt locale:(id)loc {
    (void)loc;
    return fmt ? fmt : @"<caldate>";
}
@end

static NSLocale *g_cur_locale = nil;
@implementation NSLocale
+ (id)currentLocale {
    if (!g_cur_locale) g_cur_locale = [[NSLocale alloc] initWithLocaleIdentifier:@"en_US"];
    return g_cur_locale;
}
- (id)initWithLocaleIdentifier:(NSString *)ident {
    self = [super init];
    if (self) _ident = [ident copy];
    return self;
}
- (void)dealloc { [_ident release]; [super dealloc]; }
- (NSString *)localeIdentifier { return _ident; }
- (BOOL)isEqual:(id)other {
    if (!other || ![other isKindOfClass:[NSLocale class]]) return NO;
    return [_ident isEqualToString:((NSLocale *)other)->_ident];
}
@end

@implementation NSTimeZone
+ (id)timeZoneWithName:(NSString *)name {
    NSTimeZone *tz = [[NSTimeZone alloc] init];
    tz->_name = [name copy];
    return [tz autorelease];
}
- (void)dealloc { [_name release]; [super dealloc]; }
- (BOOL)isEqual:(id)other {
    if (!other || ![other isKindOfClass:[NSTimeZone class]]) return NO;
    return [_name isEqualToString:((NSTimeZone *)other)->_name];
}
@end

@implementation NSCalendar
@end

@implementation NSError
+ (id)errorWithDescription:(NSString *)desc {
    NSError *e = [[NSError alloc] init];
    e->_desc = [desc copy];
    return [e autorelease];
}
- (void)dealloc { [_desc release]; [super dealloc]; }
- (NSString *)localizedDescription { return _desc; }
@end

@implementation NSFormatter
- (id)copyWithZone:(NSZone *)zone { (void)zone; return [self retain]; }
@end

const CFStringRef kCFDateFormatterIsLenient = (CFStringRef)@"kCFDateFormatterIsLenient";
const CFStringRef kCFDateFormatterTimeZone = (CFStringRef)@"kCFDateFormatterTimeZone";
const CFStringRef kCFDateFormatterCalendarName = (CFStringRef)@"kCFDateFormatterCalendarName";
const CFStringRef kCFDateFormatterDefaultFormat = (CFStringRef)@"kCFDateFormatterDefaultFormat";
const CFStringRef kCFDateFormatterTwoDigitStartDate = (CFStringRef)@"kCFDateFormatterTwoDigitStartDate";
const CFStringRef kCFDateFormatterDefaultDate = (CFStringRef)@"kCFDateFormatterDefaultDate";
const CFStringRef kCFDateFormatterCalendar = (CFStringRef)@"kCFDateFormatterCalendar";
const CFStringRef kCFDateFormatterEraSymbols = (CFStringRef)@"kCFDateFormatterEraSymbols";
const CFStringRef kCFDateFormatterMonthSymbols = (CFStringRef)@"kCFDateFormatterMonthSymbols";
const CFStringRef kCFDateFormatterShortMonthSymbols = (CFStringRef)@"kCFDateFormatterShortMonthSymbols";
const CFStringRef kCFDateFormatterWeekdaySymbols = (CFStringRef)@"kCFDateFormatterWeekdaySymbols";
const CFStringRef kCFDateFormatterShortWeekdaySymbols = (CFStringRef)@"kCFDateFormatterShortWeekdaySymbols";
const CFStringRef kCFDateFormatterAMSymbol = (CFStringRef)@"kCFDateFormatterAMSymbol";
const CFStringRef kCFDateFormatterPMSymbol = (CFStringRef)@"kCFDateFormatterPMSymbol";
const CFStringRef kCFDateFormatterLongEraSymbols = (CFStringRef)@"kCFDateFormatterLongEraSymbols";
const CFStringRef kCFDateFormatterVeryShortMonthSymbols = (CFStringRef)@"kCFDateFormatterVeryShortMonthSymbols";
const CFStringRef kCFDateFormatterStandaloneMonthSymbols = (CFStringRef)@"kCFDateFormatterStandaloneMonthSymbols";
const CFStringRef kCFDateFormatterShortStandaloneMonthSymbols = (CFStringRef)@"kCFDateFormatterShortStandaloneMonthSymbols";
const CFStringRef kCFDateFormatterVeryShortStandaloneMonthSymbols = (CFStringRef)@"kCFDateFormatterVeryShortStandaloneMonthSymbols";
const CFStringRef kCFDateFormatterVeryShortWeekdaySymbols = (CFStringRef)@"kCFDateFormatterVeryShortWeekdaySymbols";
const CFStringRef kCFDateFormatterStandaloneWeekdaySymbols = (CFStringRef)@"kCFDateFormatterStandaloneWeekdaySymbols";
const CFStringRef kCFDateFormatterShortStandaloneWeekdaySymbols = (CFStringRef)@"kCFDateFormatterShortStandaloneWeekdaySymbols";
const CFStringRef kCFDateFormatterVeryShortStandaloneWeekdaySymbols = (CFStringRef)@"kCFDateFormatterVeryShortStandaloneWeekdaySymbols";
const CFStringRef kCFDateFormatterQuarterSymbols = (CFStringRef)@"kCFDateFormatterQuarterSymbols";
const CFStringRef kCFDateFormatterShortQuarterSymbols = (CFStringRef)@"kCFDateFormatterShortQuarterSymbols";
const CFStringRef kCFDateFormatterStandaloneQuarterSymbols = (CFStringRef)@"kCFDateFormatterStandaloneQuarterSymbols";
const CFStringRef kCFDateFormatterShortStandaloneQuarterSymbols = (CFStringRef)@"kCFDateFormatterShortStandaloneQuarterSymbols";
const CFStringRef kCFDateFormatterGregorianStartDate = (CFStringRef)@"kCFDateFormatterGregorianStartDate";
const CFStringRef kCFDateFormatterDoesRelativeDateFormattingKey = (CFStringRef)@"kCFDateFormatterDoesRelativeDateFormattingKey";

struct __CFDateFormatter {
    int rc;
    NSLocale *locale;
    CFDateFormatterStyle dstyle;
    CFDateFormatterStyle tstyle;
    NSString *format;
    BOOL has_custom_format;
    int icu_context;
    NSMutableDictionary *props;
};

static int g_cf_create_calls = 0;
static int g_cf_release_calls = 0;
static int g_cf_live = 0;
static int g_cf_set_format_calls = 0;
static int g_cf_set_prop_calls = 0;
static int g_cf_copy_prop_calls = 0;
static int g_fail_cf_create = 0;
static int g_last_icu_context = -1;

static void reset_counters(void) {
    g_cf_create_calls = 0;
    g_cf_release_calls = 0;
    g_cf_set_format_calls = 0;
    g_cf_set_prop_calls = 0;
    g_cf_copy_prop_calls = 0;
    g_last_icu_context = -1;
}

/* Registry for mock CFDateFormatter pointers so CFRelease handles both CFDateFormatter and ObjC objects safely. */
static struct __CFDateFormatter *g_df_reg[64];
static int g_df_reg_count = 0;
static void reg_df(struct __CFDateFormatter *df) {
    if (g_df_reg_count >= 64) mock_die("df reg overflow");
    g_df_reg[g_df_reg_count++] = df;
}
static int unreg_df(const void *p) {
    for (int i = 0; i < g_df_reg_count; i++) {
        if (g_df_reg[i] == p) {
            g_df_reg[i] = g_df_reg[--g_df_reg_count];
            return 1;
        }
    }
    return 0;
}

CFDateFormatterRef CFDateFormatterCreate(CFAllocatorRef alloc, CFLocaleRef locale, CFDateFormatterStyle dstyle, CFDateFormatterStyle tstyle) {
    (void)alloc;
    if (g_fail_cf_create) return NULL;
    g_cf_create_calls++;
    g_cf_live++;
    /* Mirror CFDateFormatter.c:929-930 clamping unknown styles to kCFDateFormatterMediumStyle. */
    if (dstyle > kCFDateFormatterFullStyle) dstyle = kCFDateFormatterMediumStyle;
    if (tstyle > kCFDateFormatterFullStyle) tstyle = kCFDateFormatterMediumStyle;
    struct __CFDateFormatter *df = (struct __CFDateFormatter *)calloc(1, sizeof(*df));
    df->rc = 1;
    df->locale = [(NSLocale *)(locale ? (id)locale : [NSLocale currentLocale]) retain];
    df->dstyle = dstyle;
    df->tstyle = tstyle;
    df->format = [@"default-fmt" copy];
    df->has_custom_format = NO;
    df->icu_context = UDISPCTX_CAPITALIZATION_NONE;
    df->props = [[NSMutableDictionary alloc] init];
    reg_df(df);
    return df;
}

void CFRelease(CFTypeRef cf) {
    if (!cf) mock_die("CFRelease(NULL)");
    if (unreg_df(cf)) {
        struct __CFDateFormatter *df = (struct __CFDateFormatter *)cf;
        g_cf_release_calls++;
        g_cf_live--;
        [df->locale release];
        [df->format release];
        [df->props release];
        free(df);
        return;
    }
    [(id)cf release];
}

void CFDateFormatterSetFormat(CFDateFormatterRef df, CFStringRef fmt) {
    if (!df) mock_die("CFDateFormatterSetFormat(NULL df)");
    if (!fmt) mock_die("CFDateFormatterSetFormat(NULL fmt)");
    g_cf_set_format_calls++;
    NSString *old = df->format;
    df->format = [(id)fmt copy];
    df->has_custom_format = YES;
    [old release];
}

CFStringRef CFDateFormatterGetFormat(CFDateFormatterRef df) {
    if (!df) mock_die("CFDateFormatterGetFormat(NULL)");
    return (CFStringRef)df->format;
}

CFLocaleRef CFDateFormatterGetLocale(CFDateFormatterRef df) {
    if (!df) mock_die("CFDateFormatterGetLocale(NULL)");
    return (CFLocaleRef)df->locale;
}

CFDateFormatterStyle CFDateFormatterGetDateStyle(CFDateFormatterRef df) {
    if (!df) mock_die("CFDateFormatterGetDateStyle(NULL)");
    return df->dstyle;
}

CFDateFormatterStyle CFDateFormatterGetTimeStyle(CFDateFormatterRef df) {
    if (!df) mock_die("CFDateFormatterGetTimeStyle(NULL)");
    return df->tstyle;
}

void CFDateFormatterSetProperty(CFDateFormatterRef df, CFStringRef key, CFTypeRef value) {
    if (!df) mock_die("CFDateFormatterSetProperty(NULL df)");
    if (!key) mock_die("CFDateFormatterSetProperty(NULL key)");
    if (!value) mock_die("CFDateFormatterSetProperty(NULL value)");
    g_cf_set_prop_calls++;
    [df->props setObject:(id)value forKey:(id)key];
    if (str_eq_c((id)key, @"kCFDateFormatterFormattingContextKey")) {
        df->icu_context = [(NSNumber *)value intValue];
        g_last_icu_context = df->icu_context;
    }
    if (key == kCFDateFormatterDoesRelativeDateFormattingKey ||
        key == kCFDateFormatterIsLenient ||
        key == kCFDateFormatterTimeZone ||
        key == kCFDateFormatterCalendar ||
        key == kCFDateFormatterCalendarName ||
        key == kCFDateFormatterGregorianStartDate) {
        /* Mirror CFDateFormatter.c:721: __ResetUDateFormat(df, false) drops custom format when wantRelative is true. */
        BOOL wantRelative = [[df->props objectForKey:(id)kCFDateFormatterDoesRelativeDateFormattingKey] boolValue];
        if (key == kCFDateFormatterDoesRelativeDateFormattingKey && wantRelative) {
            df->icu_context = UDISPCTX_CAPITALIZATION_FOR_UI_LIST_OR_MENU;
            g_last_icu_context = df->icu_context;
        }
        if (wantRelative && df->has_custom_format) {
            NSString *old = df->format;
            df->format = [@"default-fmt" copy];
            [old release];
        }
    }
}

CFTypeRef CFDateFormatterCopyProperty(CFDateFormatterRef df, CFStringRef key) {
    if (!df) mock_die("CFDateFormatterCopyProperty(NULL df)");
    if (!key) mock_die("CFDateFormatterCopyProperty(NULL key)");
    g_cf_copy_prop_calls++;
    id val = [df->props objectForKey:(id)key];
    if (val) return (CFTypeRef)[val retain];
    if (key == kCFDateFormatterIsLenient || key == kCFDateFormatterDoesRelativeDateFormattingKey) {
        return (CFTypeRef)[[NSNumber numberWithBool:NO] retain];
    }
    return NULL;
}

CFStringRef CFDateFormatterCreateStringWithDate(CFAllocatorRef alloc, CFDateFormatterRef df, CFDateRef date) {
    (void)alloc;
    if (!df) mock_die("CFDateFormatterCreateStringWithDate(NULL df)");
    if (!date) mock_die("CFDateFormatterCreateStringWithDate(NULL date)");
    return (CFStringRef)[df->format copy];
}

CFDateRef CFDateFormatterCreateDateFromString(CFAllocatorRef alloc, CFDateFormatterRef df, CFStringRef str, CFRange *rangep) {
    (void)alloc; (void)rangep;
    if (!df) mock_die("CFDateFormatterCreateDateFromString(NULL df)");
    if (!str) mock_die("CFDateFormatterCreateDateFromString(NULL str)");
    return (CFDateRef)[[NSDate dateWithTimeIntervalSinceReferenceDate:42.0] retain];
}

BOOL CFDateFormatterGetAbsoluteTimeFromString(CFDateFormatterRef df, CFStringRef str, CFRange *rangep, CFAbsoluteTime *atp) {
    if (!df) mock_die("CFDateFormatterGetAbsoluteTimeFromString(NULL df)");
    if (!str) mock_die("CFDateFormatterGetAbsoluteTimeFromString(NULL str)");
    if (rangep) {
        NSUInteger len = [(id)str length];
        if (rangep->location < 0 || rangep->length < 0 || (NSUInteger)rangep->location > len || (NSUInteger)rangep->length > len - (NSUInteger)rangep->location) {
            mock_die("CFDateFormatterGetAbsoluteTimeFromString OOB range");
        }
    }
    if (atp) *atp = 42.0;
    return YES;
}

CFStringRef CFDateFormatterCreateDateFormatFromTemplate(CFAllocatorRef alloc, CFStringRef tmplate, CFOptionFlags opts, CFLocaleRef locale) {
    (void)alloc; (void)opts; (void)locale;
    if (!tmplate) mock_die("CFDateFormatterCreateDateFormatFromTemplate(NULL)");
    return (CFStringRef)[@"yMMMd" copy];
}

/* Include the NSDateFormatter.m body preprocessed by run.sh */
