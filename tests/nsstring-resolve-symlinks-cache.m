// CFLAGS: -fno-objc-arc -framework Foundation
#import <Foundation/Foundation.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>

@interface NSString (PrivateResolveSymlinks)
- (NSString *)_stringByResolvingSymlinksInPathUsingCache:(BOOL)shouldCache;
@end

@interface CustomTestString : NSString {
    NSString *_backing;
}
- (instancetype)initWithString:(NSString *)str;
@end

@implementation CustomTestString

- (instancetype)initWithString:(NSString *)str
{
    self = [super init];
    if (self != nil) {
        _backing = [str copy];
    }
    return self;
}

- (void)dealloc
{
    [_backing release];
    [super dealloc];
}

- (NSUInteger)length
{
    return [_backing length];
}

- (unichar)characterAtIndex:(NSUInteger)index
{
    return [_backing characterAtIndex:index];
}

@end

static int failures;

static void expect_ok(const char *name, int ok)
{
    printf("%s: %s\n", ok ? "PASS" : "FAIL", name);
    if (!ok) {
        failures++;
    }
}

int main(void)
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    NSFileManager *fm = [NSFileManager defaultManager];

    NSString *constStr = @"/tmp";
    NSMutableString *mutStr = [NSMutableString stringWithString:@"/tmp"];
    NSString *pathStoreStr = [NSString pathWithComponents:@[@"/", @"tmp"]];
    CustomTestString *customStr = [[[CustomTestString alloc] initWithString:@"/tmp"] autorelease];

    SEL sel = @selector(_stringByResolvingSymlinksInPathUsingCache:);
    expect_ok("constant NSString responds to selector", [constStr respondsToSelector:sel]);
    expect_ok("NSMutableString responds to selector", [mutStr respondsToSelector:sel]);
    expect_ok("NSPathStore2 responds to selector", [pathStoreStr respondsToSelector:sel]);
    expect_ok("custom NSString subclass responds to selector", [customStr respondsToSelector:sel]);

    char dirTemplate[] = "/tmp/nsstring-symlinks.XXXXXX";
    if (mkdtemp(dirTemplate) == NULL) {
        perror("mkdtemp");
        [pool drain];
        return 1;
    }

    NSString *root = [NSString stringWithUTF8String:dirTemplate];
    NSString *realDir = [root stringByAppendingPathComponent:@"realdir"];
    NSString *linkDir = [root stringByAppendingPathComponent:@"linkdir"];

    NSError *err = nil;
    BOOL ok = [fm createDirectoryAtPath:realDir
            withIntermediateDirectories:YES
                             attributes:nil
                                  error:&err];
    expect_ok("create realdir", ok);
    ok = [fm createSymbolicLinkAtPath:linkDir withDestinationPath:@"realdir" error:&err];
    expect_ok("create symlink linkdir -> realdir", ok);

    NSString *expected = [realDir stringByResolvingSymlinksInPath];
    NSString *linkResolvedPlain = [linkDir stringByResolvingSymlinksInPath];
    expect_ok("symlink resolves via stringByResolvingSymlinksInPath",
          [linkResolvedPlain isEqualToString:expected]);

    if ([linkDir respondsToSelector:sel]) {
        NSString *resYes = [linkDir _stringByResolvingSymlinksInPathUsingCache:YES];
        NSString *resNo = [linkDir _stringByResolvingSymlinksInPathUsingCache:NO];
        expect_ok("linkDir YES matches expected", [resYes isEqualToString:expected]);
        expect_ok("linkDir NO matches expected", [resNo isEqualToString:expected]);
    } else {
        expect_ok("linkDir responds to selector for resolution test", 0);
    }

    NSMutableString *mutLink = [NSMutableString stringWithString:linkDir];
    if ([mutLink respondsToSelector:sel]) {
        expect_ok("NSMutableString YES matches expected",
              [[mutLink _stringByResolvingSymlinksInPathUsingCache:YES] isEqualToString:expected]);
        expect_ok("NSMutableString NO matches expected",
              [[mutLink _stringByResolvingSymlinksInPathUsingCache:NO] isEqualToString:expected]);
    } else {
        expect_ok("NSMutableString responds to selector for resolution test", 0);
    }

    NSString *storeLink = [NSString pathWithComponents:[linkDir pathComponents]];
    if ([storeLink respondsToSelector:sel]) {
        expect_ok("NSPathStore2 YES matches expected",
              [[storeLink _stringByResolvingSymlinksInPathUsingCache:YES] isEqualToString:expected]);
        expect_ok("NSPathStore2 NO matches expected",
              [[storeLink _stringByResolvingSymlinksInPathUsingCache:NO] isEqualToString:expected]);
    } else {
        expect_ok("NSPathStore2 responds to selector for resolution test", 0);
    }

    CustomTestString *customLink = [[[CustomTestString alloc] initWithString:linkDir] autorelease];
    if ([customLink respondsToSelector:sel]) {
        expect_ok("custom NSString YES matches expected",
              [[customLink _stringByResolvingSymlinksInPathUsingCache:YES] isEqualToString:expected]);
        expect_ok("custom NSString NO matches expected",
              [[customLink _stringByResolvingSymlinksInPathUsingCache:NO] isEqualToString:expected]);
    } else {
        expect_ok("custom NSString responds to selector for resolution test", 0);
    }

    NSString *missing = [root stringByAppendingPathComponent:@"does-not-exist"];
    if ([missing respondsToSelector:sel]) {
        expect_ok("non-existent path YES returns input",
              [[missing _stringByResolvingSymlinksInPathUsingCache:YES] isEqualToString:missing]);
        expect_ok("non-existent path NO returns input",
              [[missing _stringByResolvingSymlinksInPathUsingCache:NO] isEqualToString:missing]);
    } else {
        expect_ok("missing path responds to selector", 0);
    }

    if ([@"" respondsToSelector:sel]) {
        expect_ok("empty string YES returns empty string",
              [[@"" _stringByResolvingSymlinksInPathUsingCache:YES] isEqualToString:@""]);
        expect_ok("empty string NO returns empty string",
              [[@"" _stringByResolvingSymlinksInPathUsingCache:NO] isEqualToString:@""]);
    } else {
        expect_ok("empty string responds to selector", 0);
    }

    [fm removeItemAtPath:root error:NULL];
    printf("%s\n", failures ? "FAILED" : "ALL PASSED");
    [pool drain];
    return failures != 0;
}
