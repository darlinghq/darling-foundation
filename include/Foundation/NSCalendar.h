#import <Foundation/NSObject.h>
#import <Foundation/NSRange.h>
#import <Foundation/NSDate.h>
#import <CoreFoundation/CFCalendar.h>

@class NSDateComponents, NSLocale, NSTimeZone, NSString;

typedef NS_OPTIONS(NSUInteger, NSCalendarUnit) {
    NSCalendarUnitEra               = kCFCalendarUnitEra,
    NSCalendarUnitYear              = kCFCalendarUnitYear,
    NSCalendarUnitMonth             = kCFCalendarUnitMonth,
    NSCalendarUnitDay               = kCFCalendarUnitDay,
    NSCalendarUnitHour              = kCFCalendarUnitHour,
    NSCalendarUnitMinute            = kCFCalendarUnitMinute,
    NSCalendarUnitSecond            = kCFCalendarUnitSecond,
    NSCalendarUnitWeekday           = kCFCalendarUnitWeekday,
    NSCalendarUnitWeekdayOrdinal    = kCFCalendarUnitWeekdayOrdinal,
    NSCalendarUnitQuarter           = kCFCalendarUnitQuarter,
    NSCalendarUnitWeekOfMonth       = kCFCalendarUnitWeekOfMonth,
    NSCalendarUnitWeekOfYear        = kCFCalendarUnitWeekOfYear,
    NSCalendarUnitYearForWeekOfYear = kCFCalendarUnitYearForWeekOfYear,
    NSCalendarUnitNanosecond        = (1 << 15),
    NSCalendarUnitCalendar          = (1 << 20),
    NSCalendarUnitTimeZone          = (1 << 21),

    // Legacy spellings, kept for existing Objective-C callers. NS_SWIFT_UNAVAILABLE takes them out of
    // the Clang importer's common-prefix computation: without it the longest prefix shared by every
    // enumerator is just "NS", and the modern names above import into Swift as .calendarUnitEra,
    // .calendarUnitYear, ... instead of macOS's .era, .year, ...
    NSEraCalendarUnit NS_SWIFT_UNAVAILABLE("Use NSCalendarUnitEra")                             = NSCalendarUnitEra,
    NSYearCalendarUnit NS_SWIFT_UNAVAILABLE("Use NSCalendarUnitYear")                           = NSCalendarUnitYear,
    NSMonthCalendarUnit NS_SWIFT_UNAVAILABLE("Use NSCalendarUnitMonth")                         = NSCalendarUnitMonth,
    NSDayCalendarUnit NS_SWIFT_UNAVAILABLE("Use NSCalendarUnitDay")                             = NSCalendarUnitDay,
    NSHourCalendarUnit NS_SWIFT_UNAVAILABLE("Use NSCalendarUnitHour")                           = NSCalendarUnitHour,
    NSMinuteCalendarUnit NS_SWIFT_UNAVAILABLE("Use NSCalendarUnitMinute")                       = NSCalendarUnitMinute,
    NSSecondCalendarUnit NS_SWIFT_UNAVAILABLE("Use NSCalendarUnitSecond")                       = NSCalendarUnitSecond,
    NSWeekCalendarUnit NS_SWIFT_UNAVAILABLE("Use NSCalendarUnitWeekOfYear")                     = kCFCalendarUnitWeek,
    NSWeekdayCalendarUnit NS_SWIFT_UNAVAILABLE("Use NSCalendarUnitWeekday")                     = NSCalendarUnitWeekday,
    NSWeekdayOrdinalCalendarUnit NS_SWIFT_UNAVAILABLE("Use NSCalendarUnitWeekdayOrdinal")       = NSCalendarUnitWeekdayOrdinal,
    NSQuarterCalendarUnit NS_SWIFT_UNAVAILABLE("Use NSCalendarUnitQuarter")                     = NSCalendarUnitQuarter,
    NSWeekOfMonthCalendarUnit NS_SWIFT_UNAVAILABLE("Use NSCalendarUnitWeekOfMonth")             = NSCalendarUnitWeekOfMonth,
    NSWeekOfYearCalendarUnit NS_SWIFT_UNAVAILABLE("Use NSCalendarUnitWeekOfYear")               = NSCalendarUnitWeekOfYear,
    NSYearForWeekOfYearCalendarUnit NS_SWIFT_UNAVAILABLE("Use NSCalendarUnitYearForWeekOfYear") = NSCalendarUnitYearForWeekOfYear,
    NSCalendarCalendarUnit NS_SWIFT_UNAVAILABLE("Use NSCalendarUnitCalendar")                   = NSCalendarUnitCalendar,
    NSTimeZoneCalendarUnit NS_SWIFT_UNAVAILABLE("Use NSCalendarUnitTimeZone")                   = NSCalendarUnitTimeZone,
};

