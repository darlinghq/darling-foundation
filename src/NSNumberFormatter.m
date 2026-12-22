//
//  NSNumberFormatter.m
//  Foundation
//
//  Copyright (c) 2014 Apportable. All rights reserved.
//

#import <CoreFoundation/CFNumberFormatter.h>
#import <Foundation/NSNumberFormatter.h>
#import <Foundation/NSCoder.h>
#import <Foundation/NSDictionary.h>
#import <Foundation/NSError.h>
#import <Foundation/FoundationErrors.h>
#import <Foundation/NSString.h>
#import <Foundation/NSLocale.h>
#import <Foundation/NSException.h>
#import <Foundation/NSArray.h>
#import <Foundation/NSDecimalNumber.h>
#import "NSFormatterInternal.h"
#include <math.h>

// Splits a number pattern at the semicolons outside '...' quotes.
static NSArray *patternSegments(NSString *pattern)
{
    NSMutableArray *segments = [NSMutableArray array];
    NSUInteger start = 0;
    BOOL quoted = NO;
    for (NSUInteger i = 0; i < [pattern length]; i++)
    {
        unichar c = [pattern characterAtIndex:i];
        if (c == '\'')
        {
            quoted = !quoted;
        }
        else if (c == ';' && !quoted)
        {
            [segments addObject:[pattern substringWithRange:NSMakeRange(start, i - start)]];
            start = i + 1;
        }
    }
    [segments addObject:[pattern substringFromIndex:start]];
    return segments;
}

// The text of a pattern without digit placeholders ("'none'", "-"), with ICU quoting
// removed; nil when the pattern has digits and must be formatted.
static NSString *literalPattern(NSString *pattern)
{
    NSMutableString *text = [NSMutableString string];
    BOOL quoted = NO;
    for (NSUInteger i = 0; i < [pattern length]; i++)
    {
        unichar c = [pattern characterAtIndex:i];
        if (c == '\'')
        {
            if (i + 1 < [pattern length] && [pattern characterAtIndex:i + 1] == '\'')
            {
                [text appendString:@"'"];
                i++;
            }
            else
            {
                quoted = !quoted;
            }
            continue;
        }
        if (!quoted && ((c >= '0' && c <= '9') || c == '#' || c == '@'))
        {
            return nil;
        }
        [text appendFormat:@"%C", c];
    }
    return text;
}

// The error for a number outside the formatter's minimum and maximum. As on macOS 26.7.3
// (black-box), the message shows the number in the decimal style of the current locale.
static NSError *limitError(NSNumber *number, BOOL tooSmall)
{
    NSString *value = [NSNumberFormatter localizedStringFromNumber:number numberStyle:NSNumberFormatterDecimalStyle];
    NSString *description = [NSString stringWithFormat:tooSmall ? @"The value %@ is too small." : @"The value %@ is too large.", value];
    return [NSError errorWithDomain:NSCocoaErrorDomain code:NSFormattingError
                           userInfo:[NSDictionary dictionaryWithObjects:(id[]){ description } forKeys:(id[]){ NSLocalizedDescriptionKey } count:1]];
}

// Copies the settings between -_attributes and the "NS.attributes" dictionary of a keyed archive.
// The first eight archive names are those of the number formatter in cocotron's NSColorPanel.nib;
// the others are assumed to be the public property names.
static void copyArchivedAttributes(NSDictionary *source, NSMutableDictionary *destination, BOOL toArchive)
{
    // A plain array and loop: the ppc slice is built with GCC, without literals or blocks.
    const struct { NSString *name; id key; } entries[] = {
        { @"allowsFloats", @"allowsFloats" },
        { @"formatterBehavior", @"formatterBehavior" },
        { @"locale", @"locale" },
        { @"maximumFractionDigits", (id)kCFNumberFormatterMaxFractionDigits },
        { @"negativeInfinitySymbol", @"negativeInfinitySymbol" },
        { @"nilSymbol", @"nilSymbol" },
        { @"numberStyle", @"style" },
        { @"positiveInfinitySymbol", @"positiveInfinitySymbol" },
        // Not seen in an Apple-written archive.
        { @"alwaysShowsDecimalSeparator", (id)kCFNumberFormatterAlwaysShowDecimalSeparator },
        { @"currencyCode", (id)kCFNumberFormatterCurrencyCode },
        { @"currencyDecimalSeparator", (id)kCFNumberFormatterCurrencyDecimalSeparator },
        { @"currencyGroupingSeparator", (id)kCFNumberFormatterCurrencyGroupingSeparator },
        { @"currencySymbol", (id)kCFNumberFormatterCurrencySymbol },
        { @"decimalSeparator", (id)kCFNumberFormatterDecimalSeparator },
        { @"exponentSymbol", (id)kCFNumberFormatterExponentSymbol },
        { @"formatWidth", (id)kCFNumberFormatterFormatWidth },
        { @"groupingSeparator", (id)kCFNumberFormatterGroupingSeparator },
        { @"groupingSize", (id)kCFNumberFormatterGroupingSize },
        { @"internationalCurrencySymbol", (id)kCFNumberFormatterInternationalCurrencySymbol },
        { @"lenient", (id)kCFNumberFormatterIsLenient },
        { @"maximumIntegerDigits", (id)kCFNumberFormatterMaxIntegerDigits },
        { @"maximumSignificantDigits", (id)kCFNumberFormatterMaxSignificantDigits },
        { @"minimumFractionDigits", (id)kCFNumberFormatterMinFractionDigits },
        { @"minimumIntegerDigits", (id)kCFNumberFormatterMinIntegerDigits },
        { @"minimumSignificantDigits", (id)kCFNumberFormatterMinSignificantDigits },
        { @"minusSign", (id)kCFNumberFormatterMinusSign },
        { @"multiplier", (id)kCFNumberFormatterMultiplier },
        { @"negativePrefix", (id)kCFNumberFormatterNegativePrefix },
        { @"negativeSuffix", (id)kCFNumberFormatterNegativeSuffix },
        { @"notANumberSymbol", (id)kCFNumberFormatterNaNSymbol },
        { @"paddingCharacter", (id)kCFNumberFormatterPaddingCharacter },
        { @"paddingPosition", (id)kCFNumberFormatterPaddingPosition },
        { @"percentSymbol", (id)kCFNumberFormatterPercentSymbol },
        { @"perMillSymbol", (id)kCFNumberFormatterPerMillSymbol },
        { @"plusSign", (id)kCFNumberFormatterPlusSign },
        { @"positivePrefix", (id)kCFNumberFormatterPositivePrefix },
        { @"positiveSuffix", (id)kCFNumberFormatterPositiveSuffix },
        { @"roundingIncrement", (id)kCFNumberFormatterRoundingIncrement },
        { @"roundingMode", (id)kCFNumberFormatterRoundingMode },
        { @"secondaryGroupingSize", (id)kCFNumberFormatterSecondaryGroupingSize },
        { @"usesGroupingSeparator", (id)kCFNumberFormatterUseGroupingSeparator },
        { @"usesSignificantDigits", (id)kCFNumberFormatterUseSignificantDigits },
        { @"zeroSymbol", (id)kCFNumberFormatterZeroSymbol },
        { @"generatesDecimalNumbers", @"generatesDecimalNumbers" },
        { @"localizesFormat", @"localizesFormat" },
        { @"maximum", @"maximum" },
        { @"minimum", @"minimum" },
        { @"negativeFormat", @"negativeFormat" },
        { @"positiveFormat", @"positiveFormat" },
        { @"textAttributesForNegativeInfinity", @"textAttributesForNegativeInfinity" },
        { @"textAttributesForNegativeValues", @"textAttributesForNegativeValues" },
        { @"textAttributesForNil", @"textAttributesForNil" },
        { @"textAttributesForNotANumber", @"textAttributesForNotANumber" },
        { @"textAttributesForPositiveInfinity", @"textAttributesForPositiveInfinity" },
        { @"textAttributesForPositiveValues", @"textAttributesForPositiveValues" },
        { @"textAttributesForZero", @"textAttributesForZero" },
        { @"zeroFormat", @"zeroFormat" },
        { @"formattingContext", @"formattingContext" },
        { @"minimumGroupingDigits", @"minimumGroupingDigits" },
        { @"partialStringValidationEnabled", @"partialStringValidationEnabled" },
    };
    for (size_t i = 0; i < sizeof(entries) / sizeof(entries[0]); i++)
    {
        id value = [source objectForKey:toArchive ? entries[i].key : entries[i].name];
        if (value != nil)
        {
            [destination setObject:value forKey:toArchive ? entries[i].name : entries[i].key];
        }
    }
}

