#import <Foundation/NSFormatter.h>
#import <CoreFoundation/CFDateFormatter.h>

typedef NS_ENUM(NSUInteger, NSDateFormatterStyle) {
    NSDateFormatterNoStyle     = kCFDateFormatterNoStyle,
    NSDateFormatterShortStyle  = kCFDateFormatterShortStyle,
    NSDateFormatterMediumStyle = kCFDateFormatterMediumStyle,
    NSDateFormatterLongStyle   = kCFDateFormatterLongStyle,
    NSDateFormatterFullStyle   = kCFDateFormatterFullStyle
};

typedef NS_ENUM(NSUInteger, NSDateFormatterBehavior) {
    NSDateFormatterBehaviorDefault = 0,
    NSDateFormatterBehavior10_0    = 1000,
    NSDateFormatterBehavior10_4    = 1040,
};

@class NSLocale, NSDate, NSCalendar, NSTimeZone, NSError, NSArray, NSMutableDictionary;

@interface NSDateFormatter : NSFormatter
{
    NSMutableDictionary *_attributes;
    struct __CFDateFormatter *_formatter;
}

+ (NSString *)localizedStringFromDate:(NSDate *)date dateStyle:(NSDateFormatterStyle)dstyle timeStyle:(NSDateFormatterStyle)tstyle;
+ (NSString *)dateFormatFromTemplate:(NSString *)tmplate options:(NSUInteger)opts locale:(NSLocale *)locale;
+ (NSDateFormatterBehavior)defaultFormatterBehavior;
+ (void)setDefaultFormatterBehavior:(NSDateFormatterBehavior)behavior;

- (id _Nonnull)init;
- (BOOL)getObjectValue:(out id *)obj forString:(NSString *)string range:(inout NSRange *)rangep error:(out NSError **)error;
- (NSString *)stringFromDate:(NSDate *)date;
- (NSDate *)dateFromString:(NSString *)string;
@property NSDateFormatterStyle dateStyle;
@property NSDateFormatterStyle timeStyle;
@property (retain) NSLocale *locale;
@property NSFormattingContext formattingContext;
@property BOOL generatesCalendarDates;
@property NSDateFormatterBehavior formatterBehavior;

// Set and get all CFDate formatter property keys except kCFDateFormatterCalendarName
@property (null_resettable, copy) NSString *dateFormat;
- (void)setLocalizedDateFormatFromTemplate:(NSString *)dateFormatTemplate;
@property (retain) NSTimeZone *timeZone;
@property (retain) NSCalendar *calendar;
@property (getter=isLenient) BOOL lenient;
@property (copy) NSDate *twoDigitStartDate;
@property (copy) NSDate *defaultDate;
@property (copy) NSArray *eraSymbols;
@property (copy) NSArray *monthSymbols;
@property (copy) NSArray *shortMonthSymbols;
@property (copy) NSArray *weekdaySymbols;
@property (copy) NSArray *shortWeekdaySymbols;
@property (copy) NSString *AMSymbol;
@property (copy) NSString *PMSymbol;
@property (copy) NSArray *longEraSymbols;
@property (copy) NSArray *veryShortMonthSymbols;
@property (copy) NSArray *standaloneMonthSymbols;
@property (copy) NSArray *shortStandaloneMonthSymbols;
@property (copy) NSArray *veryShortStandaloneMonthSymbols;
@property (copy) NSArray *veryShortWeekdaySymbols;
@property (copy) NSArray *standaloneWeekdaySymbols;
@property (copy) NSArray *shortStandaloneWeekdaySymbols;
@property (copy) NSArray *veryShortStandaloneWeekdaySymbols;
@property (copy) NSArray *quarterSymbols;
@property (copy) NSArray *shortQuarterSymbols;
@property (copy) NSArray *standaloneQuarterSymbols;
@property (copy) NSArray *shortStandaloneQuarterSymbols;
@property (copy) NSDate *gregorianStartDate;
@property BOOL doesRelativeDateFormatting;

@end

@interface NSDateFormatter (NSDateFormatterDeprecated)
- (instancetype)initWithDateFormat:(NSString *)format allowNaturalLanguage:(BOOL)flag;
- (BOOL)allowsNaturalLanguage;
@end
