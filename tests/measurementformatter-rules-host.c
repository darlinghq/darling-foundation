// The choices of NSMeasurementFormatter that run on any host; see measurementformatter-rules-host.sh.
#include <stdio.h>
#include <stdlib.h>
#include "NSMeasurementFormatterRules.h"

static int failures;

#define EXPECT(condition) \
    do { if (!(condition)) { printf("FAIL line %d: %s\n", __LINE__, #condition); failures++; } } while (0)

// The preferred unit of a dimension in a region, or "" if the unit is kept.
static int prefers(const char *className, const char *region, const char *expected)
{
    const char *unit = NSMFPreferredUnit(className, region);
    return strcmp(unit ? unit : "", expected) == 0;
}

static int scales(const char *className, const char *name, double baseValue, const char *expected)
{
    return strcmp(NSMFNaturalUnit(className, name, baseValue), expected) == 0;
}

int main(void)
{
    // An ICU unit names one NSUnit, except that imperial spoons, ounces, pints and quarts come after
    // the US ones.
    for (size_t i = 0; i < NSMF_UNIT_COUNT; i++)
    {
        for (size_t j = 0; j < i; j++)
        {
            EXPECT(NSMFUnits[i].unit != NSMFUnits[j].unit || strncmp(NSMFUnits[i].name, "imperial", 8) == 0);
            EXPECT(strcmp(NSMFUnits[i].className, NSMFUnits[j].className) != 0
                   || strcmp(NSMFUnits[i].name, NSMFUnits[j].name) != 0);
        }
        printf("id %s %s %d\n", NSMFUnits[i].className, NSMFUnits[i].name, (int)NSMFUnits[i].unit);
    }

    EXPECT(prefers("NSUnitLength", "US", "miles"));
    EXPECT(prefers("NSUnitLength", "DE", "kilometers"));
    EXPECT(prefers("NSUnitLength", "", "kilometers"));
    EXPECT(prefers("NSUnitMass", "GB", ""));
    EXPECT(prefers("NSUnitMass", "US", "poundsMass"));
    EXPECT(prefers("NSUnitTemperature", "PR", "fahrenheit"));
    EXPECT(prefers("NSUnitTemperature", "R", "celsius"));
    EXPECT(prefers("NSUnitEnergy", "US", "joules"));
    EXPECT(prefers("NSUnitFuelEfficiency", "JP", ""));
    EXPECT(prefers("NSUnitFuelEfficiency", "US", "milesPerGallon"));
    EXPECT(prefers("NSUnitPressure", "MX", "millimetersOfMercury"));
    EXPECT(prefers("NSUnitPressure", "GB", "millibars"));
    EXPECT(prefers("NSUnitArea", "US", ""));

    EXPECT(strcmp(NSMFUSNamesake("imperialPints"), "pints") == 0);
    EXPECT(NSMFUSNamesake("imperialGallons") == NULL);

    EXPECT(scales("NSUnitLength", "meters", 12000, "kilometers"));
    EXPECT(scales("NSUnitLength", "meters", -12000, "kilometers"));
    EXPECT(scales("NSUnitLength", "meters", 999, "meters"));
    EXPECT(scales("NSUnitLength", "meters", 0.5, "meters"));
    EXPECT(scales("NSUnitLength", "meters", 0.0005, "millimeters"));
    EXPECT(scales("NSUnitLength", "meters", 0, "millimeters"));
    EXPECT(scales("NSUnitLength", "meters", NAN, "meters"));
    EXPECT(scales("NSUnitLength", "feet", 0.5 * 0.3048, "inches"));
    EXPECT(scales("NSUnitLength", "feet", 900 * 0.3048 * (1 - 1e-15), "yards"));
    EXPECT(scales("NSUnitLength", "miles", 12000, "miles"));
    EXPECT(scales("NSUnitLength", "nauticalMiles", 5, "nauticalMiles"));
    EXPECT(scales("NSUnitMass", "grams", 0.012, "kilograms"));
    EXPECT(scales("NSUnitMass", "poundsMass", 900, "shortTons"));
    EXPECT(scales("NSUnitVolume", "liters", 12000, "kiloliters"));
    EXPECT(scales("NSUnitVolume", "gallons", 0.5 * 3.785411784, "cups"));
    EXPECT(scales("NSUnitVolume", "gallons", 0.9 * 3.785411784, "quarts"));
    EXPECT(scales("NSUnitSpeed", "knots", 5000, "knots"));

    EXPECT(NSMFWidth(1) == UAMEASFMT_WIDTH_NARROW);
    EXPECT(NSMFWidth(2) == UAMEASFMT_WIDTH_SHORT);
    EXPECT(NSMFWidth(3) == UAMEASFMT_WIDTH_WIDE);

    fprintf(stderr, "%s\n", failures == 0 ? "PASS" : "FAIL");
    return failures != 0;
}
