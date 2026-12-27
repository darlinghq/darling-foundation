// CFLAGS: -framework Foundation
// Copyright (C) 2026 Darling contributors
//
// A task whose spawned process is disclaimed starts it as its own responsible process, so the children of that process name
// it as theirs. Not in the public headers; observed on macOS 26.7.3, where every check passes.
//
// Prints PASS or FAIL lines, then ALL PASSED or FAILED n.
#import <Foundation/Foundation.h>
#include <mach-o/dyld.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>

extern int responsibility_get_pid_responsible_for_pid(int pid);

@interface NSTask (Disclaimed)
- (BOOL)isSpawnedProcessDisclaimed;
- (void)setSpawnedProcessDisclaimed:(BOOL)disclaimed;
@end

static int failures;

static void expect(const char *what, int got, int want)
{
    printf("%s: %s (%d)\n", got == want ? "PASS" : "FAIL", what, got);
    failures += got != want;
}

static NSTask *task(NSString *mode)
{
    char path[4096];
    uint32_t size = sizeof(path);
    _NSGetExecutablePath(path, &size);
    NSTask *result = [[[NSTask alloc] init] autorelease];
    result.launchPath = [NSString stringWithUTF8String:path];
    result.arguments = [NSArray arrayWithObject:mode];
    return result;
}

static int status(NSTask *task)
{
    [task launch];
    [task waitUntilExit];
    return task.terminationStatus;
}

int main(int argc, char **argv)
{
    @autoreleasepool {
        alarm(30);
        if (argc > 1 && strcmp(argv[1], "who") == 0)
            return responsibility_get_pid_responsible_for_pid(getpid()) == getppid();
        if (argc > 1 && strcmp(argv[1], "child") == 0)
            return status(task(@"who"));

        NSTask *plain = task(@"child");
        if (![plain respondsToSelector:@selector(setSpawnedProcessDisclaimed:)]) {
            printf("FAIL: NSTask has no -setSpawnedProcessDisclaimed:\nFAILED 1\n");
            return 1;
        }
        expect("not disclaimed by default", plain.isSpawnedProcessDisclaimed, NO);
        expect("the child of a plain task's process does not name it", status(plain), 0);

        NSTask *disclaimed = task(@"child");
        [disclaimed setSpawnedProcessDisclaimed:YES];
        expect("disclaimed", disclaimed.isSpawnedProcessDisclaimed, YES);
        expect("the child of a disclaimed process names it", status(disclaimed), 1);
        expect("still disclaimed after the end", disclaimed.isSpawnedProcessDisclaimed, YES);

        NSTask *undone = task(@"child");
        [undone setSpawnedProcessDisclaimed:YES];
        [undone setSpawnedProcessDisclaimed:NO];
        expect("not disclaimed any more", undone.isSpawnedProcessDisclaimed, NO);
        expect("the child of that process does not name it", status(undone), 0);

        NSTask *missing = task(@"child");
        missing.launchPath = @"/nonexistent";
        [missing setSpawnedProcessDisclaimed:YES];
        NSError *error = nil;
        expect("a missing program is not launched", [missing launchAndReturnError:&error], NO);
        expect("and gives an error", error != nil, YES);
    }
    if (failures) printf("FAILED %d\n", failures); else printf("ALL PASSED\n");
    return failures;
}
