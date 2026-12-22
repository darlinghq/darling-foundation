#import <Foundation/NSMeasurementFormatter.h>
#import <Foundation/NSCoder.h>
#import <Foundation/NSData.h>
#import <Foundation/NSLocale.h>
#import <Foundation/NSMeasurement.h>
#import <Foundation/NSNumberFormatter.h>
#import <Foundation/NSString.h>
#import <Foundation/NSUnit.h>
#import <Foundation/NSUnitConverter.h>
#import <Foundation/NSValue.h>
#include <objc/runtime.h>
#include <unicode/uameasureformat.h>
#include <unicode/unum.h>
#import "NSMeasurementFormatterRules.h"

// A number formatter in decimal style, which is what a measurement formatter starts with.
static NSNumberFormatter *newDefaultNumberFormatter(void)
{
    NSNumberFormatter *formatter = [[NSNumberFormatter alloc] init];
    [formatter setNumberStyle:NSNumberFormatterDecimalStyle];
    return formatter;
}

static NSUnit *unitAtIndex(NSUInteger i)
{
    Class dimension = objc_getClass(NSMFUnits[i].className);
    return [dimension performSelector:sel_registerName(NSMFUnits[i].name)];
}

// The index in NSMFUnits of a predefined unit, or NSNotFound.
static NSUInteger indexOfUnit(NSUnit *unit)
{
    for (NSUInteger i = 0; i < NSMF_UNIT_COUNT; i++)
    {
        if ([unit isKindOfClass:objc_getClass(NSMFUnits[i].className)] && [unit isEqual:unitAtIndex(i)])
        {
            return i;
        }
    }
    return NSNotFound;
}

// The first row for an ICU unit, or NSNotFound.
static NSUInteger indexOfMeasureUnit(UAMeasureUnit measureUnit)
{
    for (NSUInteger i = 0; i < NSMF_UNIT_COUNT; i++)
    {
        if (NSMFUnits[i].unit == measureUnit)
        {
            return i;
        }
    }
    return NSNotFound;
}

// Runs an ICU function that writes a string, again with a larger buffer if the first is too small.
#define ICU_STRING(result, call) \
    do \
    { \
        int32_t capacity = 128, length = 0; \
        UErrorCode status; \
        NSMutableData *data; \
        do \
        { \
            data = [NSMutableData dataWithLength:capacity * sizeof(UChar)]; \
            UChar *buffer = [data mutableBytes]; \
            status = U_ZERO_ERROR; \
            length = (call); \
            capacity = length + 1; \
        } while (status == U_BUFFER_OVERFLOW_ERROR); \
        result = U_SUCCESS(status) ? [NSString stringWithCharacters:[data bytes] length:length] : nil; \
    } while (0)

@implementation NSMeasurementFormatter

+ (BOOL)supportsSecureCoding
{
    return YES;
}

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        _unitStyle = NSFormattingUnitStyleMedium;
        _locale = [[NSLocale currentLocale] copy];
        _numberFormatter = newDefaultNumberFormatter();
        _usesDefaultNumberFormatter = YES;
    }
    return self;
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
    self = [self init];
    if (self != nil)
    {
        _unitOptions = [coder decodeIntegerForKey:@"NS.unitOptions"];
        _unitStyle = [coder decodeIntegerForKey:@"NS.unitStyle"];
        BOOL isDefault = [coder decodeBoolForKey:@"NS.usesDefaultNumberFormatter"];
        NSNumberFormatter *numberFormatter = [coder decodeObjectOfClass:[NSNumberFormatter class] forKey:@"NS.numberFormatter"];
        // NSNumberFormatter restores nothing from a keyed archive yet (darling-foundation#407),
        // which would leave the default formatter without its style.
        if (numberFormatter != nil && !(isDefault && [numberFormatter numberStyle] == NSNumberFormatterNoStyle))
        {
            [_numberFormatter release];
            _numberFormatter = [numberFormatter copy];
            _usesDefaultNumberFormatter = isDefault;
        }
        NSLocale *locale = [coder decodeObjectOfClass:[NSLocale class] forKey:@"NS.locale"];
        [self setLocale:locale];
    }
    return self;
}

// The keys are Darling's own: the archive is not meant to be read by macOS.
- (void)encodeWithCoder:(NSCoder *)coder
{
    [coder encodeInteger:_unitOptions forKey:@"NS.unitOptions"];
    [coder encodeInteger:_unitStyle forKey:@"NS.unitStyle"];
    [coder encodeObject:_locale forKey:@"NS.locale"];
    // A secure archive raises on a class without secure coding, which NSNumberFormatter still is.
    // The formatter is then left out, and decoding gives the default one.
    Class numberFormatterClass = [_numberFormatter class];
    if (![coder requiresSecureCoding]
        || ([_numberFormatter conformsToProtocol:@protocol(NSSecureCoding)]
            && [(id)numberFormatterClass supportsSecureCoding]))
    {
        [coder encodeObject:_numberFormatter forKey:@"NS.numberFormatter"];
    }
    [coder encodeBool:_usesDefaultNumberFormatter forKey:@"NS.usesDefaultNumberFormatter"];
}

