//
//  NSDateFormatter.m
//  Foundation
//
//  Copyright (c) 2014 Apportable. All rights reserved.
//

#import <Foundation/NSDateFormatter.h>
#import "NSFormatterInternal.h"
#import <Foundation/NSDictionary.h>
#import <Foundation/NSError.h>
#import <Foundation/FoundationErrors.h>
#import <Foundation/NSString.h>
#import <Foundation/NSDate.h>
#import <Foundation/NSArray.h>
#import <Foundation/NSTimeZone.h>
#import <Foundation/NSCalendar.h>
#import <Foundation/NSCalendarDate.h>
#import <Foundation/NSLocale.h>
#include <unicode/udisplaycontext.h>

static UDisplayContext displayContextForFormattingContext(NSFormattingContext context)
{
    switch (context)
    {
        case NSFormattingContextStandalone:
            return UDISPCTX_CAPITALIZATION_FOR_STANDALONE;
        case NSFormattingContextListItem:
            return UDISPCTX_CAPITALIZATION_FOR_UI_LIST_OR_MENU;
        case NSFormattingContextBeginningOfSentence:
            return UDISPCTX_CAPITALIZATION_FOR_BEGINNING_OF_SENTENCE;
        case NSFormattingContextMiddleOfSentence:
            return UDISPCTX_CAPITALIZATION_FOR_MIDDLE_OF_SENTENCE;
        case NSFormattingContextUnknown:
        case NSFormattingContextDynamic:
        default:
            return UDISPCTX_CAPITALIZATION_NONE;
    }
}

@implementation NSDateFormatter

+ (NSString *)localizedStringFromDate:(NSDate *)date dateStyle:(NSDateFormatterStyle)dateStyle timeStyle:(NSDateFormatterStyle)timeStyle
{
    // TODO: localizedStringFromDate does not localize
    NSString* ret;
    NSDateFormatter* formatter = [[NSDateFormatter alloc] init];
    formatter.dateStyle = dateStyle;
    formatter.timeStyle = timeStyle;
    ret = [formatter stringFromDate:date];
    [formatter release];
    return ret;
}

+ (NSString *)dateFormatFromTemplate:(NSString *)tmplate options:(NSUInteger)opts locale:(NSLocale *)locale
{
    return [(NSString *)CFDateFormatterCreateDateFormatFromTemplate(kCFAllocatorDefault, (CFStringRef)tmplate, opts, (CFLocaleRef)locale) autorelease];
}

static NSDateFormatterBehavior defaultBehavior = NSDateFormatterBehaviorDefault;

+ (NSDateFormatterBehavior)defaultFormatterBehavior
{
    return defaultBehavior;
}

+ (void)setDefaultFormatterBehavior:(NSDateFormatterBehavior)behavior
{
    defaultBehavior = behavior;
}

- (id)init
{
    self = [super init];
    if (self)
    {
        _attributes = [[NSMutableDictionary alloc] init];
        [self setFormatterBehavior:NSDateFormatterBehavior10_4];
    }
    return self;
}

- (id)copyWithZone:(NSZone *)zone
{
    NSDateFormatter *formatter = [[NSDateFormatter alloc] init];
    [formatter->_attributes release];
    formatter->_attributes = [_attributes copy];
    return formatter;
}

- (void)dealloc
{
    [self _clearFormatter];
    [_attributes release];
    [super dealloc];
}

- (NSString *)stringForObjectValue:(id)obj
{
    if (![obj isKindOfClass:[NSDate class]])
    {
        return nil;
    }
    return [self stringFromDate:obj];
}

