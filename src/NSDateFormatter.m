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
// Declared in the header; the accessors are the methods of this class.
@dynamic eraSymbols, monthSymbols, shortMonthSymbols, weekdaySymbols, shortWeekdaySymbols, AMSymbol, PMSymbol, longEraSymbols, veryShortMonthSymbols, standaloneMonthSymbols, shortStandaloneMonthSymbols, veryShortStandaloneMonthSymbols, veryShortWeekdaySymbols, standaloneWeekdaySymbols, shortStandaloneWeekdaySymbols, veryShortStandaloneWeekdaySymbols, quarterSymbols, shortQuarterSymbols, standaloneQuarterSymbols, shortStandaloneQuarterSymbols;

+ (NSString *)localizedStringFromDate:(NSDate *)date dateStyle:(NSDateFormatterStyle)dateStyle timeStyle:(NSDateFormatterStyle)timeStyle
{
    if (date == nil)
    {
        return nil;
    }
    NSString *ret;
    NSDateFormatter *formatter = [[NSDateFormatter alloc] init];
    formatter.formatterBehavior = NSDateFormatterBehavior10_4;
    formatter.dateStyle = dateStyle;
    formatter.timeStyle = timeStyle;
    ret = [formatter stringFromDate:date];
    [formatter release];
    return ret;
}

#if !defined(__ppc__) /* dateFormatFromTemplate:options:locale: is Mac OS X 10.6 and later */
+ (NSString *)dateFormatFromTemplate:(NSString *)tmplate options:(NSUInteger)opts locale:(NSLocale *)locale
{
    if (tmplate == nil)
    {
        return nil;
    }
    return [(NSString *)CFDateFormatterCreateDateFormatFromTemplate(kCFAllocatorDefault, (CFStringRef)tmplate, opts, (CFLocaleRef)locale) autorelease];
}
#endif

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
        if (_attributes == nil)
        {
            [self release];
            return nil;
        }
        NSDateFormatterBehavior behavior = defaultBehavior;
        if (behavior == NSDateFormatterBehaviorDefault)
        {
            behavior = NSDateFormatterBehavior10_4;
        }
        [self setFormatterBehavior:behavior];
    }
    return self;
}