- (void)dealloc
{
    [_locale release];
    [_numberFormatter release];
    [super dealloc];
}

- (NSLocale *)locale
{
    return _locale;
}

- (void)setLocale:(NSLocale *)locale
{
    NSLocale *old = _locale;
    _locale = [locale ?: [NSLocale currentLocale] copy];
    [old release];
    // Numbers follow the formatter's locale until the caller supplies a number formatter.
    if (_usesDefaultNumberFormatter)
    {
        [_numberFormatter setLocale:_locale];
    }
}

- (NSNumberFormatter *)numberFormatter
{
    return _numberFormatter;
}

- (void)setNumberFormatter:(NSNumberFormatter *)numberFormatter
{
    NSNumberFormatter *old = _numberFormatter;
    _numberFormatter = numberFormatter != nil ? [numberFormatter copy] : newDefaultNumberFormatter();
    _usesDefaultNumberFormatter = numberFormatter == nil;
    if (_usesDefaultNumberFormatter)
    {
        [_numberFormatter setLocale:_locale];
    }
    [old release];
}

- (id)copyWithZone:(NSZone *)zone
{
    NSMeasurementFormatter *copy = [[[self class] allocWithZone:zone] init];
    copy->_unitOptions = _unitOptions;
    copy->_unitStyle = _unitStyle;
    [copy setLocale:_locale];
    // Not through the setter: a copy of the default formatter is still the default one.
    [copy->_numberFormatter release];
    copy->_numberFormatter = [_numberFormatter copy];
    copy->_usesDefaultNumberFormatter = _usesDefaultNumberFormatter;
    return copy;
}

// Converts to the unit the locale prefers for this dimension, if CLDR names one that NSUnit has,
// and sets `row` to that unit's entry in NSMFUnits.
- (NSMeasurement *)_measurementInPreferredUnit:(NSMeasurement *)measurement row:(NSUInteger *)row
{
    for (NSUInteger i = 0; i < NSMF_CATEGORY_COUNT; i++)
    {
        const NSMFCategory *category = &NSMFCategories[i];
        Class dimension = objc_getClass(category->className);
        if (![[measurement unit] isKindOfClass:dimension])
        {
            continue;
        }
        // A subclass with a base unit of its own cannot be converted.
        if (![measurement canBeConvertedToUnit:[dimension baseUnit]])
        {
            break;
        }
        NSUInteger provided = indexOfUnit([measurement unit]);
        double unitSize = [[(NSDimension *)[measurement unit] converter] baseUnitValueFromValue:1.0];
        UAMeasureUnit preferred;
        if (!NSMFPreferredUnit(category, [[_locale localeIdentifier] UTF8String],
                               provided != NSNotFound ? (long)NSMFUnits[provided].unit : -1, unitSize, &preferred))
        {
            break;
        }
        NSUInteger found = indexOfMeasureUnit(preferred);
        if (found == NSNotFound)
        {
            break;
        }
        *row = found;
        return [measurement measurementByConvertingToUnit:unitAtIndex(found)];
    }
    return measurement;
}

- (NSMeasurement *)_measurementInNaturalUnit:(NSMeasurement *)measurement row:(NSUInteger *)row
{
    if (*row == NSNotFound)
    {
        return measurement;
    }
    Class dimension = objc_getClass(NSMFUnits[*row].className);
    double baseValue = [[measurement measurementByConvertingToUnit:[dimension baseUnit]] doubleValue];
    UAMeasureUnit natural = NSMFNaturalUnit(NSMFUnits[*row].unit, baseValue);
    if (natural == NSMFUnits[*row].unit)
    {
        return measurement;
    }
    *row = indexOfMeasureUnit(natural);
    return [measurement measurementByConvertingToUnit:unitAtIndex(*row)];
}

// An ICU number format that shows the digits the number formatter shows, from which the measure
// format picks the plural form.
- (UNumberFormat *)_newPluralNumberFormat
{
    UErrorCode status = U_ZERO_ERROR;
    UNumberFormat *format = unum_open(UNUM_DECIMAL, NULL, 0, [[_locale localeIdentifier] UTF8String], NULL, &status);
    if (U_FAILURE(status))
    {
        return NULL;
    }
    unum_setAttribute(format, UNUM_MIN_FRACTION_DIGITS, (int32_t)[_numberFormatter minimumFractionDigits]);
    unum_setAttribute(format, UNUM_MAX_FRACTION_DIGITS, (int32_t)[_numberFormatter maximumFractionDigits]);
    unum_setAttribute(format, UNUM_ROUNDING_MODE, (int32_t)[_numberFormatter roundingMode]);
    if ([_numberFormatter usesSignificantDigits])
    {
        unum_setAttribute(format, UNUM_SIGNIFICANT_DIGITS_USED, 1);
        unum_setAttribute(format, UNUM_MIN_SIGNIFICANT_DIGITS, (int32_t)[_numberFormatter minimumSignificantDigits]);
        unum_setAttribute(format, UNUM_MAX_SIGNIFICANT_DIGITS, (int32_t)[_numberFormatter maximumSignificantDigits]);
    }
    return format;
}

