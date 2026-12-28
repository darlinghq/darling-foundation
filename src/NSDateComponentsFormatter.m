#if !defined(__ppc__) /* WHOLE-FILE: NSDateComponentsFormatter is Mac OS X 10.10 and later */
/*
 This file is part of Darling.

 Copyright (C) 2019 Lubos Dolezel

 Darling is free software: you can redistribute it and/or modify
 it under the terms of the GNU General Public License as published by
 the Free Software Foundation, either version 3 of the License, or
 (at your option) any later version.

 Darling is distributed in the hope that it will be useful,
 but WITHOUT ANY WARRANTY; without even the implied warranty of
 MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 GNU General Public License for more details.

 You should have received a copy of the GNU General Public License
 along with Darling.  If not, see <http://www.gnu.org/licenses/>.
*/

#import <Foundation/NSDateComponentsFormatter.h>
#include "CFOnce.h"
#import <Foundation/NSArray.h>
#import <Foundation/NSException.h>
#import <Foundation/NSLocale.h>
#import <Foundation/NSString.h>
#if !DARLING_NO_LIBDISPATCH
#include <dispatch/dispatch.h>
#endif
#include <limits.h>
#include <math.h>
#include <stdlib.h>
#include <string.h>
#include <unicode/uameasureformat.h>
#include <unicode/udata.h>
#include <unicode/uloc.h>
#include <unicode/ulistformatter.h>
#include <unicode/unum.h>
#include <unicode/ures.h>

// Darling's NSDateComponents marks unset fields with INT_MAX; Apple's use NSUndefinedDateComponent.
static BOOL NSDCFIsUnset(NSInteger value)
{
    return value == INT_MAX || value == NSUndefinedDateComponent;
}

enum {
    NSDCFYear, NSDCFMonth, NSDCFWeek, NSDCFDay, NSDCFHour, NSDCFMinute, NSDCFSecond, NSDCFUnitCount
};

static const NSCalendarUnit NSDCFCalendarUnits[NSDCFUnitCount] = {
    NSCalendarUnitYear, NSCalendarUnitMonth, NSCalendarUnitWeekOfMonth, NSCalendarUnitDay,
    NSCalendarUnitHour, NSCalendarUnitMinute, NSCalendarUnitSecond,
};

static const UAMeasureUnit NSDCFMeasureUnits[NSDCFUnitCount] = {
    UAMEASUNIT_DURATION_YEAR, UAMEASUNIT_DURATION_MONTH, UAMEASUNIT_DURATION_WEEK, UAMEASUNIT_DURATION_DAY,
    UAMEASUNIT_DURATION_HOUR, UAMEASUNIT_DURATION_MINUTE, UAMEASUNIT_DURATION_SECOND,
};

static const NSCalendarUnit NSDCFSupportedUnits = NSCalendarUnitYear | NSCalendarUnitMonth | NSCalendarUnitWeekOfMonth |
    NSCalendarUnitDay | NSCalendarUnitHour | NSCalendarUnitMinute | NSCalendarUnitSecond;

static NSInteger NSDCFComponentValue(NSDateComponents *components, int index)
{
    switch (index)
    {
        case NSDCFYear: return [components year];
        case NSDCFMonth: return [components month];
        case NSDCFWeek: return [components weekOfMonth];
        case NSDCFDay: return [components day];
        case NSDCFHour: return [components hour];
        case NSDCFMinute: return [components minute];
        default: return [components second];
    }
}

static void NSDCFSetComponentValue(NSDateComponents *components, int index, NSInteger value)
{
    switch (index)
    {
        case NSDCFYear: [components setYear:value]; break;
        case NSDCFMonth: [components setMonth:value]; break;
        case NSDCFWeek: [components setWeekOfMonth:value]; break;
        case NSDCFDay: [components setDay:value]; break;
        case NSDCFHour: [components setHour:value]; break;
        case NSDCFMinute: [components setMinute:value]; break;
        default: [components setSecond:value]; break;
    }
}

typedef int32_t (*NSDCFICUWriter)(void *ctx, UChar *buffer, int32_t capacity, UErrorCode *status);