@implementation NSNumberFormatter

// Declared by the header but not implemented yet; @dynamic keeps Clang from synthesizing inert storage.
@dynamic partialStringValidationEnabled;

+ (NSString *)localizedStringFromNumber:(NSNumber *)num numberStyle:(NSNumberFormatterStyle)nstyle
{
    NSNumberFormatter *formatter = [[NSNumberFormatter alloc] init];
    [formatter setNumberStyle:nstyle];
    NSString *str = [formatter stringFromNumber:num];
    [formatter release];
    return str;
}

static NSNumberFormatterBehavior defaultBehavior = NSNumberFormatterBehaviorDefault;

+ (NSNumberFormatterBehavior)defaultFormatterBehavior
{
    return defaultBehavior;
}

+ (void)setDefaultFormatterBehavior:(NSNumberFormatterBehavior)behavior
{
    defaultBehavior = behavior;
}

- (id)init
{
    self = [super init];
    if (self)
    {
        _attributes = [[NSMutableDictionary alloc] init];
        [self setAllowsFloats:YES];
        [self setFormatterBehavior:NSNumberFormatterBehavior10_4];
        [self setNilSymbol:@""];
        [self setNegativeInfinitySymbol:[NSString stringWithUTF8String:"-∞"]];
        [self setPositiveInfinitySymbol:[NSString stringWithUTF8String:"+∞"]];
    }
    return self;
}

- (id)initWithCoder:(NSCoder *)coder
{
    self = [self init];
    if (self == nil)
    {
        return nil;
    }
    if ([coder allowsKeyedCoding])
    {
        NSDictionary *attributes = [coder decodeObjectForKey:@"NS.attributes"];
        copyArchivedAttributes(attributes, _attributes, NO);
        [self _clearFormatter];
        return self;
    }

    // NSArchiver (typedstream) data, as written for every number formatter regardless of its
    // behavior (and decoded as one of the original 10.0 behavior): seven objects (positive format,
    // negative format, the text attributes for negative and for positive values, then the
    // attributed strings for zero, nil and not-a-number), followed by five objects (minimum,
    // maximum, one that is always nil, decimal separator, thousand separator; the limits are
    // decimal numbers, not-a-number when unset) and three flags (has thousand separators,
    // localizes format, allows floats). Layout established by archiving formatters with
    // NSArchiver on macOS 10.14.4 (black-box, tests/src/typedstream_numberformatter.m).
    // The minimum and maximum are decoded but not applied.
    NSString *positiveFormat = nil, *negativeFormat = nil;
    id positiveAttributes = nil, negativeAttributes = nil;
    NSAttributedString *zero = nil, *nilValue = nil, *notANumber = nil;
    NSDecimalNumber *minimum = nil, *maximum = nil;
    id unused = nil;
    NSString *decimalSeparator = nil, *thousandSeparator = nil;
    char hasThousandSeparators = 0, localizesFormat = 0, allowsFloats = 0;

    [coder decodeValuesOfObjCTypes:"@@@@@@@", &positiveFormat, &negativeFormat, &negativeAttributes,
        &positiveAttributes, &zero, &nilValue, &notANumber];
    [coder decodeValuesOfObjCTypes:"@@@@@ccc", &minimum, &maximum, &unused, &decimalSeparator,
        &thousandSeparator, &hasThousandSeparators, &localizesFormat, &allowsFloats];

    if ([positiveFormat length] > 0)
        [self setPositiveFormat:positiveFormat];
    if ([negativeFormat length] > 0)
        [self setNegativeFormat:negativeFormat];
    if (positiveAttributes != nil)
        [self setTextAttributesForPositiveValues:positiveAttributes];
    if (negativeAttributes != nil)
        [self setTextAttributesForNegativeValues:negativeAttributes];
    // The zero symbol is "0" unless the archive carries a non-empty one (observed on macOS 10.14.4,
    // tests/src/typedstream_numberformatter.m, nf-default: nil there).
    NSString *zeroString = [zero string];
    [self setZeroSymbol:[zeroString length] > 0 ? zeroString : @"0"];
    if (nilValue != nil)
        [self setNilSymbol:[nilValue string]];
    if (notANumber != nil)
        [self setNotANumberSymbol:[notANumber string]];
    if (decimalSeparator != nil)
        [self setDecimalSeparator:decimalSeparator];
    if (thousandSeparator != nil)
        [self setThousandSeparator:thousandSeparator];
    [self setAllowsFloats:allowsFloats != 0];
    [self setHasThousandSeparators:hasThousandSeparators != 0];
    [self setLocalizesFormat:localizesFormat != 0];
    // With localizesFormat set, the thousand separators flag follows the positive format instead
    // of the archived flag (observed on macOS 10.14.4, tests/src/typedstream_numberformatter.m:
    // on only for the formats with a grouping separator, flag cases and nf-default).
    if (localizesFormat && [positiveFormat length] > 0)
        [self setHasThousandSeparators:[positiveFormat rangeOfString:@","].location != NSNotFound];

    [positiveFormat release];
    [negativeFormat release];
    [positiveAttributes release];
    [negativeAttributes release];
    [zero release];
    [nilValue release];
    [notANumber release];
    [minimum release];
    [maximum release];
    [unused release];
    [decimalSeparator release];
    [thousandSeparator release];
    return self;
}

