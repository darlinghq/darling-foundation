#import <Foundation/Foundation.h>
#include <stdlib.h>

static void expect(BOOL condition, NSString *message)
{
    if (!condition)
    {
        NSLog(@"FAIL: %@", message);
        exit(1);
    }
}

// The unit names and patterns expected here are CLDR's.
static NSString *format(NSString *localeIdentifier, NSFormattingUnitStyle style, NSMeasurementFormatterUnitOptions options,
                        double value, NSUnit *unit)
{
    NSMeasurementFormatter *formatter = [[[NSMeasurementFormatter alloc] init] autorelease];
    formatter.locale = [NSLocale localeWithLocaleIdentifier:localeIdentifier];
    formatter.unitStyle = style;
    formatter.unitOptions = options;
    NSMeasurement *measurement = [[[NSMeasurement alloc] initWithDoubleValue:value unit:unit] autorelease];
    return [formatter stringFromMeasurement:measurement];
}

static void expectString(NSString *string, NSString *expected)
{
    expect([string isEqualToString:expected], [NSString stringWithFormat:@"'%@' instead of '%@'", string, expected]);
}

// A dimension that does not convert to the other lengths.
@interface SmootLength : NSUnitLength
@end

@implementation SmootLength
+ (instancetype)baseUnit
{
    return [[[self alloc] initWithSymbol:@"sm" converter:[[[NSUnitConverterLinear alloc] initWithCoefficient:1] autorelease]] autorelease];
}
@end