static NSString *NSDCFStringFromICU(NSDCFICUWriter write, void *ctx)
{
    UChar stackBuffer[128];
    UErrorCode status = U_ZERO_ERROR;
    int32_t stackCap = (int32_t)(sizeof(stackBuffer) / sizeof(stackBuffer[0]));
    int32_t length = write(ctx, stackBuffer, stackCap, &status);
    if (status != U_BUFFER_OVERFLOW_ERROR)
    {
        return (U_SUCCESS(status) && length >= 0 && length <= stackCap)
            ? [NSString stringWithCharacters:stackBuffer length:(NSUInteger)length] : nil;
    }
    if (length <= 0 || length >= INT32_MAX || (size_t)length >= SIZE_MAX / sizeof(UChar) - 1)
    {
        return nil;
    }
    int32_t heapCap = length + 1;
    UChar *heapBuffer = malloc(sizeof(UChar) * (size_t)heapCap);
    if (heapBuffer == NULL)
    {
        return nil;
    }
    status = U_ZERO_ERROR;
    length = write(ctx, heapBuffer, heapCap, &status);
    NSString *result = (U_SUCCESS(status) && length >= 0 && length <= heapCap)
        ? [NSString stringWithCharacters:heapBuffer length:(NSUInteger)length] : nil;
    free(heapBuffer);
    return result;
}

typedef struct {
    UListFormatter *list;
    const UChar **strings;
    int32_t *lengths;
    int32_t count;
} NSDCFListCtx;

static int32_t NSDCFWriteList(void *raw, UChar *buffer, int32_t capacity, UErrorCode *error)
{
    NSDCFListCtx *ctx = (NSDCFListCtx *)raw;
    return ulistfmt_format(ctx->list, ctx->strings, ctx->lengths, ctx->count, buffer, capacity, error);
}

static NSString *NSDCFJoinUnits(NSArray *parts, const char *locale, UListFormatterWidth width)
{
    NSUInteger ucount = [parts count];
    if (ucount == 0)
    {
        return @"";
    }
    if (ucount == 1)
    {
        return [parts objectAtIndex:0];
    }
    if (ucount > 8)
    {
        return nil;
    }
    NSUInteger totalLen = 0;
    int32_t stackLengths[8];
    const NSUInteger maxTotalLen = SIZE_MAX / sizeof(UChar) - 1;
    for (NSUInteger i = 0; i < ucount; i++)
    {
        NSUInteger partLen = [[parts objectAtIndex:i] length];
        if (partLen > (NSUInteger)INT32_MAX || partLen >= maxTotalLen || totalLen >= maxTotalLen - partLen)
        {
            return nil;
        }
        stackLengths[i] = (int32_t)partLen;
        totalLen += partLen;
    }
    UErrorCode status = U_ZERO_ERROR;
    UListFormatter *list = ulistfmt_openForType(locale, ULISTFMT_TYPE_UNITS, width, &status);
    if (U_FAILURE(status) || list == NULL)
    {
        return nil;
    }
    int32_t count = (int32_t)ucount;
    UChar stackChars[256];
    const UChar *stackStrings[8];
    BOOL useHeapChars = totalLen > 256;
    UChar *characters = useHeapChars ? malloc(sizeof(UChar) * (totalLen + 1)) : stackChars;
    NSString *result = nil;
    if (characters != NULL)
    {
        NSUInteger offset = 0;
        for (int32_t i = 0; i < count; i++)
        {
            NSUInteger partLen = (NSUInteger)stackLengths[i];
            if (partLen > 0)
            {
                [[parts objectAtIndex:(NSUInteger)i] getCharacters:characters + offset range:NSMakeRange(0, partLen)];
            }
            stackStrings[i] = characters + offset;
            offset += partLen;
        }
        NSDCFListCtx ctx = { list, stackStrings, stackLengths, count };
        result = NSDCFStringFromICU(NSDCFWriteList, &ctx);
    }
    if (useHeapChars)
    {
        free(characters);
    }
    ulistfmt_close(list);
    return result;
}

typedef struct {
    UAMeasureFormat *format;
    double value;
    int index;
} NSDCFMeasureCtx;