- (BOOL)getObjectValue:(out id *)obj forString:(NSString *)string range:(inout NSRange *)rangep error:(out NSError **)error
{
    if ([self formatterBehavior] == NSDateFormatterBehavior10_0)
    {
        NSString *fmt = _attributes[@"dateFormat"] ?: @"%Y-%m-%d %H:%M:%S %z";
        NSCalendarDate *parsed = [NSCalendarDate dateWithString:string calendarFormat:fmt locale:_attributes[@"locale"]];
        if (!parsed && [self allowsNaturalLanguage])
            parsed = [NSCalendarDate dateWithNaturalLanguageString:string locale:_attributes[@"locale"]];
        if (!parsed)
        {
            if (error != NULL)
                *error = _NSFormatterInvalidValueError(string);
            return NO;
        }
        if (rangep != NULL)
            *rangep = NSMakeRange(0, [string length]);
        if (obj != NULL)
            *obj = [self generatesCalendarDates] ? (id)parsed : (id)[NSDate dateWithTimeIntervalSinceReferenceDate:[parsed timeIntervalSinceReferenceDate]];
        return YES;
    }
    NSRange range = rangep != NULL ? *rangep : NSMakeRange(0, [string length]);
    CFRange cfRange = CFRangeMake(range.location, range.length);
    CFAbsoluteTime time = 0;
    [self _regenerateFormatter];
    if (_formatter == NULL || !CFDateFormatterGetAbsoluteTimeFromString(_formatter, (CFStringRef)string, &cfRange, &time))
    {
        if (error != NULL)
        {
            *error = _NSFormatterInvalidValueError(string);
        }
        return NO;
    }
    if (rangep != NULL)
    {
        *rangep = NSMakeRange(cfRange.location, cfRange.length);
    }
    if (obj != NULL)
    {
        *obj = [NSDate dateWithTimeIntervalSinceReferenceDate:time];
    }
    return YES;
}

- (BOOL)getObjectValue:(out id *)obj forString:(NSString *)string errorDescription:(out NSString **)error
{
    NSError *err = nil;
    NSRange r = NSMakeRange(0, [string length]);
    id value = nil;
    BOOL success = [self getObjectValue:&value forString:string range:&r error:&err];
    if (success && r.length != [string length])
    {
        success = NO;
        err = _NSFormatterInvalidValueError(string);
    }
    if (success && obj != NULL)
    {
        *obj = value;
    }
    if (!success && error != NULL)
    {
        *error = [err localizedDescription];
    }
    return success;
}

- (NSString *)stringFromDate:(NSDate *)date
{
    if ([self formatterBehavior] == NSDateFormatterBehavior10_0)
    {
        if (!date)
            return nil;
        NSString *fmt = _attributes[@"dateFormat"] ?: @"%Y-%m-%d %H:%M:%S %z";
        NSTimeZone *tz = _attributes[(id)kCFDateFormatterTimeZone];
        return [[date dateWithCalendarFormat:fmt timeZone:tz] descriptionWithCalendarFormat:fmt locale:_attributes[@"locale"]];
    }
    [self _regenerateFormatter];
    return [(NSString *)CFDateFormatterCreateStringWithDate(kCFAllocatorDefault, _formatter, (CFDateRef)date) autorelease];
}

- (NSDate *)dateFromString:(NSString *)string
{
    if ([self formatterBehavior] == NSDateFormatterBehavior10_0)
    {
        id obj = nil;
        return [self getObjectValue:&obj forString:string range:NULL error:NULL] ? obj : nil;
    }
    [self _regenerateFormatter];
    return [(NSDate *)CFDateFormatterCreateDateFromString(kCFAllocatorDefault, _formatter, (CFStringRef)string, NULL) autorelease];
}

- (NSDateFormatterStyle)dateStyle
{
    [self _regenerateFormatter];
    return (NSDateFormatterStyle)CFDateFormatterGetDateStyle(_formatter);
}

- (void)setDateStyle:(NSDateFormatterStyle)style
{
    _attributes[@"dateStyle"] = @(style);
    [self _reset];
}

- (NSDateFormatterStyle)timeStyle
{
    [self _regenerateFormatter];
    return (NSDateFormatterStyle)CFDateFormatterGetTimeStyle(_formatter);
}

- (void)setTimeStyle:(NSDateFormatterStyle)style
{
    _attributes[@"timeStyle"] = @(style);
    [self _reset];
}

- (NSString *)dateFormat
{
    NSString *format = _attributes[@"dateFormat"];
    if (format != nil)
    {
        return format;
    }
    // null_resettable: without an explicit format, report the one the date and time styles produce.
    [self _regenerateFormatter];
    return _formatter != NULL ? (NSString *)CFDateFormatterGetFormat(_formatter) : nil;
}

