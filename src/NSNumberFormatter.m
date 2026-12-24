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
    if (num == nil)
    {
        return nil;
    }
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
        if (_attributes == nil)
        {
            [self release];
            return nil;
        }
        [self setAllowsFloats:YES];
        NSNumberFormatterBehavior behavior = defaultBehavior == NSNumberFormatterBehaviorDefault ? NSNumberFormatterBehavior10_4 : defaultBehavior;
        [self setFormatterBehavior:behavior];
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
    NSNumberFormatter *formatter = [[[self class] allocWithZone:zone] init];
    if (formatter == nil)
    {
        return nil;
    }
    NSMutableDictionary *copied = [_attributes mutableCopyWithZone:zone];
    if (copied == nil)
    {
        [formatter release];
        return nil;
    }
    [formatter->_attributes release];
    formatter->_attributes = copied;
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
    if (_formatter == NULL) {
        return nil;
    }
    return [(NSString *)CFNumberFormatterCreateStringWithNumber(kCFAllocatorDefault, _formatter, (CFNumberRef)number) autorelease];
}

- (NSNumber *)numberFromString:(NSString *)string
{
    if (string == nil) {
        return nil;
    }
    [self _regenerateFormatter];
    if (_formatter == NULL) {
        return nil;
    }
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

- (void)_setCopiedObject:(id)value forKey:(id)key
{
    if (value != nil)
    {
        id copied = [value copy];
        if (copied == nil)
        {
            return;
        }
        [_attributes setObject:copied forKeyedSubscript:key];
        [copied release];
    }
    else
    {
        [_attributes removeObjectForKey:key];
    }
}

- (NSNumber *)minimum
{
    return [_attributes objectForKey:@"minimum"];
}

- (void)setMinimum:(NSNumber *)number
{
    [self _setCopiedObject:number forKey:@"minimum"];
}

- (NSNumber *)maximum
{
    return [_attributes objectForKey:@"maximum"];
}

- (void)setMaximum:(NSNumber *)number
{
    [self _setCopiedObject:number forKey:@"maximum"];
}

- (NSNumberFormatterStyle)numberStyle
{
    [self _regenerateFormatter];
    if (_formatter == NULL)
    {
        return (NSNumberFormatterStyle)[[_attributes objectForKey:@"style"] unsignedIntegerValue];
    }
    return (NSNumberFormatterStyle)CFNumberFormatterGetStyle(_formatter);
}

- (void)setNumberStyle:(NSNumberFormatterStyle)style
{
    NSNumber *existing = [_attributes objectForKey:@"style"];
    BOOL hasFormats = [_attributes objectForKey:@"positiveFormat"] != nil ||
                      [_attributes objectForKey:@"zeroFormat"] != nil ||
                      [_attributes objectForKey:@"negativeFormat"] != nil;
    if (existing != nil && [existing unsignedIntegerValue] == style && !hasFormats)
    {
        return;
    }
    [_attributes setObject:[NSNumber numberWithUnsignedInteger:style] forKeyedSubscript:@"style"];
    if (hasFormats)
    {
        [_attributes removeObjectForKey:@"positiveFormat"];
        [_attributes removeObjectForKey:@"zeroFormat"];
        [_attributes removeObjectForKey:@"negativeFormat"];
    }
    [self _reset];
}

- (NSLocale *)locale
{
    [self _regenerateFormatter];
    if (_formatter == NULL)
    {
        return [_attributes objectForKey:@"locale"] ?: [NSLocale currentLocale];
    }
    return (NSLocale *)CFNumberFormatterGetLocale(_formatter);
}

- (void)setLocale:(NSLocale *)locale
{
    NSLocale *existing = [_attributes objectForKey:@"locale"];
    if (locale == nil)
    {
        if (existing == nil)
        {
            if (_formatter == NULL || [(NSLocale *)CFNumberFormatterGetLocale(_formatter) isEqual:[NSLocale currentLocale]])
            {
                return;
            }
        }
        [_attributes removeObjectForKey:@"locale"];
        [self _reset];
        return;
    }
    if (existing == locale || [existing isEqual:locale])
    {
        return;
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
    return [[_attributes objectForKey:@"formatterBehavior"] unsignedIntegerValue];
}

- (void)setFormatterBehavior:(NSNumberFormatterBehavior)behavior
{
    NSNumber *existing = [_attributes objectForKey:@"formatterBehavior"];
    if (existing != nil && [existing unsignedIntegerValue] == behavior)
    {
        return;
    }
    [_attributes setObject:[NSNumber numberWithUnsignedInteger:behavior] forKeyedSubscript:@"formatterBehavior"];
    [self _clearFormatter];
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
    [self _setCopiedObject:newAttributes forKey:@"textAttributesForNegativeValues"];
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
    NSString *baseFormat = (NSString *)CFNumberFormatterGetFormat(_formatter);
    return baseFormat != nil ? [patternSegments(baseFormat) objectAtIndex:0] : nil;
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
    [self _setCopiedObject:newAttributes forKey:@"textAttributesForPositiveValues"];
}

- (BOOL)allowsFloats
{
    return [[_attributes objectForKey:@"allowsFloats"] boolValue];
}

- (void)setAllowsFloats:(BOOL)flag
{
    [_attributes setObject:[NSNumber numberWithBool:flag] forKeyedSubscript:@"allowsFloats"];
}


- (BOOL)_boolProperty:(CFStringRef)prop
{
    [self _regenerateFormatter];
    if (_formatter == NULL)
    {
        return [[_attributes objectForKey:(id)prop] boolValue];
    }
    CFTypeRef val = CFNumberFormatterCopyProperty(_formatter, prop);
    if (val == NULL)
    {
        return NO;
    }
    BOOL result = [(NSNumber *)val boolValue];
    CFRelease(val);
    return result;
}

- (void)_setProperty:(CFStringRef)prop boolValue:(BOOL)val
{
    BOOL norm = (val != NO);
    NSNumber *existing = [_attributes objectForKey:(id)prop];
    if (existing != nil && [existing boolValue] == norm)
    {
        return;
    }
    NSNumber *boxed = [NSNumber numberWithBool:norm];
    [_attributes setObject:boxed forKeyedSubscript:(id)prop];
    if (_formatter != NULL)
    {
        CFNumberFormatterSetProperty(_formatter, prop, (CFTypeRef)boxed);
    }
}

- (NSUInteger)_unsignedIntegerProperty:(CFStringRef)prop
{
    [self _regenerateFormatter];
    if (_formatter == NULL)
    {
        return [[_attributes objectForKey:(id)prop] unsignedIntegerValue];
    }
    CFTypeRef val = CFNumberFormatterCopyProperty(_formatter, prop);
    if (val == NULL)
    {
        return 0;
    }
    NSUInteger result = [(NSNumber *)val unsignedIntegerValue];
    CFRelease(val);
    return result;
}

- (void)_setProperty:(CFStringRef)prop unsignedIntegerValue:(NSUInteger)val
{
    NSNumber *existing = [_attributes objectForKey:(id)prop];
    if (existing != nil && [existing unsignedIntegerValue] == val)
    {
        if (_formatter != NULL)
        {
            // Forward to live CF formatter because ICU couples min/max digit bounds.
            CFNumberFormatterSetProperty(_formatter, prop, (CFTypeRef)existing);
        }
        return;
    }
    NSNumber *boxed = [NSNumber numberWithUnsignedInteger:val];
    [_attributes setObject:boxed forKeyedSubscript:(id)prop];
    if (_formatter != NULL)
    {
        CFNumberFormatterSetProperty(_formatter, prop, (CFTypeRef)boxed);
    }
}

- (id)_objectProperty:(CFStringRef)prop
{
    [self _regenerateFormatter];
    if (_formatter == NULL)
    {
        return [_attributes objectForKey:(id)prop];
    }
    return [(id)CFNumberFormatterCopyProperty(_formatter, prop) autorelease];
}

- (void)_setProperty:(CFStringRef)prop objectValue:(id)val
{
    if (val != nil)
    {
        id existing = [_attributes objectForKey:(id)prop];
        if (existing == val || [existing isEqual:val])
        {
            return;
        }
        id copied = [val copy];
        if (copied == nil)
        {
            return;
        }
        [_attributes setObject:copied forKeyedSubscript:(id)prop];
        if (_formatter != NULL)
        {
            CFNumberFormatterSetProperty(_formatter, prop, (CFTypeRef)copied);
        }
        [copied release];
    }
    else
    {
        if ([_attributes objectForKey:(id)prop] == nil)
        {
            return;
        }
        [_attributes removeObjectForKey:(id)prop];
        [self _clearFormatter];
    }
}

#define GET_BOOL(prop) [self _boolProperty:(prop)]
#define SET_BOOL(prop, val) [self _setProperty:(prop) boolValue:(val)]
#define GET_UNSIGNEDINTEGER(prop) [self _unsignedIntegerProperty:(prop)]
#define SET_UNSIGNEDINTEGER(prop, val) [self _setProperty:(prop) unsignedIntegerValue:(val)]
#define GET_ID(prop) [self _objectProperty:(prop)]
#define SET_ID(prop, val) [self _setProperty:(prop) objectValue:(val)]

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
    NSString *existing = [_attributes objectForKey:(id)kCFNumberFormatterZeroSymbol];
    if (existing == string || [existing isEqual:string])
    {
        return;
    }
    [self _setCopiedObject:string forKey:(id)kCFNumberFormatterZeroSymbol];
    [self _clearFormatter];
}

- (NSDictionary *)textAttributesForZero
{
    return [_attributes objectForKey:@"textAttributesForZero"];
}

- (void)setTextAttributesForZero:(NSDictionary *)newAttributes
{
    [self _setCopiedObject:newAttributes forKey:@"textAttributesForZero"];
}

- (NSString *)nilSymbol
{
    return [_attributes objectForKey:@"nilSymbol"];
}

- (void)setNilSymbol:(NSString *)string
{
    [self _setCopiedObject:string forKey:@"nilSymbol"];
}

- (NSDictionary *)textAttributesForNil
{
    return [_attributes objectForKey:@"textAttributesForNil"];
}

- (void)setTextAttributesForNil:(NSDictionary *)newAttributes
{
    [self _setCopiedObject:newAttributes forKey:@"textAttributesForNil"];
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
    [self _setCopiedObject:newAttributes forKey:@"textAttributesForNotANumber"];
}

- (NSString *)positiveInfinitySymbol
{
    return [_attributes objectForKey:@"positiveInfinitySymbol"];
}

- (void)setPositiveInfinitySymbol:(NSString *)string
{
    [self _setCopiedObject:string forKey:@"positiveInfinitySymbol"];
}

- (NSDictionary *)textAttributesForPositiveInfinity
{
    return [_attributes objectForKey:@"textAttributesForPositiveInfinity"];
}

- (void)setTextAttributesForPositiveInfinity:(NSDictionary *)newAttributes
{
    [self _setCopiedObject:newAttributes forKey:@"textAttributesForPositiveInfinity"];
}


- (NSString *)negativeInfinitySymbol
{
    return [_attributes objectForKey:@"negativeInfinitySymbol"];
}

- (void)setNegativeInfinitySymbol:(NSString *)string
{
    [self _setCopiedObject:string forKey:@"negativeInfinitySymbol"];
}

- (NSDictionary *)textAttributesForNegativeInfinity
{
    return [_attributes objectForKey:@"textAttributesForNegativeInfinity"];
}

- (void)setTextAttributesForNegativeInfinity:(NSDictionary *)newAttributes
{
    [self _setCopiedObject:newAttributes forKey:@"textAttributesForNegativeInfinity"];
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
}

// Pointers because extern const CFStringRef globals are not compile-time constants.
static const CFStringRef * const kCFNumberFormatterProps[] = {
    &kCFNumberFormatterCurrencyCode,
    &kCFNumberFormatterDecimalSeparator,
    &kCFNumberFormatterCurrencyDecimalSeparator,
    &kCFNumberFormatterAlwaysShowDecimalSeparator,
    &kCFNumberFormatterGroupingSeparator,
    &kCFNumberFormatterUseGroupingSeparator,
    &kCFNumberFormatterPercentSymbol,
    &kCFNumberFormatterZeroSymbol,
    &kCFNumberFormatterNaNSymbol,
    &kCFNumberFormatterInfinitySymbol,
    &kCFNumberFormatterMinusSign,
    &kCFNumberFormatterPlusSign,
    &kCFNumberFormatterCurrencySymbol,
    &kCFNumberFormatterExponentSymbol,
    &kCFNumberFormatterMinIntegerDigits,
    &kCFNumberFormatterMaxIntegerDigits,
    &kCFNumberFormatterMinFractionDigits,
    &kCFNumberFormatterMaxFractionDigits,
    &kCFNumberFormatterGroupingSize,
    &kCFNumberFormatterSecondaryGroupingSize,
    &kCFNumberFormatterRoundingMode,
    &kCFNumberFormatterRoundingIncrement,
    &kCFNumberFormatterFormatWidth,
    &kCFNumberFormatterPaddingPosition,
    &kCFNumberFormatterPaddingCharacter,
    &kCFNumberFormatterDefaultFormat,
    &kCFNumberFormatterMultiplier,
    &kCFNumberFormatterPositivePrefix,
    &kCFNumberFormatterPositiveSuffix,
    &kCFNumberFormatterNegativePrefix,
    &kCFNumberFormatterNegativeSuffix,
    &kCFNumberFormatterPerMillSymbol,
    &kCFNumberFormatterInternationalCurrencySymbol,
    &kCFNumberFormatterCurrencyGroupingSeparator,
    &kCFNumberFormatterIsLenient,
    &kCFNumberFormatterUseSignificantDigits,
    &kCFNumberFormatterMinSignificantDigits,
    &kCFNumberFormatterMaxSignificantDigits,
};

- (void)_regenerateFormatter
{
    if (_formatter != NULL)
    {
        return;
    }
    // NOTE: _attributes stores both the creation/parameters AND properties, so a simple iterator wont work
    _formatter = CFNumberFormatterCreate(kCFAllocatorDefault, (CFLocaleRef)[_attributes objectForKey:@"locale"] ?: (CFLocaleRef)[NSLocale currentLocale], (CFNumberFormatterStyle)[[_attributes objectForKey:@"style"] unsignedIntegerValue]);

    if (_formatter == NULL)
    {
        DEBUG_LOG("Number Formatter creation failed.  Are ICU tables built in?");
        return;
    }

    NSString *positive = [_attributes objectForKey:@"positiveFormat"];
    NSString *negative = [_attributes objectForKey:@"negativeFormat"];
    if (positive != nil || negative != nil)
    {
        if (positive == nil)
        {
            NSString *baseFormat = (NSString *)CFNumberFormatterGetFormat(_formatter);
            positive = baseFormat != nil ? [patternSegments(baseFormat) objectAtIndex:0] : nil;
        }
        if (positive != nil)
        {
            NSString *pattern = negative != nil ? [NSString stringWithFormat:@"%@;%@", positive, negative] : positive;
            CFNumberFormatterSetFormat(_formatter, (CFStringRef)pattern);
        }
    }
    NSString *zero = [_attributes objectForKey:@"zeroFormat"];
    if (zero != nil && [_attributes objectForKey:(id)kCFNumberFormatterZeroSymbol] == nil)
    {
        NSString *symbol = literalPattern(zero);
        if (symbol == nil)
        {
            CFNumberFormatterRef zeroFormatter = CFNumberFormatterCreate(kCFAllocatorDefault, CFNumberFormatterGetLocale(_formatter), kCFNumberFormatterNoStyle);
            if (zeroFormatter != NULL)
            {
                CFNumberFormatterSetFormat(zeroFormatter, (CFStringRef)zero);
                symbol = [(NSString *)CFNumberFormatterCreateStringWithNumber(kCFAllocatorDefault, zeroFormatter, (CFNumberRef)[NSNumber numberWithInt:0]) autorelease];
                CFRelease(zeroFormatter);
            }
        }
        if (symbol != nil)
        {
            CFNumberFormatterSetProperty(_formatter, kCFNumberFormatterZeroSymbol, (CFStringRef)symbol);
        }
    }
    for (size_t i = 0; i < sizeof(kCFNumberFormatterProps) / sizeof(kCFNumberFormatterProps[0]); i++)
    {
        CFStringRef key = *kCFNumberFormatterProps[i];
        id value = [_attributes objectForKey:(id)key];
        if (value != nil)
        {
            CFNumberFormatterSetProperty(_formatter, key, (CFTypeRef)value);
        }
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
