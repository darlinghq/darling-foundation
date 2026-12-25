#import <Foundation/NSMeasurementFormatter.h>
#import <Foundation/NSLegacyIvarAccess.h>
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
#include <unicode/uloc.h>
#include <unicode/unum.h>
#import "NSMeasurementFormatterRules.h"

// A number formatter in decimal style, which is what a measurement formatter starts with.
static NSNumberFormatter *newDefaultNumberFormatter(void)
{
    NSNumberFormatter *formatter = [[NSNumberFormatter alloc] init];
    [formatter setNumberStyle:NSNumberFormatterDecimalStyle];
    return formatter;
}

// The predefined unit of a class property, such as NSUnitLength.meters.
static NSUnit *unitNamed(const char *className, const char *name)
{
    return [objc_getClass(className) performSelector:sel_registerName(name)];
}

// The index in NSMFUnits of a predefined unit, or NSNotFound.
static NSUInteger indexOfUnit(NSUnit *unit)
{
    for (NSUInteger i = 0; i < NSMF_UNIT_COUNT; i++)
    {
        if ([unit isKindOfClass:objc_getClass(NSMFUnits[i].className)]
            && [unit isEqual:unitNamed(NSMFUnits[i].className, NSMFUnits[i].name)])
        {
            return i;
        }
    }
    return NSNotFound;
}

// The dimensions for which a unit is chosen or scaled.
static const char *dimensionOfUnit(NSUnit *unit)
{
    static const char *const names[] = {"NSUnitLength", "NSUnitMass", "NSUnitTemperature", "NSUnitSpeed",
        "NSUnitEnergy", "NSUnitFuelEfficiency", "NSUnitVolume", "NSUnitPressure"};
    for (size_t i = 0; i < sizeof(names) / sizeof(names[0]); i++)
    {
        if ([unit isKindOfClass:objc_getClass(names[i])])
        {
            return names[i];
        }
    }
    return NULL;
}

// Converts through the two converters.
// QUIRK: unlike -measurementByConvertingToUnit:, this also converts from a subclass with a base
// unit of its own. Not documented; seen on Mac OS X 10.14.4 (macOS 26.7.3 gives an empty string).
// Test: the "foreign" unit in measurementformatter.m.
static NSMeasurement *convertMeasurement(NSMeasurement *measurement, NSUnit *unit)
{
    double base = [[(NSDimension *)[measurement unit] converter] baseUnitValueFromValue:[measurement doubleValue]];
    double value = [[(NSDimension *)unit converter] valueFromBaseUnitValue:base];
    return [[[NSMeasurement alloc] initWithDoubleValue:value unit:unit] autorelease];
}

// The region of a locale, filled in from the language if the identifier has none.
static void regionOfLocale(NSLocale *locale, char *region, int32_t capacity)
{
    char likely[ULOC_FULLNAME_CAPACITY];
    UErrorCode status = U_ZERO_ERROR;
    uloc_addLikelySubtags([[locale localeIdentifier] UTF8String], likely, sizeof(likely), &status);
    if (U_SUCCESS(status))
    {
        uloc_getCountry(likely, region, capacity, &status);
    }
    if (U_FAILURE(status))
    {
        region[0] = 0;
    }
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

// The i386 runtime does not synthesize these by itself.
NS_EXTRA_SYNTHESIZE_ASSIGN(NSMeasurementFormatter, unitOptions, _unitOptions, NSMeasurementFormatterUnitOptions, unitOptions, setUnitOptions:)
NS_EXTRA_SYNTHESIZE_ASSIGN(NSMeasurementFormatter, unitStyle, _unitStyle, NSFormattingUnitStyle, unitStyle, setUnitStyle:)

+ (BOOL)supportsSecureCoding
{
    return YES;
}

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        NS_EXTRA(NSMeasurementFormatter, self)->_unitStyle = NSFormattingUnitStyleMedium;
        NS_EXTRA(NSMeasurementFormatter, self)->_locale = [[NSLocale currentLocale] copy];
        NS_EXTRA(NSMeasurementFormatter, self)->_numberFormatter = newDefaultNumberFormatter();
        NS_EXTRA(NSMeasurementFormatter, self)->_usesDefaultNumberFormatter = YES;
    }
    return self;
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
    self = [self init];
    if (self != nil)
    {
        NS_EXTRA(NSMeasurementFormatter, self)->_unitOptions = [coder decodeIntegerForKey:@"NS.unitOptions"];
        NS_EXTRA(NSMeasurementFormatter, self)->_unitStyle = [coder decodeIntegerForKey:@"NS.unitStyle"];
        BOOL isDefault = [coder decodeBoolForKey:@"NS.usesDefaultNumberFormatter"];
        NSNumberFormatter *numberFormatter = [coder decodeObjectOfClass:[NSNumberFormatter class] forKey:@"NS.numberFormatter"];
        [self setLocale:[coder decodeObjectOfClass:[NSLocale class] forKey:@"NS.locale"]];
        // NSNumberFormatter restores nothing from a keyed archive yet (darling-foundation#407),
        // which would leave the default formatter without its style.
        if (numberFormatter != nil && !(isDefault && [numberFormatter numberStyle] == NSNumberFormatterNoStyle))
        {
            [NS_EXTRA(NSMeasurementFormatter, self)->_numberFormatter release];
            NS_EXTRA(NSMeasurementFormatter, self)->_numberFormatter = [numberFormatter copy];
            NS_EXTRA(NSMeasurementFormatter, self)->_usesDefaultNumberFormatter = isDefault;
        }
    }
    return self;
}

