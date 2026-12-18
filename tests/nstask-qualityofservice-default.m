// Copyright (C) 2026 Lubos Dolezel
// Guest test: a fresh NSTask reports NSQualityOfServiceDefault and round-trips a set value.
// Prints "PASS name" or "FAIL name (got 0x..)" per check; exits 1 on any failure.
#import <Foundation/Foundation.h>
#include <stdio.h>

static int failures;

static void expect(const char *name, NSInteger got, NSInteger want) {
    if (got == want) {
        printf("PASS %s\n", name);
    } else {
        printf("FAIL %s (got 0x%lx)\n", name, (long)got);
        failures++;
    }
}

int main(void) {
    setvbuf(stdout, NULL, _IOLBF, 0);
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];

    NSTask *t = [[NSTask alloc] init];
    expect("task alloc/init default", t.qualityOfService, NSQualityOfServiceDefault);
    t.qualityOfService = NSQualityOfServiceUtility;
    expect("task setter round trip", t.qualityOfService, NSQualityOfServiceUtility);
    [t release];

    [pool release];
    return failures ? 1 : 0;
}
