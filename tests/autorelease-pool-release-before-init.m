// Copyright (C) 2026 Lubos Dolezel
// Guest test: an NSAutoreleasePool is pushed by -init. Releasing (or draining) one that was allocated but not yet
// initialized does nothing, and it can still be initialized afterwards; releasing an initialized pool pops it.
// QUIRK test: see src/NSAutoreleasePool.m. Prints "N/N passed".
#import <Foundation/Foundation.h>
#include <stdio.h>

static int pass, total, deallocated;

static void expect(const char *label, int ok) {
    total++;
    pass += ok;
    printf("%s %s\n", ok ? "PASS" : "FAIL", label);
}

@interface Probe : NSObject
@end
@implementation Probe
- (void)dealloc {
    deallocated++;
    [super dealloc];
}
@end

int main(void) {
    NSAutoreleasePool *outer = [[NSAutoreleasePool alloc] init];

    // the sequence of a bridge that releases the result of +alloc before it sends -init
    NSAutoreleasePool *pool = [NSAutoreleasePool alloc];
    [[[Probe alloc] init] autorelease];	// belongs to the enclosing pool: the new pool has not been pushed
    [pool release];
    expect("release before init pops nothing", deallocated == 0);
    [pool drain];
    expect("drain before init pops nothing", deallocated == 0);
    pool = [pool init];
    expect("init after release gives a pool", pool != nil);
    [[[Probe alloc] init] autorelease];
    expect("nothing is freed while the pool is open", deallocated == 0);
    [pool release];
    expect("release after init pops the pool", deallocated == 1);

    // the ordinary sequence
    pool = [[NSAutoreleasePool alloc] init];
    [[[Probe alloc] init] autorelease];
    [[[Probe alloc] init] autorelease];
    [pool drain];
    expect("drain pops the pool", deallocated == 3);

    [outer release];
    expect("the enclosing pool frees what was autoreleased before the inner pool existed", deallocated == 4);

    printf("%d/%d passed\n", pass, total);
    return pass == total ? 0 : 1;
}