static int32_t NSDCFWriteMeasure(void *raw, UChar *buffer, int32_t capacity, UErrorCode *error)
{
    NSDCFMeasureCtx *ctx = (NSDCFMeasureCtx *)raw;
    return uameasfmt_format(ctx->format, ctx->value, NSDCFMeasureUnits[ctx->index], buffer, capacity, error);
}

static NSString *NSDCFFormatMeasure(UAMeasureFormat *format, double value, int index)
{
    NSDCFMeasureCtx ctx = { format, value, index };
    return NSDCFStringFromICU(NSDCFWriteMeasure, &ctx);
}

// The CLDR "durationUnits" pattern (e.g. "h:mm:ss") for hours-minutes, minutes-seconds or all three,
// looked up in the locale and then its parents, as a table can lack some of the three keys.
static NSString *NSDCFPositionalPattern(const char *locale, const char *key)
{
    if (locale == NULL)
    {
        return nil;
    }
    char current[ULOC_FULLNAME_CAPACITY];
    strlcpy(current, locale, sizeof(current));
    for (;;)
    {
        UErrorCode status = U_ZERO_ERROR;
        UResourceBundle *units = ures_open(U_ICUDATA_NAME U_TREE_SEPARATOR_STRING "unit", current, &status);
        UResourceBundle *durations = U_SUCCESS(status) ? ures_getByKey(units, "durationUnits", NULL, &status) : NULL;
        int32_t length = 0;
        const UChar *pattern = U_SUCCESS(status) ? ures_getStringByKey(durations, key, &length, &status) : NULL;
        NSString *result = (U_SUCCESS(status) && pattern != NULL && length >= 0)
            ? [NSString stringWithCharacters:pattern length:(NSUInteger)length] : nil;
        ures_close(durations);
        ures_close(units);
        if (result != nil || current[0] == '\0')
        {
            return result;
        }
        char parent[ULOC_FULLNAME_CAPACITY];
        status = U_ZERO_ERROR;
        int32_t plen = uloc_getParent(current, parent, sizeof(parent), &status);
        if (U_FAILURE(status) || plen < 0 || plen >= (int32_t)sizeof(parent) || strcmp(parent, current) == 0)
        {
            return nil;
        }
        strlcpy(current, parent, sizeof(current));
    }
}

typedef struct {
    UNumberFormat *format;
    double value;
} NSDCFNumberCtx;

static int32_t NSDCFWriteNumber(void *raw, UChar *buffer, int32_t capacity, UErrorCode *error)
{
    NSDCFNumberCtx *ctx = (NSDCFNumberCtx *)raw;
    return unum_formatDouble(ctx->format, ctx->value, buffer, capacity, NULL, error);
}

static NSString *NSDCFFormatNumber(UNumberFormat *format, double value, int32_t minimumDigits)
{
    unum_setAttribute(format, UNUM_MIN_INTEGER_DIGITS, minimumDigits);
    NSDCFNumberCtx ctx = { format, value };
    return NSDCFStringFromICU(NSDCFWriteNumber, &ctx);
}

// Fills the pattern the way ICU's MeasureFormat does for its numeric width; padAll gives every field
// two digits instead of the pattern's own (doubled letters).
static NSString *NSDCFFormatPositional(const char *locale, const double *values, BOOL hasHour, BOOL hasSecond,
                                       BOOL padAll)
{
    const char *key = hasHour && !hasSecond ? "hm" : (!hasHour ? "ms" : "hms");
    NSString *pattern = NSDCFPositionalPattern(locale, key);
    if (pattern == nil)
    {
        return nil;
    }
    UErrorCode status = U_ZERO_ERROR;
    UNumberFormat *number = unum_open(UNUM_DECIMAL, NULL, 0, locale, NULL, &status);
    if (U_FAILURE(status))
    {
        return nil;
    }
    unum_setAttribute(number, UNUM_GROUPING_USED, 0);

    NSMutableString *result = [NSMutableString string];
    NSUInteger length = [pattern length];
    BOOL quoted = NO;
    for (NSUInteger i = 0; i < length; i++)
    {
        unichar c = [pattern characterAtIndex:i];
        if (c == '\'')
        {
            if (i + 1 < length && [pattern characterAtIndex:i + 1] == '\'')
            {
                [result appendString:@"'"];
                i++;
            }
            else
            {
                quoted = !quoted;
            }
            continue;
        }
        double value;
        if (!quoted && (c == 'h' || c == 'H'))
        {
            value = values[NSDCFHour];
        }
        else if (!quoted && c == 'm')
        {
            value = values[NSDCFMinute];
        }
        else if (!quoted && c == 's')
        {
            value = values[NSDCFSecond];
        }
        else
        {
            [result appendFormat:@"%C", c];
            continue;
        }
        int32_t run = 1;
        while (i + 1 < length && [pattern characterAtIndex:i + 1] == c)
        {
            run++;
            i++;
        }
        int32_t digits = padAll ? 2 : run;
        NSString *field = NSDCFFormatNumber(number, value, digits);
        if (field == nil)
        {
            result = nil;
            break;
        }
        [result appendString:field];
    }
    unum_close(number);
    return result;
}

