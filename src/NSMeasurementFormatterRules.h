// The choices of NSMeasurementFormatter that need no Objective-C: which ICU unit a predefined
// NSUnit is, which of the locale's preferred units to show, and the natural scale.
// The ICU units and widths are those of unicode/uameasureformat.h.

#include <math.h>
#include <string.h>
#include <unicode/uameasureformat.h>

// A predefined unit, by its class and class property, and the ICU unit that names it. A unit that
// is not listed has no ICU name and is shown with its symbol. A lookup by ICU unit takes the first
// entry.
typedef struct {
    const char *className;
    const char *name;
    UAMeasureUnit unit;
} NSMFUnit;

static const NSMFUnit NSMFUnits[] = {
    {"NSUnitAcceleration", "metersPerSecondSquared", UAMEASUNIT_ACCELERATION_METER_PER_SECOND_SQUARED},
    {"NSUnitAcceleration", "gravity", UAMEASUNIT_ACCELERATION_G_FORCE},
    {"NSUnitAngle", "degrees", UAMEASUNIT_ANGLE_DEGREE},
    {"NSUnitAngle", "arcMinutes", UAMEASUNIT_ANGLE_ARC_MINUTE},
    {"NSUnitAngle", "arcSeconds", UAMEASUNIT_ANGLE_ARC_SECOND},
    {"NSUnitAngle", "radians", UAMEASUNIT_ANGLE_RADIAN},
    {"NSUnitAngle", "revolutions", UAMEASUNIT_ANGLE_REVOLUTION},
    {"NSUnitArea", "squareKilometers", UAMEASUNIT_AREA_SQUARE_KILOMETER},
    {"NSUnitArea", "squareMeters", UAMEASUNIT_AREA_SQUARE_METER},
    {"NSUnitArea", "squareCentimeters", UAMEASUNIT_AREA_SQUARE_CENTIMETER},
    {"NSUnitArea", "squareInches", UAMEASUNIT_AREA_SQUARE_INCH},
    {"NSUnitArea", "squareFeet", UAMEASUNIT_AREA_SQUARE_FOOT},
    {"NSUnitArea", "squareYards", UAMEASUNIT_AREA_SQUARE_YARD},
    {"NSUnitArea", "squareMiles", UAMEASUNIT_AREA_SQUARE_MILE},
    {"NSUnitArea", "acres", UAMEASUNIT_AREA_ACRE},
    {"NSUnitArea", "hectares", UAMEASUNIT_AREA_HECTARE},
    {"NSUnitConcentrationMass", "milligramsPerDeciliter", UAMEASUNIT_CONCENTRATION_MILLIGRAM_PER_DECILITER},
    {"NSUnitDispersion", "partsPerMillion", UAMEASUNIT_CONCENTRATION_PART_PER_MILLION},
    {"NSUnitDuration", "nanoseconds", UAMEASUNIT_DURATION_NANOSECOND},
    {"NSUnitDuration", "microseconds", UAMEASUNIT_DURATION_MICROSECOND},
    {"NSUnitDuration", "milliseconds", UAMEASUNIT_DURATION_MILLISECOND},
    {"NSUnitDuration", "seconds", UAMEASUNIT_DURATION_SECOND},
    {"NSUnitDuration", "minutes", UAMEASUNIT_DURATION_MINUTE},
    {"NSUnitDuration", "hours", UAMEASUNIT_DURATION_HOUR},
    {"NSUnitElectricCurrent", "amperes", UAMEASUNIT_ELECTRIC_AMPERE},
    {"NSUnitElectricCurrent", "milliamperes", UAMEASUNIT_ELECTRIC_MILLIAMPERE},
    {"NSUnitElectricPotentialDifference", "volts", UAMEASUNIT_ELECTRIC_VOLT},
    {"NSUnitElectricResistance", "ohms", UAMEASUNIT_ELECTRIC_OHM},
    {"NSUnitEnergy", "kilojoules", UAMEASUNIT_ENERGY_KILOJOULE},
    {"NSUnitEnergy", "joules", UAMEASUNIT_ENERGY_JOULE},
    {"NSUnitEnergy", "kilocalories", UAMEASUNIT_ENERGY_KILOCALORIE},
    // the unit that US English calls "Cal", preferred for food energy
    {"NSUnitEnergy", "kilocalories", UAMEASUNIT_ENERGY_FOODCALORIE},
    {"NSUnitEnergy", "calories", UAMEASUNIT_ENERGY_CALORIE},
    {"NSUnitEnergy", "kilowattHours", UAMEASUNIT_ENERGY_KILOWATT_HOUR},
    {"NSUnitFrequency", "gigahertz", UAMEASUNIT_FREQUENCY_GIGAHERTZ},
    {"NSUnitFrequency", "megahertz", UAMEASUNIT_FREQUENCY_MEGAHERTZ},
    {"NSUnitFrequency", "kilohertz", UAMEASUNIT_FREQUENCY_KILOHERTZ},
    {"NSUnitFrequency", "hertz", UAMEASUNIT_FREQUENCY_HERTZ},
    {"NSUnitFuelEfficiency", "litersPer100Kilometers", UAMEASUNIT_CONSUMPTION_LITER_PER_100_KILOMETERs},
    {"NSUnitFuelEfficiency", "milesPerImperialGallon", UAMEASUNIT_CONSUMPTION_MILE_PER_GALLON_IMPERIAL},
    {"NSUnitFuelEfficiency", "milesPerGallon", UAMEASUNIT_CONSUMPTION_MILE_PER_GALLON},
    {"NSUnitIlluminance", "lux", UAMEASUNIT_LIGHT_LUX},
    {"NSUnitInformationStorage", "bits", UAMEASUNIT_DIGITAL_BIT},
    {"NSUnitInformationStorage", "bytes", UAMEASUNIT_DIGITAL_BYTE},
    {"NSUnitInformationStorage", "petabytes", UAMEASUNIT_DIGITAL_PETABYTE},
    {"NSUnitInformationStorage", "terabytes", UAMEASUNIT_DIGITAL_TERABYTE},
    {"NSUnitInformationStorage", "gigabytes", UAMEASUNIT_DIGITAL_GIGABYTE},
    {"NSUnitInformationStorage", "megabytes", UAMEASUNIT_DIGITAL_MEGABYTE},
    {"NSUnitInformationStorage", "kilobytes", UAMEASUNIT_DIGITAL_KILOBYTE},
    {"NSUnitInformationStorage", "terabits", UAMEASUNIT_DIGITAL_TERABIT},
    {"NSUnitInformationStorage", "gigabits", UAMEASUNIT_DIGITAL_GIGABIT},
    {"NSUnitInformationStorage", "megabits", UAMEASUNIT_DIGITAL_MEGABIT},
    {"NSUnitInformationStorage", "kilobits", UAMEASUNIT_DIGITAL_KILOBIT},
    {"NSUnitLength", "kilometers", UAMEASUNIT_LENGTH_KILOMETER},
    {"NSUnitLength", "meters", UAMEASUNIT_LENGTH_METER},
    {"NSUnitLength", "decimeters", UAMEASUNIT_LENGTH_DECIMETER},
    {"NSUnitLength", "centimeters", UAMEASUNIT_LENGTH_CENTIMETER},
    {"NSUnitLength", "millimeters", UAMEASUNIT_LENGTH_MILLIMETER},
    {"NSUnitLength", "micrometers", UAMEASUNIT_LENGTH_MICROMETER},
    {"NSUnitLength", "nanometers", UAMEASUNIT_LENGTH_NANOMETER},
    {"NSUnitLength", "picometers", UAMEASUNIT_LENGTH_PICOMETER},
    {"NSUnitLength", "inches", UAMEASUNIT_LENGTH_INCH},
    {"NSUnitLength", "feet", UAMEASUNIT_LENGTH_FOOT},
    {"NSUnitLength", "yards", UAMEASUNIT_LENGTH_YARD},
    {"NSUnitLength", "miles", UAMEASUNIT_LENGTH_MILE},
    {"NSUnitLength", "scandinavianMiles", UAMEASUNIT_LENGTH_MILE_SCANDINAVIAN},
    {"NSUnitLength", "lightyears", UAMEASUNIT_LENGTH_LIGHT_YEAR},
    {"NSUnitLength", "nauticalMiles", UAMEASUNIT_LENGTH_NAUTICAL_MILE},
    {"NSUnitLength", "fathoms", UAMEASUNIT_LENGTH_FATHOM},
    {"NSUnitLength", "furlongs", UAMEASUNIT_LENGTH_FURLONG},
    {"NSUnitLength", "astronomicalUnits", UAMEASUNIT_LENGTH_ASTRONOMICAL_UNIT},
    {"NSUnitLength", "parsecs", UAMEASUNIT_LENGTH_PARSEC},
    {"NSUnitMass", "kilograms", UAMEASUNIT_MASS_KILOGRAM},
    {"NSUnitMass", "grams", UAMEASUNIT_MASS_GRAM},
    {"NSUnitMass", "milligrams", UAMEASUNIT_MASS_MILLIGRAM},
    {"NSUnitMass", "micrograms", UAMEASUNIT_MASS_MICROGRAM},
    {"NSUnitMass", "ounces", UAMEASUNIT_MASS_OUNCE},
    {"NSUnitMass", "poundsMass", UAMEASUNIT_MASS_POUND},
    {"NSUnitMass", "stones", UAMEASUNIT_MASS_STONE},
    {"NSUnitMass", "metricTons", UAMEASUNIT_MASS_METRIC_TON},
    {"NSUnitMass", "shortTons", UAMEASUNIT_MASS_TON},
    {"NSUnitMass", "carats", UAMEASUNIT_MASS_CARAT},
    {"NSUnitMass", "ouncesTroy", UAMEASUNIT_MASS_OUNCE_TROY},
    {"NSUnitPower", "gigawatts", UAMEASUNIT_POWER_GIGAWATT},
    {"NSUnitPower", "megawatts", UAMEASUNIT_POWER_MEGAWATT},
    {"NSUnitPower", "kilowatts", UAMEASUNIT_POWER_KILOWATT},
    {"NSUnitPower", "watts", UAMEASUNIT_POWER_WATT},
    {"NSUnitPower", "milliwatts", UAMEASUNIT_POWER_MILLIWATT},
    {"NSUnitPower", "horsepower", UAMEASUNIT_POWER_HORSEPOWER},
    {"NSUnitPressure", "megapascals", UAMEASUNIT_PRESSURE_MEGAPASCAL},
    {"NSUnitPressure", "kilopascals", UAMEASUNIT_PRESSURE_KILOPASCAL},
    {"NSUnitPressure", "hectopascals", UAMEASUNIT_PRESSURE_HECTOPASCAL},
    {"NSUnitPressure", "inchesOfMercury", UAMEASUNIT_PRESSURE_INCH_HG},
    {"NSUnitPressure", "bars", UAMEASUNIT_PRESSURE_BAR},
    {"NSUnitPressure", "millibars", UAMEASUNIT_PRESSURE_MILLIBAR},
    {"NSUnitPressure", "millimetersOfMercury", UAMEASUNIT_PRESSURE_MILLIMETER_OF_MERCURY},
    {"NSUnitPressure", "poundsForcePerSquareInch", UAMEASUNIT_PRESSURE_POUND_PER_SQUARE_INCH},
    {"NSUnitSpeed", "metersPerSecond", UAMEASUNIT_SPEED_METER_PER_SECOND},
    {"NSUnitSpeed", "kilometersPerHour", UAMEASUNIT_SPEED_KILOMETER_PER_HOUR},
    {"NSUnitSpeed", "milesPerHour", UAMEASUNIT_SPEED_MILE_PER_HOUR},
    {"NSUnitSpeed", "knots", UAMEASUNIT_SPEED_KNOT},
    {"NSUnitTemperature", "kelvin", UAMEASUNIT_TEMPERATURE_KELVIN},
    {"NSUnitTemperature", "celsius", UAMEASUNIT_TEMPERATURE_CELSIUS},
    {"NSUnitTemperature", "fahrenheit", UAMEASUNIT_TEMPERATURE_FAHRENHEIT},
    {"NSUnitVolume", "megaliters", UAMEASUNIT_VOLUME_MEGALITER},
    {"NSUnitVolume", "liters", UAMEASUNIT_VOLUME_LITER},
    {"NSUnitVolume", "deciliters", UAMEASUNIT_VOLUME_DECILITER},
    {"NSUnitVolume", "centiliters", UAMEASUNIT_VOLUME_CENTILITER},
    {"NSUnitVolume", "milliliters", UAMEASUNIT_VOLUME_MILLILITER},
    {"NSUnitVolume", "cubicKilometers", UAMEASUNIT_VOLUME_CUBIC_KILOMETER},
    {"NSUnitVolume", "cubicMeters", UAMEASUNIT_VOLUME_CUBIC_METER},
    {"NSUnitVolume", "cubicCentimeters", UAMEASUNIT_VOLUME_CUBIC_CENTIMETER},
    {"NSUnitVolume", "cubicInches", UAMEASUNIT_VOLUME_CUBIC_INCH},
    {"NSUnitVolume", "cubicFeet", UAMEASUNIT_VOLUME_CUBIC_FOOT},
    {"NSUnitVolume", "cubicYards", UAMEASUNIT_VOLUME_CUBIC_YARD},
    {"NSUnitVolume", "cubicMiles", UAMEASUNIT_VOLUME_CUBIC_MILE},
    {"NSUnitVolume", "acreFeet", UAMEASUNIT_VOLUME_ACRE_FOOT},
    {"NSUnitVolume", "bushels", UAMEASUNIT_VOLUME_BUSHEL},
    {"NSUnitVolume", "teaspoons", UAMEASUNIT_VOLUME_TEASPOON},
    {"NSUnitVolume", "tablespoons", UAMEASUNIT_VOLUME_TABLESPOON},
    {"NSUnitVolume", "fluidOunces", UAMEASUNIT_VOLUME_FLUID_OUNCE},
    {"NSUnitVolume", "cups", UAMEASUNIT_VOLUME_CUP},
    {"NSUnitVolume", "pints", UAMEASUNIT_VOLUME_PINT},
    {"NSUnitVolume", "quarts", UAMEASUNIT_VOLUME_QUART},
    {"NSUnitVolume", "gallons", UAMEASUNIT_VOLUME_GALLON},
    {"NSUnitVolume", "imperialGallons", UAMEASUNIT_VOLUME_GALLON_IMPERIAL},
    {"NSUnitVolume", "metricCups", UAMEASUNIT_VOLUME_CUP_METRIC},
    // These share the ICU unit (and the archive id) of their US namesakes.
    {"NSUnitVolume", "imperialTeaspoons", UAMEASUNIT_VOLUME_TEASPOON},
    {"NSUnitVolume", "imperialTablespoons", UAMEASUNIT_VOLUME_TABLESPOON},
    {"NSUnitVolume", "imperialFluidOunces", UAMEASUNIT_VOLUME_FLUID_OUNCE},
    {"NSUnitVolume", "imperialPints", UAMEASUNIT_VOLUME_PINT},
    {"NSUnitVolume", "imperialQuarts", UAMEASUNIT_VOLUME_QUART},
};