// The keys are Darling's own: the archive is not meant to be read by macOS.
- (void)encodeWithCoder:(NSCoder *)coder
{
    [coder encodeInteger:NS_EXTRA(NSMeasurementFormatter, self)->_unitOptions forKey:@"NS.unitOptions"];
    [coder encodeInteger:NS_EXTRA(NSMeasurementFormatter, self)->_unitStyle forKey:@"NS.unitStyle"];
    [coder encodeObject:NS_EXTRA(NSMeasurementFormatter, self)->_locale forKey:@"NS.locale"];
    // A secure archive raises on a class without secure coding, which NSNumberFormatter still is.
    // The formatter is then left out, and decoding gives the default one.
    Class numberFormatterClass = [NS_EXTRA(NSMeasurementFormatter, self)->_numberFormatter class];
    if (![coder requiresSecureCoding]
        || ([NS_EXTRA(NSMeasurementFormatter, self)->_numberFormatter conformsToProtocol:@protocol(NSSecureCoding)]
            && [(id)numberFormatterClass supportsSecureCoding]))
    {
        [coder encodeObject:NS_EXTRA(NSMeasurementFormatter, self)->_numberFormatter forKey:@"NS.numberFormatter"];
    }
    [coder encodeBool:NS_EXTRA(NSMeasurementFormatter, self)->_usesDefaultNumberFormatter forKey:@"NS.usesDefaultNumberFormatter"];
}

- (void)dealloc
{
    [NS_EXTRA(NSMeasurementFormatter, self)->_locale release];
    [NS_EXTRA(NSMeasurementFormatter, self)->_numberFormatter release];
    NS_EXTRA_FREE(NSMeasurementFormatter, self);
    [super dealloc];
}

- (NSLocale *)locale
{
    return NS_EXTRA(NSMeasurementFormatter, self)->_locale;
}

- (void)setLocale:(NSLocale *)locale
{
    NSLocale *old = NS_EXTRA(NSMeasurementFormatter, self)->_locale;
    NS_EXTRA(NSMeasurementFormatter, self)->_locale = [locale ?: [NSLocale currentLocale] copy];
    [old release];
    // QUIRK: this also replaces the locale of a number formatter that the caller set. Not documented;
    // seen on Mac OS X 10.14.4 and macOS 26.7.3 (black box). Test: measurementformatter.m.
    [NS_EXTRA(NSMeasurementFormatter, self)->_numberFormatter setLocale:NS_EXTRA(NSMeasurementFormatter, self)->_locale];
}

- (NSNumberFormatter *)numberFormatter
{
    return NS_EXTRA(NSMeasurementFormatter, self)->_numberFormatter;
}

