// SPDX-License-Identifier: GPL-3.0-or-later
static NSLocale *g_cur_locale = nil;
static void mock_set_current_locale(const char *ident) {
    [g_cur_locale release];
    g_cur_locale = [[NSLocale alloc] initWithLocaleIdentifier:[NSString stringWithUTF8String:ident]];
}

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

@implementation NSError
+ (id)errorWithDomain:(NSString *)domain code:(NSInteger)code userInfo:(NSDictionary *)info {
    (void)domain; (void)code;
    return [self errorWithDescription:[info objectForKey:NSLocalizedDescriptionKey]];
}
+ (id)errorWithDescription:(NSString *)desc {
    NSError *e = [[NSError alloc] init]; e->_desc = [desc copy]; return [e autorelease];
}
- (void)dealloc { [_desc release]; [super dealloc]; }
- (NSString *)localizedDescription { return _desc; }
@end

@implementation NSException
+ (void)raise:(NSString *)name format:(NSString *)fmt, ... {
    (void)fmt;
    NSException *e = [[NSException alloc] init];
    e->_name = [name copy];
    @throw [e autorelease];
}
- (void)dealloc { [_name release]; [super dealloc]; }
- (NSString *)name { return _name; }
@end

@implementation NSNumberFormatter (MockAttributedZero)
- (void)setAttributedStringForZero:(NSAttributedString *)string { (void)string; }
@end

@implementation NSCoder
- (BOOL)allowsKeyedCoding { return YES; }
- (id)decodeObjectForKey:(NSString *)key { (void)key; return nil; }
- (BOOL)containsValueForKey:(NSString *)key { (void)key; return NO; }
- (BOOL)decodeBoolForKey:(NSString *)key { (void)key; return NO; }
- (void)encodeBool:(BOOL)value forKey:(NSString *)key { (void)value; (void)key; }
- (void)decodeValuesOfObjCTypes:(const char *)types, ... { (void)types; }
- (void)encodeObject:(id)obj forKey:(NSString *)key { (void)obj; (void)key; }
@end

@implementation NSAttributedString
- (NSString *)string { return @""; }
@end

@implementation NSFormatter
- (id)copyWithZone:(NSZone *)zone { (void)zone; return [self retain]; }
@end