static void testFormatting(void)
{
    const NSMeasurementFormatterUnitOptions provided = NSMeasurementFormatterUnitOptionsProvidedUnit;
    const NSMeasurementFormatterUnitOptions natural = provided | NSMeasurementFormatterUnitOptionsNaturalScale;
    const NSFormattingUnitStyle medium = NSFormattingUnitStyleMedium, wide = NSFormattingUnitStyleLong;
    NSUnit *km = [NSUnitLength kilometers];

    expectString(format(@"en_US", medium, provided, 1, km), @"1 km");
    expectString(format(@"en_US", NSFormattingUnitStyleShort, provided, 1, km), @"1km");
    expectString(format(@"en_US", wide, provided, 1, km), @"1 kilometer");
    expectString(format(@"en_US", wide, provided, 2, km), @"2 kilometers");
    expectString(format(@"de_DE", medium, provided, 1.5, km), @"1,5 km");
    expectString(format(@"pl_PL", wide, provided, 2, km), @"2 kilometry");
    expectString(format(@"pl_PL", wide, provided, 5, km), @"5 kilometr\u00f3w");
    expectString(format(@"fr_FR", wide, provided, 1.5, km), @"1,5\u00a0kilom\u00e8tre");

    // the region's unit, unless the provided one is asked for. Expected values here and for the
    // natural scale are what Mac OS X 10.14.4 and/or macOS 26.7.3 show.
    expectString(format(@"en_US", medium, 0, 100, [NSUnitSpeed kilometersPerHour]), @"62.137 mph");
    expectString(format(@"de_DE", medium, 0, 100, [NSUnitSpeed kilometersPerHour]), @"100 km/h");
    expectString(format(@"en_US", medium, provided, 100, [NSUnitSpeed kilometersPerHour]), @"100 km/h");
    expectString(format(@"en_US", medium, 0, 1, km), @"0.621 mi");
    expectString(format(@"de_DE", medium, 0, 100, [NSUnitTemperature fahrenheit]), @"37,778 \u00b0C");
    expectString(format(@"de_DE", medium, 0, 12000, [NSUnitLength meters]), @"12 km");
    expectString(format(@"de_DE", medium, 0, 0.5, [NSUnitLength meters]), @"0 km");
    expectString(format(@"en_US", medium, 0, 1, [NSUnitMass poundsMass]), @"1 lb");
    expectString(format(@"en_US", medium, 0, 100, [NSUnitMass kilograms]), @"220.462 lb");
    expectString(format(@"de_DE", medium, 0, 100, [NSUnitMass grams]), @"0,1 kg");
    expectString(format(@"en_GB", medium, 0, 100, [NSUnitMass grams]), @"100 g");
    expectString(format(@"en_US", medium, 0, 1, [NSUnitLength feet]), @"0 mi");
    expectString(format(@"en_US", medium, 0, 1, [NSUnitLength yards]), @"0.001 mi");
    expectString(format(@"en_US", medium, 0, 20, [NSUnitTemperature celsius]), @"68\u00b0F");
    expectString(format(@"en_US", medium, 0, 100, [NSUnitEnergy kilocalories]), @"418,400 J");
    expectString(format(@"en_US", medium, provided, 100, [NSUnitEnergy kilocalories]), @"100 kcal");
    expectString(format(@"en_US", medium, 0, 100, [NSUnitVolume liters]), @"26.417 gal");
    expectString(format(@"en_GB", medium, 0, 100, [NSUnitVolume cups]), @"24 l");
    expectString(format(@"ja_JP", medium, 0, 30, [NSUnitFuelEfficiency milesPerGallon]),
                 format(@"ja_JP", medium, provided, 30, [NSUnitFuelEfficiency milesPerGallon]));
    expectString(format(@"en_US", medium, 0, 100, [NSUnitPressure millimetersOfMercury]), @"3.937 inHg");
    expectString(format(@"en_US", medium, 0, 100, [NSUnitArea acres]), @"100 ac");
    expectString(format(@"en_US", medium, provided, 1, [NSUnitVolume imperialTeaspoons]), @"1.201 tsp");
    expectString(format(@"en_US", medium, provided, 1, [NSUnitVolume imperialTablespoons]), @"1.201 tbsp");
    expectString(format(@"en_US", medium, provided, 1, [NSUnitVolume imperialPints]), @"1.201 pt");
    expectString(format(@"en_US", medium, provided, 1, [NSUnitVolume imperialQuarts]), @"1.201 qt");
    SmootLength *foreign = [[[SmootLength alloc] initWithSymbol:@"x" converter:[[[NSUnitConverterLinear alloc] initWithCoefficient:2] autorelease]] autorelease];
    expectString(format(@"en_US", medium, 0, 3, foreign), @"0.004 mi");
    expectString(format(@"en_US", medium, provided, 3, foreign), @"3 x");

    // the pattern has a number of its own before the value
    NSMeasurementFormatter *consumption = [[[NSMeasurementFormatter alloc] init] autorelease];
    consumption.locale = [NSLocale localeWithLocaleIdentifier:@"az_AZ"];
    consumption.unitOptions = provided;
    consumption.unitStyle = wide;
    NSNumberFormatter *marked = [[[NSNumberFormatter alloc] init] autorelease];
    marked.numberStyle = NSNumberFormatterDecimalStyle;
    marked.positivePrefix = @"~";
    // unit names follow the number formatter's locale
    marked.locale = consumption.locale;
    consumption.numberFormatter = marked;
    NSMeasurement *hundred = [[[NSMeasurement alloc] initWithDoubleValue:100 unit:[NSUnitFuelEfficiency litersPer100Kilometers]] autorelease];
    expectString([consumption stringFromMeasurement:hundred], @"100 kilometr\u0259 ~100 litr");

    const NSMeasurementFormatterUnitOptions scaled = NSMeasurementFormatterUnitOptionsNaturalScale;
    expectString(format(@"en_US", medium, natural, 12000, [NSUnitLength meters]), @"12 km");
    expectString(format(@"en_US", medium, natural, 0.5, [NSUnitLength meters]), @"0.5 m");
    expectString(format(@"en_US", medium, natural, 0.0005, [NSUnitLength meters]), @"0.5 mm");
    expectString(format(@"en_US", medium, natural, 0.5, [NSUnitLength feet]), @"6 in");
    expectString(format(@"en_US", medium, natural, 900, [NSUnitLength feet]), @"300 yd");
    expectString(format(@"en_US", medium, natural, 12000, [NSUnitLength feet]), @"2.273 mi");
    expectString(format(@"en_US", medium, natural, 12000, [NSUnitVolume liters]), @"12 kL");
    expectString(format(@"en_US", medium, natural, 0.0005, [NSUnitVolume liters]), @"0.05 cL");
    expectString(format(@"en_US", medium, scaled, 0.5, [NSUnitLength meters]), @"19.685 in");
    expectString(format(@"en_US", medium, scaled, 12, [NSUnitLength meters]), @"39.37 ft");
    expectString(format(@"en_US", medium, scaled, 900, [NSUnitLength meters]), @"0.559 mi");
    expectString(format(@"en_US", medium, scaled, 0.5, [NSUnitVolume liters]), @"2.083 c");
    expectString(format(@"en_US", medium, scaled, 900, [NSUnitMass kilograms]), @"0.992 tn");
    expectString(format(@"en_US", medium, scaled, 0.5, [NSUnitMass grams]), @"0.018 oz");
    expectString(format(@"de_DE", medium, scaled, 0.5, [NSUnitLength feet]), @"0,152 m");
    expectString(format(@"en_GB", medium, scaled, 0.0005, [NSUnitMass kilograms]), @"0 kg");
    expectString(format(@"en_GB", medium, natural, 0.0005, [NSUnitMass kilograms]), @"0.5 g");
    expectString(format(@"en_US", medium, provided | NSMeasurementFormatterUnitOptionsTemperatureWithoutUnit, 72,
                        [NSUnitTemperature fahrenheit]), @"72\u00b0");
    expectString(format(@"en_US", medium, NSMeasurementFormatterUnitOptionsTemperatureWithoutUnit, 72,
                        [NSUnitTemperature celsius]), @"72\u00b0");
    expectString(format(@"de_DE", medium, NSMeasurementFormatterUnitOptionsTemperatureWithoutUnit, 72,
                        [NSUnitTemperature kelvin]), @"72\u00b0");

    NSUnit *smoot = [[[NSUnit alloc] initWithSymbol:@"smoot"] autorelease];
    expectString(format(@"en_US", wide, 0, 3, smoot), @"3 smoot");

    NSMeasurementFormatter *formatter = [[[NSMeasurementFormatter alloc] init] autorelease];
    formatter.locale = [NSLocale localeWithLocaleIdentifier:@"en_US"];
    formatter.unitOptions = provided;
    formatter.unitStyle = wide;
    formatter.numberFormatter.maximumFractionDigits = 0;
    NSMeasurement *measurement = [[[NSMeasurement alloc] initWithDoubleValue:1.2 unit:km] autorelease];
    // the plural form follows the digits that are shown
    expectString([formatter stringFromMeasurement:measurement], @"1 kilometer");
    expectString([formatter stringForObjectValue:measurement], @"1 kilometer");
    expect([formatter stringForObjectValue:@"1 km"] == nil && [formatter stringForObjectValue:nil] == nil, @"wrong class");
    expect([formatter stringFromUnit:nil] == nil, @"nil");
    expectString([formatter stringFromUnit:km], @"kilometers");
    expectString([formatter stringFromUnit:smoot], @"smoot");

    NSData *data = [NSKeyedArchiver archivedDataWithRootObject:formatter];
    NSMeasurementFormatter *decoded = [NSKeyedUnarchiver unarchiveObjectWithData:data];
    expect(decoded.unitStyle == wide && decoded.unitOptions == provided, @"archive keeps options");
    expect([decoded.locale.localeIdentifier isEqualToString:@"en_US"], @"archive keeps locale");
    expect(decoded.numberFormatter.numberStyle == NSNumberFormatterDecimalStyle, @"decoded default number formatter");
    // the default formatter is archived too, as the caller may have changed it
    BOOL archived = NO;
    NSDictionary *plist = [NSPropertyListSerialization propertyListWithData:data options:0 format:NULL error:NULL];
    for (id object in [plist objectForKey:@"$objects"])
    {
        archived |= [object isKindOfClass:[NSDictionary class]] && [object objectForKey:@"NS.numberFormatter"] != nil;
    }
    expect(archived, @"number formatter is archived");

    NSMutableData *secureData = [NSMutableData data];
    NSKeyedArchiver *archiver = [[[NSKeyedArchiver alloc] initForWritingWithMutableData:secureData] autorelease];
    archiver.requiresSecureCoding = YES;
    [archiver encodeObject:formatter forKey:@"formatter"];
    [archiver finishEncoding];
    NSKeyedUnarchiver *unarchiver = [[[NSKeyedUnarchiver alloc] initForReadingWithData:secureData] autorelease];
    unarchiver.requiresSecureCoding = YES;
    NSMeasurementFormatter *securelyDecoded = [unarchiver decodeObjectOfClass:[NSMeasurementFormatter class] forKey:@"formatter"];
    expect(securelyDecoded.unitStyle == wide && securelyDecoded.unitOptions == provided, @"secure archive keeps options");
    expect([securelyDecoded.locale.localeIdentifier isEqualToString:@"en_US"], @"secure archive keeps locale");
    expect(securelyDecoded.numberFormatter.numberStyle == NSNumberFormatterDecimalStyle,
           @"a secure archive gives the default number formatter");

    // unit names follow a number formatter of the caller's, the unit follows the formatter's locale
    NSMeasurementFormatter *mixed = [[[NSMeasurementFormatter alloc] init] autorelease];
    mixed.locale = [NSLocale localeWithLocaleIdentifier:@"de_DE"];
    mixed.unitStyle = wide;
    NSNumberFormatter *english = [[[NSNumberFormatter alloc] init] autorelease];
    english.numberStyle = NSNumberFormatterDecimalStyle;
    english.locale = [NSLocale localeWithLocaleIdentifier:@"en_US"];
    mixed.numberFormatter = english;
    expectString([mixed stringFromMeasurement:[[[NSMeasurement alloc] initWithDoubleValue:1000 unit:[NSUnitLength meters]] autorelease]],
                 @"1 kilometer");
    expect([mixed stringFromMeasurement:nil] != nil && [[mixed stringFromMeasurement:nil] length] == 0, @"nil measurement");

    NSMeasurementFormatter *copy = [[formatter copy] autorelease];
    copy.locale = [NSLocale localeWithLocaleIdentifier:@"de_DE"];
    expectString([copy stringFromMeasurement:[[[NSMeasurement alloc] initWithDoubleValue:2000 unit:km] autorelease]],
                 @"2.000 Kilometer");
}

