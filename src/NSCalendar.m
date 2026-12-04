//
//  NSCalendar.m
//  Foundation
//
//  Copyright (c) 2014 Apportable. All rights reserved.
//

#import "NSCalendarInternal.h"
#include "CFOnce.h"
#import "NSObjectInternal.h"
#import <Foundation/NSNotification.h>
#import <unicode/uloc.h>

@implementation NSCalendar (NSCalendar)

- (NSInteger)component:(NSCalendarUnit)unit fromDate:(NSDate *)date
{
    NSDateComponents *components = [self components:unit fromDate:date];
    switch (unit)
    {
        case NSCalendarUnitEra: return [components era];
        case NSCalendarUnitYear: return [components year];
        case NSCalendarUnitMonth: return [components month];
        case NSCalendarUnitDay: return [components day];
        case NSCalendarUnitHour: return [components hour];
        case NSCalendarUnitMinute: return [components minute];
        case NSCalendarUnitSecond: return [components second];
        case NSCalendarUnitWeekday: return [components weekday];
        case NSCalendarUnitWeekdayOrdinal: return [components weekdayOrdinal];
        case NSCalendarUnitQuarter: return [components quarter];
        case NSCalendarUnitWeekOfMonth: return [components weekOfMonth];
        case NSCalendarUnitWeekOfYear: return [components weekOfYear];
        case NSCalendarUnitYearForWeekOfYear: return [components yearForWeekOfYear];
        case NSCalendarUnitNanosecond: return [components nanosecond];
        default: return NSUndefinedDateComponent;
    }
}

OBJC_PROTOCOL_IMPL_PUSH
+ (id)autoupdatingCurrentCalendar
{
    return [[[NSAutoCalendar alloc] init] autorelease];
}

// QUIRK: the new calendar has the default time zone and the system (root) locale, not the current locale that the
// documentation names. Not documented. Evidence: black-box observation on macOS 10.14.4 (x86_64 and i386) and 26.7.3
// (tier 2), where the result matches -initWithCalendarIdentifier: and ignores the current locale. This is therefore
// nothing more than that initializer; nil for an unknown identifier comes from it.
// Test: tests/nscalendar-calendarwithidentifier.m ("default locale is the system locale")
+ (NSCalendar *)calendarWithIdentifier:(NSCalendarIdentifier)calendarIdentifierConstant
{
    return [[[self alloc] initWithCalendarIdentifier:calendarIdentifierConstant] autorelease];
}
OBJC_PROTOCOL_IMPL_POP

- (NSDate *)dateByAddingUnit:(NSCalendarUnit)unit value:(NSInteger)value toDate:(NSDate *)date options:(NSCalendarOptions)options
{
    NSDateComponents *components = [[NSDateComponents alloc] init];
    switch (unit)
    {
        case NSCalendarUnitEra: [components setEra:value]; break;
        case NSCalendarUnitYear: [components setYear:value]; break;
        case NSCalendarUnitMonth: [components setMonth:value]; break;
        case NSCalendarUnitDay: [components setDay:value]; break;
        case NSCalendarUnitHour: [components setHour:value]; break;
        case NSCalendarUnitMinute: [components setMinute:value]; break;
        case NSCalendarUnitSecond: [components setSecond:value]; break;
        case NSCalendarUnitWeekday: [components setWeekday:value]; break;
        case NSCalendarUnitWeekdayOrdinal: [components setWeekdayOrdinal:value]; break;
        case NSCalendarUnitQuarter: [components setQuarter:value]; break;
        case NSCalendarUnitWeekOfMonth: [components setWeekOfMonth:value]; break;
        case NSCalendarUnitWeekOfYear: [components setWeekOfYear:value]; break;
        case NSCalendarUnitYearForWeekOfYear: [components setYearForWeekOfYear:value]; break;
        case NSCalendarUnitNanosecond: [components setNanosecond:value]; break;
        default:
            [components release];
            return nil;
    }

    NSDate *result = [self dateByAddingComponents:components toDate:date options:options];
    [components release];
    return result;
}

// The documentation says nil is returned for components that do not make a date, and gives no boundary. This builds
// the components and returns what -dateFromComponents: makes of them: nil exactly where that is nil, and its
// treatment of out-of-range fields otherwise. The open-source reference implementation (the swift-foundation
// sources vendored in the darling superproject, path src/external/swift-foundation there, Calendar_ObjC.swift) does
// the same: a DateComponents with these eight fields passed to the calendar's date(from:).
// The guard silences the diagnostic that comes from this method being declared in the primary class's interface.
OBJC_PROTOCOL_IMPL_PUSH
- (NSDate *)dateWithEra:(NSInteger)era year:(NSInteger)year month:(NSInteger)month day:(NSInteger)day hour:(NSInteger)hour minute:(NSInteger)minute second:(NSInteger)second nanosecond:(NSInteger)nanosecond
{
    NSDateComponents *components = [[NSDateComponents alloc] init];
    [components setEra:era];
    [components setYear:year];
    [components setMonth:month];
    [components setDay:day];
    [components setHour:hour];
    [components setMinute:minute];
    [components setSecond:second];
    [components setNanosecond:nanosecond];
    NSDate *date = [self dateFromComponents:components];
    [components release];
    return date;
}
OBJC_PROTOCOL_IMPL_POP

@end



@implementation NSAutoCalendar

- (id)init
{
    self = [super init];
    if (self)
    {
        cal = [[NSCalendar currentCalendar] retain];
        NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
        [center addObserver:self selector:@selector(_update:) name:(NSString *)kCFLocaleCurrentLocaleDidChangeNotification object:nil];
        [center addObserver:self selector:@selector(_update:) name:(NSString *)kCFTimeZoneSystemTimeZoneDidChangeNotification object:nil];
    }
    return self;
}

- (id)initWithCalendarIdentifier:(NSCalendarIdentifier)ident
{
    return [self init];
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [cal release];
    [super dealloc];
}

- (NSCalendarIdentifier)calendarIdentifier
{
    return [cal calendarIdentifier];
}

- (void)setLocale:(NSLocale *)locale
{
    [cal setLocale:locale];
}

- (NSLocale *)locale
{
    return [cal locale];
}

- (void)setTimeZone:(NSTimeZone *)tz
{
    [cal setTimeZone:tz];
}

- (NSTimeZone *)timeZone
{
    return [cal timeZone];
}