#define NSMF_UNIT_COUNT (sizeof(NSMFUnits) / sizeof(NSMFUnits[0]))

// The dimensions for which CLDR has a preferred unit. A dimension that is not listed keeps the unit
// it was given. `usage` is fixed for the dimensions that have no general preference; otherwise a
// unit of at least `large` base units is converted to the large preference, and one under `small`
// to the small one (0 means the dimension has no such variant).
typedef struct {
    const char *className;
    const char *category;
    const char *usage;
    double large;
    double small;
} NSMFCategory;

static const NSMFCategory NSMFCategories[] = {
    {"NSUnitLength", "length", NULL, 1000, 0.1},
    // 900 kg takes in the short ton
    {"NSUnitMass", "mass", NULL, 900, 0.1},
    {"NSUnitArea", "area", NULL, 1e6, 0.01},
    {"NSUnitVolume", "volume", NULL, 0, 0.1},
    {"NSUnitPower", "power", NULL, 1000, 0.1},
    {"NSUnitTemperature", "temperature", NULL, 0, 0},
    // so that US and UK English get miles per hour
    {"NSUnitSpeed", "speed", "road-travel", 0, 0},
    {"NSUnitEnergy", "energy", "person-usage", 0, 0},
    {"NSUnitFuelEfficiency", "consumption", "vehicle-fuel", 0, 0},
};