const CFStringRef kCFNumberFormatterCurrencyCode = (CFStringRef)@"kCFNumberFormatterCurrencyCode";
const CFStringRef kCFNumberFormatterDecimalSeparator = (CFStringRef)@"kCFNumberFormatterDecimalSeparator";
const CFStringRef kCFNumberFormatterCurrencyDecimalSeparator = (CFStringRef)@"kCFNumberFormatterCurrencyDecimalSeparator";
const CFStringRef kCFNumberFormatterAlwaysShowDecimalSeparator = (CFStringRef)@"kCFNumberFormatterAlwaysShowDecimalSeparator";
const CFStringRef kCFNumberFormatterGroupingSeparator = (CFStringRef)@"kCFNumberFormatterGroupingSeparator";
const CFStringRef kCFNumberFormatterUseGroupingSeparator = (CFStringRef)@"kCFNumberFormatterUseGroupingSeparator";
const CFStringRef kCFNumberFormatterPercentSymbol = (CFStringRef)@"kCFNumberFormatterPercentSymbol";
const CFStringRef kCFNumberFormatterZeroSymbol = (CFStringRef)@"kCFNumberFormatterZeroSymbol";
const CFStringRef kCFNumberFormatterNaNSymbol = (CFStringRef)@"kCFNumberFormatterNaNSymbol";
const CFStringRef kCFNumberFormatterInfinitySymbol = (CFStringRef)@"kCFNumberFormatterInfinitySymbol";
const CFStringRef kCFNumberFormatterMinusSign = (CFStringRef)@"kCFNumberFormatterMinusSign";
const CFStringRef kCFNumberFormatterPlusSign = (CFStringRef)@"kCFNumberFormatterPlusSign";
const CFStringRef kCFNumberFormatterCurrencySymbol = (CFStringRef)@"kCFNumberFormatterCurrencySymbol";
const CFStringRef kCFNumberFormatterExponentSymbol = (CFStringRef)@"kCFNumberFormatterExponentSymbol";
const CFStringRef kCFNumberFormatterMinIntegerDigits = (CFStringRef)@"kCFNumberFormatterMinIntegerDigits";
const CFStringRef kCFNumberFormatterMaxIntegerDigits = (CFStringRef)@"kCFNumberFormatterMaxIntegerDigits";
const CFStringRef kCFNumberFormatterMinFractionDigits = (CFStringRef)@"kCFNumberFormatterMinFractionDigits";
const CFStringRef kCFNumberFormatterMaxFractionDigits = (CFStringRef)@"kCFNumberFormatterMaxFractionDigits";
const CFStringRef kCFNumberFormatterGroupingSize = (CFStringRef)@"kCFNumberFormatterGroupingSize";
const CFStringRef kCFNumberFormatterSecondaryGroupingSize = (CFStringRef)@"kCFNumberFormatterSecondaryGroupingSize";
const CFStringRef kCFNumberFormatterRoundingMode = (CFStringRef)@"kCFNumberFormatterRoundingMode";
const CFStringRef kCFNumberFormatterRoundingIncrement = (CFStringRef)@"kCFNumberFormatterRoundingIncrement";
const CFStringRef kCFNumberFormatterFormatWidth = (CFStringRef)@"kCFNumberFormatterFormatWidth";
const CFStringRef kCFNumberFormatterPaddingPosition = (CFStringRef)@"kCFNumberFormatterPaddingPosition";
const CFStringRef kCFNumberFormatterPaddingCharacter = (CFStringRef)@"kCFNumberFormatterPaddingCharacter";
const CFStringRef kCFNumberFormatterDefaultFormat = (CFStringRef)@"kCFNumberFormatterDefaultFormat";
const CFStringRef kCFNumberFormatterMultiplier = (CFStringRef)@"kCFNumberFormatterMultiplier";
const CFStringRef kCFNumberFormatterPositivePrefix = (CFStringRef)@"kCFNumberFormatterPositivePrefix";
const CFStringRef kCFNumberFormatterPositiveSuffix = (CFStringRef)@"kCFNumberFormatterPositiveSuffix";
const CFStringRef kCFNumberFormatterNegativePrefix = (CFStringRef)@"kCFNumberFormatterNegativePrefix";
const CFStringRef kCFNumberFormatterNegativeSuffix = (CFStringRef)@"kCFNumberFormatterNegativeSuffix";
const CFStringRef kCFNumberFormatterPerMillSymbol = (CFStringRef)@"kCFNumberFormatterPerMillSymbol";
const CFStringRef kCFNumberFormatterInternationalCurrencySymbol = (CFStringRef)@"kCFNumberFormatterInternationalCurrencySymbol";
const CFStringRef kCFNumberFormatterCurrencyGroupingSeparator = (CFStringRef)@"kCFNumberFormatterCurrencyGroupingSeparator";
const CFStringRef kCFNumberFormatterIsLenient = (CFStringRef)@"kCFNumberFormatterIsLenient";
const CFStringRef kCFNumberFormatterUseSignificantDigits = (CFStringRef)@"kCFNumberFormatterUseSignificantDigits";
const CFStringRef kCFNumberFormatterMinSignificantDigits = (CFStringRef)@"kCFNumberFormatterMinSignificantDigits";
const CFStringRef kCFNumberFormatterMaxSignificantDigits = (CFStringRef)@"kCFNumberFormatterMaxSignificantDigits";

struct __CFNumberFormatter {
    NSLocale *locale;
    CFNumberFormatterStyle style;
    NSString *format;
    NSMutableDictionary *props;
};

static int g_cf_create_calls = 0;
static int g_cf_release_calls = 0;
static int g_cf_live = 0;
static int g_cf_set_format_calls = 0;
static int g_cf_set_prop_calls = 0;
static int g_cf_copy_prop_calls = 0;
static int g_fail_cf_create = 0;
static int g_fail_second_cf_create = 0;
static CFStringRef g_prop_order[64];
static int g_prop_order_count = 0;

static void reset_counters(void) {
    g_cf_create_calls = 0;
    g_cf_release_calls = 0;
    g_cf_set_format_calls = 0;
    g_cf_set_prop_calls = 0;
    g_cf_copy_prop_calls = 0;
    g_array_alloc_calls = 0;
    g_nf_alloc_calls = 0;
    g_prop_order_count = 0;
}

