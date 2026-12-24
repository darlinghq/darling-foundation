/*
 * Guest test for NSUserDefaults objectForKey: leak fix, nil key handling,
 * domain precedence, stringArrayForKey: stack/heap paths, and setVolatileDomain:.
 */
#import <Foundation/Foundation.h>
#include <limits.h>
#include <stdio.h>
#include <unistd.h>

static int fails = 0;
static void check(int ok, const char *name)
{
    if (ok) {
        printf("PASS %s\n", name);
    } else {
        printf("FAIL %s\n", name);
        fails++;
    }
}

int main(void)
{
    @autoreleasepool {
        NSUserDefaults *ud = [[NSUserDefaults alloc] initWithSuiteName:@"org.darlinghq.test.udfast"];
        NSString *dynVal = [NSString stringWithFormat:@"persisted-value-%d-padding", (int)getpid()];
        [ud setObject:dynVal forKey:@"k_pref"];
        [ud setObject:@"from_pref" forKey:@"k_arg"];
        [ud registerDefaults:[NSDictionary dictionaryWithObjectsAndKeys:@"from_reg", @"k_reg", @"from_reg", @"k_pref", nil]];
        [ud setVolatileDomain:[NSDictionary dictionaryWithObject:@"from_arg" forKey:@"k_arg"] forName:NSArgumentDomain];

        check([ud objectForKey:nil] == nil, "objectForKey:nil returns nil");
        check([[ud objectForKey:@"k_arg"] isEqualToString:@"from_arg"], "NSArgumentDomain overrides persistent");
        check([[ud objectForKey:@"k_pref"] isEqualToString:dynVal], "persistent overrides NSRegistrationDomain");
        check([[ud objectForKey:@"k_reg"] isEqualToString:@"from_reg"], "falls back to NSRegistrationDomain");

        id first = [ud objectForKey:@"k_pref"];
        CFIndex rc0 = CFGetRetainCount((CFTypeRef)first);
        for (int i = 0; i < 50; i++) {
            @autoreleasepool {
                (void)[ud objectForKey:@"k_pref"];
            }
        }
        CFIndex rc1 = CFGetRetainCount((CFTypeRef)first);
        check(rc0 > 0 && rc0 < LONG_MAX && rc1 == rc0, "repeated objectForKey: does not leak retain count");

        NSMutableArray *mixed = [NSMutableArray array];
        for (int i = 0; i < 300; i++)
            [mixed addObject:(i % 2 == 0) ? (id)[NSString stringWithFormat:@"s%d", i] : (id)[NSNumber numberWithInt:i]];
        [ud setObject:mixed forKey:@"k_sa"];
        NSArray *sa = [ud stringArrayForKey:@"k_sa"];
        check([sa count] == 150 && [[sa objectAtIndex:0] isEqualToString:@"s0"] && [[sa objectAtIndex:149] isEqualToString:@"s298"],
              "stringArrayForKey: >256 filters non-strings cleanly");

        [ud setObject:[NSArray arrayWithObjects:@"a", [NSNumber numberWithInt:1], @"b", nil] forKey:@"k_sa_small"];
        NSArray *saSmall = [ud stringArrayForKey:@"k_sa_small"];
        check([saSmall count] == 2 && [[saSmall objectAtIndex:1] isEqualToString:@"b"],
              "stringArrayForKey: <=256 filters non-strings cleanly");

        [ud setVolatileDomain:[NSDictionary dictionaryWithObject:@"v2" forKey:@"k_reg2"] forName:NSRegistrationDomain];
        check([[ud objectForKey:@"k_reg"] isEqualToString:@"from_reg"] &&
              [[ud objectForKey:@"k_reg2"] isEqualToString:@"v2"],
              "setVolatileDomain: merges into existing domain");

        [ud removeObjectForKey:@"k_pref"];
        [ud removeObjectForKey:@"k_arg"];
        [ud removeObjectForKey:@"k_sa"];
        [ud removeObjectForKey:@"k_sa_small"];
        [ud release];
    }
    return fails != 0;
}