- (void)setNumberFormatter:(NSNumberFormatter *)numberFormatter
{
    NSNumberFormatter *old = NS_EXTRA(NSMeasurementFormatter, self)->_numberFormatter;
    NS_EXTRA(NSMeasurementFormatter, self)->_numberFormatter = numberFormatter != nil ? [numberFormatter copy] : newDefaultNumberFormatter();
    NS_EXTRA(NSMeasurementFormatter, self)->_usesDefaultNumberFormatter = numberFormatter == nil;
    if (NS_EXTRA(NSMeasurementFormatter, self)->_usesDefaultNumberFormatter)
    {
        [NS_EXTRA(NSMeasurementFormatter, self)->_numberFormatter setLocale:NS_EXTRA(NSMeasurementFormatter, self)->_locale];
    }
    [old release];
}

- (id)copyWithZone:(NSZone *)zone
{
    NSMeasurementFormatter *copy = [[[self class] allocWithZone:zone] init];
    NS_EXTRA(NSMeasurementFormatter, copy)->_unitOptions = NS_EXTRA(NSMeasurementFormatter, self)->_unitOptions;
    NS_EXTRA(NSMeasurementFormatter, copy)->_unitStyle = NS_EXTRA(NSMeasurementFormatter, self)->_unitStyle;
    [copy setLocale:NS_EXTRA(NSMeasurementFormatter, self)->_locale];
    // QUIRK: the copy shares the number formatter with the original. Not documented; seen on
    // Mac OS X 10.14.4 and macOS 26.7.3 (black box). Test: "copy shares the number formatter".
    [NS_EXTRA(NSMeasurementFormatter, copy)->_numberFormatter release];
    NS_EXTRA(NSMeasurementFormatter, copy)->_numberFormatter = [NS_EXTRA(NSMeasurementFormatter, self)->_numberFormatter retain];
    NS_EXTRA(NSMeasurementFormatter, copy)->_usesDefaultNumberFormatter = NS_EXTRA(NSMeasurementFormatter, self)->_usesDefaultNumberFormatter;
    return copy;
}

// The locale of the unit names and patterns.
// QUIRK: it is the number formatter's, not the formatter's, when the caller sets a number formatter
// with another locale. Not documented; seen on Mac OS X 10.14.4 and macOS 26.7.3 (black box).
// Test: the "mixed" formatter in measurementformatter.m.
- (const char *)_unitLocale
{
    NSLocale *locale = [NS_EXTRA(NSMeasurementFormatter, self)->_numberFormatter locale] ?: NS_EXTRA(NSMeasurementFormatter, self)->_locale;
    return [[locale localeIdentifier] UTF8String];
}

// Converts to the unit the formatter's region is shown, or for an imperial spoon, ounce, pint or
// quart with the provided unit asked for, to the US unit.
- (NSMeasurement *)_measurementInShownUnit:(NSMeasurement *)measurement
{
    const char *dimension = dimensionOfUnit([measurement unit]);
    if (dimension == NULL)
    {
        return measurement;
    }
    const char *name = NULL;
    BOOL temperature = strcmp(dimension, "NSUnitTemperature") == 0;
    if (NS_EXTRA(NSMeasurementFormatter, self)->_unitOptions & NSMeasurementFormatterUnitOptionsProvidedUnit)
    {
        NSUInteger provided = indexOfUnit([measurement unit]);
        if (provided != NSNotFound)
        {
            name = NSMFUSNamesake(NSMFUnits[provided].name);
        }
    }
    // Without the unit a temperature is shown as given.
    else if (!(temperature && (NS_EXTRA(NSMeasurementFormatter, self)->_unitOptions & NSMeasurementFormatterUnitOptionsTemperatureWithoutUnit)))
    {
        char region[ULOC_COUNTRY_CAPACITY];
        regionOfLocale(NS_EXTRA(NSMeasurementFormatter, self)->_locale, region, sizeof(region));
        name = NSMFPreferredUnit(dimension, region);
    }
    if (name == NULL)
    {
        return measurement;
    }
    NSUnit *unit = unitNamed(dimension, name);
    return [unit isEqual:[measurement unit]] ? measurement : convertMeasurement(measurement, unit);
}

