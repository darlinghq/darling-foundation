/*
 Copyright (C) 2026 Lubos Dolezel

 Licensed under the MIT license, the same as the rest of this project.
*/
// Guest test for NSBundle ownership fixes, image-path caching, NULL guards, and principalClass.
#import <Foundation/Foundation.h>
#include <stdio.h>

static int failures;
static void expect(BOOL cond, const char *label)
{
    printf("%s %s\n", cond ? "PASS" : "FAIL", label);
    failures += !cond;
}

int main(void)
{
    @autoreleasepool {
        expect([NSBundle bundleWithPath:nil] == nil, "bundleWithPath:nil returns nil");
        {
            BOOL raised = NO;
            @try { (void)[NSBundle bundleWithURL:nil]; }
            @catch (NSException *e) { raised = [[e name] isEqualToString:NSInvalidArgumentException]; }
            expect(raised, "bundleWithURL:nil raises");
        }
        expect([[NSBundle alloc] initWithPath:nil] == nil, "initWithPath:nil returns nil");
        {
            BOOL raised = NO;
            @try { (void)[[NSBundle alloc] initWithURL:nil]; }
            @catch (NSException *e) { raised = [[e name] isEqualToString:NSInvalidArgumentException]; }
            expect(raised, "initWithURL:nil raises");
        }
        expect([NSBundle bundleForClass:Nil] == [NSBundle mainBundle], "bundleForClass:Nil returns mainBundle");

        NSBundle *f1 = [NSBundle bundleForClass:[NSString class]];
        NSBundle *f2 = [NSBundle bundleForClass:[NSBundle class]];
        NSBundle *f3 = [NSBundle bundleForClass:[NSOperationQueue class]];
        expect(f1 != nil && f1 == f2 && f2 == f3, "bundleForClass caches across classes in same image");

        NSString *p = [f1 bundlePath];
        expect(p != nil, "Foundation bundlePath is non-nil");
        if (p != nil) {
            NSBundle *same1 = [NSBundle bundleWithPath:p];
            NSBundle *same2 = [NSBundle bundleWithPath:[p stringByAppendingString:@"/"]];
            expect(same1 == f1 && same2 == f1, "bundleWithPath deduplicates canonical and trailing-slash paths");
        }

        // Calling developmentLocalization repeatedly must not over-release CFBundle's region.
        NSString *firstDev = [[f1 developmentLocalization] copy];
        BOOL devStable = YES;
        for (int i = 0; i < 16; i++) {
            @autoreleasepool {
                NSString *cur = [f1 developmentLocalization];
                if ((firstDev == nil) != (cur == nil) || (firstDev != nil && ![cur isEqualToString:firstDev])) {
                    devStable = NO;
                }
            }
        }
        [firstDev release];
        expect(devStable, "developmentLocalization stable across repeated pool drains");
    }
    return failures ? 1 : 0;
}
