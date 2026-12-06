// +[NSDictionary dictionaryWithContentsOfURL:error:] and -[NSDictionary initWithContentsOfURL:error:] report why a
// property list file could not be loaded: a missing file is the Cocoa "no such file" error (NSFileReadNoSuchFileError),
// the same error a plain NSData read of that file gives, and an unparsable file or one whose root is not a dictionary
// is NSFileReadCorruptFileError; a file that loads leaves the error alone. +[NSArray arrayWithContentsOfURL:error:] does the same (a file that is not an array is also NSFileReadCorruptFileError). Run unchanged on the Apple
// stack and on ours. MRC.
#import <Foundation/Foundation.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>

static int failures;
static void expect(BOOL ok, const char *what) {
    fprintf(stderr, "%s: %s\n", ok ? "PASS" : "FAIL", what);
    if (!ok) failures++;
}
static BOOL isCocoa(NSError *e, NSInteger code) { return e && [[e domain] isEqualToString:NSCocoaErrorDomain] && [e code] == code; }

int main(void) {
    @autoreleasepool {
        NSString *dir = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"dict-url-error-%d", getpid()]];
        [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:NULL];
        NSURL *missing = [NSURL fileURLWithPath:[dir stringByAppendingPathComponent:@"absent.plist"]];
        NSURL *good = [NSURL fileURLWithPath:[dir stringByAppendingPathComponent:@"good.plist"]];
        NSURL *junk = [NSURL fileURLWithPath:[dir stringByAppendingPathComponent:@"junk.plist"]];
        NSURL *list = [NSURL fileURLWithPath:[dir stringByAppendingPathComponent:@"list.plist"]];
        [@{ @"k": @"v" } writeToURL:good atomically:NO];
        [@[ @1, @2 ] writeToURL:list atomically:NO];
        [[NSData dataWithBytes:"\x01\x02<<not a plist{{" length:17] writeToURL:junk atomically:NO];

        NSError *ref = nil;
        (void)[NSData dataWithContentsOfURL:missing options:0 error:&ref];
        expect(isCocoa(ref, NSFileReadNoSuchFileError), "control: a plain NSData read of the missing file is NSFileReadNoSuchFileError");

        NSError *err = nil;
        expect([NSDictionary dictionaryWithContentsOfURL:missing error:&err] == nil, "missing: dictionaryWithContentsOfURL:error: is nil");
        expect(isCocoa(err, NSFileReadNoSuchFileError), "missing: the error is NSCocoaErrorDomain NSFileReadNoSuchFileError");
        err = nil;
        expect([[NSDictionary alloc] initWithContentsOfURL:missing error:&err] == nil, "missing: initWithContentsOfURL:error: is nil");
        expect(isCocoa(err, NSFileReadNoSuchFileError), "missing: init error is NSFileReadNoSuchFileError");
        err = nil;
        expect([NSMutableDictionary dictionaryWithContentsOfURL:missing error:&err] == nil && isCocoa(err, NSFileReadNoSuchFileError), "missing: NSMutableDictionary too");
        expect([NSDictionary dictionaryWithContentsOfURL:missing error:NULL] == nil, "missing: NULL error pointer is fine");

        err = nil;
        expect([NSArray arrayWithContentsOfURL:missing error:&err] == nil && isCocoa(err, NSFileReadNoSuchFileError), "missing: arrayWithContentsOfURL:error: is nil with NSFileReadNoSuchFileError");

        err = nil;
        expect([NSDictionary dictionaryWithContentsOfURL:junk error:&err] == nil, "junk: nil");
        expect(isCocoa(err, NSFileReadCorruptFileError), "junk: NSCocoaErrorDomain NSFileReadCorruptFileError");

        err = nil;
        expect([NSDictionary dictionaryWithContentsOfURL:list error:&err] == nil, "an array file is not a dictionary: nil");
        expect(isCocoa(err, NSFileReadCorruptFileError), "an array file: NSCocoaErrorDomain NSFileReadCorruptFileError");

        err = nil;
        expect([NSArray arrayWithContentsOfURL:junk error:&err] == nil && isCocoa(err, NSFileReadCorruptFileError), "array of junk: nil with NSFileReadCorruptFileError");
        err = nil;
        expect([NSArray arrayWithContentsOfURL:good error:&err] == nil && isCocoa(err, NSFileReadCorruptFileError), "dictionary file as array: nil with NSFileReadCorruptFileError");
        err = nil;
        expect([[NSArray arrayWithContentsOfURL:list error:&err] isEqual:(@[ @1, @2 ])] && err == nil, "array file: loads, error stays nil");

        err = nil;
        expect([NSDictionary dictionaryWithContentsOfURL:nil error:&err] == nil, "a nil URL gives nil without raising (dictionary)");
        expect([NSArray arrayWithContentsOfURL:nil error:&err] == nil, "a nil URL gives nil without raising (array)");
        err = nil;
        expect([NSDictionary dictionaryWithContentsOfURL:list error:&err] == nil && [[[err userInfo] objectForKey:@"NSDebugDescription"] hasSuffix:@"did not contain a top-level dictionary value"], "the reason is the NSDebugDescription");

        err = nil;
        NSDictionary *d = [NSDictionary dictionaryWithContentsOfURL:good error:&err];
        expect([d isEqual:@{ @"k": @"v" }] && err == nil, "good: loads, error stays nil");
        err = nil;
        NSMutableDictionary *m = [NSMutableDictionary dictionaryWithContentsOfURL:good error:&err];
        BOOL mutated = NO;
        @try { [m setObject:@"x" forKey:@"y"]; mutated = [[m objectForKey:@"y"] isEqual:@"x"]; } @catch (id e) { }
        expect(mutated && [m objectForKey:@"k"] != nil && err == nil, "good: NSMutableDictionary can be changed");
        NSMutableArray *ma = [NSMutableArray arrayWithContentsOfURL:list error:&err];
        mutated = NO;
        @try { [ma addObject:@3]; mutated = [ma count] == 3; } @catch (id e) { }
        expect(mutated && err == nil, "good: NSMutableArray can be changed");
        err = nil;
        expect([[[NSDictionary alloc] initWithContentsOfURL:good error:&err] isEqual:@{ @"k": @"v" }] && err == nil, "good: initWithContentsOfURL:error:");

        [[NSFileManager defaultManager] removeItemAtPath:dir error:NULL];
    }
    fprintf(stderr, failures ? "FAILED %d\n" : "PASSED\n", failures);
    return failures != 0;
}