- (void)setFirstWeekday:(NSUInteger)weekday
{
    [cal setFirstWeekday:weekday];
}

- (NSUInteger)firstWeekday
{
    return [cal firstWeekday];
}

- (void)setMinimumDaysInFirstWeek:(NSUInteger)mdw
{
    [cal setMinimumDaysInFirstWeek:mdw];
}

- (NSUInteger)minimumDaysInFirstWeek
{
    return [cal minimumDaysInFirstWeek];
}

- (NSRange)minimumRangeOfUnit:(NSCalendarUnit)unit
{
    return [cal minimumRangeOfUnit:unit];
}

- (NSRange)maximumRangeOfUnit:(NSCalendarUnit)unit
{
    return [cal maximumRangeOfUnit:unit];
}

- (NSRange)rangeOfUnit:(NSCalendarUnit)smaller inUnit:(NSCalendarUnit)larger forDate:(NSDate *)date
{
    return [cal rangeOfUnit:smaller inUnit:larger forDate:date];
}

- (NSUInteger)ordinalityOfUnit:(NSCalendarUnit)smaller inUnit:(NSCalendarUnit)larger forDate:(NSDate *)date
{
    return [cal ordinalityOfUnit:smaller inUnit:larger forDate:date];
}

- (BOOL)rangeOfUnit:(NSCalendarUnit)unit startDate:(NSDate **)datep interval:(NSTimeInterval *)tip forDate:(NSDate *)date
{
    return [cal rangeOfUnit:unit startDate:datep interval:tip forDate:date];
}

- (NSDate *)dateFromComponents:(NSDateComponents *)comps
{
    return [cal dateFromComponents:comps];
}

- (NSDateComponents *)components:(NSUInteger)unitFlags fromDate:(NSDate *)date
{
    return [cal components:unitFlags fromDate:date];
}

- (NSDate *)dateByAddingComponents:(NSDateComponents *)comps toDate:(NSDate *)date options:(NSUInteger)opts
{
    return [cal dateByAddingComponents:comps toDate:date options:opts];
}

- (NSDateComponents *)components:(NSUInteger)unitFlags fromDate:(NSDate *)startingDate toDate:(NSDate *)resultDate options:(NSUInteger)opts
{
    return [cal components:unitFlags fromDate:startingDate toDate:resultDate options:opts];
}

- (void)_update:(NSNotification *)notif
{
    [cal release];
    cal = [[NSCalendar currentCalendar] retain];
}

@end


// Calendar convenience, comparison, weekend and date-matching API. Behaviour follows the public NSCalendar header
// documentation; where the documentation leaves a corner open, the corner is noted at the method.
@interface NSCalendar (DarlingConvenience)
- (NSDateFormatter *)_darlingSymbolFormatter;
@end

@implementation NSCalendar (DarlingConvenience)

- (NSDateFormatter *)_darlingSymbolFormatter
{
    NSDateFormatter *formatter = [[[NSDateFormatter alloc] init] autorelease];
    [formatter setLocale:[self locale]];
    [formatter setCalendar:self];
    [formatter setTimeZone:[self timeZone]];
    return formatter;
}

#define DARLING_CAL_SYMBOLS(name) - (NSArray *)name { return [[self _darlingSymbolFormatter] name]; }
DARLING_CAL_SYMBOLS(eraSymbols)
DARLING_CAL_SYMBOLS(longEraSymbols)
DARLING_CAL_SYMBOLS(monthSymbols)
DARLING_CAL_SYMBOLS(shortMonthSymbols)
DARLING_CAL_SYMBOLS(veryShortMonthSymbols)
DARLING_CAL_SYMBOLS(standaloneMonthSymbols)
DARLING_CAL_SYMBOLS(shortStandaloneMonthSymbols)
DARLING_CAL_SYMBOLS(veryShortStandaloneMonthSymbols)
DARLING_CAL_SYMBOLS(weekdaySymbols)
DARLING_CAL_SYMBOLS(shortWeekdaySymbols)
DARLING_CAL_SYMBOLS(veryShortWeekdaySymbols)
DARLING_CAL_SYMBOLS(standaloneWeekdaySymbols)
DARLING_CAL_SYMBOLS(shortStandaloneWeekdaySymbols)
DARLING_CAL_SYMBOLS(veryShortStandaloneWeekdaySymbols)
DARLING_CAL_SYMBOLS(quarterSymbols)
DARLING_CAL_SYMBOLS(shortQuarterSymbols)
DARLING_CAL_SYMBOLS(standaloneQuarterSymbols)
DARLING_CAL_SYMBOLS(shortStandaloneQuarterSymbols)
#undef DARLING_CAL_SYMBOLS

- (NSString *)AMSymbol { return [[self _darlingSymbolFormatter] AMSymbol]; }
- (NSString *)PMSymbol { return [[self _darlingSymbolFormatter] PMSymbol]; }

- (void)getEra:(NSInteger *)era year:(NSInteger *)year month:(NSInteger *)month day:(NSInteger *)day fromDate:(NSDate *)date
{
    NSDateComponents *c = [self components:(NSCalendarUnitEra | NSCalendarUnitYear | NSCalendarUnitMonth | NSCalendarUnitDay) fromDate:date];
    if (era) *era = [c era];
    if (year) *year = [c year];
    if (month) *month = [c month];
    if (day) *day = [c day];
}

- (void)getEra:(NSInteger *)era yearForWeekOfYear:(NSInteger *)year weekOfYear:(NSInteger *)week weekday:(NSInteger *)weekday fromDate:(NSDate *)date
{
    NSDateComponents *c = [self components:(NSCalendarUnitEra | NSCalendarUnitYearForWeekOfYear | NSCalendarUnitWeekOfYear | NSCalendarUnitWeekday) fromDate:date];
    if (era) *era = [c era];
    if (year) *year = [c yearForWeekOfYear];
    if (week) *week = [c weekOfYear];
    if (weekday) *weekday = [c weekday];
}

- (void)getHour:(NSInteger *)hour minute:(NSInteger *)minute second:(NSInteger *)second nanosecond:(NSInteger *)nano fromDate:(NSDate *)date
{
    NSDateComponents *c = [self components:(NSCalendarUnitHour | NSCalendarUnitMinute | NSCalendarUnitSecond | NSCalendarUnitNanosecond) fromDate:date];
    if (hour) *hour = [c hour];
    if (minute) *minute = [c minute];
    if (second) *second = [c second];
    if (nano) *nano = [c nanosecond];
}