enum {
    NSWrapCalendarComponents = kCFCalendarComponentsWrap,
};

typedef NS_OPTIONS(NSUInteger, NSCalendarOptions) {
    NSCalendarWrapComponents = kCFCalendarComponentsWrap,

    NSCalendarMatchStrictly   = (1ULL << 1),
    NSCalendarSearchBackwards = (1ULL << 2),

    NSCalendarMatchPreviousTimePreservingSmallerUnits = (1ULL << 8),
    NSCalendarMatchNextTimePreservingSmallerUnits     = (1ULL << 9),
    NSCalendarMatchNextTime                           = (1ULL << 10),

    NSCalendarMatchFirst = (1ULL << 12),
    NSCalendarMatchLast  = (1ULL << 13),
};

enum {
    NSDateComponentUndefined = NSIntegerMax,
    NSUndefinedDateComponent __attribute__((deprecated("use NSDateComponentUndefined"))) = NSDateComponentUndefined
};

typedef NSString *NSCalendarIdentifier;

FOUNDATION_EXPORT NSString * const NSCalendarDayChangedNotification;

FOUNDATION_EXPORT const NSCalendarIdentifier NSCalendarIdentifierGregorian;
FOUNDATION_EXPORT const NSCalendarIdentifier NSCalendarIdentifierISO8601;
FOUNDATION_EXPORT const NSCalendarIdentifier NSCalendarIdentifierBuddhist;
FOUNDATION_EXPORT const NSCalendarIdentifier NSCalendarIdentifierChinese;
FOUNDATION_EXPORT const NSCalendarIdentifier NSCalendarIdentifierCoptic;
FOUNDATION_EXPORT const NSCalendarIdentifier NSCalendarIdentifierEthiopicAmeteAlem;
FOUNDATION_EXPORT const NSCalendarIdentifier NSCalendarIdentifierEthiopicAmeteMihret;
FOUNDATION_EXPORT const NSCalendarIdentifier NSCalendarIdentifierHebrew;
FOUNDATION_EXPORT const NSCalendarIdentifier NSCalendarIdentifierIndian;
FOUNDATION_EXPORT const NSCalendarIdentifier NSCalendarIdentifierIslamic;
FOUNDATION_EXPORT const NSCalendarIdentifier NSCalendarIdentifierIslamicCivil;
FOUNDATION_EXPORT const NSCalendarIdentifier NSCalendarIdentifierIslamicTabular;
FOUNDATION_EXPORT const NSCalendarIdentifier NSCalendarIdentifierIslamicUmmAlQura;
FOUNDATION_EXPORT const NSCalendarIdentifier NSCalendarIdentifierJapanese;
FOUNDATION_EXPORT const NSCalendarIdentifier NSCalendarIdentifierPersian;
FOUNDATION_EXPORT const NSCalendarIdentifier NSCalendarIdentifierRepublicOfChina;

@interface NSCalendar : NSObject <NSCopying, NSSecureCoding>

+ (id)currentCalendar;
+ (id)autoupdatingCurrentCalendar;
// Documented as optional (nil for an unknown identifier); not marked nullable because this header has no nullability annotations at all.
+ (NSCalendar *)calendarWithIdentifier:(NSCalendarIdentifier)calendarIdentifierConstant API_AVAILABLE(macos(10.9), ios(8.0), watchos(2.0), tvos(9.0));