int main(void)
{
    @autoreleasepool
    {
        NSMeasurementFormatter *formatter = [[NSMeasurementFormatter alloc] init];
        expect(formatter.unitOptions == 0, @"default unitOptions");
        expect(formatter.unitStyle == NSFormattingUnitStyleMedium, @"default unitStyle");
        expect([formatter.locale.localeIdentifier isEqualToString:[(NSLocale *)[NSLocale currentLocale] localeIdentifier]], @"default locale is the current locale");
        expect(formatter.numberFormatter.numberStyle == NSNumberFormatterDecimalStyle, @"default number formatter is decimal");

        formatter.unitOptions = NSMeasurementFormatterUnitOptionsProvidedUnit | NSMeasurementFormatterUnitOptionsNaturalScale;
        formatter.unitStyle = NSFormattingUnitStyleLong;
        NSLocale *german = [NSLocale localeWithLocaleIdentifier:@"de_DE"];
        formatter.locale = german;
        formatter.numberFormatter.locale = german;
        expect(formatter.unitOptions == (NSMeasurementFormatterUnitOptionsProvidedUnit | NSMeasurementFormatterUnitOptionsNaturalScale), @"unitOptions");
        expect(formatter.unitStyle == NSFormattingUnitStyleLong, @"unitStyle");
        expect([formatter.locale.localeIdentifier isEqualToString:@"de_DE"], @"locale");
        expect([[formatter.numberFormatter stringFromNumber:@1234.5] isEqualToString:@"1.234,5"], @"number formatter keeps its locale");

        NSNumberFormatter *percent = [[NSNumberFormatter alloc] init];
        percent.numberStyle = NSNumberFormatterPercentStyle;
        formatter.numberFormatter = percent;
        expect(formatter.numberFormatter != percent && formatter.numberFormatter.numberStyle == NSNumberFormatterPercentStyle, @"numberFormatter is copied");

        NSMeasurementFormatter *copy = [formatter copy];
        expect(copy.unitStyle == NSFormattingUnitStyleLong && copy.unitOptions == formatter.unitOptions, @"copy keeps options");
        expect([copy.locale.localeIdentifier isEqualToString:@"de_DE"], @"copy keeps locale");
        expect(copy.numberFormatter.numberStyle == NSNumberFormatterPercentStyle, @"copy keeps number formatter");
        expect(copy.numberFormatter == formatter.numberFormatter, @"copy shares the number formatter");
        copy.numberFormatter.numberStyle = NSNumberFormatterScientificStyle;
        expect(formatter.numberFormatter.numberStyle == NSNumberFormatterScientificStyle, @"a change shows in both");

        formatter.locale = nil;
        formatter.numberFormatter = nil;
        expect([formatter.locale.localeIdentifier isEqualToString:[(NSLocale *)[NSLocale currentLocale] localeIdentifier]], @"nil locale resets");
        expect(formatter.numberFormatter.numberStyle == NSNumberFormatterDecimalStyle, @"nil numberFormatter resets");

        testFormatting();

        NSLog(@"PASS: NSMeasurementFormatter");
    }
    return 0;
}