- (NSDate *)dateWithEra:(NSInteger)era yearForWeekOfYear:(NSInteger)year weekOfYear:(NSInteger)week weekday:(NSInteger)weekday hour:(NSInteger)hour minute:(NSInteger)minute second:(NSInteger)second nanosecond:(NSInteger)nano
{
    NSDateComponents *c = [[[NSDateComponents alloc] init] autorelease];
    [c setEra:era];
    [c setYearForWeekOfYear:year];
    [c setWeekOfYear:week];
    [c setWeekday:weekday];
    [c setHour:hour];
    [c setMinute:minute];
    [c setSecond:second];
    [c setNanosecond:nano];
    return [self dateFromComponents:c];
}

// Documented: the first moment of the day; of two midnights the first, and when midnight does not exist the first
// moment that does. The day interval's start date from -rangeOfUnit:startDate:interval:forDate: is that moment.
- (NSDate *)startOfDayForDate:(NSDate *)date
{
    NSDate *start = nil;
    if (![self rangeOfUnit:NSCalendarUnitDay startDate:&start interval:NULL forDate:date])
        [NSException raise:NSInternalInconsistencyException format:@"-[NSCalendar startOfDayForDate:]: the calendar has no day interval for the date"];
    return start;
}

- (NSDateComponents *)componentsInTimeZone:(NSTimeZone *)timezone fromDate:(NSDate *)date
{
    NSCalendar *zoned = [[self copy] autorelease];
    [zoned setTimeZone:timezone];
    NSCalendarUnit all = NSCalendarUnitEra | NSCalendarUnitYear | NSCalendarUnitMonth | NSCalendarUnitDay | NSCalendarUnitHour |
        NSCalendarUnitMinute | NSCalendarUnitSecond | NSCalendarUnitNanosecond | NSCalendarUnitWeekday | NSCalendarUnitWeekdayOrdinal |
        NSCalendarUnitQuarter | NSCalendarUnitWeekOfMonth | NSCalendarUnitWeekOfYear | NSCalendarUnitYearForWeekOfYear;
    NSDateComponents *c = [zoned components:all fromDate:date];
    [c setCalendar:zoned];
    [c setTimeZone:timezone];
    return c;
}

// Units above the granularity are compared from the largest down; the first difference decides.
- (NSComparisonResult)compareDate:(NSDate *)date1 toDate:(NSDate *)date2 toUnitGranularity:(NSCalendarUnit)unit
{
    static const NSCalendarUnit order[] = {
        NSCalendarUnitEra, NSCalendarUnitYear, NSCalendarUnitMonth, NSCalendarUnitDay, NSCalendarUnitHour, NSCalendarUnitMinute, NSCalendarUnitSecond, NSCalendarUnitNanosecond,
    };
    NSCalendarUnit want = unit;
    switch (unit)
    {
        case NSCalendarUnitQuarter:
        case NSCalendarUnitWeekOfYear:
        case NSCalendarUnitWeekOfMonth:
        case NSCalendarUnitYearForWeekOfYear:
        case NSCalendarUnitWeekday:
        case NSCalendarUnitWeekdayOrdinal:
        {
            // Not a position in the era/year/month/day chain: compare the interval each date falls into.
            NSDate *s1 = nil, *s2 = nil;
            NSCalendarUnit u = (unit == NSCalendarUnitQuarter) ? NSCalendarUnitQuarter : (unit == NSCalendarUnitWeekday || unit == NSCalendarUnitWeekdayOrdinal) ? NSCalendarUnitDay : (unit == NSCalendarUnitYearForWeekOfYear) ? NSCalendarUnitYearForWeekOfYear : NSCalendarUnitWeekOfYear;
            if (![self rangeOfUnit:u startDate:&s1 interval:NULL forDate:date1] || ![self rangeOfUnit:u startDate:&s2 interval:NULL forDate:date2])
                [NSException raise:NSInternalInconsistencyException format:@"-[NSCalendar compareDate:toDate:toUnitGranularity:]: the calendar has no interval of that unit for the dates"];
            return [s1 compare:s2];
        }
        default:
            break;
    }
    NSCalendarUnit mask = 0;
    BOOL known = NO;
    for (size_t i = 0; i < sizeof(order) / sizeof(order[0]) && !known; i++)
    {
        mask |= order[i];
        known = order[i] == want;
    }
    // Observed on macOS 26.7.3 and 10.14.4: a unit outside the list above compares as equal; it does not raise.
    if (!known)
        return NSOrderedSame;
    NSDateComponents *c1 = [self components:mask fromDate:date1];
    NSDateComponents *c2 = [self components:mask fromDate:date2];
    for (size_t i = 0; i < sizeof(order) / sizeof(order[0]); i++)
    {
        if (!(mask & order[i]))
            break;
        NSInteger v1 = [c1 valueForComponent:order[i]], v2 = [c2 valueForComponent:order[i]];
        if (v1 < v2) return NSOrderedAscending;
        if (v1 > v2) return NSOrderedDescending;
    }
    return NSOrderedSame;
}

- (BOOL)isDate:(NSDate *)date1 equalToDate:(NSDate *)date2 toUnitGranularity:(NSCalendarUnit)unit
{
    return [self compareDate:date1 toDate:date2 toUnitGranularity:unit] == NSOrderedSame;
}

- (BOOL)isDate:(NSDate *)date1 inSameDayAsDate:(NSDate *)date2
{
    return [self compareDate:date1 toDate:date2 toUnitGranularity:NSCalendarUnitDay] == NSOrderedSame;
}

- (BOOL)isDateInToday:(NSDate *)date
{
    return [self isDate:date inSameDayAsDate:[NSDate date]];
}

- (BOOL)isDateInYesterday:(NSDate *)date
{
    return [self isDate:date inSameDayAsDate:[self dateByAddingUnit:NSCalendarUnitDay value:-1 toDate:[NSDate date] options:0]];
}

- (BOOL)isDateInTomorrow:(NSDate *)date
{
    return [self isDate:date inSameDayAsDate:[self dateByAddingUnit:NSCalendarUnitDay value:1 toDate:[NSDate date] options:0]];
}

