/*
 Copyright (C) 2027 Lubos Dolezel

 Licensed under the MIT license, the same as the rest of this project.
*/
// What NSBundle does with URL and path arguments that name no bundle directory. Behaviour observed on
// macOS 10.14.4, 26.7.3 and 27.3: a nil URL and a URL that is not a file URL raise, a nil or empty path
// and a file that does not exist give nil.
#import <Foundation/Foundation.h>
#include <stdio.h>

static int failures;

static void expect(BOOL cond, const char *label)
{
    printf("%s %s\n", cond ? "PASS" : "FAIL", label);
    failures += !cond;
}

static void expectRaises(NSURL *url, BOOL factory, NSString *reason, const char *label)
{
    NSException *caught = nil;
    @try {
        if (factory)
            [NSBundle bundleWithURL:url];
        else
            [[[NSBundle alloc] initWithURL:url] release];
    } @catch (NSException *e) {
        caught = e;
    }
    BOOL ok = [[caught name] isEqualToString:NSInvalidArgumentException] && [[caught reason] isEqualToString:reason];
    expect(ok, label);
    if (!ok)
        printf("  got %s: %s\n", [[caught name] UTF8String], [[caught reason] UTF8String]);
}

int main(void)
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    NSString *nilReason = @"*** -[NSBundle initWithURL:]: nil URL argument";
    NSString *nonFileReason = @"*** -[NSBundle initWithURL:]: non-file URL argument";
    NSString *noPath = nil;
    NSURL *web = [NSURL URLWithString:@"http://example.invalid/x"];

    expectRaises(nil, YES, nilReason, "bundleWithURL: with nil raises");
    expectRaises(nil, NO, nilReason, "initWithURL: with nil raises");
    expectRaises(web, YES, nonFileReason, "bundleWithURL: with an http URL raises");
    expectRaises(web, NO, nonFileReason, "initWithURL: with an http URL raises");

    expect([NSBundle bundleWithPath:noPath] == nil, "bundleWithPath: with nil gives nil");
    expect([[NSBundle alloc] initWithPath:noPath] == nil, "initWithPath: with nil gives nil");
    expect([NSBundle bundleWithPath:@""] == nil, "bundleWithPath: with an empty string gives nil");
    expect([NSBundle bundleWithURL:[NSURL fileURLWithPath:@"/nonexistent/x"]] == nil,
        "bundleWithURL: with a missing file gives nil");

    [pool drain];
    return failures ? 1 : 0;
}
