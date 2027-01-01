// CFLAGS: -framework Foundation -Wno-nonnull
// Copyright (C) 2027 Marco Rolappe
//
// The NSString methods that read from a URL return nil for a nil URL, with the Cocoa error 262
// (NSFileReadUnsupportedSchemeError) if the caller asks for an error, and raise nothing. Pins the quirk in NSString.m.
// -[NSData initWithContentsOfURL:options:error:] does raise NSInvalidArgumentException for a nil URL.
// Expected values are what macOS 15.8.3 (arm64 and x86_64) does.
#import <Foundation/Foundation.h>
#include <stdio.h>
#include <unistd.h>

static int failures;

static void check(BOOL ok, const char *what)
{
    printf("%s: %s\n", ok ? "PASS" : "FAIL", what);
    failures += !ok;
}

typedef id (*Read)(NSURL *url, NSError **error);

static id stringWithEncoding(NSURL *url, NSError **error)
{
    return [NSString stringWithContentsOfURL:url encoding:NSUTF8StringEncoding error:error];
}

static id initWithEncoding(NSURL *url, NSError **error)
{
    return [[[NSString alloc] initWithContentsOfURL:url encoding:NSUTF8StringEncoding error:error] autorelease];
}

static id initWithUsedEncoding(NSURL *url, NSError **error)
{
    NSStringEncoding used = 0;
    return [[[NSString alloc] initWithContentsOfURL:url usedEncoding:&used error:error] autorelease];
}

static id stringWithUsedEncoding(NSURL *url, NSError **error)
{
    NSStringEncoding used = 0;
    return [NSString stringWithContentsOfURL:url usedEncoding:&used error:error];
}

static id dataWithOptions(NSURL *url, NSError **error)
{
    return [[[NSData alloc] initWithContentsOfURL:url options:0 error:error] autorelease];
}

static id dataWithoutOptions(NSURL *url, NSError **error)
{
    return [NSData dataWithContentsOfURL:url];
}

// The name of the exception that the call raises, nil if it returns.
static NSString *raised(Read read, NSError **error, id *result)
{
    @try
    {
        *result = read(nil, error);
    }
    @catch (NSException *exception)
    {
        return [exception name];
    }
    return nil;
}

static void checkString(const char *name, Read read, NSURL *file, NSURL *missing)
{
    char what[200];
    id result = @"unset";
    NSError *error = nil;
    NSString *exception = raised(read, &error, &result);
    snprintf(what, sizeof(what), "%s nil URL: returns nil (raised %s)", name, exception ? [exception UTF8String] : "nothing");
    check(exception == nil && result == nil, what);
    snprintf(what, sizeof(what), "%s nil URL: error is %s %ld", name, error ? [[error domain] UTF8String] : "nil", (long)[error code]);
    check([[error domain] isEqualToString:NSCocoaErrorDomain] && [error code] == 262, what);

    result = @"unset";
    exception = raised(read, NULL, &result);
    snprintf(what, sizeof(what), "%s nil URL, error NULL: returns nil (raised %s)", name, exception ? [exception UTF8String] : "nothing");
    check(exception == nil && result == nil, what);

    // controls: other URLs are not affected
    error = nil;
    snprintf(what, sizeof(what), "%s control: a file is read, no error", name);
    check([read(file, &error) isEqual:@"contents"] && error == nil, what);
    snprintf(what, sizeof(what), "%s control: a missing file is NSFileReadNoSuchFileError", name);
    check(read(missing, &error) == nil && [error code] == NSFileReadNoSuchFileError, what);
}

int main(void)
{
    @autoreleasepool
    {
        NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"nil-url-%d", getpid()]];
        NSURL *file = [NSURL fileURLWithPath:path];
        NSURL *missing = [NSURL fileURLWithPath:[path stringByAppendingString:@"-missing"]];
        [[@"contents" dataUsingEncoding:NSUTF8StringEncoding] writeToFile:path atomically:NO];

        checkString("+stringWithContentsOfURL:encoding:error:", stringWithEncoding, file, missing);
        checkString("-initWithContentsOfURL:encoding:error:", initWithEncoding, file, missing);
        checkString("-initWithContentsOfURL:usedEncoding:error:", initWithUsedEncoding, file, missing);

        checkString("+stringWithContentsOfURL:usedEncoding:error:", stringWithUsedEncoding, file, missing);

        // controls: NSData
        id result = nil;
        NSError *error = nil;
        check([raised(dataWithOptions, &error, &result) isEqualToString:NSInvalidArgumentException],
              "control: -[NSData initWithContentsOfURL:options:error:] raises NSInvalidArgumentException");
        check([raised(dataWithOptions, NULL, &result) isEqualToString:NSInvalidArgumentException],
              "control: the same, error NULL");
        result = @"unset";
        check(raised(dataWithoutOptions, NULL, &result) == nil && result == nil, "control: +[NSData dataWithContentsOfURL:] returns nil");

        unlink([path fileSystemRepresentation]);
    }
    printf("%s: %d failed checks\n", failures ? "FAIL" : "PASS", failures);
    return failures != 0;
}