#define NSMF_CATEGORY_COUNT (sizeof(NSMFCategories) / sizeof(NSMFCategories[0]))

// The single unit ICU prefers for a usage (NULL is the general one), if it prefers just one.
static inline int NSMFUsageUnit(const char *locale, const char *category, const char *usage, UAMeasureUnit *unit)
{
    UAMeasureUnit units[4];
    UErrorCode status = U_ZERO_ERROR;
    int32_t count = uameasfmt_getUnitsForUsage(locale, category, usage, units, 4, &status);
    // A preference for several units together, such as feet and inches, is not applied.
    if (U_FAILURE(status) || count != 1)
    {
        return 0;
    }
    *unit = units[0];
    return 1;
}

// The unit to show a measurement in, for a unit of `unitSize` base units; `provided` is its ICU
// unit, or -1. It depends on the unit only, never on the value: a unit the locale already prefers
// for some size is kept.
static inline int NSMFPreferredUnit(const NSMFCategory *category, const char *locale, long provided,
                                    double unitSize, UAMeasureUnit *preferred)
{
    const char *usage = category->usage;
    if (usage == NULL)
    {
        const char *usages[] = {NULL, "large", "small"};
        // A dimension without sizes, as temperature, has no large or small preference. ICU answers
        // such a query with another region's general unit, so it must not be asked.
        int count = category->large > 0 || category->small > 0 ? 3 : 1;
        for (int i = 0; i < count; i++)
        {
            if (NSMFUsageUnit(locale, category->category, usages[i], preferred) && *preferred == provided)
            {
                return 1;
            }
        }
        if (category->large > 0 && unitSize >= category->large)
        {
            usage = "large";
        }
        else if (unitSize < category->small)
        {
            usage = "small";
        }
    }
    return NSMFUsageUnit(locale, category->category, usage, preferred);
}