- (NSString *)stringFromMeasurement:(NSMeasurement *)measurement
{
    if (measurement == nil)
    {
        return nil;
    }
    // The row of NSMFUnits to format with; a preferred unit keeps its own, such as food calories.
    NSUInteger index = NSNotFound;
    if (!(_unitOptions & NSMeasurementFormatterUnitOptionsProvidedUnit))
    {
        measurement = [self _measurementInPreferredUnit:measurement row:&index];
    }
    if (index == NSNotFound)
    {
        index = indexOfUnit([measurement unit]);
    }
    if (_unitOptions & NSMeasurementFormatterUnitOptionsNaturalScale)
    {
        measurement = [self _measurementInNaturalUnit:measurement row:&index];
    }
    double value = [measurement doubleValue];
    NSString *number = [_numberFormatter stringFromNumber:[NSNumber numberWithDouble:value]];
    if (number == nil)
    {
        return nil;
    }
    if (index == NSNotFound)
    {
        return [NSString stringWithFormat:@"%@ %@", number, [[measurement unit] symbol]];
    }

    UAMeasureUnit measureUnit = NSMFUnits[index].unit;
    if ((_unitOptions & NSMeasurementFormatterUnitOptionsTemperatureWithoutUnit)
        && (measureUnit == UAMEASUNIT_TEMPERATURE_CELSIUS || measureUnit == UAMEASUNIT_TEMPERATURE_FAHRENHEIT))
    {
        measureUnit = UAMEASUNIT_TEMPERATURE_GENERIC;
    }

    UNumberFormat *numberFormat = [self _newPluralNumberFormat];
    if (numberFormat == NULL)
    {
        return nil;
    }
    // The integer field of the number, alone and in the measure, locates the number in the latter:
    // a pattern may have other digits before it, as "100 km" in some consumption patterns.
    UFieldPosition numberPosition = {UNUM_INTEGER_FIELD, 0, 0}, position = {UNUM_INTEGER_FIELD, 0, 0};
    NSString *icuNumber;
    ICU_STRING(icuNumber, unum_formatDouble(numberFormat, value, buffer, capacity, &numberPosition, &status));
    UErrorCode openStatus = U_ZERO_ERROR;
    // adopts numberFormat
    UAMeasureFormat *format = uameasfmt_open([[_locale localeIdentifier] UTF8String], NSMFWidth(_unitStyle),
                                             numberFormat, &openStatus);
    if (U_FAILURE(openStatus))
    {
        return nil;
    }
    NSString *string;
    ICU_STRING(string, uameasfmt_formatGetPosition(format, value, measureUnit, buffer, capacity, &position, &status));
    uameasfmt_close(format);

    // The number is shown as the number formatter writes it. Some plural forms have no number.
    int32_t start = position.beginIndex - numberPosition.beginIndex;
    if (position.endIndex > position.beginIndex && start >= 0 && start + [icuNumber length] <= [string length])
    {
        NSRange range = NSMakeRange(start, [icuNumber length]);
        if ([[string substringWithRange:range] isEqualToString:icuNumber])
        {
            return [string stringByReplacingCharactersInRange:range withString:number];
        }
    }
    return string;
}

- (NSString *)stringFromUnit:(NSUnit *)unit
{
    if (unit == nil)
    {
        return nil;
    }
    NSUInteger index = indexOfUnit(unit);
    if (index == NSNotFound)
    {
        return [unit symbol];
    }
    UErrorCode openStatus = U_ZERO_ERROR;
    UAMeasureFormat *format = uameasfmt_open([[_locale localeIdentifier] UTF8String], NSMFWidth(_unitStyle),
                                             NULL, &openStatus);
    if (U_FAILURE(openStatus))
    {
        return nil;
    }
    NSString *name;
    ICU_STRING(name, uameasfmt_getUnitName(format, NSMFUnits[index].unit, buffer, capacity, &status));
    uameasfmt_close(format);
    return name;
}

- (NSString *)stringForObjectValue:(id)obj
{
    return [obj isKindOfClass:[NSMeasurement class]] ? [self stringFromMeasurement:obj] : nil;
}

@end