- (void)setDateFormat:(NSString *)string
{
    if (string != nil)
    {
        _attributes[@"dateFormat"] = [[string copy] autorelease];
    }
    else
    {
        [_attributes removeObjectForKey:@"dateFormat"];
    }
    [self _reset];
}

- (void)setLocalizedDateFormatFromTemplate:(NSString *)dateFormatTemplate
{
    NSString *format = [[self class] dateFormatFromTemplate:dateFormatTemplate
                                                   options:0
                                                    locale:[self locale]];
    [self setDateFormat:format];
}

- (NSLocale *)locale
{
    [self _regenerateFormatter];
    return (NSLocale *)CFDateFormatterGetLocale(_formatter);
}

- (void)setLocale:(NSLocale *)locale
{
    _attributes[@"locale"] = locale;
    [self _reset];
}

- (NSFormattingContext)formattingContext
{
    return (NSFormattingContext)[_attributes[@"formattingContext"] integerValue];
}

- (void)setFormattingContext:(NSFormattingContext)context
{
    _attributes[@"formattingContext"] = @(context);
    [self _reset];
}

- (BOOL)generatesCalendarDates
{
    return [_attributes[@"generatesCalendarDates"] boolValue];
}

- (void)setGeneratesCalendarDates:(BOOL)generate
{
    _attributes[@"generatesCalendarDates"] = @(generate);
}

- (void)_reset
{
    [self _clearFormatter];
    [self _regenerateFormatter];
}