@implementation NSDateComponentsFormatter

// The 32-bit (fragile) runtime does not synthesize properties by itself.
@synthesize unitsStyle = _unitsStyle;
@synthesize allowedUnits = _allowedUnits;
@synthesize zeroFormattingBehavior = _zeroFormattingBehavior;
@synthesize calendar = _calendar;
@synthesize referenceDate = _referenceDate;
@synthesize allowsFractionalUnits = _allowsFractionalUnits;
@synthesize maximumUnitCount = _maximumUnitCount;
@synthesize collapsesLargestUnit = _collapsesLargestUnit;
@synthesize includesApproximationPhrase = _includesApproximationPhrase;
@synthesize includesTimeRemainingPhrase = _includesTimeRemainingPhrase;
@synthesize formattingContext = _formattingContext;

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        _unitsStyle = NSDateComponentsFormatterUnitsStylePositional;
        _zeroFormattingBehavior = NSDateComponentsFormatterZeroFormattingBehaviorDefault;
        _calendar = [[NSCalendar autoupdatingCurrentCalendar] retain];
        _formattingContext = NSFormattingContextUnknown;
    }
    return self;
}

- (void)dealloc
{
    [_calendar release];
    [_referenceDate release];
    [super dealloc];
}

- (id)copyWithZone:(NSZone *)zone
{
    NSDateComponentsFormatter *copy = [[[self class] allocWithZone:zone] init];
    if (copy == nil)
    {
        return nil;
    }
    [copy->_calendar release];
    copy->_calendar = [_calendar copy];
    copy->_referenceDate = [_referenceDate copy];
    copy->_unitsStyle = _unitsStyle;
    copy->_allowedUnits = _allowedUnits;
    copy->_zeroFormattingBehavior = _zeroFormattingBehavior;
    copy->_allowsFractionalUnits = _allowsFractionalUnits;
    copy->_maximumUnitCount = _maximumUnitCount;
    copy->_collapsesLargestUnit = _collapsesLargestUnit;
    copy->_includesApproximationPhrase = _includesApproximationPhrase;
    copy->_includesTimeRemainingPhrase = _includesTimeRemainingPhrase;
    copy->_formattingContext = _formattingContext;
    return copy;
}

+ (NSString *)localizedStringFromDateComponents:(NSDateComponents *)components unitsStyle:(NSDateComponentsFormatterUnitsStyle)unitsStyle
{
    NSDateComponentsFormatter *formatter = [[self alloc] init];
    [formatter setUnitsStyle:unitsStyle];
    NSString *result = [formatter stringFromDateComponents:components];
    [formatter release];
    return result;
}

- (NSString *)stringForObjectValue:(id)obj
{
    if ([obj isKindOfClass:[NSDateComponents class]])
    {
        return [self stringFromDateComponents:obj];
    }
    return nil;
}

