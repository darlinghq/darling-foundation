//
//  NSByteCountFormatter.m
//  Foundation
//
//  Copyright (c) 2014 Apportable. All rights reserved.
//

#import <Foundation/NSByteCountFormatter.h>
#import <Foundation/NSNumberFormatter.h>
#import "NSObjectInternal.h"
#import <Foundation/NSLocale.h>
#import <Foundation/NSException.h>
#include <math.h>

static NSArray *_NSByteCountFormatterUnits;

static NSString *formatNumber(NSNumber *number, NSUInteger fractionDigits, BOOL zeroPads)
{
    NSNumberFormatter *formatter = [[NSNumberFormatter alloc] init];
    [formatter setLocale:[NSLocale currentLocale]];
    [formatter setNumberStyle:NSNumberFormatterDecimalStyle];
    [formatter setUsesGroupingSeparator:YES];
    [formatter setMaximumFractionDigits:fractionDigits];
    [formatter setMinimumFractionDigits:zeroPads ? fractionDigits : 0];
    NSString *string = [formatter stringFromNumber:number];
    [formatter release];
    return string;
}

static NSString *unitName(NSUInteger unit, double magnitude)
{
    // GUESS: exactly one byte is singular.
    if (unit == 0 && magnitude == 1)
    {
        return @"byte";
    }
    return [_NSByteCountFormatterUnits objectAtIndex:unit];
}

static double roundedValue(double value, NSUInteger digits)
{
    return rint(value * pow(10, digits)) / pow(10, digits);
}

// The number of fraction digits for a value expressed in the unit with this index.
static NSUInteger fractionDigitsForValue(NSUInteger unit, double magnitude, BOOL adaptive)
{
    if (unit == 0 || magnitude == 0)
    {
        return 0;
    }

    // Enough for three significant digits.
    NSInteger significant = 2 - (NSInteger)floor(log10(magnitude));
    if (significant < 0)
    {
        significant = 0;
    }
    if (!adaptive)
    {
        return significant;
    }

    NSUInteger digits = unit == 1 ? 0 : (unit == 2 ? 1 : 2);
    // GUESS: a value too small for the adaptive digits (a large unit that
    // allowedUnits forces) keeps three significant digits instead of showing 0.
    if (rint(magnitude * pow(10, digits)) == 0)
    {
        return significant;
    }
    return digits;
}

// The digits are those of the number as shown: 9.999 is shown as 10.0, not 10.00.
static NSUInteger fractionDigitsFor(NSUInteger unit, double magnitude, BOOL adaptive)
{
    NSUInteger digits = fractionDigitsForValue(unit, magnitude, adaptive);
    return fractionDigitsForValue(unit, roundedValue(magnitude, digits), adaptive);
}

@implementation NSByteCountFormatter

// The i386 runtime does not synthesize properties by itself.
@synthesize allowedUnits = _allowedUnits;
@synthesize allowsNonnumericFormatting = _allowsNonnumericFormatting;
@synthesize includesUnit = _includesUnit;
@synthesize includesCount = _includesCount;
@synthesize includesActualByteCount = _includesActualByteCount;
@synthesize adaptive = _adaptive;
@synthesize zeroPadsFractionDigits = _zeroPadsFractionDigits;
@synthesize formattingContext = _formattingContext;

// The instance variable is narrower than the property type, so @synthesize cannot use it.
- (NSByteCountFormatterCountStyle)countStyle
{
    return _countStyle;
}

- (void)setCountStyle:(NSByteCountFormatterCountStyle)countStyle
{
    _countStyle = countStyle;
}

+ (void)initialize
{
    if ([self class] == [NSByteCountFormatter class])
    {
        _NSByteCountFormatterUnits = [[NSArray alloc] initWithObjects:@"bytes", @"KB", @"MB", @"GB", @"TB", @"PB", @"EB", @"ZB", @"YB", nil];
    }
}

+ (NSString *)stringFromByteCount:(long long)byteCount countStyle:(NSByteCountFormatterCountStyle)style
{
    NSByteCountFormatter *formatter = [[NSByteCountFormatter alloc] init];
    formatter->_countStyle = style;

    NSString *string = [formatter stringFromByteCount:byteCount];

    [formatter release];

    return string;
}