// Only keyed archives are written; NSArchiver (typedstream) output is still empty.
- (void)encodeWithCoder:(NSCoder *)coder
{
    if (![coder allowsKeyedCoding])
    {
        return;
    }
    NSMutableDictionary *attributes = [NSMutableDictionary dictionary];
    copyArchivedAttributes(_attributes, attributes, YES);
    [coder encodeObject:attributes forKey:@"NS.attributes"];
}

- (id)copyWithZone:(NSZone *)zone
{
    NSNumberFormatter *formatter = [[NSNumberFormatter alloc] init];
    [formatter->_attributes release];
    formatter->_attributes = [_attributes mutableCopy];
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
    if (obj == nil)
    {
        return [self nilSymbol];
    }
    if (![obj isKindOfClass:[NSNumber class]])
    {
        return nil;
    }
    return [self stringFromNumber:obj];
}

- (BOOL)getObjectValue:(out id *)obj forString:(NSString *)string range:(inout NSRange *)rangep error:(out NSError **)error
{
    NSRange range = rangep != NULL ? *rangep : NSMakeRange(0, [string length]);
    NSUInteger length = [string length];
    if (range.location > length || range.length > length - range.location)
    {
        [NSException raise:NSRangeException format:@"range %@ out of bounds for string of length %lu", NSStringFromRange(range), (unsigned long)length];
    }
    NSString *nilSymbol = [self nilSymbol];
    if (nilSymbol != nil && string != nil && [[string substringWithRange:range] isEqualToString:nilSymbol])
    {
        if (obj != NULL)
        {
            *obj = nil;
        }
        return YES;
    }

    CFRange cfRange = CFRangeMake(range.location, range.length);
    NSNumber *number = nil;
    [self _regenerateFormatter];
    if (string != nil && _formatter != NULL)
    {
        CFOptionFlags options = [[_attributes objectForKey:@"parseIntegersOnly"] boolValue] ? kCFNumberFormatterParseIntegersOnly : 0;
        number = [(NSNumber *)CFNumberFormatterCreateNumberFromString(kCFAllocatorDefault, _formatter, (CFStringRef)string, &cfRange, options) autorelease];
    }
    if (number != nil && ![self allowsFloats] && [number doubleValue] != trunc([number doubleValue]))
    {
        number = nil;
    }
    if (number == nil)
    {
        if (error != NULL)
        {
            *error = _NSFormatterInvalidValueError(string ?: @"");
        }
        return NO;
    }
    NSError *outOfRange = [self _limitErrorForNumber:number];
    if (outOfRange != nil)
    {
        if (error != NULL)
        {
            *error = outOfRange;
        }
        return NO;
    }
    if (rangep != NULL)
    {
        *rangep = NSMakeRange(cfRange.location, cfRange.length);
    }
    if (obj != NULL)
    {
        *obj = [self generatesDecimalNumbers] ? [NSDecimalNumber decimalNumberWithDecimal:[number decimalValue]] : number;
    }
    return YES;
}

- (BOOL)getObjectValue:(out id *)obj forString:(NSString *)string errorDescription:(out NSString **)errorStr
{
    NSError *error = nil;
    NSRange r = NSMakeRange(0, [string length]);
    id value = nil;
    BOOL success = [self getObjectValue:&value forString:string range:&r error:&error];
    if (success && r.length != [string length])
    {
        success = NO;
        error = _NSFormatterInvalidValueError(string ?: @"");
    }
    if (success && obj != NULL)
    {
        *obj = value;
    }
    if (!success && errorStr != NULL)
    {
        *errorStr = [error localizedDescription];
    }
    return success;
}

- (NSString *)stringFromNumber:(NSNumber *)number
{
    if (number == nil) {
        return nil;
    }
    [self _regenerateFormatter];
    return [(NSString *)CFNumberFormatterCreateStringWithNumber(kCFAllocatorDefault, _formatter, (CFNumberRef)number) autorelease];
}

- (NSNumber *)numberFromString:(NSString *)string
{
    if (string == nil) {
        return nil;
    }
    [self _regenerateFormatter];
    NSNumber *number = [(NSNumber *)CFNumberFormatterCreateNumberFromString(kCFAllocatorDefault, _formatter, (CFStringRef)string, NULL, [[_attributes objectForKey:@"parseIntegersOnly"] boolValue] ? kCFNumberFormatterParseIntegersOnly : 0) autorelease];
    // Like on macOS, a number outside the minimum and maximum is not one the formatter accepts.
    if (number != nil && [self _limitErrorForNumber:number] != nil)
    {
        return nil;
    }
    return number;
}

// The minimum is checked first, so with a maximum below the minimum a number below both is
// reported as too small (macOS 26.7.3, black-box).
- (NSError *)_limitErrorForNumber:(NSNumber *)number
{
    NSNumber *minimum = [self minimum];
    if (minimum != nil && [number compare:minimum] == NSOrderedAscending)
    {
        return limitError(number, YES);
    }
    NSNumber *maximum = [self maximum];
    if (maximum != nil && [number compare:maximum] == NSOrderedDescending)
    {
        return limitError(number, NO);
    }
    return nil;
}

- (NSNumber *)minimum
{
    return [_attributes objectForKey:@"minimum"];
}

- (void)setMinimum:(NSNumber *)number
{
    if (number != nil)
    {
        [_attributes setObject:number forKeyedSubscript:@"minimum"];
    }
    else
    {
        [_attributes removeObjectForKey:@"minimum"];
    }
}

- (NSNumber *)maximum
{
    return [_attributes objectForKey:@"maximum"];
}

- (void)setMaximum:(NSNumber *)number
{
    if (number != nil)
    {
        [_attributes setObject:number forKeyedSubscript:@"maximum"];
    }
    else
    {
        [_attributes removeObjectForKey:@"maximum"];
    }
}

- (NSNumberFormatterStyle)numberStyle
{
    [self _regenerateFormatter];
    return (NSNumberFormatterStyle)CFNumberFormatterGetStyle(_formatter);
}

- (void)setNumberStyle:(NSNumberFormatterStyle)style
{
    [_attributes setObject:[NSNumber numberWithUnsignedInt:style] forKeyedSubscript:@"style"];
    [_attributes removeObjectsForKeys:[NSArray arrayWithObjects:(id[]){ @"positiveFormat", @"zeroFormat", @"negativeFormat" } count:3]];
    [self _reset];
}

- (NSLocale *)locale
{
    [self _regenerateFormatter];
    return (NSLocale *)CFNumberFormatterGetLocale(_formatter);
}