// Weekend days (1 = Sunday ... 7 = Saturday) by the locale's region. The table follows the weekData of the
// Unicode CLDR supplemental data (https://www.unicode.org/cldr/, distributed under the Unicode License v3,
// https://www.unicode.org/license.txt) and was checked against NSCalendar on macOS 10.14.4 and 26.7.3: Saturday and
// Sunday by default; Friday and Saturday in AE, BD, BH, EG, IL, IQ, JO, KW, LY, OM, QA, SA, SD, SY and YE; Thursday
// and Friday in AF; Friday alone in IR; Sunday alone in IN. Where the two macOS versions differ (AE has Friday and
// Saturday only on 10.14.4, UG Sunday only on 26.7.3) the older result is used. The weekend is whole days.
// A locale without a region (for example "ar") uses the region its likely subtags imply (EG for "ar").
// Test: tests/nscalendar-convenience.m
- (BOOL)_darlingGetWeekendFirstDay:(NSInteger *)first lastDay:(NSInteger *)last
{
    NSString *region = [[self locale] objectForKey:NSLocaleCountryCode];
    if (![region length])
    {
        NSString *ident = [[self locale] localeIdentifier];
        char in[ULOC_FULLNAME_CAPACITY], full[ULOC_FULLNAME_CAPACITY], country[ULOC_COUNTRY_CAPACITY];
        UErrorCode status = U_ZERO_ERROR;
        if ([ident getCString:in maxLength:sizeof(in) encoding:NSASCIIStringEncoding])
        {
            uloc_addLikelySubtags(in, full, sizeof(full), &status);
            if (U_SUCCESS(status))
            {
                int32_t n = uloc_getCountry(full, country, sizeof(country), &status);
                if (U_SUCCESS(status) && n > 0)
                    region = [NSString stringWithUTF8String:country];
            }
        }
    }
    static NSDictionary *table;
    static __CFOnceToken once;
    CF_ONCE_BEGIN(once)
        NSArray *friSat = [NSArray arrayWithObjects:(id[]){ @"AE", @"BD", @"BH", @"EG", @"IL", @"IQ", @"JO", @"KW", @"LY", @"OM", @"QA", @"SA", @"SD", @"SY", @"YE" } count:15];
        NSMutableDictionary *d = [NSMutableDictionary dictionary];
        for (NSString *r in friSat) [d setObject:[NSArray arrayWithObjects:(id[]){ [NSNumber numberWithInt:6], [NSNumber numberWithInt:7] } count:2] forKey:r];
        [d setObject:[NSArray arrayWithObjects:(id[]){ [NSNumber numberWithInt:5], [NSNumber numberWithInt:6] } count:2] forKey:@"AF"];
        [d setObject:[NSArray arrayWithObjects:(id[]){ [NSNumber numberWithInt:6], [NSNumber numberWithInt:6] } count:2] forKey:@"IR"];
        [d setObject:[NSArray arrayWithObjects:(id[]){ [NSNumber numberWithInt:1], [NSNumber numberWithInt:1] } count:2] forKey:@"IN"];
        table = [d retain];
    CF_ONCE_END(once);
    NSArray *days = region ? [table objectForKey:region] : nil;
    *first = days ? [[days objectAtIndex:0] integerValue] : 7;
    *last = days ? [[days objectAtIndex:1] integerValue] : 1;
    return YES;
}

- (BOOL)_darlingIsWeekendWeekday:(NSInteger)weekday
{
    NSInteger first, last;
    [self _darlingGetWeekendFirstDay:&first lastDay:&last];
    if (first <= last)
        return weekday >= first && weekday <= last;
    return weekday >= first || weekday <= last;
}

- (BOOL)isDateInWeekend:(NSDate *)date
{
    return [self _darlingIsWeekendWeekday:[self component:NSCalendarUnitWeekday fromDate:date]];
}

- (BOOL)rangeOfWeekendStartDate:(NSDate **)datep interval:(NSTimeInterval *)tip containingDate:(NSDate *)date
{
    if (![self isDateInWeekend:date])
        return NO;
    NSDate *start = [self startOfDayForDate:date];
    while ([self isDateInWeekend:[self dateByAddingUnit:NSCalendarUnitDay value:-1 toDate:start options:0]])
        start = [self dateByAddingUnit:NSCalendarUnitDay value:-1 toDate:start options:0];
    NSDate *end = [self startOfDayForDate:date];
    do
        end = [self dateByAddingUnit:NSCalendarUnitDay value:1 toDate:end options:0];
    while ([self isDateInWeekend:end]);
    if (datep) *datep = start;
    if (tip) *tip = [end timeIntervalSinceDate:start];
    return YES;
}

- (BOOL)nextWeekendStartDate:(NSDate **)datep interval:(NSTimeInterval *)tip options:(NSCalendarOptions)options afterDate:(NSDate *)date
{
    BOOL backwards = (options & NSCalendarSearchBackwards) != 0;
    NSDate *day = [self startOfDayForDate:date];
    for (int i = 0; i < 400; i++)
    {
        NSDate *start = nil;
        NSTimeInterval interval = 0;
        if ([self rangeOfWeekendStartDate:&start interval:&interval containingDate:day])
        {
            BOOL qualifies = backwards ? ([[start dateByAddingTimeInterval:interval] compare:date] != NSOrderedDescending && [start compare:date] == NSOrderedAscending)
                                       : [start compare:date] == NSOrderedDescending;
            if (qualifies)
            {
                if (datep) *datep = start;
                if (tip) *tip = interval;
                return YES;
            }
            day = backwards ? [self dateByAddingUnit:NSCalendarUnitDay value:-1 toDate:start options:0]
                            : [self dateByAddingUnit:NSCalendarUnitDay value:1 toDate:[start dateByAddingTimeInterval:interval - 1] options:0];
            continue;
        }
        day = [self dateByAddingUnit:NSCalendarUnitDay value:(backwards ? -1 : 1) toDate:day options:0];
    }
    return NO;
}

// Documented: for units the date components do not specify but an absolute date needs, the base value is assumed
// (day 1, time 00:00:00.000000000). Each date components object's own calendar/time zone take precedence.
- (NSDateComponents *)components:(NSCalendarUnit)unitFlags fromDateComponents:(NSDateComponents *)start toDateComponents:(NSDateComponents *)result options:(NSCalendarOptions)options
{
    NSCalendar *c1 = [start calendar] ?: self, *c2 = [result calendar] ?: self;
    if ([start timeZone]) { c1 = [[c1 copy] autorelease]; [c1 setTimeZone:[start timeZone]]; }
    if ([result timeZone]) { c2 = [[c2 copy] autorelease]; [c2 setTimeZone:[result timeZone]]; }
    NSDate *d1 = [c1 dateFromComponents:start], *d2 = [c2 dateFromComponents:result];
    if (!d1 || !d2)
        return [[[NSDateComponents alloc] init] autorelease];
    return [self components:unitFlags fromDate:d1 toDate:d2 options:options];
}