+ (NSString *)stringFromMeasurement:(NSMeasurement<NSUnitInformationStorage *> *)measurement countStyle:(NSByteCountFormatterCountStyle)style
{
    NSByteCountFormatter *formatter = [[[NSByteCountFormatter alloc] init] autorelease];
    formatter->_countStyle = style;

    return [formatter stringFromMeasurement:measurement];
}

- (NSByteCountFormatter *)init
{
    self = [super init];

    if (self)
    {
        _adaptive = YES;
        _allowsNonnumericFormatting = YES;
        _includesUnit = YES;
        _includesCount = YES;
    }

    return self;
}

- (id)copyWithZone:(NSZone *)zone
{
    NSByteCountFormatter *copy = [[NSByteCountFormatter allocWithZone:zone] init];

    copy->_allowedUnits = _allowedUnits;
    copy->_countStyle = _countStyle;
    copy->_allowsNonnumericFormatting = _allowsNonnumericFormatting;
    copy->_includesUnit = _includesUnit;
    copy->_includesCount = _includesCount;
    copy->_includesActualByteCount = _includesActualByteCount;
    copy->_adaptive = _adaptive;
    copy->_zeroPadsFractionDigits = _zeroPadsFractionDigits;
    copy->_formattingContext = _formattingContext;

    return copy;
}

- (id)initWithCoder:(NSCoder *)coder
{
#warning TODO coder
    return self;
}

- (void)encodeWithCoder:(NSCoder *)aCoder
{
#warning TODO coder
    return;
}

// This property must be defined by hand as the type of the ivar does
// not match the declared type in the getter and setter.
- (NSByteCountFormatterCountStyle)countStyle
{
    return _countStyle;
}

- (void)setCountStyle:(NSByteCountFormatterCountStyle)countStyle
{
    _countStyle = countStyle;
}

- (BOOL)isPartialStringValid:(NSString **)partialStringPtr proposedSelectedRange:(NSRangePointer)proposedSelRangePtr
              originalString:(NSString *)origString originalSelectedRange:(NSRange)origSelRange errorDescription:(NSString **)error
{
    return NO;
}

- (BOOL)getObjectValue:(out id *)obj forString:(NSString *)string errorDescription:(out NSString **)error
{
    return NO;
}

- (BOOL)_allowsUnit:(NSUInteger)unit
{
    NSUInteger units = _allowedUnits & NSByteCountFormatterUseAll;
    // GUESS: a mask without any known unit is the default.
    if (units == NSByteCountFormatterUseDefault)
    {
        return YES;
    }
    // The units after ZB share NSByteCountFormatterUseYBOrHigher.
    return (units & (unit < 8 ? 1UL << unit : NSByteCountFormatterUseYBOrHigher)) != 0;
}