- (NSMeasurement *)_measurementInNaturalUnit:(NSMeasurement *)measurement
{
    const char *dimension = dimensionOfUnit([measurement unit]);
    NSUInteger index = indexOfUnit([measurement unit]);
    if (dimension == NULL)
    {
        return measurement;
    }
    const char *name = index != NSNotFound ? NSMFUnits[index].name : NULL;
    if (name == NULL && [[measurement unit] isEqual:[NSUnitVolume kiloliters]])
    {
        name = "kiloliters";
    }
    if (name == NULL)
    {
        return measurement;
    }
    if (!(NS_EXTRA(NSMeasurementFormatter, self)->_unitOptions & NSMeasurementFormatterUnitOptionsProvidedUnit))
    {
        // A region that is given no unit for the dimension, as GB for mass, gets no scale either.
        char region[ULOC_COUNTRY_CAPACITY];
        regionOfLocale(NS_EXTRA(NSMeasurementFormatter, self)->_locale, region, sizeof(region));
        if (NSMFPreferredUnit(dimension, region) == NULL)
        {
            return measurement;
        }
    }
    double baseValue = [[(NSDimension *)[measurement unit] converter] baseUnitValueFromValue:[measurement doubleValue]];
    const char *natural = NSMFNaturalUnit(dimension, name, baseValue);
    return strcmp(natural, name) == 0 ? measurement : convertMeasurement(measurement, unitNamed(dimension, natural));
}

// An ICU number format that shows the digits the number formatter shows, from which the measure
// format picks the plural form.
- (UNumberFormat *)_newPluralNumberFormat
{
    UErrorCode status = U_ZERO_ERROR;
    UNumberFormat *format = unum_open(UNUM_DECIMAL, NULL, 0, [self _unitLocale], NULL, &status);
    if (U_FAILURE(status))
    {
        return NULL;
    }
    unum_setAttribute(format, UNUM_MIN_FRACTION_DIGITS, (int32_t)[NS_EXTRA(NSMeasurementFormatter, self)->_numberFormatter minimumFractionDigits]);
    unum_setAttribute(format, UNUM_MAX_FRACTION_DIGITS, (int32_t)[NS_EXTRA(NSMeasurementFormatter, self)->_numberFormatter maximumFractionDigits]);
    unum_setAttribute(format, UNUM_ROUNDING_MODE, (int32_t)[NS_EXTRA(NSMeasurementFormatter, self)->_numberFormatter roundingMode]);
    if ([NS_EXTRA(NSMeasurementFormatter, self)->_numberFormatter usesSignificantDigits])
    {
        unum_setAttribute(format, UNUM_SIGNIFICANT_DIGITS_USED, 1);
        unum_setAttribute(format, UNUM_MIN_SIGNIFICANT_DIGITS, (int32_t)[NS_EXTRA(NSMeasurementFormatter, self)->_numberFormatter minimumSignificantDigits]);
        unum_setAttribute(format, UNUM_MAX_SIGNIFICANT_DIGITS, (int32_t)[NS_EXTRA(NSMeasurementFormatter, self)->_numberFormatter maximumSignificantDigits]);
    }
    return format;
}

- (NSString *)stringFromMeasurement:(NSMeasurement *)measurement
{
    if (measurement == nil)
    {
        return @"";
    }
    measurement = [self _measurementInShownUnit:measurement];
    if (NS_EXTRA(NSMeasurementFormatter, self)->_unitOptions & NSMeasurementFormatterUnitOptionsNaturalScale)
    {
        measurement = [self _measurementInNaturalUnit:measurement];
    }
    NSUInteger index = indexOfUnit([measurement unit]);
    double value = [measurement doubleValue];
    NSString *number = [NS_EXTRA(NSMeasurementFormatter, self)->_numberFormatter stringFromNumber:[NSNumber numberWithDouble:value]];
    if (number == nil)
    {
        return nil;
    }
    if (index == NSNotFound)
    {
        return [NSString stringWithFormat:@"%@ %@", number, [[measurement unit] symbol]];
    }

    UAMeasureUnit measureUnit = NSMFUnits[index].unit;
    if ((NS_EXTRA(NSMeasurementFormatter, self)->_unitOptions & NSMeasurementFormatterUnitOptionsTemperatureWithoutUnit)
        && [[measurement unit] isKindOfClass:[NSUnitTemperature class]])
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
    UAMeasureFormat *format = uameasfmt_open([self _unitLocale], NSMFWidth(NS_EXTRA(NSMeasurementFormatter, self)->_unitStyle),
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
    UAMeasureFormat *format = uameasfmt_open([self _unitLocale], NSMFWidth(NS_EXTRA(NSMeasurementFormatter, self)->_unitStyle),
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
