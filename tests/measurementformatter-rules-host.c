// The choices of NSMeasurementFormatter that run on any host; see measurementformatter-rules-host.sh.
#include <stdio.h>
#include <string.h>
#include "NSMeasurementFormatterRules.h"

static int failures;

#define EXPECT(condition) \
    do { if (!(condition)) { printf("FAIL line %d: %s\n", __LINE__, #condition); failures++; } } while (0)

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

    fprintf(stderr, "%s\n", failures == 0 ? "PASS" : "FAIL");
    return failures != 0;
}