- (void)_regenerateFormatter
{
    if (_formatter != NULL)
    {
        return;
    }
    // NOTE: _attributes stores both the creation/parameters AND properties, so a simple iterator wont work
    _formatter = CFDateFormatterCreate(kCFAllocatorDefault, (CFLocaleRef)(_attributes[@"locale"] ?: [NSLocale currentLocale]), [_attributes[@"dateStyle"] intValue], [_attributes[@"timeStyle"] intValue]);

    if (_formatter == nil)
    {
        DEBUG_LOG("Date Formatter creation failed.  Are ICU tables built in?");
        return;
    }

    if (_attributes[@"dateFormat"])
    {
        CFDateFormatterSetFormat(_formatter, (CFStringRef)_attributes[@"dateFormat"]);
    }

    if (_attributes[@"formattingContext"])
    {
        // CoreFoundation already passes this private property through to ICU.
        // Its key is currently private, so use the same string as CFDateFormatter.
        NSNumber *icuContext = @(displayContextForFormattingContext([self formattingContext]));
        CFDateFormatterSetProperty(_formatter, CFSTR("kCFDateFormatterFormattingContextKey"), (CFTypeRef)icuContext);
    }

    if (_attributes[(id)kCFDateFormatterIsLenient])
    {
        CFDateFormatterSetProperty(_formatter, kCFDateFormatterIsLenient, (CFTypeRef)_attributes[(id)kCFDateFormatterIsLenient]);
    }
    if (_attributes[(id)kCFDateFormatterTimeZone])
    {
        CFDateFormatterSetProperty(_formatter, kCFDateFormatterTimeZone, (CFTypeRef)_attributes[(id)kCFDateFormatterTimeZone ]);
    }
    if (_attributes[(id)kCFDateFormatterCalendarName])
    {
        CFDateFormatterSetProperty(_formatter, kCFDateFormatterCalendarName, (CFTypeRef)_attributes[(id) kCFDateFormatterCalendarName]);
    }
    if (_attributes[(id)kCFDateFormatterDefaultFormat])
    {
        CFDateFormatterSetProperty(_formatter, kCFDateFormatterDefaultFormat, (CFTypeRef)_attributes[(id)kCFDateFormatterDefaultFormat]);
    }
    if (_attributes[(id)kCFDateFormatterTwoDigitStartDate])
    {
        CFDateFormatterSetProperty(_formatter, kCFDateFormatterTwoDigitStartDate, (CFTypeRef)_attributes[(id)kCFDateFormatterTwoDigitStartDate]);
    }
    if (_attributes[(id)kCFDateFormatterDefaultDate])
    {
        CFDateFormatterSetProperty(_formatter, kCFDateFormatterDefaultDate, (CFTypeRef)_attributes[(id)kCFDateFormatterDefaultDate ]);
    }
    if (_attributes[(id)kCFDateFormatterCalendar])
    {
        CFDateFormatterSetProperty(_formatter, kCFDateFormatterCalendar, (CFTypeRef)_attributes[(id)kCFDateFormatterCalendar]);
    }
    if (_attributes[(id)kCFDateFormatterEraSymbols])
    {
        CFDateFormatterSetProperty(_formatter, kCFDateFormatterEraSymbols, (CFTypeRef)_attributes[(id)kCFDateFormatterEraSymbols]);
    }
    if (_attributes[(id)kCFDateFormatterMonthSymbols])
    {
        CFDateFormatterSetProperty(_formatter, kCFDateFormatterMonthSymbols, (CFTypeRef)_attributes[(id) kCFDateFormatterMonthSymbols]);
    }
    if (_attributes[(id)kCFDateFormatterShortMonthSymbols])
    {
        CFDateFormatterSetProperty(_formatter, kCFDateFormatterShortMonthSymbols, (CFTypeRef)_attributes[(id) kCFDateFormatterShortMonthSymbols]);
    }
    if (_attributes[(id)kCFDateFormatterWeekdaySymbols])
    {
        CFDateFormatterSetProperty(_formatter, kCFDateFormatterWeekdaySymbols, (CFTypeRef)_attributes[(id) kCFDateFormatterWeekdaySymbols]);
    }
    if (_attributes[(id)kCFDateFormatterShortWeekdaySymbols])
    {
        CFDateFormatterSetProperty(_formatter, kCFDateFormatterShortWeekdaySymbols, (CFTypeRef)_attributes[(id) kCFDateFormatterShortWeekdaySymbols]);
    }
    if (_attributes[(id)kCFDateFormatterAMSymbol])
    {
        CFDateFormatterSetProperty(_formatter, kCFDateFormatterAMSymbol, (CFTypeRef)_attributes[(id)kCFDateFormatterAMSymbol ]);
    }
    if (_attributes[(id)kCFDateFormatterPMSymbol])
    {
        CFDateFormatterSetProperty(_formatter, kCFDateFormatterPMSymbol, (CFTypeRef)_attributes[(id) kCFDateFormatterPMSymbol]);
    }
    if (_attributes[(id)kCFDateFormatterLongEraSymbols])
    {
        CFDateFormatterSetProperty(_formatter, kCFDateFormatterLongEraSymbols, (CFTypeRef)_attributes[(id) kCFDateFormatterLongEraSymbols]);
    }
    if (_attributes[(id)kCFDateFormatterVeryShortMonthSymbols])
    {
        CFDateFormatterSetProperty(_formatter, kCFDateFormatterVeryShortMonthSymbols, (CFTypeRef)_attributes[(id) kCFDateFormatterVeryShortMonthSymbols]);
    }
    if (_attributes[(id)kCFDateFormatterStandaloneMonthSymbols])
    {
        CFDateFormatterSetProperty(_formatter, kCFDateFormatterStandaloneMonthSymbols, (CFTypeRef)_attributes[(id) kCFDateFormatterStandaloneMonthSymbols]);
    }
    if (_attributes[(id)kCFDateFormatterShortStandaloneMonthSymbols])
    {
        CFDateFormatterSetProperty(_formatter, kCFDateFormatterShortStandaloneMonthSymbols, (CFTypeRef)_attributes[(id) kCFDateFormatterShortStandaloneMonthSymbols]);
    }
    if (_attributes[(id)kCFDateFormatterVeryShortStandaloneMonthSymbols])
    {
        CFDateFormatterSetProperty(_formatter, kCFDateFormatterVeryShortStandaloneMonthSymbols, (CFTypeRef)_attributes[(id)kCFDateFormatterVeryShortStandaloneMonthSymbols]);
    }
    if (_attributes[(id)kCFDateFormatterVeryShortWeekdaySymbols])
    {
        CFDateFormatterSetProperty(_formatter, kCFDateFormatterVeryShortStandaloneMonthSymbols, (CFTypeRef)_attributes[(id)kCFDateFormatterVeryShortStandaloneMonthSymbols ]);
    }
    if (_attributes[(id)kCFDateFormatterStandaloneWeekdaySymbols])
    {
        CFDateFormatterSetProperty(_formatter, kCFDateFormatterStandaloneWeekdaySymbols, (CFTypeRef)_attributes[(id)kCFDateFormatterStandaloneWeekdaySymbols ]);
    }
    if (_attributes[(id)kCFDateFormatterShortStandaloneWeekdaySymbols])
    {
        CFDateFormatterSetProperty(_formatter, kCFDateFormatterShortStandaloneWeekdaySymbols, (CFTypeRef)_attributes[(id) kCFDateFormatterShortStandaloneWeekdaySymbols]);
    }
    if (_attributes[(id)kCFDateFormatterVeryShortStandaloneWeekdaySymbols])
    {
        CFDateFormatterSetProperty(_formatter, kCFDateFormatterVeryShortStandaloneWeekdaySymbols, (CFTypeRef)_attributes[(id) kCFDateFormatterVeryShortStandaloneWeekdaySymbols]);
    }
    if (_attributes[(id)kCFDateFormatterQuarterSymbols])
    {
        CFDateFormatterSetProperty(_formatter, kCFDateFormatterQuarterSymbols, (CFTypeRef)_attributes[(id) kCFDateFormatterQuarterSymbols]);
    }
    if (_attributes[(id)kCFDateFormatterShortQuarterSymbols])
    {
        CFDateFormatterSetProperty(_formatter, kCFDateFormatterShortQuarterSymbols, (CFTypeRef)_attributes[(id) kCFDateFormatterShortQuarterSymbols]);
    }
    if (_attributes[(id)kCFDateFormatterStandaloneQuarterSymbols])
    {
        CFDateFormatterSetProperty(_formatter, kCFDateFormatterStandaloneQuarterSymbols, (CFTypeRef)_attributes[(id) kCFDateFormatterStandaloneQuarterSymbols]);
    }
    if (_attributes[(id)kCFDateFormatterShortStandaloneQuarterSymbols])
    {
        CFDateFormatterSetProperty(_formatter, kCFDateFormatterShortStandaloneQuarterSymbols, (CFTypeRef)_attributes[(id)kCFDateFormatterShortStandaloneQuarterSymbols ]);
    }
    if (_attributes[(id)kCFDateFormatterGregorianStartDate])
    {
        CFDateFormatterSetProperty(_formatter, kCFDateFormatterGregorianStartDate, (CFTypeRef)_attributes[(id) kCFDateFormatterGregorianStartDate]);
    }
    if (_attributes[(id)kCFDateFormatterDoesRelativeDateFormattingKey])
    {
        CFDateFormatterSetProperty(_formatter, kCFDateFormatterDoesRelativeDateFormattingKey, (CFTypeRef)_attributes[(id) kCFDateFormatterDoesRelativeDateFormattingKey]);
    }
}