// Units of one system that a value is moved between, largest first, with their size in base units.
typedef struct {
    UAMeasureUnit unit;
    double size;
} NSMFStep;

static const NSMFStep NSMFLadders[][5] = {
    {{UAMEASUNIT_LENGTH_KILOMETER, 1000}, {UAMEASUNIT_LENGTH_METER, 1},
     {UAMEASUNIT_LENGTH_CENTIMETER, 0.01}, {UAMEASUNIT_LENGTH_MILLIMETER, 0.001}},
    {{UAMEASUNIT_LENGTH_MILE, 1609.344}, {UAMEASUNIT_LENGTH_FOOT, 0.3048}, {UAMEASUNIT_LENGTH_INCH, 0.0254}},
    {{UAMEASUNIT_MASS_KILOGRAM, 1}, {UAMEASUNIT_MASS_GRAM, 0.001}, {UAMEASUNIT_MASS_MILLIGRAM, 0.000001}},
    {{UAMEASUNIT_VOLUME_LITER, 1}, {UAMEASUNIT_VOLUME_MILLILITER, 0.001}},
};

// The largest unit of the given unit's ladder in which the value is at least 1, or its smallest
// one. A unit on no ladder, zero and NaN are left alone.
static inline UAMeasureUnit NSMFNaturalUnit(UAMeasureUnit unit, double baseValue)
{
    double magnitude = fabs(baseValue);
    for (size_t l = 0; l < sizeof(NSMFLadders) / sizeof(NSMFLadders[0]); l++)
    {
        const NSMFStep *ladder = NSMFLadders[l];
        for (int i = 0; i < 5 && ladder[i].size > 0; i++)
        {
            if (ladder[i].unit != unit)
            {
                continue;
            }
            if (!(magnitude > 0))
            {
                return unit;
            }
            int step = 0;
            // the tolerance absorbs the rounding of a conversion to base units
            while (step < 4 && ladder[step + 1].size > 0 && magnitude < ladder[step].size * (1 - 1e-12))
            {
                step++;
            }
            return ladder[step].unit;
        }
    }
    return unit;
}

// NSFormattingUnitStyleShort, Medium and Long are 1, 2 and 3.
static inline UAMeasureFormatWidth NSMFWidth(long unitStyle)
{
    if (unitStyle == 1)
    {
        return UAMEASFMT_WIDTH_NARROW;
    }
    return unitStyle == 3 ? UAMEASFMT_WIDTH_WIDE : UAMEASFMT_WIDTH_SHORT;
}
