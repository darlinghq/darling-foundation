// Copyright (C) 2026 Lubos Dolezel
//
// NSDeallocateObject(nil) does nothing. An object whose -dealloc ends in NSDeallocateObject (made by
// NSAllocateObject, or by NSCopyObject) is destroyed and freed exactly once: its weak references are
// cleared and its associated objects released, and a double free would show with MallocScribble=1.
// Build without ARC, with -fobjc-weak.
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#include <stdio.h>

static int failures, deallocs, heldReleases;
#define CHECK(c, m) do { if (!(c)) { printf("FAIL %s\n", m); failures++; } } while (0)

@interface Owner : NSObject { @public id _held; } @end
@implementation Owner
- (void) dealloc { deallocs++; [_held release]; NSDeallocateObject(self); return; [super dealloc]; }
@end

@interface Held : NSObject @end
@implementation Held
- (void) dealloc { heldReleases++; [super dealloc]; }
@end

int main(void) {
    @autoreleasepool {
        NSDeallocateObject(nil);

        for (int i = 0; i < 1000; i++) {
            Owner *original = [[Owner alloc] init];
            original->_held = [[Held alloc] init];
            Owner *copy = NSCopyObject(original, 0, NULL);
            copy->_held = [original->_held retain];
            [copy release];
            [original release];
        }
        CHECK(deallocs == 2000, "every object deallocated through NSDeallocateObject is deallocated once");
        CHECK(heldReleases == 1000, "the objects they held are released once");

        Owner *tracked = [[Owner alloc] init];
        __weak id weak = tracked;
        int before = heldReleases;
        Held *associated = [[Held alloc] init];
        objc_setAssociatedObject(tracked, &failures, associated, OBJC_ASSOCIATION_RETAIN);
        [associated release];
        [tracked release];
        CHECK(weak == nil, "weak references to the object are cleared");
        CHECK(heldReleases == before + 1, "associated objects of the object are released");

        for (int i = 0; i < 100; i++) {
            Owner *extra = NSAllocateObject([Owner class], 256, NULL);
            memset((char *) extra + class_getInstanceSize([Owner class]), 0xAB, 256);
            [extra release];
        }
    }
    printf(failures ? "FAIL\n" : "PASS\n");
    return failures != 0;
}