- (id)copyWithZone:(NSZone *)zone
{
    NSDateFormatter *formatter = [[[self class] allocWithZone:zone] init];
    if (formatter == nil)
    {
        return nil;
    }
    NSMutableDictionary *attrs = [_attributes mutableCopyWithZone:zone];
    if (attrs == nil)
    {
        [formatter release];
        return nil;
    }
    [formatter->_attributes release];
    formatter->_attributes = attrs;
    [formatter _clearFormatter];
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
    if (string == nil)
    {
        if (error != NULL)
        {
            *error = _NSFormatterInvalidValueError(@"");
        }
        return NO;
    }
    if ([self formatterBehavior] == NSDateFormatterBehavior10_0)
    {
        NSString *fmt = [_attributes objectForKey:@"dateFormat"] ?: @"%Y-%m-%d %H:%M:%S %z";
        NSCalendarDate *parsed = [NSCalendarDate dateWithString:string calendarFormat:fmt locale:[_attributes objectForKey:@"locale"]];
        if (!parsed && [self allowsNaturalLanguage])
            parsed = [NSCalendarDate dateWithNaturalLanguageString:string locale:[_attributes objectForKey:@"locale"]];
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
    NSUInteger len = [string length];
    NSRange range = rangep != NULL ? *rangep : NSMakeRange(0, len);
    if (range.location > len || range.length > len - range.location)
    {
        if (error != NULL)
        {
            *error = _NSFormatterInvalidValueError(string);
        }
        return NO;
    }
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
    if (date == nil)
    {
        return nil;
    }
    if ([self formatterBehavior] == NSDateFormatterBehavior10_0)
    {
        NSString *fmt = [_attributes objectForKey:@"dateFormat"] ?: @"%Y-%m-%d %H:%M:%S %z";
        NSTimeZone *tz = [_attributes objectForKey:(id)kCFDateFormatterTimeZone];
        return [[date dateWithCalendarFormat:fmt timeZone:tz] descriptionWithCalendarFormat:fmt locale:[_attributes objectForKey:@"locale"]];
    }
    [self _regenerateFormatter];
    if (_formatter == NULL)
    {
        return nil;
    }
    return [(NSString *)CFDateFormatterCreateStringWithDate(kCFAllocatorDefault, _formatter, (CFDateRef)date) autorelease];
}

- (NSDate *)dateFromString:(NSString *)string
{
    if (string == nil)
    {
        return nil;
    }
    if ([self formatterBehavior] == NSDateFormatterBehavior10_0)
    {
        id obj = nil;
        return [self getObjectValue:&obj forString:string range:NULL error:NULL] ? obj : nil;
    }
    [self _regenerateFormatter];
    if (_formatter == NULL)
    {
        return nil;
    }
    return [(NSDate *)CFDateFormatterCreateDateFromString(kCFAllocatorDefault, _formatter, (CFStringRef)string, NULL) autorelease];
}

- (NSDateFormatterStyle)dateStyle
{
    if (_formatter != NULL)
    {
        return (NSDateFormatterStyle)CFDateFormatterGetDateStyle(_formatter);
    }
    NSNumber *num = [_attributes objectForKey:@"dateStyle"];
    if (num == nil)
    {
        return NSDateFormatterNoStyle;
    }
    NSDateFormatterStyle style = (NSDateFormatterStyle)[num unsignedIntegerValue];
    if (style <= NSDateFormatterFullStyle)
    {
        return style;
    }
    [self _regenerateFormatter];
    return _formatter != NULL ? (NSDateFormatterStyle)CFDateFormatterGetDateStyle(_formatter) : NSDateFormatterNoStyle;
}

- (void)setDateStyle:(NSDateFormatterStyle)style
{
    NSNumber *old = [_attributes objectForKey:@"dateStyle"];
    if ((old == nil && style == NSDateFormatterNoStyle) ||
        (old != nil && (NSDateFormatterStyle)[old unsignedIntegerValue] == style))
    {
        return;
    }
    [_attributes setObject:[NSNumber numberWithUnsignedInteger:style] forKey:@"dateStyle"];
    [self _clearFormatter];
}

- (NSDateFormatterStyle)timeStyle
{
    if (_formatter != NULL)
    {
        return (NSDateFormatterStyle)CFDateFormatterGetTimeStyle(_formatter);
    }
    NSNumber *num = [_attributes objectForKey:@"timeStyle"];
    if (num == nil)
    {
        return NSDateFormatterNoStyle;
    }
    NSDateFormatterStyle style = (NSDateFormatterStyle)[num unsignedIntegerValue];
    if (style <= NSDateFormatterFullStyle)
    {
        return style;
    }
    [self _regenerateFormatter];
    return _formatter != NULL ? (NSDateFormatterStyle)CFDateFormatterGetTimeStyle(_formatter) : NSDateFormatterNoStyle;
}

- (void)setTimeStyle:(NSDateFormatterStyle)style
{
    NSNumber *old = [_attributes objectForKey:@"timeStyle"];
    if ((old == nil && style == NSDateFormatterNoStyle) ||
        (old != nil && (NSDateFormatterStyle)[old unsignedIntegerValue] == style))
    {
        return;
    }
    [_attributes setObject:[NSNumber numberWithUnsignedInteger:style] forKey:@"timeStyle"];
    [self _clearFormatter];
}

- (NSString *)dateFormat
{
    NSString *format = [_attributes objectForKey:@"dateFormat"];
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
    NSString *old = [_attributes objectForKey:@"dateFormat"];
    if (string != nil)
    {
        if (old != nil && (old == string || [old isEqualToString:string]))
        {
            return;
        }
        NSString *copy = [string copy];
        if (copy == nil)
        {
            return;
        }
        [_attributes setObject:copy forKey:@"dateFormat"];
        if (_formatter != NULL && [self formatterBehavior] != NSDateFormatterBehavior10_0)
        {
            CFDateFormatterSetFormat(_formatter, (CFStringRef)copy);
        }
        [copy release];
    }
    else if (old != nil)
    {
        [_attributes removeObjectForKey:@"dateFormat"];
        [self _clearFormatter];
    }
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
    if (_formatter == NULL)
    {
        return [_attributes objectForKey:@"locale"] ?: [NSLocale currentLocale];
    }
    return (NSLocale *)CFDateFormatterGetLocale(_formatter);
}

- (void)setLocale:(NSLocale *)locale
{
    NSLocale *old = [_attributes objectForKey:@"locale"];
    if (locale == nil)
    {
        if (old != nil)
        {
            [_attributes removeObjectForKey:@"locale"];
            [self _clearFormatter];
        }
        return;
    }
    if (old != nil && (old == locale || [old isEqual:locale]))
    {
        return;
    }
    [_attributes setObject:locale forKey:@"locale"];
    [self _clearFormatter];
}

- (NSFormattingContext)formattingContext
{
    return (NSFormattingContext)[[_attributes objectForKey:@"formattingContext"] integerValue];
}

- (void)setFormattingContext:(NSFormattingContext)context
{
    NSNumber *old = [_attributes objectForKey:@"formattingContext"];
    if ((old == nil && context == NSFormattingContextUnknown && _formatter == NULL) ||
        (old != nil && [old integerValue] == context))
    {
        return;
    }
    [_attributes setObject:[NSNumber numberWithInteger:context] forKey:@"formattingContext"];
    if (_formatter != NULL)
    {
        NSNumber *icuContext = [NSNumber numberWithInt:(int)displayContextForFormattingContext(context)];
        CFDateFormatterSetProperty(_formatter, CFSTR("kCFDateFormatterFormattingContextKey"), (CFTypeRef)icuContext);
    }
}

- (BOOL)generatesCalendarDates
{
    return [[_attributes objectForKey:@"generatesCalendarDates"] boolValue];
}

- (void)setGeneratesCalendarDates:(BOOL)generate
{
    [_attributes setObject:[NSNumber numberWithBool:generate] forKeyedSubscript:@"generatesCalendarDates"];
}

- (void)_reset
{
    [self _clearFormatter];
}

- (void)_regenerateFormatter
{
    if (_formatter != NULL)
    {
        return;
    }
    NSNumber *dateStyleNum = [_attributes objectForKey:@"dateStyle"];
    NSNumber *timeStyleNum = [_attributes objectForKey:@"timeStyle"];
    CFDateFormatterStyle dateStyle = dateStyleNum != nil ? (CFDateFormatterStyle)[dateStyleNum unsignedIntegerValue] : kCFDateFormatterNoStyle;
    CFDateFormatterStyle timeStyle = timeStyleNum != nil ? (CFDateFormatterStyle)[timeStyleNum unsignedIntegerValue] : kCFDateFormatterNoStyle;
    // NOTE: _attributes stores both the creation/parameters AND properties, so a simple iterator wont work
    _formatter = CFDateFormatterCreate(kCFAllocatorDefault, (CFLocaleRef)([_attributes objectForKey:@"locale"] ?: [NSLocale currentLocale]), dateStyle, timeStyle);

    if (_formatter == NULL)
    {
        DEBUG_LOG("Date Formatter creation failed.  Are ICU tables built in?");
        return;
    }

    // Use pointers because extern const CFStringRef symbols are not compile-time constants in C/ObjC.
    static const CFStringRef * const kCFDateFormatterProps[] = {
        &kCFDateFormatterIsLenient,
        &kCFDateFormatterTimeZone,
        &kCFDateFormatterCalendarName,
        &kCFDateFormatterDefaultFormat,
        &kCFDateFormatterTwoDigitStartDate,
        &kCFDateFormatterDefaultDate,
        &kCFDateFormatterCalendar,
        &kCFDateFormatterEraSymbols,
        &kCFDateFormatterMonthSymbols,
        &kCFDateFormatterShortMonthSymbols,
        &kCFDateFormatterWeekdaySymbols,
        &kCFDateFormatterShortWeekdaySymbols,
        &kCFDateFormatterAMSymbol,
        &kCFDateFormatterPMSymbol,
        &kCFDateFormatterLongEraSymbols,
        &kCFDateFormatterVeryShortMonthSymbols,
        &kCFDateFormatterStandaloneMonthSymbols,
        &kCFDateFormatterShortStandaloneMonthSymbols,
        &kCFDateFormatterVeryShortStandaloneMonthSymbols,
        &kCFDateFormatterVeryShortWeekdaySymbols,
        &kCFDateFormatterStandaloneWeekdaySymbols,
        &kCFDateFormatterShortStandaloneWeekdaySymbols,
        &kCFDateFormatterVeryShortStandaloneWeekdaySymbols,
        &kCFDateFormatterQuarterSymbols,
        &kCFDateFormatterShortQuarterSymbols,
        &kCFDateFormatterStandaloneQuarterSymbols,
        &kCFDateFormatterShortStandaloneQuarterSymbols,
        &kCFDateFormatterGregorianStartDate,
        &kCFDateFormatterDoesRelativeDateFormattingKey,
    };

    const size_t propCount = sizeof(kCFDateFormatterProps) / sizeof(kCFDateFormatterProps[0]);
    for (size_t i = 0; i < propCount; i++)
    {
        CFStringRef key = *kCFDateFormatterProps[i];
        id val = [_attributes objectForKey:(id)key];
        if (val != nil)
        {
            CFDateFormatterSetProperty(_formatter, key, (CFTypeRef)val);
        }
    }

    // Apply custom dateFormat after CF properties so doesRelativeDateFormatting does not reset it away.
    NSString *dateFormat = [_attributes objectForKey:@"dateFormat"];
    if (dateFormat != nil)
    {
        CFDateFormatterSetFormat(_formatter, (CFStringRef)dateFormat);
    }

    if ([_attributes objectForKey:@"formattingContext"] != nil)
    {
        // CoreFoundation already passes this private property through to ICU.
        // Its key is currently private, so use the same string as CFDateFormatter.
        NSNumber *icuContext = [NSNumber numberWithInt:(int)displayContextForFormattingContext([self formattingContext])];
        CFDateFormatterSetProperty(_formatter, CFSTR("kCFDateFormatterFormattingContextKey"), (CFTypeRef)icuContext);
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

- (BOOL)_boolProperty:(CFStringRef)prop
{
    NSNumber *cached = [_attributes objectForKey:(id)prop];
    if (cached != nil)
    {
        return [cached boolValue];
    }
    [self _regenerateFormatter];
    if (_formatter == NULL)
    {
        return NO;
    }
    CFTypeRef val = CFDateFormatterCopyProperty(_formatter, prop);
    BOOL result = [(NSNumber *)val boolValue];
    if (val != NULL)
    {
        CFRelease(val);
    }
    return result;
}

static BOOL _NSDateFormatterPropertyResetsICU(CFStringRef prop)
{
    return prop == kCFDateFormatterDoesRelativeDateFormattingKey ||
           prop == kCFDateFormatterIsLenient ||
           prop == kCFDateFormatterTimeZone ||
           prop == kCFDateFormatterCalendar ||
           prop == kCFDateFormatterCalendarName ||
           prop == kCFDateFormatterGregorianStartDate;
}

- (void)_reapplyDateFormatIfNeededForProperty:(CFStringRef)prop
{
    if (_formatter == NULL || !_NSDateFormatterPropertyResetsICU(prop))
    {
        return;
    }
    if (![[_attributes objectForKey:(id)kCFDateFormatterDoesRelativeDateFormattingKey] boolValue])
    {
        return;
    }
    NSString *dateFormat = [_attributes objectForKey:@"dateFormat"];
    if (dateFormat != nil)
    {
        CFDateFormatterSetFormat(_formatter, (CFStringRef)dateFormat);
    }
}

- (void)_setProperty:(CFStringRef)prop boolValue:(BOOL)val
{
    BOOL normalized = (val != NO);
    NSNumber *old = [_attributes objectForKey:(id)prop];
    if ((old != nil && [old boolValue] == normalized) || (old == nil && !normalized))
    {
        return;
    }
    NSNumber *boxed = [NSNumber numberWithBool:normalized];
    [_attributes setObject:boxed forKey:(id)prop];
    if (_formatter != NULL)
    {
        CFDateFormatterSetProperty(_formatter, prop, (CFTypeRef)boxed);
        // CFDateFormatter.c skips re-applying custom format on __ResetUDateFormat when relative formatting is active.
        [self _reapplyDateFormatIfNeededForProperty:prop];
    }
}

- (id)_objectProperty:(CFStringRef)prop
{
    [self _regenerateFormatter];
    if (_formatter == NULL)
    {
        return [_attributes objectForKey:(id)prop];
    }
    return [(id)CFDateFormatterCopyProperty(_formatter, prop) autorelease];
}

- (void)_setProperty:(CFStringRef)prop objectValue:(id)val copy:(BOOL)shouldCopy
{
    id old = [_attributes objectForKey:(id)prop];
    if (val == nil)
    {
        if (old != nil)
        {
            [_attributes removeObjectForKey:(id)prop];
            [self _clearFormatter];
        }
        return;
    }
    if ((shouldCopy || prop == kCFDateFormatterTimeZone) &&
        old != nil && (old == val || [old isEqual:val]))
    {
        return;
    }
    id stored = shouldCopy ? [val copy] : [val retain];
    if (stored == nil)
    {
        return;
    }
    [_attributes setObject:stored forKey:(id)prop];
    if (_formatter != NULL)
    {
        CFDateFormatterSetProperty(_formatter, prop, (CFTypeRef)stored);
        [self _reapplyDateFormatIfNeededForProperty:prop];
    }
    [stored release];
}

#define GET_BOOL(prop) [self _boolProperty:(prop)]
#define SET_BOOL(prop, val) [self _setProperty:(prop) boolValue:(val)]
#define GET_ID(prop) [self _objectProperty:(prop)]
#define SET_ID(prop, val) [self _setProperty:(prop) objectValue:(val) copy:YES]
#define SET_ID_RETAIN(prop, val) [self _setProperty:(prop) objectValue:(val) copy:NO]

- (NSTimeZone *)timeZone
{
    return GET_ID(kCFDateFormatterTimeZone);
}

- (void)setTimeZone:(NSTimeZone *)tz
{
    SET_ID_RETAIN(kCFDateFormatterTimeZone, tz);
}

- (NSCalendar *)calendar
{
    return GET_ID(kCFDateFormatterCalendar);
}

- (void)setCalendar:(NSCalendar *)calendar
{
    SET_ID_RETAIN(kCFDateFormatterCalendar, calendar);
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
    return (NSDateFormatterBehavior)[[_attributes objectForKey:@"formatterBehavior"] unsignedIntegerValue];
}

- (void)setFormatterBehavior:(NSDateFormatterBehavior)behavior
{
    NSNumber *old = [_attributes objectForKey:@"formatterBehavior"];
    if (old != nil && (NSDateFormatterBehavior)[old unsignedIntegerValue] == behavior)
    {
        return;
    }
    [_attributes setObject:[NSNumber numberWithUnsignedInteger:behavior] forKey:@"formatterBehavior"];
    [self _clearFormatter];
}

@end