- (void)_clearFormatter
{
    if (_formatter != NULL)
    {
        CFRelease(_formatter);
        _formatter = NULL;
    }
}

#define GET_BOOL(prop) ({ \
    if (_formatter == NULL) { \
        [self _reset]; \
    } \
    [[(NSNumber *)CFDateFormatterCopyProperty(_formatter, prop) autorelease] boolValue]; \
});

#define SET_BOOL(prop, val) \
_attributes[(id)prop] = @(val); \
if (_formatter != NULL) { \
    CFDateFormatterSetProperty(_formatter, prop, (CFTypeRef)@(val)); \
}

#define GET_ID(prop) ({ \
    if (_formatter == NULL) { \
        [self _reset]; \
    } \
    [(id)CFDateFormatterCopyProperty(_formatter, prop) autorelease]; \
})

#define SET_ID(prop, val) \
_attributes[(id)prop] = val; \
if (_formatter != NULL) { \
    CFDateFormatterSetProperty(_formatter, prop, (CFTypeRef)val); \
}

- (NSTimeZone *)timeZone
{
    return GET_ID(kCFDateFormatterTimeZone);
}

- (void)setTimeZone:(NSTimeZone *)tz
{
    SET_ID(kCFDateFormatterTimeZone, tz);
}

- (NSCalendar *)calendar
{
    return GET_ID(kCFDateFormatterCalendar);
}