- (NSString *)stringFromDateComponents:(NSDateComponents *)components
{
    if (components == nil)
    {
        return nil;
    }
    NSCalendarUnit units = _allowedUnits;
    NSDateComponents *duration = [[[NSDateComponents alloc] init] autorelease];
    for (int i = 0; i < NSDCFUnitCount; i++)
    {
        NSInteger value = NSDCFComponentValue(components, i);
        if (!NSDCFIsUnset(value))
        {
            NSDCFSetComponentValue(duration, i, value);
            if (_allowedUnits == 0)
            {
                units |= NSDCFCalendarUnits[i];
            }
        }
    }
    if (units == 0)
    {
        return nil;
    }
    NSCalendar *calendar = [components calendar] ?: [self _formattingCalendar];
    NSDate *start = _referenceDate ?: [NSDate date];
    NSDate *end = [calendar dateByAddingComponents:duration toDate:start options:0];
    if (end == nil)
    {
        return nil;
    }
    return [self _stringFromDate:start toDate:end units:units calendar:calendar];
}

- (NSString *)stringFromDate:(NSDate *)startDate toDate:(NSDate *)endDate
{
    return [self _stringFromDate:startDate toDate:endDate units:[self _intervalUnits] calendar:[self _formattingCalendar]];
}

- (NSString *)stringFromTimeInterval:(NSTimeInterval)ti
{
    if (!isfinite(ti))
    {
        return nil;
    }
    NSDate *start = _referenceDate ?: [NSDate date];
    return [self stringFromDate:start toDate:[start dateByAddingTimeInterval:ti]];
}

- (BOOL)getObjectValue:(out id *)obj forString:(NSString *)string errorDescription:(out NSString **)error
{
    return NO;
}

- (NSCalendarUnit)allowedUnits
{
    return _allowedUnits;
}

- (void)setAllowedUnits:(NSCalendarUnit)allowedUnits
{
    if ((allowedUnits & ~NSDCFSupportedUnits) != 0)
    {
        [NSException raise:NSInvalidArgumentException
                    format:@"NSDateComponentsFormatter: allowed units must be years, months, weeks (NSCalendarUnitWeekOfMonth), days, hours, minutes or seconds"];
    }
    _allowedUnits = allowedUnits;
}

- (NSCalendarUnit)_intervalUnits
{
    return _allowedUnits != 0 ? _allowedUnits : NSDCFSupportedUnits;
}

