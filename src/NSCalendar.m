//
//  NSCalendar.m
//  Foundation
//
//  Copyright (c) 2014 Apportable. All rights reserved.
//

#import "NSCalendarInternal.h"
#import "NSObjectInternal.h"
#import <Foundation/NSNotification.h>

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
    if (!known)
        [NSException raise:NSInvalidArgumentException format:@"-[NSCalendar compareDate:toDate:toUnitGranularity:]: unsupported unit %lu", (unsigned long)unit];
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

// Weekend days (1 = Sunday ... 7 = Saturday) by the locale's region. The table is derived from the weekData of the
// Unicode CLDR supplemental data (https://www.unicode.org/cldr/, distributed under the Unicode License v3,
// https://www.unicode.org/license.txt): Saturday and Sunday by default; Friday and Saturday in BH, DZ, EG, IL, IQ, JO,
// KW, LY, OM, QA, SA, SD, SY and YE; Thursday and Friday in AF; Friday alone in IR; Sunday alone in IN and UG. The
// weekend is whole days (the CLDR weekend start and end times of day are midnight for these regions).
// QUIRK: a locale without a region (for example "ar") gets the default Saturday and Sunday: the region the locale
// would imply by likely-subtags is not consulted. Evidence tier: inference. Test: tests/nscalendar-convenience.m
- (BOOL)_darlingGetWeekendFirstDay:(NSInteger *)first lastDay:(NSInteger *)last
{
    NSString *region = [[self locale] objectForKey:NSLocaleCountryCode];
    static NSDictionary *table;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSArray *friSat = @[@"BH", @"DZ", @"EG", @"IL", @"IQ", @"JO", @"KW", @"LY", @"OM", @"QA", @"SA", @"SD", @"SY", @"YE"];
        NSMutableDictionary *d = [NSMutableDictionary dictionary];
        for (NSString *r in friSat) d[r] = @[@6, @7];
        d[@"AF"] = @[@5, @6];
        d[@"IR"] = @[@6, @6];
        d[@"IN"] = @[@1, @1];
        d[@"UG"] = @[@1, @1];
        table = [d retain];
    });
    NSArray *days = region ? table[region] : nil;
    *first = days ? [days[0] integerValue] : 7;
    *last = days ? [days[1] integerValue] : 1;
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