- (void)setLocale:(NSLocale *)locale
{
    if (locale == nil)
    {
        locale = [NSLocale currentLocale];
    }
    [_attributes setObject:locale forKeyedSubscript:@"locale"];
    [self _reset];
}

- (BOOL)generatesDecimalNumbers
{
    return [[_attributes objectForKey:@"generatesDecimalNumbers"] boolValue];
}

- (void)setGeneratesDecimalNumbers:(BOOL)b
{
    [_attributes setObject:[NSNumber numberWithBool:b] forKeyedSubscript:@"generatesDecimalNumbers"];
}

- (NSNumberFormatterBehavior)formatterBehavior
{
    return [[_attributes objectForKey:@"formatterBehavior"] intValue];
}

- (void)setFormatterBehavior:(NSNumberFormatterBehavior)behavior
{
    [_attributes setObject:[NSNumber numberWithUnsignedInt:behavior] forKeyedSubscript:@"formatterBehavior"];
}

- (void)_setAttribute:(NSString *)key toPattern:(NSString *)pattern
{
    if ([pattern length] > 0)
    {
        [_attributes setObject:[[pattern copy] autorelease] forKeyedSubscript:key];
    }
    else
    {
        [_attributes removeObjectForKey:key];
    }
    [self _clearFormatter];
}

- (NSString *)format
{
    NSString *zero = [_attributes objectForKey:@"zeroFormat"];
    if (zero != nil)
    {
        return [NSString stringWithFormat:@"%@;%@;%@", [self positiveFormat], zero, [self negativeFormat]];
    }
    return [NSString stringWithFormat:@"%@;%@", [self positiveFormat], [self negativeFormat]];
}

// "positive", "positive;negative" or "positive;zero;negative"
- (void)setFormat:(NSString *)format
{
    NSArray *segments = patternSegments(format ?: @"");
    NSUInteger count = [segments count];
    if (count > 3)
    {
        [NSException raise:NSInvalidArgumentException format:@"-[NSNumberFormatter setFormat:]: more than three patterns in \"%@\"", format];
    }
    [self _setAttribute:@"positiveFormat" toPattern:[segments objectAtIndex:0]];
    [self _setAttribute:@"zeroFormat" toPattern:count == 3 ? [segments objectAtIndex:1] : nil];
    [self _setAttribute:@"negativeFormat" toPattern:count > 1 ? [segments objectAtIndex:count - 1] : nil];
}

- (NSString *)negativeFormat
{
    NSString *format = [_attributes objectForKey:@"negativeFormat"];
    if (format != nil)
    {
        return format;
    }
    // Without a negative pattern, negatives get the minus sign before the positive pattern.
    NSString *positive = [self positiveFormat];
    return positive != nil ? [@"-" stringByAppendingString:positive] : nil;
}

- (void)setNegativeFormat:(NSString *)format
{
    [self _setAttribute:@"negativeFormat" toPattern:format];
}

- (NSDictionary *)textAttributesForNegativeValues
{
    return [_attributes objectForKey:@"textAttributesForNegativeValues"];
}

- (void)setTextAttributesForNegativeValues:(NSDictionary *)newAttributes
{
    [_attributes setObject:newAttributes forKeyedSubscript:@"textAttributesForNegativeValues"];
}

- (NSString *)positiveFormat
{
    NSString *format = [_attributes objectForKey:@"positiveFormat"];
    if (format != nil)
    {
        return format;
    }
    [self _regenerateFormatter];
    if (_formatter == NULL)
    {
        return nil;
    }
    return [patternSegments((NSString *)CFNumberFormatterGetFormat(_formatter)) objectAtIndex:0];
}

- (void)setPositiveFormat:(NSString *)format
{
    [self _setAttribute:@"positiveFormat" toPattern:format];
}

- (NSDictionary *)textAttributesForPositiveValues
{
    return [_attributes objectForKey:@"textAttributesForPositiveValues"];
}

- (void)setTextAttributesForPositiveValues:(NSDictionary *)newAttributes
{
    [_attributes setObject:newAttributes forKeyedSubscript:@"textAttributesForPositiveValues"];
}

- (BOOL)allowsFloats
{
    return [[_attributes objectForKey:@"allowsFloats"] boolValue];
}

- (void)setAllowsFloats:(BOOL)flag
{
    [_attributes setObject:[NSNumber numberWithBool:flag] forKeyedSubscript:@"allowsFloats"];
}


#define GET_BOOL(prop) ({ \
    if (_formatter == NULL) { \
        [self _reset]; \
    } \
    [[(NSNumber *)CFNumberFormatterCopyProperty(_formatter, (prop)) autorelease] boolValue]; \
});

#define SET_BOOL(prop, val) \
[_attributes setObject:[NSNumber numberWithBool:val] forKeyedSubscript:(id)(prop)]; \
if (_formatter != NULL) { \
    CFNumberFormatterSetProperty(_formatter, (prop), (CFTypeRef)[NSNumber numberWithBool:val]); \
}

#define GET_UNSIGNEDINTEGER(prop) ({ \
    if (_formatter == NULL) { \
        [self _reset]; \
    } \
    [[(NSNumber *)CFNumberFormatterCopyProperty(_formatter, (prop)) autorelease] unsignedIntegerValue]; \
})

#define SET_UNSIGNEDINTEGER(prop, val) \
[_attributes setObject:[NSNumber numberWithUnsignedInteger:val] forKeyedSubscript:(id)(prop)]; \
if (_formatter != NULL) { \
    CFNumberFormatterSetProperty(_formatter, (prop), (CFTypeRef)[NSNumber numberWithUnsignedInteger:val]); \
}

#define GET_ID(prop) ({ \
    if (_formatter == NULL) { \
        [self _reset]; \
    } \
    [(id)CFNumberFormatterCopyProperty(_formatter, (prop)) autorelease]; \
})

#define SET_ID(prop, val) \
[_attributes setObject:(val) forKeyedSubscript:(id)(prop)]; \
if (_formatter != NULL) { \
    CFNumberFormatterSetProperty(_formatter, (prop), (CFTypeRef)val); \
}

- (NSString *)decimalSeparator
{
    return GET_ID(kCFNumberFormatterDecimalSeparator);
}

- (void)setDecimalSeparator:(NSString *)string
{
    SET_ID(kCFNumberFormatterDecimalSeparator, string);
}

- (BOOL)alwaysShowsDecimalSeparator
{
    return GET_BOOL(kCFNumberFormatterAlwaysShowDecimalSeparator);
}

- (void)setAlwaysShowsDecimalSeparator:(BOOL)b
{
    SET_BOOL(kCFNumberFormatterAlwaysShowDecimalSeparator, b);
}

- (NSString *)currencyDecimalSeparator
{
    return GET_ID(kCFNumberFormatterCurrencyDecimalSeparator);
}