@end

// Date matching, and setting a unit of a date. Matching steps a candidate date to the next value of each specified
// unit (era, year, month, day, weekday, hour, minute, second, nanosecond), largest unit first, until every
// specified unit matches, using calendar arithmetic (components and -dateFromComponents:, -dateByAddingUnit:...) so that
// days of 23 and 25 hours do not shift the result. Units below the smallest specified one are at their base value
// in a match. The date components may not name week of month, weekday ordinal or year for week of year: those raise
// NSInvalidArgumentException (not implemented). A quarter alone matches its first month, and a week of the year alone
// matches the first instant of that week. Without NSCalendarMatchStrictly the search is bounded as documented (the end
// of the next instance of the unit above the largest specified one) and, when it finds nothing, the components are
// resolved as the NextTime and the two PreservingSmallerUnits options describe. NSCalendarMatchLast is not
// distinguished from MatchFirst. A time of day that occurs twice (the end of daylight saving time) is matched at each
// occurrence, in order. Backward search finds the last forward match before the date.
// The quarter, week of the year, NextTime and PreviousTimePreservingSmallerUnits results were taken from black-box
// runs on macOS 26.7.3 (evidence tier 2); tests/nscalendar-matching.m pins them.

static const NSCalendarUnit DarlingMatchUnits[] = { NSCalendarUnitEra, NSCalendarUnitYear, NSCalendarUnitMonth, NSCalendarUnitDay, NSCalendarUnitWeekday, NSCalendarUnitHour, NSCalendarUnitMinute, NSCalendarUnitSecond, NSCalendarUnitNanosecond };
#define DARLING_MATCH_UNIT_COUNT (sizeof(DarlingMatchUnits) / sizeof(DarlingMatchUnits[0]))
static const NSCalendarUnit DarlingDateFieldUnits = NSCalendarUnitEra | NSCalendarUnitYear | NSCalendarUnitMonth | NSCalendarUnitDay | NSCalendarUnitHour | NSCalendarUnitMinute | NSCalendarUnitSecond;

@interface NSCalendar (DarlingMatching)
- (NSDate *)_darlingMatchDateAfter:(NSDate *)date components:(NSDateComponents *)comps backwards:(BOOL)backwards options:(NSCalendarOptions)options;
- (NSDate *)_darlingDateBySettingUnit:(NSCalendarUnit)unit value:(NSInteger)value ofDate:(NSDate *)date;
@end

@implementation NSCalendar (DarlingMatching)

- (BOOL)date:(NSDate *)date matchesComponents:(NSDateComponents *)components
{
    NSCalendarUnit all[] = { NSCalendarUnitEra, NSCalendarUnitYear, NSCalendarUnitMonth, NSCalendarUnitDay, NSCalendarUnitHour, NSCalendarUnitMinute, NSCalendarUnitSecond, NSCalendarUnitNanosecond,
        NSCalendarUnitWeekday, NSCalendarUnitWeekdayOrdinal, NSCalendarUnitQuarter, NSCalendarUnitWeekOfMonth, NSCalendarUnitWeekOfYear, NSCalendarUnitYearForWeekOfYear };
    NSCalendarUnit units = 0;
    for (size_t i = 0; i < sizeof(all) / sizeof(all[0]); i++)
        if ([components valueForComponent:all[i]] != NSDateComponentUndefined)
            units |= all[i];
    NSDateComponents *actual = [self components:units fromDate:date];
    for (size_t i = 0; i < sizeof(all) / sizeof(all[0]); i++)
        if ((units & all[i]) && [actual valueForComponent:all[i]] != [components valueForComponent:all[i]])
            return NO;
    return YES;
}

// The date with one unit set and the units below it at their base value (1 for day and month): the date a person
// means by "the 15th" or "09:00" within the interval the date is in. The result can lie before the argument.
- (NSDate *)_darlingDateBySettingUnit:(NSCalendarUnit)unit value:(NSInteger)value ofDate:(NSDate *)date
{
    NSDateComponents *c = [self components:DarlingDateFieldUnits fromDate:date];
    [c setValue:value forComponent:unit];
    switch (unit)
    {
        case NSCalendarUnitEra: [c setYear:1]; [c setMonth:1]; [c setDay:1]; [c setHour:0]; [c setMinute:0]; [c setSecond:0]; break;
        case NSCalendarUnitYear: [c setMonth:1]; [c setDay:1]; [c setHour:0]; [c setMinute:0]; [c setSecond:0]; break;
        case NSCalendarUnitMonth: [c setDay:1]; [c setHour:0]; [c setMinute:0]; [c setSecond:0]; break;
        case NSCalendarUnitDay: [c setHour:0]; [c setMinute:0]; [c setSecond:0]; break;
        case NSCalendarUnitHour: [c setMinute:0]; [c setSecond:0]; break;
        case NSCalendarUnitMinute: [c setSecond:0]; break;
        default: break;
    }
    [c setNanosecond:0];
    return [self dateFromComponents:c];
}

// Observed on macOS 26.7.3 and 10.14.4: the date is returned unchanged when the unit already has the value; otherwise the
// result is the next date after it at which the unit has the value, with the smaller units at their base values
// (setting the day 15 of 2024-02-28 13:45:10 gives 2024-03-15 00:00:00), and nil when the value is out of range.
// The options argument is not used. Test: tests/nscalendar-setting.m
- (NSDate *)dateBySettingUnit:(NSCalendarUnit)unit value:(NSInteger)value ofDate:(NSDate *)date options:(NSCalendarOptions)opts
{
    if (!date)
        return nil;
    if ([self component:unit fromDate:date] == value)
        return date;
    return [self nextDateAfterDate:date matchingUnit:unit value:value options:NSCalendarMatchNextTime];
}