- (void)setCalendar:(NSCalendar *)calendar
{
    SET_ID(kCFDateFormatterCalendar, calendar);
}

- (BOOL)isLenient
{
    return GET_BOOL(kCFDateFormatterIsLenient);
}

- (void)setLenient:(BOOL)lenient
{
    SET_BOOL(kCFDateFormatterIsLenient, lenient);
}

- (NSDate *)twoDigitStartDate
{
    return GET_ID(kCFDateFormatterTwoDigitStartDate);
}

- (void)setTwoDigitStartDate:(NSDate *)date
{
    SET_ID(kCFDateFormatterTwoDigitStartDate, date);
}

- (NSDate *)defaultDate
{
    return GET_ID(kCFDateFormatterDefaultDate);
}

- (void)setDefaultDate:(NSDate *)date
{
    SET_ID(kCFDateFormatterDefaultDate, date);
}

- (NSArray *)eraSymbols
{
    return GET_ID(kCFDateFormatterEraSymbols);
}

- (void)setEraSymbols:(NSArray *)symbols
{
    SET_ID(kCFDateFormatterEraSymbols, symbols);
}

- (NSArray *)monthSymbols
{
    return GET_ID(kCFDateFormatterMonthSymbols);
}

- (void)setMonthSymbols:(NSArray *)symbols
{
    SET_ID(kCFDateFormatterMonthSymbols, symbols);
}

- (NSArray *)shortMonthSymbols
{
    return GET_ID(kCFDateFormatterShortMonthSymbols);
}

- (void)setShortMonthSymbols:(NSArray *)symbols
{
    SET_ID(kCFDateFormatterShortMonthSymbols, symbols);
}

- (NSArray *)weekdaySymbols
{
    return GET_ID(kCFDateFormatterWeekdaySymbols);
}

- (void)setWeekdaySymbols:(NSArray *)symbols
{
    SET_ID(kCFDateFormatterWeekdaySymbols, symbols);
}

- (NSArray *)shortWeekdaySymbols
{
    return GET_ID(kCFDateFormatterShortWeekdaySymbols);
}

- (void)setShortWeekdaySymbols:(NSArray *)symbols
{
    SET_ID(kCFDateFormatterShortWeekdaySymbols, symbols);
}

- (NSString *)AMSymbol
{
    return GET_ID(kCFDateFormatterAMSymbol);
}

- (void)setAMSymbol:(NSString *)string
{
    SET_ID(kCFDateFormatterAMSymbol, string);
}

- (NSString *)PMSymbol
{
    return GET_ID(kCFDateFormatterPMSymbol);
}

- (void)setPMSymbol:(NSString *)string
{
    SET_ID(kCFDateFormatterPMSymbol, string);
}

- (NSArray *)longEraSymbols
{
    return GET_ID(kCFDateFormatterLongEraSymbols);
}

- (void)setLongEraSymbols:(NSArray *)array
{
    SET_ID(kCFDateFormatterLongEraSymbols, array);
}

- (NSArray *)veryShortMonthSymbols
{
    return GET_ID(kCFDateFormatterVeryShortMonthSymbols);
}

- (void)setVeryShortMonthSymbols:(NSArray *)array
{
    SET_ID(kCFDateFormatterVeryShortMonthSymbols, array);
}

- (NSArray *)standaloneMonthSymbols
{
    return GET_ID(kCFDateFormatterStandaloneMonthSymbols);
}

- (void)setStandaloneMonthSymbols:(NSArray *)array
{
    SET_ID(kCFDateFormatterStandaloneMonthSymbols, array);
}