- (void)setCurrencyDecimalSeparator:(NSString *)string
{
    SET_ID(kCFNumberFormatterCurrencyDecimalSeparator, string);
}

- (BOOL)usesGroupingSeparator
{
    return GET_BOOL(kCFNumberFormatterUseGroupingSeparator);
}

- (void)setUsesGroupingSeparator:(BOOL)b
{
    SET_BOOL(kCFNumberFormatterUseGroupingSeparator, b);
}

- (NSString *)groupingSeparator
{
    return GET_ID(kCFNumberFormatterGroupingSeparator);
}

- (void)setGroupingSeparator:(NSString *)string
{
    SET_ID(kCFNumberFormatterGroupingSeparator, string);
}

- (NSString *)thousandSeparator
{
    return [self groupingSeparator];
}

- (void)setThousandSeparator:(NSString *)string
{
    [self setGroupingSeparator:string];
}

- (BOOL)hasThousandSeparators
{
    return [self usesGroupingSeparator];
}

- (void)setHasThousandSeparators:(BOOL)b
{
    [self setUsesGroupingSeparator:b];
}

// Formatting already follows the formatter's locale, as for a 10.4-style formatter, where the
// flag does not change the output; it is only kept so it can be read back. Defaults to YES.
- (BOOL)localizesFormat
{
    NSNumber *flag = [_attributes objectForKey:@"localizesFormat"];
    return flag != nil ? [flag boolValue] : YES;
}

- (void)setLocalizesFormat:(BOOL)flag
{
    [_attributes setObject:[NSNumber numberWithBool:flag] forKeyedSubscript:@"localizesFormat"];
}

// Read back what was set: the formatter's own zero symbol may come from a zero pattern.
- (NSString *)zeroSymbol
{
    return [_attributes objectForKey:(id)kCFNumberFormatterZeroSymbol];
}

// Rebuilds the formatter so that clearing the symbol brings back a zero pattern.
- (void)setZeroSymbol:(NSString *)string
{
    if (string != nil)
    {
        [_attributes setObject:[[string copy] autorelease] forKeyedSubscript:(id)kCFNumberFormatterZeroSymbol];
    }
    else
    {
        [_attributes removeObjectForKey:(id)kCFNumberFormatterZeroSymbol];
    }
    [self _clearFormatter];
}

- (NSDictionary *)textAttributesForZero
{
    return [_attributes objectForKey:@"textAttributesForZero"];
}

- (void)setTextAttributesForZero:(NSDictionary *)newAttributes
{
    [_attributes setObject:newAttributes forKeyedSubscript:@"textAttributesForZero"];
}

- (NSString *)nilSymbol
{
    return [_attributes objectForKey:@"nilSymbol"];
}

- (void)setNilSymbol:(NSString *)string
{
    [_attributes setObject:string forKeyedSubscript:@"nilSymbol"];
}

- (NSDictionary *)textAttributesForNil
{
    return [_attributes objectForKey:@"textAttributesForNil"];
}

- (void)setTextAttributesForNil:(NSDictionary *)newAttributes
{
    [_attributes setObject:newAttributes forKeyedSubscript:@"textAttributesForNil"];
}

- (NSString *)notANumberSymbol
{
    return GET_ID(kCFNumberFormatterNaNSymbol);
}

- (void)setNotANumberSymbol:(NSString *)string
{
    SET_ID(kCFNumberFormatterNaNSymbol, string);
}

- (NSDictionary *)textAttributesForNotANumber
{
    return [_attributes objectForKey:@"textAttributesForNotANumber"]; 
}

- (void)setTextAttributesForNotANumber:(NSDictionary *)newAttributes
{
    [_attributes setObject:newAttributes forKeyedSubscript:@"textAttributesForNotANumber"];
}

- (NSString *)positiveInfinitySymbol
{
    return [_attributes objectForKey:@"positiveInfinitySymbol"];
}

- (void)setPositiveInfinitySymbol:(NSString *)string
{
    [_attributes setObject:string forKeyedSubscript:@"positiveInfinitySymbol"];
}

- (NSDictionary *)textAttributesForPositiveInfinity
{
    return [_attributes objectForKey:@"textAttributesForPositiveInfinity"];
}

- (void)setTextAttributesForPositiveInfinity:(NSDictionary *)newAttributes
{
    [_attributes setObject:newAttributes forKeyedSubscript:@"textAttributesForPositiveInfinity"];
}


- (NSString *)negativeInfinitySymbol
{
    return [_attributes objectForKey:@"negativeInfinitySymbol"];
}

- (void)setNegativeInfinitySymbol:(NSString *)string
{
    [_attributes setObject:string forKeyedSubscript:@"negativeInfinitySymbol"];
}

- (NSDictionary *)textAttributesForNegativeInfinity
{
    return [_attributes objectForKey:@"textAttributesForNegativeInfinity"];
}

- (void)setTextAttributesForNegativeInfinity:(NSDictionary *)newAttributes
{
    [_attributes setObject:newAttributes forKeyedSubscript:@"textAttributesForNegativeInfinity"];
}

- (NSString *)positivePrefix
{
    return GET_ID(kCFNumberFormatterPositivePrefix);
}

- (void)setPositivePrefix:(NSString *)string
{
    SET_ID(kCFNumberFormatterPositivePrefix, string);
}

- (NSString *)positiveSuffix
{
    return GET_ID(kCFNumberFormatterPositiveSuffix);
}

- (void)setPositiveSuffix:(NSString *)string
{
    SET_ID(kCFNumberFormatterPositiveSuffix, string);
}

- (NSString *)negativePrefix
{
    return GET_ID(kCFNumberFormatterNegativePrefix);
}

- (void)setNegativePrefix:(NSString *)string
{
    SET_ID(kCFNumberFormatterNegativePrefix, string);
}

- (NSString *)negativeSuffix
{
    return GET_ID(kCFNumberFormatterNegativeSuffix);
}

- (void)setNegativeSuffix:(NSString *)string
{
    SET_ID(kCFNumberFormatterNegativeSuffix, string);
}

- (NSString *)currencyCode
{
    return GET_ID(kCFNumberFormatterCurrencyCode);
}

- (void)setCurrencyCode:(NSString *)string
{
    SET_ID(kCFNumberFormatterCurrencyCode, string);
}

- (NSString *)currencySymbol
{
    return GET_ID(kCFNumberFormatterCurrencySymbol);
}

- (void)setCurrencySymbol:(NSString *)string
{
    SET_ID(kCFNumberFormatterCurrencySymbol, string);
}

- (NSString *)internationalCurrencySymbol
{
    return GET_ID(kCFNumberFormatterInternationalCurrencySymbol);
}

- (void)setInternationalCurrencySymbol:(NSString *)string
{
    SET_ID(kCFNumberFormatterInternationalCurrencySymbol, string);
}