// The intent is a date on the same day as the argument, possibly earlier than it; the seconds and nanoseconds below
// the given time are zero. A time that does not exist on that day (a daylight saving gap) is resolved to the next
// available time by -dateFromComponents:.
- (NSDate *)dateBySettingHour:(NSInteger)h minute:(NSInteger)m second:(NSInteger)s ofDate:(NSDate *)date options:(NSCalendarOptions)opts
{
    NSDateComponents *c = [self components:(NSCalendarUnitEra | NSCalendarUnitYear | NSCalendarUnitMonth | NSCalendarUnitDay) fromDate:date];
    [c setHour:h];
    [c setMinute:m];
    [c setSecond:s];
    [c setNanosecond:0];
    return [self dateFromComponents:c];
}

- (NSDate *)nextDateAfterDate:(NSDate *)date matchingUnit:(NSCalendarUnit)unit value:(NSInteger)value options:(NSCalendarOptions)options
{
    NSDateComponents *c = [[[NSDateComponents alloc] init] autorelease];
    [c setValue:value forComponent:unit];
    return [self nextDateAfterDate:date matchingComponents:c options:options];
}

- (NSDate *)nextDateAfterDate:(NSDate *)date matchingHour:(NSInteger)hour minute:(NSInteger)minute second:(NSInteger)second options:(NSCalendarOptions)options
{
    NSDateComponents *c = [[[NSDateComponents alloc] init] autorelease];
    [c setHour:hour];
    [c setMinute:minute];
    [c setSecond:second];
    return [self nextDateAfterDate:date matchingComponents:c options:options];
}

- (NSDate *)nextDateAfterDate:(NSDate *)date matchingComponents:(NSDateComponents *)comps options:(NSCalendarOptions)options
{
    BOOL backwards = (options & NSCalendarSearchBackwards) != 0;
    BOOL strict = (options & NSCalendarMatchStrictly) != 0;
    if (!strict && !(options & (NSCalendarMatchPreviousTimePreservingSmallerUnits | NSCalendarMatchNextTimePreservingSmallerUnits | NSCalendarMatchNextTime)))
        [NSException raise:NSInvalidArgumentException format:@"-[NSCalendar nextDateAfterDate:matchingComponents:options:]: exactly one option from the set {NSCalendarMatchPreviousTimePreservingSmallerUnits, NSCalendarMatchNextTimePreservingSmallerUnits, NSCalendarMatchNextTime} must be specified"];
    NSInteger week = [comps weekOfYear];
    if (week != NSDateComponentUndefined)
    {
        // A week of the year alone matches the first instant of that week (observed on macOS 26.7.3).
        BOOL alone = YES;
        NSCalendarUnit others[] = { NSCalendarUnitEra, NSCalendarUnitYear, NSCalendarUnitMonth, NSCalendarUnitDay, NSCalendarUnitHour, NSCalendarUnitMinute, NSCalendarUnitSecond, NSCalendarUnitNanosecond, NSCalendarUnitWeekday, NSCalendarUnitWeekdayOrdinal, NSCalendarUnitQuarter, NSCalendarUnitWeekOfMonth, NSCalendarUnitYearForWeekOfYear };
        for (size_t i = 0; i < sizeof(others) / sizeof(others[0]); i++)
            if ([comps valueForComponent:others[i]] != NSDateComponentUndefined)
                alone = NO;
        if (backwards || !alone)
            [NSException raise:NSInvalidArgumentException format:@"-[NSCalendar nextDateAfterDate:matchingComponents:options:]: a week of the year can only be matched alone and forwards"];
        NSDate *day = nil;
        [self rangeOfUnit:NSCalendarUnitDay startDate:&day interval:NULL forDate:date];
        for (int i = 0; i < 800 && day; i++)
        {
            day = [self dateByAddingUnit:NSCalendarUnitDay value:1 toDate:day options:0];
            NSDateComponents *c = [self components:(NSCalendarUnitWeekOfYear | NSCalendarUnitWeekday) fromDate:day];
            if ([c weekOfYear] == week && [c weekday] == (NSInteger)[self firstWeekday])
                return day;
        }
        return nil;
    }
    NSInteger quarter = [comps quarter];
    if (quarter != NSDateComponentUndefined)
    {
        // A quarter matches the first instant of its first month (observed on macOS 26.7.3).
        NSDateComponents *copy = [[comps copy] autorelease];
        [copy setQuarter:NSDateComponentUndefined];
        if ([copy month] == NSDateComponentUndefined)
            [copy setMonth:(quarter - 1) * 3 + 1];
        comps = copy;
    }
    return [self _darlingMatchDateAfter:date components:comps backwards:backwards options:options];
}

#if __BLOCKS__
- (void)enumerateDatesStartingAfterDate:(NSDate *)start matchingComponents:(NSDateComponents *)comps options:(NSCalendarOptions)opts usingBlock:(void (^)(NSDate *, BOOL, BOOL *))block
{
    NSDate *cursor = start;
    BOOL stop = NO;
    while (!stop)
    {
        NSDate *match = [self nextDateAfterDate:cursor matchingComponents:comps options:opts];
        if (!match)
        {
            block(nil, NO, &stop);
            return;
        }
        block(match, [self date:match matchesComponents:comps], &stop);
        if (!stop && ((opts & NSCalendarSearchBackwards) ? [match compare:cursor] != NSOrderedAscending : [match compare:cursor] != NSOrderedDescending))
            return; // no progress
        cursor = match;
    }
}
#endif /* __BLOCKS__ */