- (id)initWithCalendarIdentifier:(NSCalendarIdentifier)ident;
- (NSCalendarIdentifier)calendarIdentifier;
- (void)setLocale:(NSLocale *)locale;
- (NSLocale *)locale;
- (void)setTimeZone:(NSTimeZone *)tz;
- (NSTimeZone *)timeZone;
- (void)setFirstWeekday:(NSUInteger)weekday;
- (NSUInteger)firstWeekday;
- (void)setMinimumDaysInFirstWeek:(NSUInteger)mdw;
- (NSUInteger)minimumDaysInFirstWeek;
- (NSRange)minimumRangeOfUnit:(NSCalendarUnit)unit;
- (NSRange)maximumRangeOfUnit:(NSCalendarUnit)unit;
- (NSRange)rangeOfUnit:(NSCalendarUnit)smaller inUnit:(NSCalendarUnit)larger forDate:(NSDate *)date;
- (NSUInteger)ordinalityOfUnit:(NSCalendarUnit)smaller inUnit:(NSCalendarUnit)larger forDate:(NSDate *)date;
- (BOOL)rangeOfUnit:(NSCalendarUnit)unit startDate:(NSDate **)datep interval:(NSTimeInterval *)tip forDate:(NSDate *)date;
- (NSDate *)dateFromComponents:(NSDateComponents *)comps;
- (NSDateComponents *)components:(NSUInteger)unitFlags fromDate:(NSDate *)date;
- (NSInteger)component:(NSCalendarUnit)unit fromDate:(NSDate *)date;
- (NSDate *)dateByAddingComponents:(NSDateComponents *)comps toDate:(NSDate *)date options:(NSUInteger)opts;
- (NSDate *)dateByAddingUnit:(NSCalendarUnit)unit value:(NSInteger)value toDate:(NSDate *)date options:(NSCalendarOptions)options;
- (NSDateComponents *)components:(NSUInteger)unitFlags fromDate:(NSDate *)startingDate toDate:(NSDate *)resultDate options:(NSUInteger)opts;
// Documented as optional (nil for values that make no date); not marked nullable, see +calendarWithIdentifier:.
- (NSDate *)dateWithEra:(NSInteger)era year:(NSInteger)year month:(NSInteger)month day:(NSInteger)day hour:(NSInteger)hour minute:(NSInteger)minute second:(NSInteger)second nanosecond:(NSInteger)nanosecond API_AVAILABLE(macos(10.9), ios(8.0), watchos(2.0), tvos(9.0));

- (NSArray *)eraSymbols;
- (NSArray *)longEraSymbols;
- (NSArray *)monthSymbols;
- (NSArray *)shortMonthSymbols;
- (NSArray *)veryShortMonthSymbols;
- (NSArray *)standaloneMonthSymbols;
- (NSArray *)shortStandaloneMonthSymbols;
- (NSArray *)veryShortStandaloneMonthSymbols;
- (NSArray *)weekdaySymbols;
- (NSArray *)shortWeekdaySymbols;
- (NSArray *)veryShortWeekdaySymbols;
- (NSArray *)standaloneWeekdaySymbols;
- (NSArray *)shortStandaloneWeekdaySymbols;
- (NSArray *)veryShortStandaloneWeekdaySymbols;
- (NSArray *)quarterSymbols;
- (NSArray *)shortQuarterSymbols;
- (NSArray *)standaloneQuarterSymbols;
- (NSArray *)shortStandaloneQuarterSymbols;
- (NSString *)AMSymbol;
- (NSString *)PMSymbol;
- (void)getEra:(NSInteger *)eraValuePointer year:(NSInteger *)yearValuePointer month:(NSInteger *)monthValuePointer day:(NSInteger *)dayValuePointer fromDate:(NSDate *)date;
- (void)getEra:(NSInteger *)eraValuePointer yearForWeekOfYear:(NSInteger *)yearValuePointer weekOfYear:(NSInteger *)weekValuePointer weekday:(NSInteger *)weekdayValuePointer fromDate:(NSDate *)date;
- (void)getHour:(NSInteger *)hourValuePointer minute:(NSInteger *)minuteValuePointer second:(NSInteger *)secondValuePointer nanosecond:(NSInteger *)nanosecondValuePointer fromDate:(NSDate *)date;
- (NSDate *)dateWithEra:(NSInteger)eraValue yearForWeekOfYear:(NSInteger)yearValue weekOfYear:(NSInteger)weekValue weekday:(NSInteger)weekdayValue hour:(NSInteger)hourValue minute:(NSInteger)minuteValue second:(NSInteger)secondValue nanosecond:(NSInteger)nanosecondValue;
- (NSDate *)startOfDayForDate:(NSDate *)date;
- (NSDateComponents *)componentsInTimeZone:(NSTimeZone *)timezone fromDate:(NSDate *)date;
- (NSComparisonResult)compareDate:(NSDate *)date1 toDate:(NSDate *)date2 toUnitGranularity:(NSCalendarUnit)unit;
- (BOOL)isDate:(NSDate *)date1 equalToDate:(NSDate *)date2 toUnitGranularity:(NSCalendarUnit)unit;
- (BOOL)isDate:(NSDate *)date1 inSameDayAsDate:(NSDate *)date2;
- (BOOL)isDateInToday:(NSDate *)date;
- (BOOL)isDateInYesterday:(NSDate *)date;
- (BOOL)isDateInTomorrow:(NSDate *)date;
- (BOOL)isDateInWeekend:(NSDate *)date;
- (BOOL)rangeOfWeekendStartDate:(NSDate **)datep interval:(NSTimeInterval *)tip containingDate:(NSDate *)date;
- (BOOL)nextWeekendStartDate:(NSDate **)datep interval:(NSTimeInterval *)tip options:(NSCalendarOptions)options afterDate:(NSDate *)date;
- (NSDateComponents *)components:(NSCalendarUnit)unitFlags fromDateComponents:(NSDateComponents *)startingDateComp toDateComponents:(NSDateComponents *)resultDateComp options:(NSCalendarOptions)options;
#if __BLOCKS__
- (void)enumerateDatesStartingAfterDate:(NSDate *)start matchingComponents:(NSDateComponents *)comps options:(NSCalendarOptions)opts usingBlock:(void (^)(NSDate *date, BOOL exactMatch, BOOL *stop))block;
#endif /* __BLOCKS__ */
- (NSDate *)nextDateAfterDate:(NSDate *)date matchingComponents:(NSDateComponents *)comps options:(NSCalendarOptions)options;
- (NSDate *)nextDateAfterDate:(NSDate *)date matchingUnit:(NSCalendarUnit)unit value:(NSInteger)value options:(NSCalendarOptions)options;
- (NSDate *)nextDateAfterDate:(NSDate *)date matchingHour:(NSInteger)hourValue minute:(NSInteger)minuteValue second:(NSInteger)secondValue options:(NSCalendarOptions)options;
- (NSDate *)dateBySettingUnit:(NSCalendarUnit)unit value:(NSInteger)v ofDate:(NSDate *)date options:(NSCalendarOptions)opts;
- (NSDate *)dateBySettingHour:(NSInteger)h minute:(NSInteger)m second:(NSInteger)s ofDate:(NSDate *)date options:(NSCalendarOptions)opts;
- (BOOL)date:(NSDate *)date matchesComponents:(NSDateComponents *)components;