// The only formatting path. exactCount is the byte count as bytes has it, but
// without the rounding of a double.
#warning TODO localization
- (NSString *)_stringFromBytes:(double)bytes exactCount:(NSNumber *)exactCount
{
    // The includesUnit page wins over allowsNonnumericFormatting's "ignoring all other flags" for zero.
    if (!_includesUnit && !_includesCount)
    {
        return @"";
    }

    if (bytes == 0 && _allowsNonnumericFormatting)
    {
        NSString *zero = _formattingContext == NSFormattingContextMiddleOfSentence ? @"zero" : @"Zero";
        // GUESS: UseAll, which has the bytes bit, counts as the default.
        BOOL useBytes = _allowedUnits != NSByteCountFormatterUseAll && (_allowedUnits & NSByteCountFormatterUseBytes);
        return [zero stringByAppendingString:useBytes ? @" bytes" : @" KB"];
    }

    double base = 1000;
    if (_countStyle == NSByteCountFormatterCountStyleBinary || _countStyle == NSByteCountFormatterCountStyleMemory)
    {
        base = 1024;
    }

    // GUESS: the largest allowed unit that the value reaches, or the smallest
    // allowed one. A negative count is formatted like the positive one.
    double size = fabs(bytes);
    NSUInteger unitCount = [_NSByteCountFormatterUnits count];
    NSUInteger unit = unitCount;
    NSUInteger next = unitCount;
    for (NSUInteger i = 0; i < unitCount; i++)
    {
        if (![self _allowsUnit:i])
        {
            continue;
        }
        if (unit != unitCount && size < pow(base, i))
        {
            next = i;
            break;
        }
        unit = i;
    }

    double magnitude = size / pow(base, unit);
    NSUInteger digits = fractionDigitsFor(unit, magnitude, _adaptive);
    // GUESS: a value that rounds up to the next allowed unit is shown in it.
    if (next != unitCount && roundedValue(magnitude, digits) * pow(base, unit) >= pow(base, next))
    {
        unit = next;
        magnitude = size / pow(base, unit);
        digits = fractionDigitsFor(unit, magnitude, _adaptive);
    }

    NSString *string = nil;
    if (_includesCount)
    {
        NSNumber *count = unit == 0 ? exactCount : [NSNumber numberWithDouble:bytes < 0 ? -magnitude : magnitude];
        string = formatNumber(count, digits, _zeroPadsFractionDigits);
    }
    if (_includesUnit)
    {
        NSString *name = unitName(unit, magnitude);
        string = _includesCount ? [NSString stringWithFormat:@"%@ %@", string, name] : name;
    }
    // GUESS: every unit but bytes hides the exact count, even when it is exact
    // (3000 gives "3 KB (3,000 bytes)"). The page does not say which that is:
    // "This will happen only if needed, that is, the first part is already not
    // showing the exact byte count."
    if (_includesActualByteCount && _includesCount && _includesUnit && unit != 0)
    {
        string = [NSString stringWithFormat:@"%@ (%@ %@)", string, formatNumber(exactCount, 0, NO), unitName(0, size)];
    }
    return string;
}

- (NSString *)stringFromByteCount:(long long)byteCount
{
    return [self _stringFromBytes:(double)byteCount exactCount:[NSNumber numberWithLongLong:byteCount]];
}

// Also behind -stringForObjectValue:, which has no availability restriction.
- (NSString *)_stringFromMeasurement:(NSMeasurement *)measurement
{
    // GUESS: the docs do not name the exception; this is the one NSMeasurement
    // raises for a unit of another dimension.
    if (![[measurement unit] isKindOfClass:[NSUnitInformationStorage class]])
    {
        [NSException raise:NSInvalidArgumentException
                    format:@"A measurement in %@ is not an amount of information", [[measurement unit] symbol]];
    }

    double bytes = [[measurement measurementByConvertingToUnit:[NSUnitInformationStorage bytes]] doubleValue];
    // GUESS: NaN and infinity are no byte count, so they raise like a wrong unit.
    if (!isfinite(bytes))
    {
        [NSException raise:NSInvalidArgumentException format:@"A measurement is not a finite number"];
    }

    // GUESS: a fraction of a byte is rounded to the nearest byte. Adding zero
    // turns -0.0 into 0.0.
    bytes = round(bytes) + 0.0;
    return [self _stringFromBytes:bytes exactCount:[NSNumber numberWithDouble:bytes]];
}

- (NSString *)stringFromMeasurement:(NSMeasurement<NSUnitInformationStorage *> *)measurement
{
    return [self _stringFromMeasurement:measurement];
}

- (NSString *)stringForObjectValue:(id)obj
{
    if ([obj isNSNumber__])
    {
        long long byteCount = [obj longLongValue];
        return [self stringFromByteCount:byteCount];
    }
    else if ([obj isKindOfClass:[NSMeasurement class]])
    {
        return [self _stringFromMeasurement:obj];
    }
    else
    {
        return nil;
    }
}

@end

// Private (Darling): the localized description of a file size, such as
// "12 KB", as NSByteCountFormatterCountStyleFile gives it. Only the defaults
// of the other parameters are known (a maximum displayed value of 0 and no
// options, which is how WebKit calls it); other values are treated like them.
NSString *NSLocalizedFileSizeDescription(uint64_t size, uint64_t maximumDisplayedValue, uint64_t options)
{
    long long byteCount = size > (uint64_t)LLONG_MAX ? LLONG_MAX : (long long)size;

    return [NSByteCountFormatter stringFromByteCount:byteCount countStyle:NSByteCountFormatterCountStyleFile];
}