- (NSString *)percentSymbol
{
    return GET_ID(kCFNumberFormatterPercentSymbol);
}

- (void)setPercentSymbol:(NSString *)string
{
    SET_ID(kCFNumberFormatterPercentSymbol, string);
}

- (NSString *)perMillSymbol
{
    return GET_ID(kCFNumberFormatterPerMillSymbol);
}

- (void)setPerMillSymbol:(NSString *)string
{
    SET_ID(kCFNumberFormatterPerMillSymbol, string);
}

- (NSString *)minusSign
{
    return GET_ID(kCFNumberFormatterMinusSign);
}

- (void)setMinusSign:(NSString *)string
{
    SET_ID(kCFNumberFormatterMinusSign, string);
}

- (NSString *)plusSign
{
    return GET_ID(kCFNumberFormatterPlusSign);
}

- (void)setPlusSign:(NSString *)string
{
    SET_ID(kCFNumberFormatterPlusSign, string);
}

- (NSString *)exponentSymbol
{
    return GET_ID(kCFNumberFormatterExponentSymbol);
}

- (void)setExponentSymbol:(NSString *)string
{
    SET_ID(kCFNumberFormatterExponentSymbol, string);
}

- (NSUInteger)groupingSize
{
    return GET_UNSIGNEDINTEGER(kCFNumberFormatterGroupingSize);
}

- (void)setGroupingSize:(NSUInteger)number
{
    SET_UNSIGNEDINTEGER(kCFNumberFormatterGroupingSize, number);
}

- (NSUInteger)secondaryGroupingSize
{
    return GET_UNSIGNEDINTEGER(kCFNumberFormatterSecondaryGroupingSize);
}

- (void)setSecondaryGroupingSize:(NSUInteger)number
{
    SET_UNSIGNEDINTEGER(kCFNumberFormatterSecondaryGroupingSize, number);
}

- (NSNumber *)multiplier
{
    return GET_ID(kCFNumberFormatterMultiplier);
}

- (void)setMultiplier:(NSNumber *)number
{
    SET_ID(kCFNumberFormatterMultiplier, number);
}

- (NSUInteger)formatWidth
{
    return GET_UNSIGNEDINTEGER(kCFNumberFormatterFormatWidth);
}

- (void)setFormatWidth:(NSUInteger)number
{
    SET_UNSIGNEDINTEGER(kCFNumberFormatterFormatWidth, number);
}

- (NSString *)paddingCharacter
{
    return GET_ID(kCFNumberFormatterPaddingCharacter);
}

- (void)setPaddingCharacter:(NSString *)string
{
    SET_ID(kCFNumberFormatterPaddingCharacter, string);
}

- (NSNumberFormatterPadPosition)paddingPosition
{
    return GET_UNSIGNEDINTEGER(kCFNumberFormatterPaddingPosition);
}

- (void)setPaddingPosition:(NSNumberFormatterPadPosition)position
{
    SET_UNSIGNEDINTEGER(kCFNumberFormatterPaddingPosition, position);
}

- (NSNumberFormatterRoundingMode)roundingMode
{
    return GET_UNSIGNEDINTEGER(kCFNumberFormatterRoundingMode);
}

- (void)setRoundingMode:(NSNumberFormatterRoundingMode)mode
{
    SET_UNSIGNEDINTEGER(kCFNumberFormatterRoundingMode, mode);
}

- (NSNumber *)roundingIncrement
{
    return GET_ID(kCFNumberFormatterRoundingIncrement);
}

- (void)setRoundingIncrement:(NSNumber *)number
{
    SET_ID(kCFNumberFormatterRoundingIncrement, number);
}

- (NSUInteger)minimumIntegerDigits
{
    return GET_UNSIGNEDINTEGER(kCFNumberFormatterMinIntegerDigits);
}

- (void)setMinimumIntegerDigits:(NSUInteger)number
{
    SET_UNSIGNEDINTEGER(kCFNumberFormatterMinIntegerDigits, number);
}

- (NSUInteger)maximumIntegerDigits
{
    return GET_UNSIGNEDINTEGER(kCFNumberFormatterMaxIntegerDigits);
}

- (void)setMaximumIntegerDigits:(NSUInteger)number
{
    SET_UNSIGNEDINTEGER(kCFNumberFormatterMaxIntegerDigits, number);
}

- (NSUInteger)minimumFractionDigits
{
    return GET_UNSIGNEDINTEGER(kCFNumberFormatterMinFractionDigits);
}

- (void)setMinimumFractionDigits:(NSUInteger)number
{
    SET_UNSIGNEDINTEGER(kCFNumberFormatterMinFractionDigits, number);
}

- (NSUInteger)maximumFractionDigits
{
    return GET_UNSIGNEDINTEGER(kCFNumberFormatterMaxFractionDigits);
}

- (void)setMaximumFractionDigits:(NSUInteger)number
{
    SET_UNSIGNEDINTEGER(kCFNumberFormatterMaxFractionDigits, number);
}

- (NSString *)currencyGroupingSeparator
{
    return GET_ID(kCFNumberFormatterCurrencyGroupingSeparator);
}

- (void)setCurrencyGroupingSeparator:(NSString *)string
{
    SET_ID(kCFNumberFormatterCurrencyGroupingSeparator, string);
}

- (BOOL)isLenient
{
    return GET_BOOL(kCFNumberFormatterIsLenient);
}

- (void)setLenient:(BOOL)b
{
    SET_BOOL(kCFNumberFormatterIsLenient, b);
}

- (BOOL)usesSignificantDigits
{
    return GET_BOOL(kCFNumberFormatterUseSignificantDigits);
}

- (void)setUsesSignificantDigits:(BOOL)b
{
    SET_BOOL(kCFNumberFormatterUseSignificantDigits, b);
}

- (NSUInteger)minimumSignificantDigits
{
    return GET_UNSIGNEDINTEGER(kCFNumberFormatterMinSignificantDigits);
}

- (void)setMinimumSignificantDigits:(NSUInteger)number
{
    SET_UNSIGNEDINTEGER(kCFNumberFormatterMinSignificantDigits, number);
}

- (NSUInteger)maximumSignificantDigits
{
    return GET_UNSIGNEDINTEGER(kCFNumberFormatterMaxSignificantDigits);
}