- (NSDate *)_darlingMatchDateAfter:(NSDate *)date components:(NSDateComponents *)comps backwards:(BOOL)backwards options:(NSCalendarOptions)options
{
    BOOL strict = (options & NSCalendarMatchStrictly) != 0;
    NSCalendarUnit unsupported[] = { NSCalendarUnitWeekOfMonth, NSCalendarUnitWeekdayOrdinal, NSCalendarUnitYearForWeekOfYear };
    for (size_t i = 0; i < sizeof(unsupported) / sizeof(unsupported[0]); i++)
        if ([comps valueForComponent:unsupported[i]] != NSDateComponentUndefined)
            [NSException raise:NSInvalidArgumentException format:@"-[NSCalendar nextDateAfterDate:matchingComponents:options:]: matching on week of month, weekday ordinal or year for week of year is not supported"];
    NSInteger want[DARLING_MATCH_UNIT_COUNT];
    BOOL set[DARLING_MATCH_UNIT_COUNT];
    int smallest = -1, largest = -1;
    for (size_t i = 0; i < DARLING_MATCH_UNIT_COUNT; i++)
    {
        want[i] = [comps valueForComponent:DarlingMatchUnits[i]];
        set[i] = want[i] != NSDateComponentUndefined;
        if (set[i]) { if (largest < 0) largest = (int)i; smallest = (int)i; }
    }
    if (largest < 0)
        [NSException raise:NSInvalidArgumentException format:@"-[NSCalendar nextDateAfterDate:matchingComponents:options:]: no component is set"];
    // A value outside the range of its unit matches nothing (observed on macOS 26.7.3: setting hour 25 gives nil).
    for (size_t i = 0; i < DARLING_MATCH_UNIT_COUNT; i++)
    {
        if (!set[i])
            continue;
        NSRange limits = [self maximumRangeOfUnit:DarlingMatchUnits[i]];
        if (DarlingMatchUnits[i] != NSCalendarUnitEra && DarlingMatchUnits[i] != NSCalendarUnitYear && limits.length > 0
            && (want[i] < (NSInteger)limits.location || want[i] >= (NSInteger)(limits.location + limits.length)))
            return nil;
    }

    if (backwards)
    {
        NSCalendarUnit period = NSCalendarUnitYear;
        NSInteger count = 5;
        switch (DarlingMatchUnits[largest])
        {
            case NSCalendarUnitNanosecond: period = NSCalendarUnitSecond; count = 2; break;
            case NSCalendarUnitSecond: period = NSCalendarUnitMinute; count = 2; break;
            case NSCalendarUnitMinute: period = NSCalendarUnitHour; count = 2; break;
            case NSCalendarUnitHour: period = NSCalendarUnitDay; count = 2; break;
            case NSCalendarUnitWeekday: period = NSCalendarUnitDay; count = 14; break;
            case NSCalendarUnitDay: period = NSCalendarUnitMonth; count = 14; break;
            case NSCalendarUnitMonth: period = NSCalendarUnitYear; count = 2; break;
            default: break;
        }
        NSDate *cursor = [self dateByAddingUnit:period value:-count toDate:date options:0];
        NSDate *best = nil;
        for (int i = 0; i < 400; i++)
        {
            NSDate *m = [self _darlingMatchDateAfter:cursor components:comps backwards:NO options:options];
            if (!m || [m compare:date] != NSOrderedAscending)
                break;
            best = m;
            cursor = m;
        }
        return best;
    }

    // Strictly after the date and past the whole interval of the smallest specified unit the date is in, so a date
    // that already matches is not returned again.
    NSDate *cand = [date dateByAddingTimeInterval:0.000000001];
    NSCalendarUnit smallUnit = DarlingMatchUnits[smallest] == NSCalendarUnitWeekday ? NSCalendarUnitDay : DarlingMatchUnits[smallest];
    {
        NSDate *s0 = nil; NSTimeInterval t0 = 0;
        if (smallUnit != NSCalendarUnitNanosecond && [self rangeOfUnit:smallUnit startDate:&s0 interval:&t0 forDate:date])
        {
            if ([s0 compare:date] != NSOrderedDescending)
                cand = [s0 dateByAddingTimeInterval:t0];
            else if (smallUnit == NSCalendarUnitHour || smallUnit == NSCalendarUnitMinute || smallUnit == NSCalendarUnitSecond)
            {
                // The calendar reported the start of the second occurrence of a repeated hour: count from the date.
                NSDateComponents *within = [self components:(NSCalendarUnitMinute | NSCalendarUnitSecond | NSCalendarUnitNanosecond) fromDate:date];
                NSTimeInterval elapsed = [within nanosecond] / 1e9, length = 1;
                if (smallUnit != NSCalendarUnitSecond) { elapsed += [within second]; length = 60; }
                if (smallUnit == NSCalendarUnitHour) { elapsed += [within minute] * 60; length = 3600; }
                cand = [date dateByAddingTimeInterval:length - elapsed];
            }
        }
    }
    NSDate *limit = nil;
    if (!strict && largest > 0)
    {
        // A weekday recurs every week, so the bound is the end of the next week.
        NSCalendarUnit up = DarlingMatchUnits[largest] == NSCalendarUnitWeekday ? NSCalendarUnitWeekOfYear : DarlingMatchUnits[largest - 1] == NSCalendarUnitWeekday ? NSCalendarUnitDay : DarlingMatchUnits[largest - 1];
        NSDate *s = nil; NSTimeInterval t = 0;
        if ([self rangeOfUnit:up startDate:&s interval:&t forDate:date])
            limit = [[s dateByAddingTimeInterval:t] dateByAddingTimeInterval:t];
    }
    static const NSCalendarUnit parentOf[] = { 0, 0, NSCalendarUnitYear, NSCalendarUnitMonth, NSCalendarUnitDay, NSCalendarUnitDay, NSCalendarUnitHour, NSCalendarUnitMinute, NSCalendarUnitSecond };
    for (int iter = 0; iter < 6000; iter++)
    {
        if (limit && [cand compare:limit] != NSOrderedAscending)
            break;
        NSDateComponents *cur = [self components:(DarlingDateFieldUnits | NSCalendarUnitWeekday | NSCalendarUnitNanosecond) fromDate:cand];
        int mismatch = -1;
        for (size_t i = 0; i < DARLING_MATCH_UNIT_COUNT && mismatch < 0; i++)
            if (set[i] && [cur valueForComponent:DarlingMatchUnits[i]] != want[i])
                mismatch = (int)i;
        if (mismatch < 0)
        {
            if (smallest < (int)DARLING_MATCH_UNIT_COUNT - 1 && DarlingMatchUnits[smallest] != NSCalendarUnitNanosecond)
            {
                NSDate *s = nil;
                // The interval start is only taken when it is not after the candidate: for the first occurrence of a
                // repeated hour the calendar can report the start of the second one.
                if ([self rangeOfUnit:smallUnit startDate:&s interval:NULL forDate:cand] && [s compare:cand] != NSOrderedDescending)
                    cand = s;
            }
            return cand;
        }
        NSCalendarUnit u = DarlingMatchUnits[mismatch];
        NSInteger have = [cur valueForComponent:u];
        NSDate *next = nil;
        switch (u)
        {
            case NSCalendarUnitEra:
                return nil;
            case NSCalendarUnitYear:
                if (want[mismatch] < have)
                    return nil;
                next = [self _darlingDateBySettingUnit:u value:want[mismatch] ofDate:cand];
                break;
            case NSCalendarUnitWeekday:
            {
                NSDate *dayStart = nil;
                [self rangeOfUnit:NSCalendarUnitDay startDate:&dayStart interval:NULL forDate:cand];
                next = [self dateByAddingUnit:NSCalendarUnitDay value:((want[mismatch] - have + 7) % 7) toDate:dayStart options:0];
                break;
            }
            case NSCalendarUnitNanosecond:
            {
                NSDate *secStart = nil;
                [self rangeOfUnit:NSCalendarUnitSecond startDate:&secStart interval:NULL forDate:cand];
                next = [secStart dateByAddingTimeInterval:(NSTimeInterval)want[mismatch] / 1e9];
                if ([next compare:cand] != NSOrderedDescending)
                    next = [[self dateByAddingUnit:NSCalendarUnitSecond value:1 toDate:secStart options:0] dateByAddingTimeInterval:(NSTimeInterval)want[mismatch] / 1e9];
                break;
            }
            default:
            {
                // Set the unit in the interval the candidate is in; when that is not after the candidate, or the unit
                // did not take the value (a nonexistent time, or a day number the month lacks), move to the next
                // interval of the parent unit and set it there.
                next = [self _darlingDateBySettingUnit:u value:want[mismatch] ofDate:cand];
                BOOL took = next && [self component:u fromDate:next] == want[mismatch];
                if (!next || !took || [next compare:cand] != NSOrderedDescending)
                {
                    NSCalendarUnit parent = parentOf[mismatch];
                    NSDate *parentStart = nil;
                    [self rangeOfUnit:parent startDate:&parentStart interval:NULL forDate:cand];
                    // Hours, minutes and seconds advance in absolute time from the candidate: wall-clock arithmetic and the
                    // interval start cannot step to the first of the two occurrences of a repeated hour.
                    NSDate *following;
                    if (parent == NSCalendarUnitHour || parent == NSCalendarUnitMinute || parent == NSCalendarUnitSecond)
                    {
                        NSDateComponents *within = [self components:(NSCalendarUnitMinute | NSCalendarUnitSecond | NSCalendarUnitNanosecond) fromDate:cand];
                        NSTimeInterval elapsed = [within nanosecond] / 1e9;
                        NSTimeInterval length = 1;
                        if (parent != NSCalendarUnitSecond) { elapsed += [within second]; length = 60; }
                        if (parent == NSCalendarUnitHour) { elapsed += [within minute] * 60; length = 3600; }
                        following = [cand dateByAddingTimeInterval:length - elapsed];
                    }
                    else
                    {
                        following = [self dateByAddingUnit:parent value:1 toDate:parentStart options:0];
                    }
                    // When the start of the next interval already has the value (minute 0 at the start of an hour), it is the
                    // answer; setting the unit again could resolve a repeated hour to its second occurrence.
                    next = [self component:u fromDate:following] == want[mismatch] && (u == NSCalendarUnitMinute || u == NSCalendarUnitSecond)
                        ? following : [self _darlingDateBySettingUnit:u value:want[mismatch] ofDate:following];
                    if (next && [self component:u fromDate:next] != want[mismatch])
                        next = following; // does not exist here; try again from the start of the following interval
                }
                // A time of day that occurs twice (the end of daylight saving time) can be resolved to the earlier
                // occurrence by -dateFromComponents:, which is not after the candidate: step through absolute time, one
                // interval of the unit at a time, to the next point where the unit has the value.
                if ((u == NSCalendarUnitHour || u == NSCalendarUnitMinute || u == NSCalendarUnitSecond) && (!next || [next compare:cand] != NSOrderedDescending))
                {
                    NSDate *probe = cand;
                    next = nil;
                    for (int k = 0; k < 200 && !next; k++)
                    {
                        NSDate *unitStart = nil;
                        NSTimeInterval length = 0;
                        if (![self rangeOfUnit:u startDate:&unitStart interval:&length forDate:probe])
                            break;
                        probe = [unitStart dateByAddingTimeInterval:length];
                        if ([self component:u fromDate:probe] == want[mismatch])
                            next = probe;
                    }
                }
                break;
            }
        }
        if (!next || [next compare:cand] != NSOrderedDescending)
            return nil;
        cand = next;
    }
    if (strict)
        return nil;
    // No exact match inside the bound: resolve a time that does not exist (February 30 for example) by the option.
    // Observed on macOS 26.7.3: NextTime resets the units below the smallest specified one (the result is the start of
    // 2024-03-01 for February 30), NextTimePreservingSmallerUnits keeps them and moves to the next existing day, and
    // PreviousTimePreservingSmallerUnits keeps them and moves back to the last existing day (2024-02-29).
    NSDateComponents *resolve = [self components:DarlingDateFieldUnits fromDate:date];
    for (size_t i = 0; i < DARLING_MATCH_UNIT_COUNT; i++)
        if (set[i] && DarlingMatchUnits[i] != NSCalendarUnitWeekday)
            [resolve setValue:want[i] forComponent:DarlingMatchUnits[i]];
    if (options & NSCalendarMatchNextTime)
    {
        NSCalendarUnit below[] = { NSCalendarUnitMonth, NSCalendarUnitDay, NSCalendarUnitHour, NSCalendarUnitMinute, NSCalendarUnitSecond };
        NSInteger base[] = { 1, 1, 0, 0, 0 };
        for (size_t i = 0; i < sizeof(below) / sizeof(below[0]); i++)
        {
            size_t idx = 0;
            while (idx < DARLING_MATCH_UNIT_COUNT && DarlingMatchUnits[idx] != below[i]) idx++;
            if (idx > (size_t)smallest)
                [resolve setValue:base[i] forComponent:below[i]];
        }
    }
    if (options & NSCalendarMatchPreviousTimePreservingSmallerUnits)
    {
        NSDateComponents *first = [[resolve copy] autorelease];
        [first setDay:1];
        NSDate *monthStart = [self dateFromComponents:first];
        NSRange days = [self rangeOfUnit:NSCalendarUnitDay inUnit:NSCalendarUnitMonth forDate:monthStart];
        if (days.length && [resolve day] > (NSInteger)days.length)
            [resolve setDay:(NSInteger)days.length];
    }
    NSDate *r = [self dateFromComponents:resolve];
    return (r && [r compare:date] == NSOrderedDescending) ? r : nil;
}

@end