// A nil calendar means the Gregorian calendar with the en_US_POSIX locale.
- (NSCalendar *)_formattingCalendar
{
    if (_calendar != nil)
    {
        return _calendar;
    }
    // The CF identifier: Darling's NSCalendarIdentifierGregorian does not match it yet (darling#979).
    NSCalendar *calendar = [[[NSCalendar alloc] initWithCalendarIdentifier:(NSString *)kCFGregorianCalendar] autorelease];
    [calendar setLocale:[NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"]];
    return calendar;
}

- (BOOL)_readComponentsFrom:(NSDate *)start to:(NSDate *)end units:(NSCalendarUnit)units calendar:(NSCalendar *)calendar
                       into:(double *)values
{
    NSDateComponents *difference = [calendar components:units fromDate:start toDate:end options:0];
    if (difference == nil)
    {
        return NO;
    }
    for (int i = 0; i < NSDCFUnitCount; i++)
    {
        values[i] = (units & NSDCFCalendarUnits[i]) != 0 ? NSDCFComponentValue(difference, i) : 0;
    }
    return YES;
}

// Whether the dropped unit `next` rounds the unit `kept` up. As measured on macOS 26, each unit has its own
// limit and no smaller unit counts: 1h 29m 40s is 1h, but 1d 30m is 2d if hours are not allowed.
- (BOOL)_unit:(int)next ofValues:(const double *)values roundsUp:(int)kept from:(NSDate *)start calendar:(NSCalendar *)calendar
{
    switch (next)
    {
        case NSDCFMonth: return values[next] > 6;
        case NSDCFWeek: return kept == NSDCFMonth && values[next] > 2;
        case NSDCFDay: break;
        case NSDCFHour: return values[next] >= 12;
        default: return values[next] >= 30;
    }
    // Days: more than half of the week, month or year that they are in.
    NSDateComponents *whole = [[[NSDateComponents alloc] init] autorelease];
    for (int i = 0; i <= kept; i++)
    {
        NSDCFSetComponentValue(whole, i, (NSInteger)values[i]);
    }
    NSDate *from = [calendar dateByAddingComponents:whole toDate:start options:0];
    NSDCFSetComponentValue(whole, kept, (NSInteger)values[kept] + 1);
    NSDate *to = [calendar dateByAddingComponents:whole toDate:start options:0];
    return from != nil && to != nil && 2 * values[next] > round([to timeIntervalSinceDate:from] / 86400);
}

- (NSString *)_stringFromDate:(NSDate *)start toDate:(NSDate *)end units:(NSCalendarUnit)units calendar:(NSCalendar *)calendar
{
    if (_includesApproximationPhrase || _includesTimeRemainingPhrase)
    {
        // Darling's ICU (CLDR 36) has no localized "About ..." or "... remaining" phrases.
        static __CFOnceToken once;
        CF_ONCE_BEGIN(once)
            NSLog(@"NSDateComponentsFormatter: includesApproximationPhrase and includesTimeRemainingPhrase are not implemented");
        CF_ONCE_END(once);
        return nil;
    }
    if (start == nil || end == nil)
    {
        return nil;
    }
    BOOL negative = [end compare:start] == NSOrderedAscending;
    if (negative)
    {
        NSDate *swap = start;
        start = end;
        end = swap;
    }

    BOOL allowed[NSDCFUnitCount];
    int smallest = -1;
    for (int i = 0; i < NSDCFUnitCount; i++)
    {
        allowed[i] = (units & NSDCFCalendarUnits[i]) != 0;
        if (allowed[i])
        {
            smallest = i;
        }
    }
    if (smallest < 0)
    {
        return nil;
    }

    double values[NSDCFUnitCount];
    if (![self _readComponentsFrom:start to:end units:units calendar:calendar into:values])
    {
        return nil;
    }

    int first = -1;
    for (int i = 0; i < NSDCFUnitCount && first < 0; i++)
    {
        if (values[i] != 0)
        {
            first = i;
        }
    }

    // "1m 3s" becomes "63s": a largest unit of exactly one is re-expressed in the next allowed unit,
    // unless it is the only one kept and rounds up to two.
    BOOL collapses = _collapsesLargestUnit && first >= 0 && first < smallest && values[first] == 1;
    if (collapses && _maximumUnitCount == 1)
    {
        int next = first + 1;
        while (!allowed[next])
        {
            next++;
        }
        collapses = ![self _unit:next ofValues:values roundsUp:first from:start calendar:calendar];
    }
    if (collapses)
    {
        units &= ~NSDCFCalendarUnits[first];
        allowed[first] = NO;
        if (![self _readComponentsFrom:start to:end units:units calendar:calendar into:values])
        {
            return nil;
        }
    }

    // Zero units take no place in the count. If the others do not all fit, the units after the last one
    // that does are not shown, not even as zeros; the next allowed one can round the last one up.
    int last = -1;
    NSInteger places = _maximumUnitCount;
    BOOL drops = NO;
    for (int i = 0; i < NSDCFUnitCount && _maximumUnitCount > 0 && !drops; i++)
    {
        if (values[i] != 0)
        {
            drops = places-- == 0;
            last = drops ? last : i;
        }
    }
    if (drops)
    {
        int next = last + 1;
        while (!allowed[next])
        {
            next++;
        }
        BOOL up = [self _unit:next ofValues:values roundsUp:last from:start calendar:calendar];
        values[last] += up;
        // Only minutes and hours carry: macOS gives 1h for 59m 40s, but 7d and 12mo.
        while (up && last > NSDCFDay && allowed[last - 1] && values[last] == (last == NSDCFMinute ? 60 : 24))
        {
            values[--last]++;
        }
        for (int i = last + 1; i < NSDCFUnitCount; i++)
        {
            allowed[i] = NO;
        }
    }

    BOOL positional = _unitsStyle == NSDateComponentsFormatterUnitsStylePositional;
    NSDateComponentsFormatterZeroFormattingBehavior zeros = _zeroFormattingBehavior;
    if ((zeros & NSDateComponentsFormatterZeroFormattingBehaviorDefault) != 0)
    {
        zeros |= positional ? NSDateComponentsFormatterZeroFormattingBehaviorDropLeading
                            : NSDateComponentsFormatterZeroFormattingBehaviorDropAll;
    }

    int firstNonZero = -1, lastNonZero = -1;
    for (int i = 0; i < NSDCFUnitCount; i++)
    {
        if (allowed[i] && values[i] != 0)
        {
            if (firstNonZero < 0)
            {
                firstNonZero = i;
            }
            lastNonZero = i;
        }
    }

    BOOL shown[NSDCFUnitCount];
    int shownCount = 0;
    for (int i = 0; i < NSDCFUnitCount; i++)
    {
        if (!allowed[i])
        {
            shown[i] = NO;
            continue;
        }
        if (values[i] != 0)
        {
            shown[i] = YES;
        }
        else if (firstNonZero < 0 || i < firstNonZero)
        {
            shown[i] = (zeros & NSDateComponentsFormatterZeroFormattingBehaviorDropLeading) == 0;
        }
        else if (i > lastNonZero)
        {
            shown[i] = (zeros & NSDateComponentsFormatterZeroFormattingBehaviorDropTrailing) == 0;
        }
        else
        {
            shown[i] = (zeros & NSDateComponentsFormatterZeroFormattingBehaviorDropMiddle) == 0;
        }
        shownCount += shown[i];
    }

    // Keep the smallest unit ("0s"); a positional clock keeps two of its units ("0:05") unless the count forbids it.
    if (shownCount == 0)
    {
        shown[smallest] = YES;
        shownCount = 1;
    }
    for (int i = smallest; positional && !drops && _maximumUnitCount != 1 && i >= NSDCFHour && shownCount < 2; i--)
    {
        if (allowed[i] && !shown[i] && (firstNonZero < 0 || i < firstNonZero))
        {
            shown[i] = YES;
            shownCount++;
        }
    }

    for (int i = 0; negative && firstNonZero >= 0 && i < NSDCFUnitCount; i++)
    {
        if (shown[i])
        {
            values[i] = -values[i];
            break;
        }
    }

    NSString *localeIdentifier = [[calendar locale] localeIdentifier];
    if ([localeIdentifier length] == 0)
    {
        localeIdentifier = [[NSLocale currentLocale] localeIdentifier];
    }
    const char *localeID = [localeIdentifier UTF8String];
    if (localeID == NULL || localeID[0] == '\0')
    {
        localeID = "en_US_POSIX";
    }

    if (positional)
    {
        return [self _positionalStringWithValues:values shown:shown locale:localeID];
    }
    return [self _unitsStringWithValues:values shown:shown locale:localeID];
}

- (NSString *)_positionalStringWithValues:(const double *)values shown:(const BOOL *)shown locale:(const char *)locale
{
    BOOL hasHour = shown[NSDCFHour], hasMinute = shown[NSDCFMinute], hasSecond = shown[NSDCFSecond];
    if (hasHour && hasSecond && !hasMinute)
    {
        [NSException raise:NSInvalidArgumentException
                    format:@"NSDateComponentsFormatter: dropping minutes between hours and seconds is ambiguous in the positional style"];
    }
    BOOL numeric = hasHour + hasMinute + hasSecond >= 2;
    BOOL padAll = (_zeroFormattingBehavior & NSDateComponentsFormatterZeroFormattingBehaviorPad) != 0;

    BOOL dates = NO;
    for (int i = 0; i < NSDCFHour; i++)
    {
        dates = dates || shown[i];
    }
    if (!dates && numeric)
    {
        return NSDCFFormatPositional(locale, values, hasHour, hasSecond, padAll);
    }
    if (!dates)
    {
        UErrorCode numberStatus = U_ZERO_ERROR;
        UNumberFormat *number = unum_open(UNUM_DECIMAL, NULL, 0, locale, NULL, &numberStatus);
        if (U_FAILURE(numberStatus))
        {
            return nil;
        }
        unum_setAttribute(number, UNUM_GROUPING_USED, 0);
        double value = values[hasHour ? NSDCFHour : hasMinute ? NSDCFMinute : NSDCFSecond];
        NSString *text = NSDCFFormatNumber(number, value, padAll ? 2 : 1);
        unum_close(number);
        return text;
    }

    // Units a clock face cannot show fall back to abbreviated units.
    NSMutableArray *parts = [NSMutableArray array];
    UErrorCode status = U_ZERO_ERROR;
    UAMeasureFormat *narrow = uameasfmt_open(locale, UAMEASFMT_WIDTH_NARROW, NULL, &status);
    if (U_FAILURE(status))
    {
        return nil;
    }
    for (int i = 0; i < NSDCFUnitCount; i++)
    {
        if (!shown[i] || (numeric && i >= NSDCFHour))
        {
            continue;
        }
        NSString *part = NSDCFFormatMeasure(narrow, values[i], i);
        if (part == nil)
        {
            uameasfmt_close(narrow);
            return nil;
        }
        [parts addObject:part];
    }
    uameasfmt_close(narrow);
    if (numeric)
    {
        NSString *clock = NSDCFFormatPositional(locale, values, hasHour, hasSecond, padAll);
        if (clock == nil)
        {
            return nil;
        }
        [parts addObject:clock];
    }
    return NSDCFJoinUnits(parts, locale, ULISTFMT_WIDTH_NARROW);
}

typedef struct {
    UAMeasureFormat *format;
    const UAMeasure *list;
    int32_t count;
} NSDCFMultiCtx;

static int32_t NSDCFWriteMultiple(void *raw, UChar *buffer, int32_t capacity, UErrorCode *error)
{
    NSDCFMultiCtx *ctx = (NSDCFMultiCtx *)raw;
    return uameasfmt_formatMultiple(ctx->format, ctx->list, ctx->count, buffer, capacity, error);
}

- (NSString *)_unitsStringWithValues:(const double *)values shown:(const BOOL *)shown locale:(const char *)locale
{
    UAMeasureFormatWidth width;
    switch (_unitsStyle)
    {
        case NSDateComponentsFormatterUnitsStyleAbbreviated: width = UAMEASFMT_WIDTH_NARROW; break;
        case NSDateComponentsFormatterUnitsStyleShort: width = UAMEASFMT_WIDTH_SHORT; break;
        case NSDateComponentsFormatterUnitsStyleBrief: width = UAMEASFMT_WIDTH_SHORTER; break;
        case NSDateComponentsFormatterUnitsStyleFull:
        case NSDateComponentsFormatterUnitsStyleSpellOut: width = UAMEASFMT_WIDTH_WIDE; break;
        default:
            [NSException raise:NSInvalidArgumentException format:@"Invalid NSDateComponentsFormatterUnitsStyle %ld", (long)_unitsStyle];
            return nil;
    }

    UErrorCode status = U_ZERO_ERROR;
    BOOL spellOut = _unitsStyle == NSDateComponentsFormatterUnitsStyleSpellOut;
    UNumberFormat *numberFormat = spellOut ? unum_open(UNUM_SPELLOUT, NULL, 0, locale, NULL, &status) : NULL;
    // Adopts numberFormat, also when it fails; after a failed unum_open it opens nothing.
    UAMeasureFormat *format = uameasfmt_open(locale, width, numberFormat, &status);
    if (U_FAILURE(status))
    {
        return nil;
    }

    NSString *result;
    if (spellOut)
    {
        // uameasfmt_formatMultiple spells out only the last value.
        NSMutableArray *parts = [NSMutableArray array];
        BOOL failed = NO;
        for (int i = 0; i < NSDCFUnitCount && !failed; i++)
        {
            if (shown[i])
            {
                NSString *part = NSDCFFormatMeasure(format, values[i], i);
                failed = part == nil;
                if (!failed)
                {
                    [parts addObject:part];
                }
            }
        }
        result = failed ? nil : NSDCFJoinUnits(parts, locale, ULISTFMT_WIDTH_WIDE);
    }
    else
    {
        UAMeasure measures[NSDCFUnitCount];
        int32_t count = 0;
        for (int i = 0; i < NSDCFUnitCount; i++)
        {
            if (shown[i])
            {
                measures[count].value = values[i];
                measures[count].unit = NSDCFMeasureUnits[i];
                count++;
            }
        }
        NSDCFMultiCtx ctx = { format, measures, count };
        result = NSDCFStringFromICU(NSDCFWriteMultiple, &ctx);
    }
    uameasfmt_close(format);
    return result;
}

@end
#endif /* !__ppc__ */
