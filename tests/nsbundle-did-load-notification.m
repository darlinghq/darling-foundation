// NSBundleDidLoadNotification: posted once, when a bundle loads its code, with
// the names of the loaded classes; not for code that is already in the process
// or that fails to load. Link nsbundle-did-load-notification-plugin.m as the
// executable of a bundle and pass the bundle's path and how to load it: "load",
// "principalClass" or "threads" (two -load calls at once). Each needs its own
// process. Exits non-zero on failure.
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#include <stdio.h>
#include <unistd.h>

static int failures = 0;
// The threads mode's start barrier.
static int arrived = 0;

@interface NSObject (DarlingBundlePlugin)
+ (NSBundle *)bundleInLoad;
+ (BOOL)loadedInLoad;
@end

static void expect(BOOL condition, const char *what)
{
    if (!condition)
    {
        printf("FAIL %s\n", what);
        failures++;
    }
}

@interface Observer : NSObject
{
@public
    int count;
    NSBundle *bundle;
    NSArray *classes;
    NSConditionLock *done;
    NSConditionLock *loaders;
}
@end

@implementation Observer

// The lock's condition counts the threads that have finished.
- (void)loadBundle:(NSBundle *)unloaded
{
    @autoreleasepool
    {
        // Spin until both threads are here, so that their loads overlap.
        __sync_add_and_fetch(&arrived, 1);
        while (__sync_add_and_fetch(&arrived, 0) < 2)
        {
        }
        BOOL loaded = [unloaded load];
        [loaders lock];
        expect(loaded, "load on a thread");
        [loaders unlockWithCondition:[loaders condition] + 1];
    }
}

- (void)useBundle:(NSBundle *)loadedBundle
{
    @autoreleasepool
    {
        BOOL usable = [loadedBundle isLoaded] && [loadedBundle load] && [loadedBundle principalClass] != Nil;
        [done lock];
        [done unlockWithCondition:usable ? 1 : 2];
    }
}

- (void)didLoad:(NSNotification *)notification
{
    @synchronized(self)
    {
        count++;
    }
    [bundle release];
    bundle = [[notification object] retain];
    [classes release];
    classes = [[[notification userInfo] objectForKey:NSLoadedClasses] retain];

    [done release];
    done = [[NSConditionLock alloc] initWithCondition:0];
    expect([bundle isLoaded] && [bundle principalClass] != Nil, "bundle usable in the observer");
    [NSThread detachNewThreadSelector:@selector(useBundle:) toTarget:self withObject:bundle];
    if ([done lockWhenCondition:1 beforeDate:[NSDate dateWithTimeIntervalSinceNow:10]])
    {
        [done unlock];
    }
    else
    {
        expect(NO, "bundle usable from a second thread in the observer");
    }
}

@end

// A bundle whose executable is not loadable code.
static NSBundle *brokenBundle(void)
{
    NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:
        [NSString stringWithFormat:@"did-load-%d.bundle", [[NSProcessInfo processInfo] processIdentifier]]];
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
    if (argc != 3)
        return 2;
    // A deadlock must not hang the test run.
    alarm(60);
    @autoreleasepool {
        Observer *observer = [[[Observer alloc] init] autorelease];
        [[NSNotificationCenter defaultCenter] addObserver:observer
                                                 selector:@selector(didLoad:)
                                                     name:NSBundleDidLoadNotification
                                                   object:nil];

        expect([[NSBundle mainBundle] load], "main bundle load");
        NSBundle *foundation = [NSBundle bundleWithPath:@"/System/Library/Frameworks/Foundation.framework"];
        expect([foundation load], "linked framework load");
        expect(observer->count == 0, "no notification for code already loaded");

        NSBundle *broken = brokenBundle();
        expect(broken != nil && ![broken load], "broken bundle does not load");
        expect(observer->count == 0, "no notification for a failed load");
        [[NSFileManager defaultManager] removeItemAtPath:[broken bundlePath] error:NULL];

        // Resolved, as +bundleForClass: resolves the path of the executable.
        NSString *path = [[NSString stringWithUTF8String:argv[1]] stringByResolvingSymlinksInPath];
        NSBundle *bundle = [NSBundle bundleWithPath:path];
        expect(objc_lookUpClass("DarlingDidLoadPrincipal") == Nil, "plug-in not yet loaded");
        NSString *how = [NSString stringWithUTF8String:argv[2]];
        if ([how isEqualToString:@"load"])
        {
            expect([bundle load], "load");
        }
        else if ([how isEqualToString:@"principalClass"])
        {
            expect([bundle principalClass] != Nil, "principal class");
        }
        else if ([how isEqualToString:@"threads"])
        {
            observer->loaders = [[[NSConditionLock alloc] initWithCondition:0] autorelease];
            for (int i = 0; i < 2; i++)
            {
                [NSThread detachNewThreadSelector:@selector(loadBundle:) toTarget:observer withObject:bundle];
            }
            if ([observer->loaders lockWhenCondition:2 beforeDate:[NSDate dateWithTimeIntervalSinceNow:30]])
            {
                [observer->loaders unlock];
            }
            else
            {
                // Going on could block on the bundle's lock.
                printf("FAIL both loads return\n");
                fflush(stdout);
                _exit(1);
            }
        }
        else
        {
            return 2;
        }
        expect(observer->count == 1, "one notification");
        Class principal = NSClassFromString(@"DarlingDidLoadPrincipal");
        expect([principal loadedInLoad], "load from +load");
        expect([principal bundleInLoad] == bundle, "the same bundle in +load");
        expect(observer->bundle == bundle, "the object is the bundle");
        NSSet *want = [NSSet setWithObjects:@"DarlingDidLoadOther", @"DarlingDidLoadPrincipal", nil];
        expect([observer->classes count] == 2 && [[NSSet setWithArray:observer->classes] isEqualToSet:want],
               "NSLoadedClasses");

        expect([bundle load] && [bundle loadAndReturnError:NULL], "second load");
        expect(observer->count == 1, "no notification on a second load");

        [[NSNotificationCenter defaultCenter] removeObserver:observer];
    }
    printf("%s\n", failures ? "FAIL" : "PASS");
    return failures ? 1 : 0;
}