@end

@interface NSDateComponents : NSObject <NSCopying, NSSecureCoding>

- (NSCalendar *)calendar;
- (NSTimeZone *)timeZone;
- (NSInteger)era;
- (NSInteger)year;
- (NSInteger)month;
- (NSInteger)day;
- (NSInteger)hour;
- (NSInteger)minute;
- (NSInteger)second;
- (NSInteger)nanosecond;
- (NSInteger)week;
- (NSInteger)weekday;
- (NSInteger)weekdayOrdinal;
- (NSInteger)valueForComponent:(NSCalendarUnit)unit;
- (void)setValue:(NSInteger)value forComponent:(NSCalendarUnit)unit;
- (NSInteger)quarter;
- (NSInteger)weekOfMonth;
- (NSInteger)weekOfYear;
- (NSInteger)yearForWeekOfYear;
- (BOOL)isLeapMonth;
- (void)setCalendar:(NSCalendar *)cal;
- (void)setTimeZone:(NSTimeZone *)tz;
- (void)setEra:(NSInteger)era;
- (void)setYear:(NSInteger)year;
- (void)setMonth:(NSInteger)month;
- (void)setDay:(NSInteger)day;
- (void)setHour:(NSInteger)hour;
- (void)setMinute:(NSInteger)min;
- (void)setSecond:(NSInteger)sec;
- (void)setNanosecond:(NSInteger)nanosecond;
- (void)setWeek:(NSInteger)week;
- (void)setWeekday:(NSInteger)weekday;
- (void)setWeekdayOrdinal:(NSInteger)ordinal;
- (void)setQuarter:(NSInteger)quarter;
- (void)setWeekOfMonth:(NSInteger)week;
- (void)setWeekOfYear:(NSInteger)week;
- (void)setYearForWeekOfYear:(NSInteger)year;
- (void)setLeapMonth:(BOOL)leapMonth;
- (NSDate *)date;

@end