static struct __CFNumberFormatter *g_nf_reg[64];
static int g_nf_reg_count = 0;
static void reg_nf(struct __CFNumberFormatter *nf) {
    if (g_nf_reg_count >= 64) mock_die("nf reg overflow");
    g_nf_reg[g_nf_reg_count++] = nf;
}
static int unreg_nf(const void *p) {
    for (int i = 0; i < g_nf_reg_count; i++) {
        if (g_nf_reg[i] == p) {
            g_nf_reg[i] = g_nf_reg[--g_nf_reg_count];
            return 1;
        }
    }
    return 0;
}

static BOOL is_rbnf_style(CFNumberFormatterStyle s) {
    return s == kCFNumberFormatterSpellOutStyle ||
           s == kCFNumberFormatterOrdinalStyle ||
           s == kCFNumberFormatterDurationStyle;
}

CFNumberFormatterRef CFNumberFormatterCreate(CFAllocatorRef alloc, CFLocaleRef locale, CFNumberFormatterStyle style) {
    (void)alloc;
    if (g_fail_cf_create) return NULL;
    if (g_fail_second_cf_create == 2) return NULL;
    if (g_fail_second_cf_create == 1) g_fail_second_cf_create = 2;
    g_cf_create_calls++;
    g_cf_live++;
    /* Mirror CFNumberFormatter.c:130 clamping unknown styles to kCFNumberFormatterDecimalStyle. */
    if (style < 0 || style > kCFNumberFormatterDurationStyle) style = kCFNumberFormatterDecimalStyle;
    struct __CFNumberFormatter *nf = (struct __CFNumberFormatter *)calloc(1, sizeof(*nf));
    nf->locale = [(NSLocale *)(locale ? (id)locale : [NSLocale currentLocale]) retain];
    nf->style = style;
    nf->format = is_rbnf_style(style) ? nil : [@"#,##0.###" copy];
    nf->props = [[NSMutableDictionary alloc] init];
    reg_nf(nf);
    return nf;
}

void CFRelease(CFTypeRef cf) {
    if (!cf) mock_die("CFRelease(NULL)");
    if (unreg_nf(cf)) {
        struct __CFNumberFormatter *nf = (struct __CFNumberFormatter *)cf;
        g_cf_release_calls++;
        g_cf_live--;
        [nf->locale release];
        [nf->format release];
        [nf->props release];
        free(nf);
        return;
    }
    [(id)cf release];
}

void CFNumberFormatterSetFormat(CFNumberFormatterRef nf, CFStringRef fmt) {
    if (!nf) mock_die("CFNumberFormatterSetFormat(NULL nf)");
    if (!fmt) mock_die("CFNumberFormatterSetFormat(NULL fmt)");
    if (is_rbnf_style(nf->style)) return;
    g_cf_set_format_calls++;
    NSString *old = nf->format;
    nf->format = [(id)fmt copy];
    [old release];
}

CFStringRef CFNumberFormatterGetFormat(CFNumberFormatterRef nf) {
    if (!nf) mock_die("CFNumberFormatterGetFormat(NULL)");
    if (is_rbnf_style(nf->style)) return NULL;
    return (CFStringRef)nf->format;
}

CFLocaleRef CFNumberFormatterGetLocale(CFNumberFormatterRef nf) {
    if (!nf) mock_die("CFNumberFormatterGetLocale(NULL)");
    return (CFLocaleRef)nf->locale;
}

CFNumberFormatterStyle CFNumberFormatterGetStyle(CFNumberFormatterRef nf) {
    if (!nf) mock_die("CFNumberFormatterGetStyle(NULL)");
    return nf->style;
}

