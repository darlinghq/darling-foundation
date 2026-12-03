#import <Foundation/NSDate.h>
#import <Foundation/NSFormatter.h>

@class NSCalendar, NSLocale, NSDateComponents;

NS_HEADER_AUDIT_BEGIN(nullability, sendability)

typedef NS_ENUM(NSInteger, NSRelativeDateTimeFormatterStyle) {
    NSRelativeDateTimeFormatterStyleNumeric = 0, // "1 day ago", "in 1 week"
    NSRelativeDateTimeFormatterStyleNamed,       // "yesterday", "last week"; numeric when no name exists
};

typedef NS_ENUM(NSInteger, NSRelativeDateTimeFormatterUnitsStyle) {
    NSRelativeDateTimeFormatterUnitsStyleFull = 0, // "2 months ago"
    NSRelativeDateTimeFormatterUnitsStyleSpellOut, // "two months ago"
    NSRelativeDateTimeFormatterUnitsStyleShort,    // "2 mo. ago"
    NSRelativeDateTimeFormatterUnitsStyleAbbreviated,
};

@interface NSRelativeDateTimeFormatter : NSFormatter
{
@private
    NSRelativeDateTimeFormatterStyle _dateTimeStyle;
    NSRelativeDateTimeFormatterUnitsStyle _unitsStyle;
    NSFormattingContext _formattingContext;
    NSCalendar * _Nullable _calendar;
    NSLocale * _Nullable _locale;
}

@property NSRelativeDateTimeFormatterStyle dateTimeStyle;
@property NSRelativeDateTimeFormatterUnitsStyle unitsStyle;
@property NSFormattingContext formattingContext;
@property (null_resettable, copy) NSCalendar *calendar;
@property (null_resettable, copy) NSLocale *locale;

// Supports year, month, week of month, day, hour, minute and second; other components are ignored.
- (NSString *)localizedStringFromDateComponents:(NSDateComponents *)dateComponents;
- (NSString *)localizedStringFromTimeInterval:(NSTimeInterval)timeInterval;
- (NSString *)localizedStringForDate:(NSDate *)date relativeToDate:(NSDate *)referenceDate;
- (nullable NSString *)stringForObjectValue:(nullable id)obj;

@end

NS_HEADER_AUDIT_END(nullability, sendability)
