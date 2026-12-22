// The choices of NSMeasurementFormatter that run on any host; see measurementformatter-rules-host.sh.
#include <stdio.h>
#include <stdlib.h>
#include "NSMeasurementFormatterRules.h"

static int failures;

#define EXPECT(condition) \
    do { if (!(condition)) { printf("FAIL line %d: %s\n", __LINE__, #condition); failures++; } } while (0)

static const NSMFCategory *categoryNamed(const char *name)
{
    for (size_t i = 0; i < NSMF_CATEGORY_COUNT; i++)
    {
        if (strcmp(NSMFCategories[i].category, name) == 0)
        {
            return &NSMFCategories[i];
        }
    }
    printf("FAIL: no category %s\n", name);
    exit(1);
}

// Stands in for ICU's lookup, with the CLDR preferences of the 001 and US locales that are used here.
// A variant a category does not have, as a large temperature, gets 001's general unit.
int32_t uameasfmt_getUnitsForUsage(const char *locale, const char *category, const char *usage,
                                   UAMeasureUnit *units, int32_t capacity, UErrorCode *status)
{
    static const struct {
        const char *category;
        const char *usage;
        UAMeasureUnit world, us;
    } table[] = {
        {"length", "", UAMEASUNIT_LENGTH_METER, UAMEASUNIT_LENGTH_FOOT},
        {"length", "large", UAMEASUNIT_LENGTH_KILOMETER, UAMEASUNIT_LENGTH_MILE},
        {"length", "small", UAMEASUNIT_LENGTH_CENTIMETER, UAMEASUNIT_LENGTH_INCH},
        {"mass", "", UAMEASUNIT_MASS_KILOGRAM, UAMEASUNIT_MASS_POUND},
        {"mass", "large", UAMEASUNIT_MASS_METRIC_TON, UAMEASUNIT_MASS_TON},
        {"mass", "small", UAMEASUNIT_MASS_GRAM, UAMEASUNIT_MASS_OUNCE},
        {"temperature", "", UAMEASUNIT_TEMPERATURE_CELSIUS, UAMEASUNIT_TEMPERATURE_FAHRENHEIT},
        {"volume", "", UAMEASUNIT_VOLUME_LITER, UAMEASUNIT_VOLUME_GALLON},
        {"volume", "large", UAMEASUNIT_VOLUME_CUBIC_KILOMETER, UAMEASUNIT_VOLUME_CUBIC_MILE},
        {"speed", "road-travel", UAMEASUNIT_SPEED_KILOMETER_PER_HOUR, UAMEASUNIT_SPEED_MILE_PER_HOUR},
        {"energy", "person-usage", UAMEASUNIT_ENERGY_KILOCALORIE, UAMEASUNIT_ENERGY_FOODCALORIE},
        {"consumption", "vehicle-fuel", UAMEASUNIT_CONSUMPTION_LITER_PER_100_KILOMETERs,
         UAMEASUNIT_CONSUMPTION_MILE_PER_GALLON},
    };
    int general = -1;
    for (size_t i = 0; i < sizeof(table) / sizeof(table[0]); i++)
    {
        if (strcmp(table[i].category, category) != 0)
        {
            continue;
        }
        if (strcmp(table[i].usage, usage ? usage : "") == 0)
        {
            units[0] = strcmp(locale, "en_US") == 0 ? table[i].us : table[i].world;
            return 1;
        }
        if (table[i].usage[0] == '\0')
        {
            general = (int)i;
        }
    }
    if (general >= 0 && usage != NULL)
    {
        units[0] = table[general].world;
        return 1;
    }
    *status = U_ILLEGAL_ARGUMENT_ERROR;
    return 0;
}

// The preferred unit of a unit of `size` base units, or -1.
static long preferred(const char *category, const char *locale, long provided, double size)
{
    UAMeasureUnit unit;
    return NSMFPreferredUnit(categoryNamed(category), locale, provided, size, &unit) ? (long)unit : -1;
}

int main(void)
{
    // An ICU unit names one NSUnit, except that imperial spoons, ounces, pints and quarts come after
    // the US ones and food calories after kilocalories.
    for (size_t i = 0; i < NSMF_UNIT_COUNT; i++)
    {
        for (size_t j = 0; j < i; j++)
        {
            EXPECT(NSMFUnits[i].unit != NSMFUnits[j].unit || strncmp(NSMFUnits[i].name, "imperial", 8) == 0);
            EXPECT(strcmp(NSMFUnits[i].className, NSMFUnits[j].className) != 0
                   || strcmp(NSMFUnits[i].name, NSMFUnits[j].name) != 0
                   || (NSMFUnits[i].unit == UAMEASUNIT_ENERGY_FOODCALORIE
                       && NSMFUnits[j].unit == UAMEASUNIT_ENERGY_KILOCALORIE));
        }
        printf("id %s %s %d\n", NSMFUnits[i].className, NSMFUnits[i].name, (int)NSMFUnits[i].unit);
    }

    // a preferred unit is kept whatever its size
    EXPECT(preferred("length", "de_DE", UAMEASUNIT_LENGTH_METER, 1) == UAMEASUNIT_LENGTH_METER);
    EXPECT(preferred("length", "en_US", UAMEASUNIT_LENGTH_FOOT, 0.3048) == UAMEASUNIT_LENGTH_FOOT);
    EXPECT(preferred("length", "en_US", UAMEASUNIT_LENGTH_INCH, 0.0254) == UAMEASUNIT_LENGTH_INCH);
    EXPECT(preferred("mass", "en_US", UAMEASUNIT_MASS_POUND, 0.45359237) == UAMEASUNIT_MASS_POUND);
    EXPECT(preferred("volume", "en_US", UAMEASUNIT_VOLUME_CUBIC_MILE, 4.168e12) == UAMEASUNIT_VOLUME_CUBIC_MILE);
    // another is replaced according to its size
    EXPECT(preferred("length", "en_US", UAMEASUNIT_LENGTH_YARD, 0.9144) == UAMEASUNIT_LENGTH_FOOT);
    EXPECT(preferred("length", "en_US", UAMEASUNIT_LENGTH_KILOMETER, 1000) == UAMEASUNIT_LENGTH_MILE);
    EXPECT(preferred("length", "en_US", UAMEASUNIT_LENGTH_CENTIMETER, 0.01) == UAMEASUNIT_LENGTH_INCH);
    EXPECT(preferred("length", "de_DE", -1, 100) == UAMEASUNIT_LENGTH_METER);
    EXPECT(preferred("mass", "de_DE", UAMEASUNIT_MASS_TON, 907.18474) == UAMEASUNIT_MASS_METRIC_TON);
    // the fixed usages replace even a unit that another usage prefers
    EXPECT(preferred("speed", "en_US", UAMEASUNIT_SPEED_KILOMETER_PER_HOUR, 1) == UAMEASUNIT_SPEED_MILE_PER_HOUR);
    EXPECT(preferred("energy", "en_US", UAMEASUNIT_ENERGY_KILOCALORIE, 4184) == UAMEASUNIT_ENERGY_FOODCALORIE);
    EXPECT(preferred("consumption", "de_DE", -1, 1) == UAMEASUNIT_CONSUMPTION_LITER_PER_100_KILOMETERs);
    EXPECT(preferred("temperature", "de_DE", -1, 1) == UAMEASUNIT_TEMPERATURE_CELSIUS);
    EXPECT(preferred("temperature", "en_US", UAMEASUNIT_TEMPERATURE_CELSIUS, 1) == UAMEASUNIT_TEMPERATURE_FAHRENHEIT);

    EXPECT(NSMFNaturalUnit(UAMEASUNIT_LENGTH_METER, 12000) == UAMEASUNIT_LENGTH_KILOMETER);
    EXPECT(NSMFNaturalUnit(UAMEASUNIT_LENGTH_METER, -12000) == UAMEASUNIT_LENGTH_KILOMETER);
    EXPECT(NSMFNaturalUnit(UAMEASUNIT_LENGTH_METER, 999) == UAMEASUNIT_LENGTH_METER);
    EXPECT(NSMFNaturalUnit(UAMEASUNIT_LENGTH_METER, 0.5) == UAMEASUNIT_LENGTH_CENTIMETER);
    EXPECT(NSMFNaturalUnit(UAMEASUNIT_LENGTH_KILOMETER, 2) == UAMEASUNIT_LENGTH_METER);
    EXPECT(NSMFNaturalUnit(UAMEASUNIT_LENGTH_METER, 0.0001) == UAMEASUNIT_LENGTH_MILLIMETER);
    EXPECT(NSMFNaturalUnit(UAMEASUNIT_LENGTH_METER, 0) == UAMEASUNIT_LENGTH_METER);
    EXPECT(NSMFNaturalUnit(UAMEASUNIT_LENGTH_METER, NAN) == UAMEASUNIT_LENGTH_METER);
    EXPECT(NSMFNaturalUnit(UAMEASUNIT_LENGTH_FOOT, 5280 * 0.3048) == UAMEASUNIT_LENGTH_MILE);
    EXPECT(NSMFNaturalUnit(UAMEASUNIT_LENGTH_INCH, 12 * 0.0254 * (1 - 1e-15)) == UAMEASUNIT_LENGTH_FOOT);
    EXPECT(NSMFNaturalUnit(UAMEASUNIT_MASS_GRAM, 2) == UAMEASUNIT_MASS_KILOGRAM);
    EXPECT(NSMFNaturalUnit(UAMEASUNIT_VOLUME_LITER, 0.25) == UAMEASUNIT_VOLUME_MILLILITER);
    EXPECT(NSMFNaturalUnit(UAMEASUNIT_SPEED_KNOT, 5000) == UAMEASUNIT_SPEED_KNOT);

    EXPECT(NSMFWidth(1) == UAMEASFMT_WIDTH_NARROW);
    EXPECT(NSMFWidth(2) == UAMEASFMT_WIDTH_SHORT);
    EXPECT(NSMFWidth(3) == UAMEASFMT_WIDTH_WIDE);

    fprintf(stderr, "%s\n", failures == 0 ? "PASS" : "FAIL");
    return failures != 0;
}