- (void)setMaximumSignificantDigits:(NSUInteger)number
{
    SET_UNSIGNEDINTEGER(kCFNumberFormatterMaxSignificantDigits, number);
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
    _formatter = CFNumberFormatterCreate(kCFAllocatorDefault, (CFLocaleRef)[_attributes objectForKey:@"locale"] ?: (CFLocaleRef)[NSLocale currentLocale], [[_attributes objectForKey:@"style"] intValue]);

    if (_formatter == nil)
    {
        DEBUG_LOG("Number Formatter creation failed.  Are ICU tables built in?");
        return;
    }

    NSString *positive = [_attributes objectForKey:@"positiveFormat"];
    NSString *negative = [_attributes objectForKey:@"negativeFormat"];
    if (positive != nil || negative != nil)
    {
        positive = positive ?: [patternSegments((NSString *)CFNumberFormatterGetFormat(_formatter)) objectAtIndex:0];
        NSString *pattern = negative != nil ? [NSString stringWithFormat:@"%@;%@", positive, negative] : positive;
        CFNumberFormatterSetFormat(_formatter, (CFStringRef)pattern);
    }
    NSString *zero = [_attributes objectForKey:@"zeroFormat"];
    if (zero != nil && [_attributes objectForKey:(id)kCFNumberFormatterZeroSymbol] == nil)
    {
        NSString *symbol = literalPattern(zero);
        if (symbol == nil)
        {
            CFNumberFormatterRef zeroFormatter = CFNumberFormatterCreate(kCFAllocatorDefault, CFNumberFormatterGetLocale(_formatter), kCFNumberFormatterNoStyle);
            CFNumberFormatterSetFormat(zeroFormatter, (CFStringRef)zero);
            symbol = [(NSString *)CFNumberFormatterCreateStringWithNumber(kCFAllocatorDefault, zeroFormatter, (CFNumberRef)[NSNumber numberWithInt:0]) autorelease];
            CFRelease(zeroFormatter);
        }
        CFNumberFormatterSetProperty(_formatter, kCFNumberFormatterZeroSymbol, (CFStringRef)symbol);
    }
    if ([_attributes objectForKey:(id)kCFNumberFormatterCurrencyCode])
    {
        CFNumberFormatterSetProperty(_formatter, kCFNumberFormatterCurrencyCode, (CFTypeRef)[_attributes objectForKey:(id)kCFNumberFormatterCurrencyCode]);
    }
    if ([_attributes objectForKey:(id)kCFNumberFormatterDecimalSeparator])
    {
        CFNumberFormatterSetProperty(_formatter, kCFNumberFormatterDecimalSeparator, (CFTypeRef)[_attributes objectForKey:(id)kCFNumberFormatterDecimalSeparator]);
    }
    if ([_attributes objectForKey:(id)kCFNumberFormatterCurrencyDecimalSeparator])
    {
        CFNumberFormatterSetProperty(_formatter, kCFNumberFormatterCurrencyDecimalSeparator, (CFTypeRef)[_attributes objectForKey:(id)kCFNumberFormatterCurrencyDecimalSeparator]);
    }
    if ([_attributes objectForKey:(id)kCFNumberFormatterAlwaysShowDecimalSeparator])
    {
        CFNumberFormatterSetProperty(_formatter, kCFNumberFormatterAlwaysShowDecimalSeparator, (CFTypeRef)[_attributes objectForKey:(id)kCFNumberFormatterAlwaysShowDecimalSeparator]);
    }
    if ([_attributes objectForKey:(id)kCFNumberFormatterGroupingSeparator])
    {
        CFNumberFormatterSetProperty(_formatter, kCFNumberFormatterGroupingSeparator, (CFTypeRef)[_attributes objectForKey:(id)kCFNumberFormatterGroupingSeparator]);
    }
    if ([_attributes objectForKey:(id)kCFNumberFormatterUseGroupingSeparator])
    {
        CFNumberFormatterSetProperty(_formatter, kCFNumberFormatterUseGroupingSeparator, (CFTypeRef)[_attributes objectForKey:(id)kCFNumberFormatterUseGroupingSeparator]);
    }
    if ([_attributes objectForKey:(id)kCFNumberFormatterPercentSymbol])
    {
        CFNumberFormatterSetProperty(_formatter, kCFNumberFormatterPercentSymbol, (CFTypeRef)[_attributes objectForKey:(id)kCFNumberFormatterPercentSymbol]);
    }
    if ([_attributes objectForKey:(id)kCFNumberFormatterZeroSymbol])
    {
        CFNumberFormatterSetProperty(_formatter, kCFNumberFormatterZeroSymbol, (CFTypeRef)[_attributes objectForKey:(id)kCFNumberFormatterZeroSymbol]);
    }
    if ([_attributes objectForKey:(id)kCFNumberFormatterNaNSymbol])
    {
        CFNumberFormatterSetProperty(_formatter, kCFNumberFormatterNaNSymbol, (CFTypeRef)[_attributes objectForKey:(id)kCFNumberFormatterNaNSymbol]);
    }
    if ([_attributes objectForKey:(id)kCFNumberFormatterInfinitySymbol])
    {
        CFNumberFormatterSetProperty(_formatter, kCFNumberFormatterInfinitySymbol, (CFTypeRef)[_attributes objectForKey:(id)kCFNumberFormatterInfinitySymbol]);
    }
    if ([_attributes objectForKey:(id)kCFNumberFormatterMinusSign])
    {
        CFNumberFormatterSetProperty(_formatter, kCFNumberFormatterMinusSign, (CFTypeRef)[_attributes objectForKey:(id)kCFNumberFormatterMinusSign]);
    }
    if ([_attributes objectForKey:(id)kCFNumberFormatterPlusSign])
    {
        CFNumberFormatterSetProperty(_formatter, kCFNumberFormatterPlusSign, (CFTypeRef)[_attributes objectForKey:(id)kCFNumberFormatterPlusSign]);
    }
    if ([_attributes objectForKey:(id)kCFNumberFormatterCurrencySymbol])
    {
        CFNumberFormatterSetProperty(_formatter, kCFNumberFormatterCurrencySymbol, (CFTypeRef)[_attributes objectForKey:(id)kCFNumberFormatterCurrencySymbol]);
    }
    if ([_attributes objectForKey:(id)kCFNumberFormatterExponentSymbol])
    {
        CFNumberFormatterSetProperty(_formatter, kCFNumberFormatterExponentSymbol, (CFTypeRef)[_attributes objectForKey:(id)kCFNumberFormatterExponentSymbol]);
    }
    if ([_attributes objectForKey:(id)kCFNumberFormatterMinIntegerDigits])
    {
        CFNumberFormatterSetProperty(_formatter, kCFNumberFormatterMinIntegerDigits, (CFTypeRef)[_attributes objectForKey:(id)kCFNumberFormatterMinIntegerDigits]);
    }
    if ([_attributes objectForKey:(id)kCFNumberFormatterMaxIntegerDigits])
    {
        CFNumberFormatterSetProperty(_formatter, kCFNumberFormatterMaxIntegerDigits, (CFTypeRef)[_attributes objectForKey:(id)kCFNumberFormatterMaxIntegerDigits]);
    }
    if ([_attributes objectForKey:(id)kCFNumberFormatterMinFractionDigits])
    {
        CFNumberFormatterSetProperty(_formatter, kCFNumberFormatterMinFractionDigits, (CFTypeRef)[_attributes objectForKey:(id)kCFNumberFormatterMinFractionDigits]);
    }
    if ([_attributes objectForKey:(id)kCFNumberFormatterMaxFractionDigits])
    {
        CFNumberFormatterSetProperty(_formatter, kCFNumberFormatterMaxFractionDigits, (CFTypeRef)[_attributes objectForKey:(id)kCFNumberFormatterMaxFractionDigits]);
    }
    if ([_attributes objectForKey:(id)kCFNumberFormatterGroupingSize])
    {
        CFNumberFormatterSetProperty(_formatter, kCFNumberFormatterGroupingSize, (CFTypeRef)[_attributes objectForKey:(id)kCFNumberFormatterGroupingSize]);
    }
    if ([_attributes objectForKey:(id)kCFNumberFormatterSecondaryGroupingSize])
    {
        CFNumberFormatterSetProperty(_formatter, kCFNumberFormatterSecondaryGroupingSize, (CFTypeRef)[_attributes objectForKey:(id)kCFNumberFormatterSecondaryGroupingSize]);
    }
    if ([_attributes objectForKey:(id)kCFNumberFormatterRoundingMode])
    {
        CFNumberFormatterSetProperty(_formatter, kCFNumberFormatterRoundingMode, (CFTypeRef)[_attributes objectForKey:(id)kCFNumberFormatterRoundingMode]);
    }
    if ([_attributes objectForKey:(id)kCFNumberFormatterRoundingIncrement])
    {
        CFNumberFormatterSetProperty(_formatter, kCFNumberFormatterRoundingIncrement, (CFTypeRef)[_attributes objectForKey:(id)kCFNumberFormatterRoundingIncrement]);
    }
    if ([_attributes objectForKey:(id)kCFNumberFormatterFormatWidth])
    {
        CFNumberFormatterSetProperty(_formatter, kCFNumberFormatterFormatWidth, (CFTypeRef)[_attributes objectForKey:(id)kCFNumberFormatterFormatWidth]);
    }
    if ([_attributes objectForKey:(id)kCFNumberFormatterPaddingPosition])
    {
        CFNumberFormatterSetProperty(_formatter, kCFNumberFormatterPaddingPosition, (CFTypeRef)[_attributes objectForKey:(id)kCFNumberFormatterPaddingPosition]);
    }
    if ([_attributes objectForKey:(id)kCFNumberFormatterPaddingCharacter])
    {
        CFNumberFormatterSetProperty(_formatter, kCFNumberFormatterPaddingCharacter, (CFTypeRef)[_attributes objectForKey:(id)kCFNumberFormatterPaddingCharacter]);
    }
    if ([_attributes objectForKey:(id)kCFNumberFormatterDefaultFormat])
    {
        CFNumberFormatterSetProperty(_formatter, kCFNumberFormatterDefaultFormat, (CFTypeRef)[_attributes objectForKey:(id)kCFNumberFormatterDefaultFormat]);
    }
    if ([_attributes objectForKey:(id)kCFNumberFormatterMultiplier])
    {
        CFNumberFormatterSetProperty(_formatter, kCFNumberFormatterMultiplier, (CFTypeRef)[_attributes objectForKey:(id)kCFNumberFormatterMultiplier]);
    }
    if ([_attributes objectForKey:(id)kCFNumberFormatterPositivePrefix])
    {
        CFNumberFormatterSetProperty(_formatter, kCFNumberFormatterPositivePrefix, (CFTypeRef)[_attributes objectForKey:(id)kCFNumberFormatterPositivePrefix]);
    }
    if ([_attributes objectForKey:(id)kCFNumberFormatterPositiveSuffix])
    {
        CFNumberFormatterSetProperty(_formatter, kCFNumberFormatterPositiveSuffix, (CFTypeRef)[_attributes objectForKey:(id)kCFNumberFormatterPositiveSuffix]);
    }
    if ([_attributes objectForKey:(id)kCFNumberFormatterNegativePrefix])
    {
        CFNumberFormatterSetProperty(_formatter, kCFNumberFormatterNegativePrefix, (CFTypeRef)[_attributes objectForKey:(id)kCFNumberFormatterNegativePrefix]);
    }
    if ([_attributes objectForKey:(id)kCFNumberFormatterNegativeSuffix])
    {
        CFNumberFormatterSetProperty(_formatter, kCFNumberFormatterNegativeSuffix, (CFTypeRef)[_attributes objectForKey:(id)kCFNumberFormatterNegativeSuffix]);
    }
    if ([_attributes objectForKey:(id)kCFNumberFormatterPerMillSymbol])
    {
        CFNumberFormatterSetProperty(_formatter, kCFNumberFormatterPerMillSymbol, (CFTypeRef)[_attributes objectForKey:(id)kCFNumberFormatterPerMillSymbol]);
    }
    if ([_attributes objectForKey:(id)kCFNumberFormatterInternationalCurrencySymbol])
    {
        CFNumberFormatterSetProperty(_formatter, kCFNumberFormatterInternationalCurrencySymbol, (CFTypeRef)[_attributes objectForKey:(id)kCFNumberFormatterInternationalCurrencySymbol]);
    }
    if ([_attributes objectForKey:(id)kCFNumberFormatterCurrencyGroupingSeparator])
    {
        CFNumberFormatterSetProperty(_formatter, kCFNumberFormatterCurrencyGroupingSeparator, (CFTypeRef)[_attributes objectForKey:(id)kCFNumberFormatterCurrencyGroupingSeparator]);
    }
    if ([_attributes objectForKey:(id)kCFNumberFormatterIsLenient])
    {
        CFNumberFormatterSetProperty(_formatter, kCFNumberFormatterIsLenient, (CFTypeRef)[_attributes objectForKey:(id)kCFNumberFormatterIsLenient]);
    }
    if ([_attributes objectForKey:(id)kCFNumberFormatterUseSignificantDigits])
    {
        CFNumberFormatterSetProperty(_formatter, kCFNumberFormatterUseSignificantDigits, (CFTypeRef)[_attributes objectForKey:(id)kCFNumberFormatterUseSignificantDigits]);
    }
    if ([_attributes objectForKey:(id)kCFNumberFormatterMinSignificantDigits])
    {
        CFNumberFormatterSetProperty(_formatter, kCFNumberFormatterMinSignificantDigits, (CFTypeRef)[_attributes objectForKey:(id)kCFNumberFormatterMinSignificantDigits]);
    }
    if ([_attributes objectForKey:(id)kCFNumberFormatterMaxSignificantDigits])
    {
        CFNumberFormatterSetProperty(_formatter, kCFNumberFormatterMaxSignificantDigits, (CFTypeRef)[_attributes objectForKey:(id)kCFNumberFormatterMaxSignificantDigits]);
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


@end