- (NSArray *)shortStandaloneMonthSymbols
{
    return GET_ID(kCFDateFormatterShortStandaloneMonthSymbols);
}

- (void)setShortStandaloneMonthSymbols:(NSArray *)array
{
    SET_ID(kCFDateFormatterShortStandaloneMonthSymbols, array);
}

- (NSArray *)veryShortStandaloneMonthSymbols
{
    return GET_ID(kCFDateFormatterVeryShortStandaloneMonthSymbols);
}

- (void)setVeryShortStandaloneMonthSymbols:(NSArray *)array
{
    SET_ID(kCFDateFormatterVeryShortStandaloneMonthSymbols, array);
}

- (NSArray *)veryShortWeekdaySymbols
{
    return GET_ID(kCFDateFormatterVeryShortWeekdaySymbols);
}

- (void)setVeryShortWeekdaySymbols:(NSArray *)array
{
    SET_ID(kCFDateFormatterVeryShortWeekdaySymbols, array);
}

- (NSArray *)standaloneWeekdaySymbols
{
    return GET_ID(kCFDateFormatterStandaloneWeekdaySymbols);
}

- (void)setStandaloneWeekdaySymbols:(NSArray *)array
{
    SET_ID(kCFDateFormatterStandaloneWeekdaySymbols, array);
}

- (NSArray *)shortStandaloneWeekdaySymbols
{
    return GET_ID(kCFDateFormatterShortStandaloneWeekdaySymbols);
}

- (void)setShortStandaloneWeekdaySymbols:(NSArray *)array
{
    SET_ID(kCFDateFormatterShortStandaloneWeekdaySymbols, array);
}

- (NSArray *)veryShortStandaloneWeekdaySymbols
{
    return GET_ID(kCFDateFormatterVeryShortStandaloneWeekdaySymbols);
}

- (void)setVeryShortStandaloneWeekdaySymbols:(NSArray *)array
{
    SET_ID(kCFDateFormatterVeryShortStandaloneWeekdaySymbols, array);
}

- (NSArray *)quarterSymbols
{
    return GET_ID(kCFDateFormatterQuarterSymbols);
}

- (void)setQuarterSymbols:(NSArray *)array
{
    SET_ID(kCFDateFormatterQuarterSymbols, array);
}

- (NSArray *)shortQuarterSymbols
{
    return GET_ID(kCFDateFormatterShortQuarterSymbols);
}

- (void)setShortQuarterSymbols:(NSArray *)array
{
    SET_ID(kCFDateFormatterShortQuarterSymbols, array);
}

- (NSArray *)standaloneQuarterSymbols
{
    return GET_ID(kCFDateFormatterStandaloneQuarterSymbols);
}

- (void)setStandaloneQuarterSymbols:(NSArray *)array
{
    SET_ID(kCFDateFormatterStandaloneQuarterSymbols, array);
}

- (NSArray *)shortStandaloneQuarterSymbols
{
    return GET_ID(kCFDateFormatterShortStandaloneQuarterSymbols);
}

- (void)setShortStandaloneQuarterSymbols:(NSArray *)array
{
    SET_ID(kCFDateFormatterShortStandaloneQuarterSymbols, array);
}

- (NSDate *)gregorianStartDate
{
    return GET_ID(kCFDateFormatterGregorianStartDate);
}

- (void)setGregorianStartDate:(NSDate *)date
{
    SET_ID(kCFDateFormatterGregorianStartDate, date);
}

- (BOOL)doesRelativeDateFormatting
{
    return GET_BOOL(kCFDateFormatterDoesRelativeDateFormattingKey);
}

- (void)setDoesRelativeDateFormatting:(BOOL)b
{
    SET_BOOL(kCFDateFormatterDoesRelativeDateFormattingKey, b);
}

- (NSDateFormatterBehavior)formatterBehavior
{
    return [_attributes[@"formatterBehavior"] intValue];
}

- (void)setFormatterBehavior:(NSDateFormatterBehavior)behavior
{
    _attributes[@"formatterBehavior"] = @(behavior);
}

@end
