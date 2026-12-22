// -[NSBundle classNamed:] loads the bundle's code first and returns nil if that
// fails. Link nsbundle-principal-class-plugin.m as the executable of a bundle
// and pass the bundle's path. Exits non-zero on failure.
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#include <stdio.h>

static int failures = 0;

static void expect(BOOL condition, const char *what)
{
    if (!condition)
    {
        printf("FAIL %s\n", what);
        failures++;
    }
}

// A bundle whose executable is not loadable code.
static NSBundle *brokenBundle(void)
{
    NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:
        [NSString stringWithFormat:@"class-named-%d.bundle", [[NSProcessInfo processInfo] processIdentifier]]];
    NSString *macOS = [path stringByAppendingPathComponent:@"Contents/MacOS"];
    [[NSFileManager defaultManager] createDirectoryAtPath:macOS withIntermediateDirectories:YES attributes:nil error:NULL];
    NSDictionary *info = [NSDictionary dictionaryWithObject:@"broken" forKey:@"CFBundleExecutable"];
    [info writeToFile:[path stringByAppendingPathComponent:@"Contents/Info.plist"] atomically:YES];
    [[@"not code" dataUsingEncoding:NSUTF8StringEncoding]
        writeToFile:[macOS stringByAppendingPathComponent:@"broken"] atomically:YES];
    return [NSBundle bundleWithPath:path];
}

int main(int argc, char **argv)
{
    if (argc != 2)
        return 2;
    @autoreleasepool {
        NSBundle *bundle = [NSBundle bundleWithPath:[NSString stringWithUTF8String:argv[1]]];
        expect(objc_lookUpClass("DarlingBundleNSObjectPrincipal") == Nil, "plug-in not yet loaded");
        Class cls = [bundle classNamed:@"DarlingBundleNSObjectPrincipal"];
        expect(cls != Nil && cls == objc_lookUpClass("DarlingBundleNSObjectPrincipal"), "class from the bundle");
        expect([bundle isLoaded], "the bundle is loaded");

        NSBundle *broken = brokenBundle();
        expect(broken != nil && [broken classNamed:@"NSString"] == Nil, "nil when loading fails");
        [[NSFileManager defaultManager] removeItemAtPath:[broken bundlePath] error:NULL];
    }
    printf("%s\n", failures ? "FAIL" : "PASS");
    return failures ? 1 : 0;
}
