// SPDX-License-Identifier: GPL-3.0-or-later
#include "mock_objc.inc"
#include "mock_cf.inc"
#include "nsnumberformatter_body.inc"

static int g_pass = 0;
static int g_fail = 0;

static void check(int cond, const char *name) {
    if (cond) {
        g_pass++;
    } else {
        g_fail++;
        fprintf(stderr, "FAIL: %s\n", name);
    }
}

static int g_sub_materialize = 0;
static int g_sub_fail_init = 0;
@interface SubNumberFormatter : NSNumberFormatter
@end
@implementation SubNumberFormatter
- (id)init {
    if (g_sub_fail_init) { g_sub_fail_init = 0; [self release]; return nil; }
    self = [super init];
    if (self && g_sub_materialize) [self _regenerateFormatter];
    return self;
}
@end

@interface NilCopyString : NSString
@end
@implementation NilCopyString
- (id)copyWithZone:(NSZone *)zone { (void)zone; return nil; }
@end

int main(void) {
    reset_counters();

    /* 1. +localizedStringFromNumber:nil skips alloc & CF create */
    NSString *nilStr = [NSNumberFormatter localizedStringFromNumber:nil numberStyle:NSNumberFormatterDecimalStyle];
    check(nilStr == nil, "localizedStringFromNumber:nil returns nil");
    check(g_nf_alloc_calls == 0 && g_cf_create_calls == 0, "localizedStringFromNumber:nil allocates nothing");

    /* 2. -init respects defaultBehavior and handles _attributes OOM */
    [NSNumberFormatter setDefaultFormatterBehavior:NSNumberFormatterBehaviorDefault];
    NSNumberFormatter *fdef = [[NSNumberFormatter alloc] init];
    check(fdef != nil && [fdef formatterBehavior] == NSNumberFormatterBehavior10_4, "init defaults to 10_4 when Default");
    [fdef release];

    [NSNumberFormatter setDefaultFormatterBehavior:(NSNumberFormatterBehavior)0x100000410UL];
    NSNumberFormatter *fbeh = [[NSNumberFormatter alloc] init];
    check(fbeh != nil && [fbeh formatterBehavior] == (NSNumberFormatterBehavior)0x100000410UL, "init respects full-width defaultBehavior");
    [fbeh release];
    [NSNumberFormatter setDefaultFormatterBehavior:NSNumberFormatterBehaviorDefault];

    g_fail_next_dict_alloc = 1;
    NSNumberFormatter *foom = [[NSNumberFormatter alloc] init];
    check(foom == nil, "init returns nil on _attributes OOM");

    /* 3. -copyWithZone: subclass preservation, stale _formatter clear, OOM guards */
    SubNumberFormatter *sub = [[SubNumberFormatter alloc] init];
    [sub setNumberStyle:NSNumberFormatterDecimalStyle];
    [sub setDecimalSeparator:@","];
    g_sub_materialize = 1;
    SubNumberFormatter *subCopy = [sub copy];
    g_sub_materialize = 0;
    check(subCopy != nil && [subCopy class] == [SubNumberFormatter class], "copyWithZone preserves subclass");
    check(subCopy->_formatter == NULL, "copyWithZone clears stale _formatter from subclass init");
    check([[subCopy decimalSeparator] isEqualToString:@","], "copyWithZone copies attributes and regenerates");
    [subCopy setDecimalSeparator:@"_"];
    check([[sub decimalSeparator] isEqualToString:@","], "mutating copy does not mutate original");

    g_sub_fail_init = 1;
    check([sub copy] == nil, "copyWithZone returns nil on subclass init OOM");
    g_fail_next_dict_mcopy = 1;
    check([sub copy] == nil, "copyWithZone returns nil on mutableCopy OOM");
    [subCopy release];
    [sub release];

    /* 4. Lazy _reset, setNumberStyle: no-op/format clearing/no temp NSArray/full width */
    mock_drain_pool();
    reset_counters();
    NSNumberFormatter *fl = [[NSNumberFormatter alloc] init];
    [fl setNumberStyle:NSNumberFormatterDecimalStyle];
    [fl setLocale:[[[NSLocale alloc] initWithLocaleIdentifier:@"fr_FR"] autorelease]];
    check(g_cf_create_calls == 0, "setNumberStyle and setLocale stay lazy");
    check(g_array_alloc_calls == 0, "setNumberStyle allocates no temp NSArray");
    check([fl stringFromNumber:[NSNumber numberWithInt:1]] != nil && g_cf_create_calls == 1, "first format creates CF formatter once");

    int relBefore = g_cf_release_calls;
    [fl setNumberStyle:NSNumberFormatterDecimalStyle];
    check(g_cf_release_calls == relBefore && fl->_formatter != NULL, "unchanged setNumberStyle without custom format is no-op");

    [fl setFormat:@"0.0;'zero';-0.0"];
    check(fl->_formatter == NULL, "setFormat clears _formatter");
    [fl setNumberStyle:NSNumberFormatterDecimalStyle];
    check([fl->_attributes objectForKey:@"positiveFormat"] == nil &&
          [fl->_attributes objectForKey:@"zeroFormat"] == nil &&
          [fl->_attributes objectForKey:@"negativeFormat"] == nil,
          "setNumberStyle same style still clears custom format keys");

    [fl setNumberStyle:(NSNumberFormatterStyle)0x100000002UL];
    check([[fl->_attributes objectForKey:@"style"] unsignedIntegerValue] == 0x100000002UL, "setNumberStyle keeps full NSUInteger width");
    check([fl numberStyle] == NSNumberFormatterDecimalStyle, "full-width unknown style clamps to DecimalStyle, not CurrencyStyle");

    /* 5. setLocale:nil tracks currentLocale changes & no-op checks */
    mock_set_current_locale("en_US");
    [fl setNumberStyle:NSNumberFormatterDecimalStyle];
    [fl setLocale:nil];
    check([[fl locale].localeIdentifier isEqualToString:@"en_US"], "setLocale:nil uses currentLocale");
    relBefore = g_cf_release_calls;
    [fl setLocale:nil];
    check(g_cf_release_calls == relBefore, "repeated setLocale:nil is no-op");
    mock_set_current_locale("de_DE");
    [fl setLocale:nil];
    check(fl->_formatter == NULL, "setLocale:nil clears stale _formatter after currentLocale change");
    check([[fl locale].localeIdentifier isEqualToString:@"de_DE"], "setLocale:nil tracks later currentLocale change");
    NSLocale *jp = [[[NSLocale alloc] initWithLocaleIdentifier:@"ja_JP"] autorelease];
    [fl setLocale:jp];
    check(fl->_formatter == NULL, "setLocale changes clear _formatter lazily");
    [fl locale];
    relBefore = g_cf_release_calls;
    [fl setLocale:[[[NSLocale alloc] initWithLocaleIdentifier:@"ja_JP"] autorelease]];
    check(g_cf_release_calls == relBefore, "equal setLocale is no-op");

    /* 6. formatterBehavior full width + clears formatter on change */
    [fl setFormatterBehavior:(NSNumberFormatterBehavior)0x100000410UL];
    check([fl formatterBehavior] == (NSNumberFormatterBehavior)0x100000410UL, "formatterBehavior keeps full NSUInteger width");
    check(fl->_formatter == NULL, "setFormatterBehavior clears _formatter on change");
    [fl locale];
    relBefore = g_cf_release_calls;
    [fl setFormatterBehavior:(NSNumberFormatterBehavior)0x100000410UL];
    check(g_cf_release_calls == relBefore, "unchanged setFormatterBehavior is no-op");
    [fl release];

    /* 7. _formatter == NULL guards (g_fail_cf_create) */
    NSNumberFormatter *fnull = [[NSNumberFormatter alloc] init];
    [fnull setNumberStyle:NSNumberFormatterPercentStyle];
    [fnull setDecimalSeparator:@"!"];
    [fnull setUsesGroupingSeparator:YES];
    [fnull setMinimumIntegerDigits:5];
    g_fail_cf_create = 1;
    check([fnull stringFromNumber:[NSNumber numberWithInt:1]] == nil, "stringFromNumber NULL formatter");
    check([fnull numberFromString:@"1"] == nil, "numberFromString NULL formatter");
    check([fnull numberStyle] == NSNumberFormatterPercentStyle, "numberStyle NULL formatter fallback");
    check([fnull locale] != nil, "locale NULL formatter fallback");
    check([fnull positiveFormat] == nil, "positiveFormat NULL formatter");
    check([[fnull decimalSeparator] isEqualToString:@"!"], "GET_ID NULL formatter fallback");
    check([fnull usesGroupingSeparator] == YES, "GET_BOOL NULL formatter fallback");
    check([fnull minimumIntegerDigits] == 5, "GET_UNSIGNEDINTEGER NULL formatter fallback");
    g_fail_cf_create = 0;
    [fnull release];

    /* 8. zeroFormatter == NULL guard */
    NSNumberFormatter *fz = [[NSNumberFormatter alloc] init];
    [fz setFormat:@"0.0;0.00;-0.0"];
    g_fail_second_cf_create = 1;
    check([fz stringFromNumber:[NSNumber numberWithInt:0]] != nil && g_fail_second_cf_create == 2,
          "zeroFormatter NULL hit and does not crash");
    g_fail_second_cf_create = 0;
    [fz release];

    /* 9. SpellOutStyle / RBNF: NULL GetFormat & CF-ignored properties */
    NSNumberFormatter *frb = [[NSNumberFormatter alloc] init];
    [frb setNumberStyle:NSNumberFormatterSpellOutStyle];
    check([frb positiveFormat] == nil, "SpellOutStyle positiveFormat returns nil without crashing");
    [frb setNegativeFormat:@"-#"];
    check([frb stringFromNumber:[NSNumber numberWithInt:1]] != nil, "SpellOutStyle regen with negativeFormat and NULL GetFormat");
    [frb setDecimalSeparator:@","];
    [frb setUsesGroupingSeparator:YES];
    [frb setGroupingSize:3];
    [frb setLenient:YES];
    check([frb decimalSeparator] == nil, "SpellOutStyle decimalSeparator queries CF (nil)");
    check([frb usesGroupingSeparator] == NO, "SpellOutStyle usesGroupingSeparator queries CF (NO)");
    check([frb groupingSize] == 0, "SpellOutStyle groupingSize queries CF (0)");
    check([frb isLenient] == YES, "SpellOutStyle isLenient preserved");
    [frb release];

    /* 10. All 38 CF property keys replayed in exact order */
    mock_drain_pool();
    NSNumberFormatter *fall = [[NSNumberFormatter alloc] init];
    const CFStringRef expectedKeys[38] = {
        kCFNumberFormatterCurrencyCode, kCFNumberFormatterDecimalSeparator,
        kCFNumberFormatterCurrencyDecimalSeparator, kCFNumberFormatterAlwaysShowDecimalSeparator,
        kCFNumberFormatterGroupingSeparator, kCFNumberFormatterUseGroupingSeparator,
        kCFNumberFormatterPercentSymbol, kCFNumberFormatterZeroSymbol,
        kCFNumberFormatterNaNSymbol, kCFNumberFormatterInfinitySymbol,
        kCFNumberFormatterMinusSign, kCFNumberFormatterPlusSign,
        kCFNumberFormatterCurrencySymbol, kCFNumberFormatterExponentSymbol,
        kCFNumberFormatterMinIntegerDigits, kCFNumberFormatterMaxIntegerDigits,
        kCFNumberFormatterMinFractionDigits, kCFNumberFormatterMaxFractionDigits,
        kCFNumberFormatterGroupingSize, kCFNumberFormatterSecondaryGroupingSize,
        kCFNumberFormatterRoundingMode, kCFNumberFormatterRoundingIncrement,
        kCFNumberFormatterFormatWidth, kCFNumberFormatterPaddingPosition,
        kCFNumberFormatterPaddingCharacter, kCFNumberFormatterDefaultFormat,
        kCFNumberFormatterMultiplier, kCFNumberFormatterPositivePrefix,
        kCFNumberFormatterPositiveSuffix, kCFNumberFormatterNegativePrefix,
        kCFNumberFormatterNegativeSuffix, kCFNumberFormatterPerMillSymbol,
        kCFNumberFormatterInternationalCurrencySymbol, kCFNumberFormatterCurrencyGroupingSeparator,
        kCFNumberFormatterIsLenient, kCFNumberFormatterUseSignificantDigits,
        kCFNumberFormatterMinSignificantDigits, kCFNumberFormatterMaxSignificantDigits
    };
    for (int i = 0; i < 38; i++) {
        [fall->_attributes setObject:[NSNumber numberWithInt:i] forKey:(id)expectedKeys[i]];
    }
    reset_counters();
    [fall _regenerateFormatter];
    int orderOk = (g_cf_set_prop_calls == 38 && g_prop_order_count == 38);
    for (int i = 0; i < 38 && orderOk; i++) {
        if (g_prop_order[i] != expectedKeys[i]) orderOk = 0;
    }
    check(orderOk, "all 38 CF property keys replayed in exact order");
    [fall release];

    /* 11. Zero autorelease on GET_BOOL/GET_UNSIGNEDINTEGER, SET_ID nil/copy/no-op */
    mock_drain_pool();
    NSNumberFormatter *fp = [[NSNumberFormatter alloc] init];
    [fp setNumberStyle:NSNumberFormatterDecimalStyle];
    [fp setUsesGroupingSeparator:YES];
    [fp setGroupingSize:4];
    [fp _regenerateFormatter];
    mock_drain_pool();
    int poolBefore = g_pool_count;
    check([fp usesGroupingSeparator] == YES && [fp groupingSize] == 4, "GET_BOOL and GET_UNSIGNEDINTEGER read CF values");
    check(g_pool_count == poolBefore, "GET_BOOL and GET_UNSIGNEDINTEGER add 0 autoreleased objects");

    reset_counters();
    [fp setUsesGroupingSeparator:YES];
    [fp setGroupingSize:4];
    check(g_cf_set_prop_calls == 1, "SET_BOOL skips unchanged; SET_UNSIGNEDINTEGER forwards to live CF");

    /* Coupled ICU min/max fraction digits must not drift under repeated setMaximumFractionDigits: */
    [fp setMaximumFractionDigits:3];
    [fp setMinimumFractionDigits:5];
    check([fp maximumFractionDigits] == 5, "ICU coupling raises maxFractionDigits to min");
    [fp setMaximumFractionDigits:3];
    check([fp maximumFractionDigits] == 3, "repeated setMaximumFractionDigits:3 updates live CF");

    /* copy returning nil must not crash CF or clobber existing key */
    NilCopyString *ncs = [[NilCopyString alloc] initWithUTF8String:"BAD"];
    [fp setDecimalSeparator:@"SEP"];
    [fp setDecimalSeparator:ncs];
    check([[fp decimalSeparator] isEqualToString:@"SEP"], "SET_ID ignores nil copy without crashing CF");
    [fp setNilSymbol:@"KEEP"];
    [fp setNilSymbol:ncs];
    check([[fp nilSymbol] isEqualToString:@"KEEP"], "_setCopiedObject ignores nil copy");
    [ncs release];

    NSMutableString *ms = [[NSMutableString alloc] initWithUTF8String:"SEP"];
    [fp setDecimalSeparator:ms];
    [ms setString:@"MUT"];
    check([[fp decimalSeparator] isEqualToString:@"SEP"], "SET_ID copies mutable string input");
    [ms release];

    reset_counters();
    [fp setDecimalSeparator:@"SEP"];
    check(g_cf_set_prop_calls == 0, "unchanged SET_ID is no-op");

    [fp setDecimalSeparator:nil];
    check(fp->_formatter == NULL && [fp->_attributes objectForKey:(id)kCFNumberFormatterDecimalSeparator] == nil,
          "SET_ID nil removes key and clears _formatter without crashing CF");
    check([[fp decimalSeparator] isEqualToString:@"."], "SET_ID nil restores locale default after regen");
    relBefore = g_cf_release_calls;
    [fp setDecimalSeparator:nil];
    check(g_cf_release_calls == relBefore, "repeated SET_ID nil is no-op");

    /* 12. setZeroSymbol: copy & no-op */
    NSMutableString *zs = [[NSMutableString alloc] initWithUTF8String:"Z"];
    [fp setZeroSymbol:zs];
    [zs setString:@"X"];
    check([[fp zeroSymbol] isEqualToString:@"Z"], "setZeroSymbol copies mutable string");
    [zs release];
    [fp _regenerateFormatter];
    relBefore = g_cf_release_calls;
    [fp setZeroSymbol:@"Z"];
    check(g_cf_release_calls == relBefore, "unchanged setZeroSymbol is no-op");
    [fp setZeroSymbol:nil];
    check(fp->_formatter == NULL && [fp zeroSymbol] == nil, "setZeroSymbol:nil clears formatter");

    /* 13. All 12 @property (copy) stored setters copy mutable inputs & handle nil */
    MockMutableNumber *mn = [[MockMutableNumber alloc] init];
    [mn setUnsignedIntegerValue:10];
    [fp setMinimum:mn]; [fp setMaximum:mn];
    [mn setUnsignedIntegerValue:99];
    check([[fp minimum] unsignedIntegerValue] == 10 && [[fp maximum] unsignedIntegerValue] == 10, "min/max copy mutable number");
    [fp setMinimum:nil]; [fp setMaximum:nil];
    check([fp minimum] == nil && [fp maximum] == nil, "min/max accept nil");
    [mn release];

    NSMutableString *sym = [[NSMutableString alloc] initWithUTF8String:"S"];
    [fp setNilSymbol:sym]; [fp setPositiveInfinitySymbol:sym]; [fp setNegativeInfinitySymbol:sym];
    [sym setString:@"M"];
    check([[fp nilSymbol] isEqualToString:@"S"] && [[fp positiveInfinitySymbol] isEqualToString:@"S"] &&
          [[fp negativeInfinitySymbol] isEqualToString:@"S"], "stored symbols copy mutable strings");
    [fp setNilSymbol:nil]; [fp setPositiveInfinitySymbol:nil]; [fp setNegativeInfinitySymbol:nil];
    check([fp nilSymbol] == nil && [fp positiveInfinitySymbol] == nil && [fp negativeInfinitySymbol] == nil,
          "stored symbols handle nil safely");
    [sym release];

    NSMutableDictionary *td = [[NSMutableDictionary alloc] init];
    [td setObject:@"v" forKey:@"k"];
    [fp setTextAttributesForNegativeValues:td]; [fp setTextAttributesForPositiveValues:td];
    [fp setTextAttributesForZero:td]; [fp setTextAttributesForNil:td];
    [fp setTextAttributesForNotANumber:td]; [fp setTextAttributesForPositiveInfinity:td];
    [fp setTextAttributesForNegativeInfinity:td];
    [td setObject:@"changed" forKey:@"k"];
    check([[[fp textAttributesForNegativeValues] objectForKey:@"k"] isEqualToString:@"v"] &&
          [[[fp textAttributesForPositiveValues] objectForKey:@"k"] isEqualToString:@"v"] &&
          [[[fp textAttributesForZero] objectForKey:@"k"] isEqualToString:@"v"] &&
          [[[fp textAttributesForNil] objectForKey:@"k"] isEqualToString:@"v"] &&
          [[[fp textAttributesForNotANumber] objectForKey:@"k"] isEqualToString:@"v"] &&
          [[[fp textAttributesForPositiveInfinity] objectForKey:@"k"] isEqualToString:@"v"] &&
          [[[fp textAttributesForNegativeInfinity] objectForKey:@"k"] isEqualToString:@"v"],
          "all 7 textAttributesFor* copy mutable dictionary");
    [fp setTextAttributesForNegativeValues:nil]; [fp setTextAttributesForPositiveValues:nil];
    [fp setTextAttributesForZero:nil]; [fp setTextAttributesForNil:nil];
    [fp setTextAttributesForNotANumber:nil]; [fp setTextAttributesForPositiveInfinity:nil];
    [fp setTextAttributesForNegativeInfinity:nil];
    check([fp textAttributesForNegativeValues] == nil && [fp textAttributesForPositiveValues] == nil &&
          [fp textAttributesForZero] == nil && [fp textAttributesForNil] == nil &&
          [fp textAttributesForNotANumber] == nil && [fp textAttributesForPositiveInfinity] == nil &&
          [fp textAttributesForNegativeInfinity] == nil,
          "all 7 textAttributesFor* accept nil");
    [td release];
    [fp release];

    mock_drain_pool();
    check(g_cf_live == 0, "no leaked CFNumberFormatter instances");
    printf("PASS=%d FAIL=%d cf_live=%d cf_create=%d cf_release=%d\n",
           g_pass, g_fail, g_cf_live, g_cf_create_calls, g_cf_release_calls);
    return g_fail ? 1 : 0;
}
