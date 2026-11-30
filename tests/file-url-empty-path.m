// Guest test: an empty path gives no file URL and no file, without an exception. Observed on macOS 27.2.1
// (arm64): +[NSURL fileURLWithPath:@""] and +fileURLWithPath:@"" isDirectory:NO return nil,
// -[NSFileManager fileExistsAtPath:@"" isDirectory:] returns NO, and -fileSystemRepresentationWithPath:@""
// raises NSInvalidArgumentException. Teams' video effects (SlimCV) call +fileURLWithPath: with an empty path.
#import <Foundation/Foundation.h>

static int failures;

static void report(const char *name, BOOL ok)
{
    printf("%s: %s\n", ok ? "PASS" : "FAIL", name);
    if (!ok)
        failures++;
}

int main(void)
{
    @autoreleasepool {
        NSURL *url = (NSURL *) @"unset";
        @try { url = [NSURL fileURLWithPath:@""]; } @catch (NSException *e) { url = (NSURL *) @"threw"; }
        report("fileURLWithPath: empty -> nil", url == nil);

        url = (NSURL *) @"unset";
        @try { url = [NSURL fileURLWithPath:@"" isDirectory:NO]; } @catch (NSException *e) { url = (NSURL *) @"threw"; }
        report("fileURLWithPath:isDirectory: empty -> nil", url == nil);

        BOOL exists = YES, threw = NO, isDir = NO;
        @try { exists = [[NSFileManager defaultManager] fileExistsAtPath:@"" isDirectory:&isDir]; } @catch (NSException *e) { threw = YES; }
        report("fileExistsAtPath:isDirectory: empty -> NO", !threw && !exists);

        threw = NO;
        @try { [[NSFileManager defaultManager] fileSystemRepresentationWithPath:@""]; } @catch (NSException *e) { threw = [e.name isEqualToString:NSInvalidArgumentException]; }
        report("fileSystemRepresentationWithPath: empty raises", threw);

        url = [NSURL fileURLWithPath:@"/tmp"];
        report("fileURLWithPath: /tmp still works", url != nil && [url.path isEqualToString:@"/tmp"]);
    }
    return failures ? 1 : 0;
}
