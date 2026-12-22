// SPDX-License-Identifier: GPL-3.0-or-later
/* Runs -[NSDecimalNumber getValue:] against a mock class whose -doubleValue returns a stored double.
 * tests/nsdecimalnumber-getvalue-host.sh cuts the method from the source at build time. */
#define _GNU_SOURCE // ULONG_LONG_MAX, which the method used before
#include <limits.h>
#include <math.h>
#include <objc/runtime.h>
#include <stdio.h>
#include <string.h>

__attribute__((objc_root_class))
@interface NSDecimalNumber { Class isa; @public double value; }
+ (Class)class;
- (double)doubleValue;
- (void)getValue:(void *)buffer;
@end

@implementation NSDecimalNumber
+ (Class)class { return self; }
- (double)doubleValue { return value; }
#include GETVALUE_INC
@end

int main(void)
{
    // volatile: the values must not be known to the compiler
    static volatile double values[] = {0.5, -0.5, 1.5, 0, -3, NAN, 1e300, 1e-20};
    int count = sizeof(values) / sizeof(values[0]), failures = 0;
    NSDecimalNumber *number = class_createInstance([NSDecimalNumber class], 0);

    for (int i = 0; i < count; i++) {
        double expected = values[i];
        struct { double value; unsigned char guard[8]; } out;
        unsigned char untouched[sizeof(out.guard)];

        memset(&out, 0xaa, sizeof(out));
        memset(untouched, 0xaa, sizeof(untouched));
        number->value = expected;
        [number getValue:&out.value];

        if (memcmp(&out.value, &expected, sizeof(expected)) != 0) {
            printf("FAIL %g: got %g\n", expected, out.value);
            failures++;
        }
        if (memcmp(out.guard, untouched, sizeof(untouched)) != 0) {
            printf("FAIL %g: wrote past the double\n", expected);
            failures++;
        }
    }
    printf("%d cases, %d failures\n", count, failures);
    return failures != 0 || count != 8;
}