void CFNumberFormatterSetProperty(CFNumberFormatterRef nf, CFStringRef key, CFTypeRef value) {
    if (!nf) mock_die("CFNumberFormatterSetProperty(NULL nf)");
    if (!key) mock_die("CFNumberFormatterSetProperty(NULL key)");
    /* Mirror CFNumberFormatter.c:815-818,899-903: only ZeroSymbol and Multiplier tolerate NULL. */
    if (!value && key != kCFNumberFormatterZeroSymbol && key != kCFNumberFormatterMultiplier) {
        mock_die("CFNumberFormatterSetProperty(NULL value)");
    }
    g_cf_set_prop_calls++;
    if (g_prop_order_count < 64) g_prop_order[g_prop_order_count++] = key;
    if (is_rbnf_style(nf->style) && key != kCFNumberFormatterIsLenient) return;
    if (key == kCFNumberFormatterDefaultFormat) return;
    if (!value) {
        [nf->props removeObjectForKey:(id)key];
        return;
    }
    [nf->props setObject:(id)value forKey:(id)key];
    /* Mirror ICU DecimalFormat min <= max coupling on fraction digits. */
    if (key == kCFNumberFormatterMinFractionDigits) {
        NSUInteger mn = [(NSNumber *)value unsignedIntegerValue];
        NSNumber *mxObj = [nf->props objectForKey:(id)kCFNumberFormatterMaxFractionDigits];
        if (mxObj && mn > [mxObj unsignedIntegerValue]) {
            [nf->props setObject:[NSNumber numberWithUnsignedInteger:mn] forKey:(id)kCFNumberFormatterMaxFractionDigits];
        }
    } else if (key == kCFNumberFormatterMaxFractionDigits) {
        NSUInteger mx = [(NSNumber *)value unsignedIntegerValue];
        NSNumber *mnObj = [nf->props objectForKey:(id)kCFNumberFormatterMinFractionDigits];
        if (mnObj && mx < [mnObj unsignedIntegerValue]) {
            [nf->props setObject:[NSNumber numberWithUnsignedInteger:mx] forKey:(id)kCFNumberFormatterMinFractionDigits];
        }
    }
}

CFTypeRef CFNumberFormatterCopyProperty(CFNumberFormatterRef nf, CFStringRef key) {
    if (!nf) mock_die("CFNumberFormatterCopyProperty(NULL nf)");
    if (!key) mock_die("CFNumberFormatterCopyProperty(NULL key)");
    g_cf_copy_prop_calls++;
    if (is_rbnf_style(nf->style) && key != kCFNumberFormatterIsLenient) return NULL;
    id val = [nf->props objectForKey:(id)key];
    if (val) return (CFTypeRef)[val retain];
    if (key == kCFNumberFormatterDecimalSeparator) return (CFTypeRef)[@"." copy];
    if (key == kCFNumberFormatterUseGroupingSeparator || key == kCFNumberFormatterIsLenient) {
        return (CFTypeRef)[[NSNumber numberWithBool:NO] retain];
    }
    if (key == kCFNumberFormatterGroupingSize || key == kCFNumberFormatterMinIntegerDigits ||
        key == kCFNumberFormatterMinFractionDigits || key == kCFNumberFormatterMaxFractionDigits) {
        return (CFTypeRef)[[NSNumber numberWithUnsignedInteger:0] retain];
    }
    return NULL;
}

CFStringRef CFNumberFormatterCreateStringWithNumber(CFAllocatorRef alloc, CFNumberFormatterRef nf, CFNumberRef number) {
    (void)alloc;
    if (!nf) mock_die("CFNumberFormatterCreateStringWithNumber(NULL nf)");
    if (!number) mock_die("CFNumberFormatterCreateStringWithNumber(NULL number)");
    if ([(NSNumber *)number doubleValue] == 0.0) {
        NSString *zeroSym = [nf->props objectForKey:(id)kCFNumberFormatterZeroSymbol];
        if (zeroSym) return (CFStringRef)[zeroSym copy];
    }
    return (CFStringRef)[nf->format ? nf->format : @"spellout" copy];
}

CFNumberRef CFNumberFormatterCreateNumberFromString(CFAllocatorRef alloc, CFNumberFormatterRef nf, CFStringRef string, CFRange *rangep, CFOptionFlags options) {
    (void)alloc; (void)options;
    if (!nf) mock_die("CFNumberFormatterCreateNumberFromString(NULL nf)");
    if (!string) mock_die("CFNumberFormatterCreateNumberFromString(NULL string)");
    if (rangep) rangep->length = [(id)string length];
    return (CFNumberRef)[[NSNumber numberWithInt:42] retain];
}
