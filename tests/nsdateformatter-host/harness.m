// SPDX-License-Identifier: GPL-3.0-or-later
#include "mock_objc.inc"
#include "mock_cf.inc"
#include "nsdateformatter_body.inc"

@implementation NSDateFormatter (DarlingPublicCompletions)
- (BOOL)allowsNaturalLanguage { return NO; }
@end

@interface SubDateFormatter : NSDateFormatter
@end
@implementation SubDateFormatter
@end

@interface MaterializingSubDateFormatter : NSDateFormatter
@end
@implementation MaterializingSubDateFormatter
- (id)init {
    self = [super init];
    if (self) {
        /* Simulate a subclass that materializes _formatter during init. */
        [self locale];
    }
    return self;
}
@end

static int g_pass = 0;
static int g_fail = 0;

#define CHECK(cond, msg) do { \
    if (cond) { g_pass++; } \
    else { g_fail++; printf("FAIL line %d: %s\n", __LINE__, (msg)); } \
} while (0)

int main(void) {
    NSDate *d = [NSDate dateWithTimeIntervalSinceReferenceDate:123.0];
    NSLocale *enUS = [[[NSLocale alloc] initWithLocaleIdentifier:@"en_US"] autorelease];
    NSLocale *frFR = [[[NSLocale alloc] initWithLocaleIdentifier:@"fr_FR"] autorelease];
    NSTimeZone *utc = [NSTimeZone timeZoneWithName:@"UTC"];
    NSTimeZone *ny = [NSTimeZone timeZoneWithName:@"America/New_York"];

    /* 1. Lazy creation: configuring many properties creates 0 CFDateFormatters until needed */
    reset_counters();
    NSDateFormatter *f = [[NSDateFormatter alloc] init];
    [f setLocale:enUS];
    [f setDateStyle:NSDateFormatterMediumStyle];
    [f setTimeStyle:NSDateFormatterShortStyle];
    [f setDateFormat:@"yyyy-MM-dd"];
    [f setTimeZone:utc];
    [f setCalendar:[[[NSCalendar alloc] init] autorelease]];
    [f setFormattingContext:NSFormattingContextStandalone];
    CHECK(g_cf_create_calls == 0, "0 CFDateFormatterCreate before formatting");
    CHECK([f dateStyle] == NSDateFormatterMediumStyle, "dateStyle reads without ICU create");
    CHECK([f timeStyle] == NSDateFormatterShortStyle, "timeStyle reads without ICU create");
    CHECK(g_cf_create_calls == 0, "style getters do not trigger ICU create");
    NSString *s = [f stringFromDate:d];
    CHECK(s != nil && [s isEqualToString:@"yyyy-MM-dd"], "stringFromDate returns custom format");
    CHECK(g_cf_create_calls == 1, "exactly 1 CFDateFormatterCreate on first format");
    [f release];
    CHECK(g_cf_live == 0, "cf_live == 0 after release");

    /* 2. NSDateIntervalFormatter-style sequence: 1 CFDateFormatterCreate */
    reset_counters();
    NSDateFormatter *iv = [[NSDateFormatter alloc] init];
    [iv setLocale:enUS];
    [iv setCalendar:[[[NSCalendar alloc] init] autorelease]];
    [iv setTimeZone:utc];
    [iv setDateStyle:NSDateFormatterShortStyle];
    [iv setTimeStyle:NSDateFormatterShortStyle];
    [iv stringFromDate:d];
    [iv stringFromDate:d];
    CHECK(g_cf_create_calls == 1, "interval sequence creates 1 CFDateFormatter");
    [iv release];

    /* 3. localizedStringFromDate: 1 create, nil date: 0 creates */
    reset_counters();
    CHECK([NSDateFormatter localizedStringFromDate:nil dateStyle:NSDateFormatterShortStyle timeStyle:NSDateFormatterShortStyle] == nil, "localizedStringFromDate:nil returns nil");
    CHECK(g_cf_create_calls == 0, "localizedStringFromDate:nil creates 0");
    NSString *ls = [NSDateFormatter localizedStringFromDate:d dateStyle:NSDateFormatterShortStyle timeStyle:NSDateFormatterShortStyle];
    CHECK(ls != nil, "localizedStringFromDate returns string");
    CHECK(g_cf_create_calls == 1, "localizedStringFromDate creates 1");

    /* 4. 10_0 behavior: 0 CFDateFormatterCreate */
    reset_counters();
    NSDateFormatter *b10 = [[NSDateFormatter alloc] init];
    [b10 setFormatterBehavior:NSDateFormatterBehavior10_0];
    [b10 setDateFormat:@"%Y-%m-%d"];
    CHECK([b10 stringFromDate:d] != nil, "10_0 stringFromDate works");
    CHECK([b10 dateFromString:@"2024-02-28"] != nil, "10_0 dateFromString works");
    CHECK(g_cf_create_calls == 0, "10_0 creates 0 CFDateFormatters");
    [b10 release];

    /* 5. In-place setDateFormat: and setFormattingContext: on materialized formatter */
    reset_counters();
    NSDateFormatter *ip = [[NSDateFormatter alloc] init];
    [ip setLocale:enUS];
    [ip stringFromDate:d];
    CHECK(g_cf_create_calls == 1, "initial create == 1");
    [ip setDateFormat:@"HH:mm:ss"];
    [ip setFormattingContext:NSFormattingContextBeginningOfSentence];
    CHECK(g_cf_create_calls == 1, "in-place format/context do not recreate");
    CHECK([[ip stringFromDate:d] isEqualToString:@"HH:mm:ss"], "in-place format updated");
    [ip release];

    /* 6. No-op setters produce 0 extra CF calls; mutable calendar re-set still forwards */
    reset_counters();
    NSDateFormatter *noop = [[NSDateFormatter alloc] init];
    NSCalendar *cal = [[[NSCalendar alloc] init] autorelease];
    [noop setLocale:enUS];
    [noop setDateStyle:NSDateFormatterShortStyle];
    [noop setTimeStyle:NSDateFormatterShortStyle];
    [noop setDateFormat:@"yyyy"];
    [noop setFormattingContext:NSFormattingContextStandalone];
    [noop setLenient:YES];
    [noop setDoesRelativeDateFormatting:YES];
    [noop setTimeZone:utc];
    [noop setAMSymbol:@"AM!"];
    [noop setCalendar:cal];
    [noop stringFromDate:d];
    int before_calls = g_cf_set_prop_calls + g_cf_set_format_calls + g_cf_create_calls;
    [noop setLocale:enUS];
    [noop setDateStyle:NSDateFormatterShortStyle];
    [noop setTimeStyle:NSDateFormatterShortStyle];
    [noop setDateFormat:@"yyyy"];
    [noop setFormattingContext:NSFormattingContextStandalone];
    [noop setLenient:YES];
    [noop setDoesRelativeDateFormatting:YES];
    [noop setTimeZone:utc];
    [noop setAMSymbol:@"AM!"];
    int after_calls = g_cf_set_prop_calls + g_cf_set_format_calls + g_cf_create_calls;
    CHECK(before_calls == after_calls, "no-op setters trigger 0 extra CF calls");
    int before_copy = g_cf_copy_prop_calls;
    CHECK([noop isLenient] == YES && [noop doesRelativeDateFormatting] == YES, "bool getters read cache");
    CHECK(g_cf_copy_prop_calls == before_copy, "cached bool getters trigger 0 CFDateFormatterCopyProperty calls");
    int before_cal = g_cf_set_prop_calls;
    [noop setCalendar:cal];
    CHECK(g_cf_set_prop_calls == before_cal + 1, "mutable calendar re-set still forwards to CF");
    [noop release];

    /* 7. veryShortWeekdaySymbols bug fix + doesRelativeDateFormatting + dateFormat order */
    reset_counters();
    NSDateFormatter *sym = [[NSDateFormatter alloc] init];
    id wk[] = { @"S0", @"M1", @"T2", @"W3", @"T4", @"F5", @"S6" };
    id mo[] = { @"J0", @"F1" };
    NSArray *wkArr = [NSArray arrayWithObjects:wk count:7];
    NSArray *moArr = [NSArray arrayWithObjects:mo count:2];
    [sym setVeryShortStandaloneMonthSymbols:moArr];
    [sym setVeryShortWeekdaySymbols:wkArr];
    [sym setDateFormat:@"yyyy-MM-dd"];
    [sym setDoesRelativeDateFormatting:YES];
    CHECK([[sym veryShortWeekdaySymbols] isEqual:wkArr], "veryShortWeekdaySymbols preserved under correct key");
    CHECK([[sym veryShortStandaloneMonthSymbols] isEqual:moArr], "veryShortStandaloneMonthSymbols untouched");
    CHECK([[sym stringFromDate:d] isEqualToString:@"yyyy-MM-dd"], "dateFormat applied after doesRelativeDateFormatting");
    [sym release];

    /* 8. Copy is mutable, independent, preserves subclass */
    SubDateFormatter *sub = [[SubDateFormatter alloc] init];
    [sub setLocale:enUS];
    [sub setDateFormat:@"yyyy-MM-dd"];
    [sub setTimeZone:utc];
    [sub stringFromDate:d];
    SubDateFormatter *subCopy = [sub copy];
    CHECK([subCopy isKindOfClass:[SubDateFormatter class]], "copy preserves subclass");
    [subCopy setDateFormat:@"dd/MM/yyyy"];
    [subCopy setTimeZone:ny];
    [subCopy setLocale:frFR];
    [subCopy setDateStyle:NSDateFormatterFullStyle];
    CHECK([[sub dateFormat] isEqualToString:@"yyyy-MM-dd"], "copy mutation does not affect original");
    [subCopy release];
    [sub release];

    /* 9. Mutable input isolation */
    NSDateFormatter *mut = [[NSDateFormatter alloc] init];
    NSMutableString *ms = [[[NSMutableString alloc] initWithUTF8String:"yyyy-MM"] autorelease];
    [mut setDateFormat:ms];
    [ms setString:@"HH:mm"];
    CHECK([[mut dateFormat] isEqualToString:@"yyyy-MM"], "dateFormat copied");
    NSMutableString *am = [[[NSMutableString alloc] initWithUTF8String:"AA"] autorelease];
    [mut setAMSymbol:am];
    [am setString:@"ZZ"];
    CHECK([[mut AMSymbol] isEqualToString:@"AA"], "AMSymbol copied");
    NSMutableArray *ma = [[[NSMutableArray alloc] init] autorelease];
    [ma addObject:@"M1"];
    [mut setMonthSymbols:ma];
    [ma replaceObjectAtIndex:0 withObject:@"BAD"];
    CHECK([[[mut monthSymbols] objectAtIndex:0] isEqual:@"M1"], "monthSymbols copied");
    [mut release];

    /* 10. nil args, OOB range, SET_ID(nil) */
    NSDateFormatter *nf = [[NSDateFormatter alloc] init];
    [nf setDateFormat:@"yyyy-MM-dd"];
    [nf setTimeZone:utc];
    [nf setDefaultDate:d];
    [nf setTwoDigitStartDate:d];
    [nf setAMSymbol:@"AM"];
    [nf setMonthSymbols:moArr];
    [nf setCalendar:cal];
    [nf setLocale:enUS];
    CHECK([nf stringFromDate:nil] == nil, "stringFromDate:nil");
    CHECK([nf dateFromString:nil] == nil, "dateFromString:nil");
    CHECK([NSDateFormatter dateFormatFromTemplate:nil options:0 locale:enUS] == nil, "dateFormatFromTemplate:nil");
    NSError *err = nil;
    id obj = nil;
    CHECK(![nf getObjectValue:&obj forString:nil range:NULL error:&err] && err != nil, "getObjectValue:nil");
    NSRange oob = NSMakeRange(10, 5);
    err = nil;
    CHECK(![nf getObjectValue:&obj forString:@"2024" range:&oob error:&err] && err != nil, "getObjectValue OOB");
    [nf stringFromDate:d];
    [nf setTimeZone:nil];
    [nf setDefaultDate:nil];
    [nf setTwoDigitStartDate:nil];
    [nf setAMSymbol:nil];
    [nf setMonthSymbols:nil];
    [nf setCalendar:nil];
    [nf setDateFormat:nil];
    [nf setLocale:nil];
    CHECK([nf stringFromDate:d] != nil, "re-materializes cleanly after nil resets");
    [nf release];

    /* 11. defaultFormatterBehavior respected by init; localizedStringFromDate stays 10_4 */
    NSDateFormatterBehavior prev = [NSDateFormatter defaultFormatterBehavior];
    [NSDateFormatter setDefaultFormatterBehavior:NSDateFormatterBehavior10_0];
    NSDateFormatter *d10 = [[NSDateFormatter alloc] init];
    CHECK([d10 formatterBehavior] == NSDateFormatterBehavior10_0, "init respects defaultFormatterBehavior");
    reset_counters();
    CHECK([NSDateFormatter localizedStringFromDate:d dateStyle:NSDateFormatterShortStyle timeStyle:NSDateFormatterShortStyle] != nil, "localizedStringFromDate succeeds under 10_0 default");
    CHECK(g_cf_create_calls == 1, "localizedStringFromDate forces 10_4 behavior");
    [d10 release];
    [NSDateFormatter setDefaultFormatterBehavior:prev];

    /* 12. _formatter == NULL fallback when CFDateFormatterCreate fails */
    g_fail_cf_create = 1;
    NSDateFormatter *fail = [[NSDateFormatter alloc] init];
    [fail setDateStyle:NSDateFormatterLongStyle];
    [fail setTimeStyle:NSDateFormatterMediumStyle];
    [fail setLocale:frFR];
    [fail setAMSymbol:@"AM"];
    CHECK([fail stringFromDate:d] == nil, "NULL formatter stringFromDate -> nil");
    CHECK([fail dateFromString:@"2024"] == nil, "NULL formatter dateFromString -> nil");
    CHECK([fail dateStyle] == NSDateFormatterLongStyle, "NULL formatter dateStyle reads attr");
    CHECK([fail timeStyle] == NSDateFormatterMediumStyle, "NULL formatter timeStyle reads attr");
    CHECK([fail locale] == frFR, "NULL formatter locale falls back to attr");
    CHECK([fail isLenient] == NO, "NULL formatter isLenient -> NO");
    CHECK([[fail AMSymbol] isEqual:@"AM"], "NULL formatter objectProperty falls back to attr");
    err = nil;
    CHECK(![fail getObjectValue:&obj forString:@"2024" range:NULL error:&err] && err != nil, "NULL formatter getObjectValue -> NO");
    [fail release];
    g_fail_cf_create = 0;

    /* 13. Out-of-range style falls through to CFDateFormatterGetDateStyle (clamped to Medium per CFDateFormatter.c:929-930) */
    NSDateFormatter *oor = [[NSDateFormatter alloc] init];
    [oor setDateStyle:(NSDateFormatterStyle)99];
    reset_counters();
    CHECK([oor dateStyle] == NSDateFormatterMediumStyle, "out-of-range style falls through and clamps to Medium");
    CHECK(g_cf_create_calls == 1, "out-of-range style materialized formatter");
    [oor release];

    /* 14. Live doesRelativeDateFormatting toggle & live resetting properties preserve custom dateFormat (CFDateFormatter.c:721 workaround) */
    reset_counters();
    NSDateFormatter *relA = [[NSDateFormatter alloc] init];
    [relA setDateStyle:NSDateFormatterShortStyle];
    [relA setDateFormat:@"yyyy-MM-dd"];
    [relA stringFromDate:d];
    [relA setDoesRelativeDateFormatting:YES];
    CHECK([[relA stringFromDate:d] isEqualToString:@"yyyy-MM-dd"], "Scenario A: live doesRelativeDateFormatting keeps custom dateFormat");
    CHECK(g_cf_create_calls == 1, "Scenario A: no extra CFDateFormatterCreate");
    /* Setting NSFormattingContextUnknown explicitly on materialized relative formatter clears ICU capitalization */
    CHECK(g_last_icu_context == UDISPCTX_CAPITALIZATION_FOR_UI_LIST_OR_MENU, "relative formatting sets UI_LIST_OR_MENU");
    [relA setFormattingContext:NSFormattingContextUnknown];
    CHECK(g_last_icu_context == UDISPCTX_CAPITALIZATION_NONE, "explicit Unknown context clears ICU capitalization");
    [relA release];

    reset_counters();
    NSDateFormatter *relB = [[NSDateFormatter alloc] init];
    [relB setDateStyle:NSDateFormatterShortStyle];
    [relB setDateFormat:@"yyyy-MM-dd"];
    [relB setDoesRelativeDateFormatting:YES];
    [relB stringFromDate:d];
    [relB setTimeZone:ny];
    CHECK([[relB stringFromDate:d] isEqualToString:@"yyyy-MM-dd"], "Scenario B: live setTimeZone preserves custom dateFormat");
    [relB setLenient:YES];
    CHECK([[relB stringFromDate:d] isEqualToString:@"yyyy-MM-dd"], "Scenario B: live setLenient preserves custom dateFormat");
    [relB setCalendar:cal];
    CHECK([[relB stringFromDate:d] isEqualToString:@"yyyy-MM-dd"], "Scenario B: live setCalendar preserves custom dateFormat");
    [relB setGregorianStartDate:d];
    CHECK([[relB stringFromDate:d] isEqualToString:@"yyyy-MM-dd"], "Scenario B: live setGregorianStartDate preserves custom dateFormat");
    CHECK(g_cf_create_calls == 1, "Scenario B: no extra CFDateFormatterCreate");
    [relB release];

    /* 15. copyWithZone: clears stale _formatter materialized by subclass -init */
    reset_counters();
    MaterializingSubDateFormatter *msub = [[MaterializingSubDateFormatter alloc] init];
    [msub setLocale:frFR];
    [msub setDateFormat:@"dd.MM.yyyy"];
    MaterializingSubDateFormatter *mcopy = [msub copy];
    CHECK([mcopy isKindOfClass:[MaterializingSubDateFormatter class]], "mcopy preserves subclass");
    CHECK([[mcopy stringFromDate:d] isEqualToString:@"dd.MM.yyyy"], "mcopy uses copied dateFormat instead of stale init _formatter");
    CHECK([[[mcopy locale] localeIdentifier] isEqualToString:@"fr_FR"], "mcopy uses copied locale instead of stale init _formatter");
    [mcopy release];
    [msub release];

    /* 16. getObjectValue:forString:errorDescription: nil & overflow range */
    NSDateFormatter *errFmt = [[NSDateFormatter alloc] init];
    NSString *errDesc = nil;
    CHECK(![errFmt getObjectValue:&obj forString:nil errorDescription:&errDesc] && errDesc != nil, "getObjectValue:errorDescription:nil");
    NSRange ovf = NSMakeRange(2, (NSUInteger)-1);
    err = nil;
    CHECK(![errFmt getObjectValue:&obj forString:@"2024" range:&ovf error:&err] && err != nil, "getObjectValue overflow range");
    [errFmt release];

    mock_drain_pool();
    CHECK(g_cf_live == 0, "g_cf_live == 0 at end");

    printf("PASS=%d FAIL=%d cf_live=%d cf_create=%d cf_release=%d\n",
           g_pass, g_fail, g_cf_live, g_cf_create_calls, g_cf_release_calls);
    return g_fail != 0;
}
