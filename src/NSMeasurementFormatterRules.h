// The choices of NSMeasurementFormatter that need no Objective-C: which ICU unit a predefined
// NSUnit is, which unit a region is shown, and the natural scale.
// The ICU units and widths are those of unicode/uameasureformat.h.

#include <math.h>
#include <stdio.h>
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
    // These share the ICU unit (and the archive id) of their US namesakes; a measurement in one of
    // them is converted to the US unit before it is shown, see NSMFUSNamesake().
    {"NSUnitVolume", "imperialTeaspoons", UAMEASUNIT_VOLUME_TEASPOON},
    {"NSUnitVolume", "imperialTablespoons", UAMEASUNIT_VOLUME_TABLESPOON},
    {"NSUnitVolume", "imperialFluidOunces", UAMEASUNIT_VOLUME_FLUID_OUNCE},
    {"NSUnitVolume", "imperialPints", UAMEASUNIT_VOLUME_PINT},
    {"NSUnitVolume", "imperialQuarts", UAMEASUNIT_VOLUME_QUART},
};

#define NSMF_UNIT_COUNT (sizeof(NSMFUnits) / sizeof(NSMFUnits[0]))

// The unit a locale's region is shown a measurement in, unless the provided unit is asked for.
// QUIRK: it depends on the dimension and the region only, never on the unit or the value. Not
// documented. The choices are
// what Mac OS X 10.14.4 shows (black-box observation through the public API); macOS 26.7.3 agrees
// except for fuel economy and energy, where the older behaviour is kept. The guest test
// measurementformatter.m pins them.

// The region is one of `list`, a space separated list of two-letter codes.
static inline int NSMFRegionIn(const char *region, const char *list)
{
    return strlen(region) == 2 && strstr(list, region) != NULL;
}

// The NSUnit class property to show a unit of the given dimension in, or NULL to keep the unit.
static inline const char *NSMFPreferredUnit(const char *className, const char *region)
{
    int us = NSMFRegionIn(region, "US");
    int gb = NSMFRegionIn(region, "GB");
    if (strcmp(className, "NSUnitLength") == 0)
    {
        return us || gb ? "miles" : "kilometers";
    }
    if (strcmp(className, "NSUnitMass") == 0)
    {
        return us ? "poundsMass" : gb ? NULL : "kilograms";
    }
    if (strcmp(className, "NSUnitTemperature") == 0)
    {
        return NSMFRegionIn(region, "US PR BS KY PW") ? "fahrenheit" : "celsius";
    }
    if (strcmp(className, "NSUnitSpeed") == 0)
    {
        return us || gb ? "milesPerHour" : "kilometersPerHour";
    }
    if (strcmp(className, "NSUnitEnergy") == 0)
    {
        return "joules";
    }
    if (strcmp(className, "NSUnitFuelEfficiency") == 0)
    {
        return us ? "milesPerGallon" : NULL;
    }
    if (strcmp(className, "NSUnitVolume") == 0)
    {
        return us ? "gallons" : "liters";
    }
    if (strcmp(className, "NSUnitPressure") == 0)
    {
        return us ? "inchesOfMercury"
             : NSMFRegionIn(region, "GB BR") ? "millibars"
             : NSMFRegionIn(region, "MX RU") ? "millimetersOfMercury"
             : "hectopascals";
    }
    return NULL;
}

// The US unit that an imperial spoon, ounce, pint or quart is shown in, or NULL.
static inline const char *NSMFUSNamesake(const char *name)
{
    static const char *const names[][2] = {
        {"imperialTeaspoons", "teaspoons"},
        {"imperialTablespoons", "tablespoons"},
        {"imperialFluidOunces", "fluidOunces"},
        {"imperialPints", "pints"},
        {"imperialQuarts", "quarts"},
    };
    for (size_t i = 0; i < sizeof(names) / sizeof(names[0]); i++)
    {
        if (strcmp(names[i][0], name) == 0)
        {
            return names[i][1];
        }
    }
    return NULL;
}

// The natural scale moves a measurement between the steps of its own system of units: a step is
// used from `from` base units on. `members` are the units that are scaled at all.
typedef struct {
    const char *name;
    double from;
} NSMFStep;

typedef struct {
    const char *className;
    const char *members;
    NSMFStep steps[5];
} NSMFLadder;

// The thresholds reproduce the values observed on Mac OS X 10.14.4 and macOS 26.7.3; where the
// observations leave a range (inches to feet, yards to miles) a round number in it is used.
static const NSMFLadder NSMFLadders[] = {
    {"NSUnitLength", " kilometers meters decimeters centimeters millimeters ",
     {{"kilometers", 1000}, {"meters", 0.001}, {"millimeters", 0}}},
    {"NSUnitLength", " miles yards feet inches ",
     {{"miles", 804.672}, {"yards", 274.32}, {"feet", 1.8288}, {"inches", 0}}},
    {"NSUnitMass", " kilograms grams milligrams ", {{"kilograms", 0.001}, {"grams", 0}}},
    {"NSUnitMass", " shortTons poundsMass ounces ",
     {{"shortTons", 453.59237}, {"poundsMass", 0.45359237}, {"ounces", 0}}},
    {"NSUnitVolume", " kiloliters liters deciliters centiliters milliliters ",
     {{"kiloliters", 1000}, {"liters", 0.001}, {"centiliters", 0}}},
    {"NSUnitVolume", " gallons quarts pints cups fluidOunces tablespoons teaspoons ",
     {{"gallons", 3.785411784}, {"quarts", 2.839}, {"cups", 0.118}, {"fluidOunces", 0}}},
};

// The unit of the same system in which the value is shown. A unit on no ladder and NaN are left
// alone.
static inline const char *NSMFNaturalUnit(const char *className, const char *name, double baseValue)
{
    double magnitude = fabs(baseValue);
    char member[64];
    snprintf(member, sizeof(member), " %s ", name);
    for (size_t l = 0; l < sizeof(NSMFLadders) / sizeof(NSMFLadders[0]); l++)
    {
        const NSMFLadder *ladder = &NSMFLadders[l];
        if (strcmp(ladder->className, className) != 0 || strstr(ladder->members, member) == NULL
            || isnan(magnitude))
        {
            continue;
        }
        int step = 0;
        // the tolerance absorbs the rounding of a conversion to base units
        while (ladder->steps[step].from > 0 && magnitude < ladder->steps[step].from * (1 - 1e-12))
        {
            step++;
        }
        return ladder->steps[step].name;
    }
    return name;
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
