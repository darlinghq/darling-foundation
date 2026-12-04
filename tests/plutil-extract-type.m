// Copyright (C) 2026 Lubos Dolezel
// Guest test: plutil -type, -extract (raw, json, xml1, binary1) and -convert json, checked against the output
// of plutil on macOS 26.7.3 (the same program run natively gives the same results; -extract and -type do not
// exist on 10.14.4). The plutil to test is $PLUTIL, default /usr/bin/plutil. No ARC.
#import <Foundation/Foundation.h>
#include <spawn.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/wait.h>
#include <unistd.h>

extern char **environ;
static int failures;
static NSString *plutil;

static void report_check(const char *name, BOOL ok)
{
    printf("%s: %s\n", ok ? "PASS" : "FAIL", name);
    if (!ok)
        failures++;
}

/* Runs plutil with ARGS; returns its standard output, and the exit status through STATUS. */
static NSString *run(NSArray *args, int *status)
{
    int out[2];
    pipe(out);
    posix_spawn_file_actions_t actions;
    posix_spawn_file_actions_init(&actions);
    posix_spawn_file_actions_adddup2(&actions, out[1], STDOUT_FILENO);
    posix_spawn_file_actions_addopen(&actions, STDERR_FILENO, "/dev/null", O_WRONLY, 0);
    posix_spawn_file_actions_addclose(&actions, out[0]);
    NSUInteger count = [args count];
    char **argv = calloc(count + 2, sizeof(char *));
    argv[0] = (char *)[plutil fileSystemRepresentation];
    for (NSUInteger i = 0; i < count; i++)
        argv[i + 1] = (char *)[[args objectAtIndex:i] UTF8String];
    pid_t pid;
    int rc = posix_spawn(&pid, argv[0], &actions, NULL, argv, environ);
    close(out[1]);
    NSMutableData *data = [NSMutableData data];
    char buffer[4096];
    ssize_t got;
    while ((got = read(out[0], buffer, sizeof(buffer))) > 0)
        [data appendBytes:buffer length:got];
    close(out[0]);
    int wait_status = 0;
    if (rc == 0)
        waitpid(pid, &wait_status, 0);
    *status = rc != 0 ? -1 : (WIFEXITED(wait_status) ? WEXITSTATUS(wait_status) : -2);
    posix_spawn_file_actions_destroy(&actions);
    free(argv);
    NSString *text = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    return [text autorelease];
}

/* Failure: a non-zero status and nothing on standard output. */
static BOOL out_fails(NSArray *args)
{
    int status;
    NSString *text = run(args, &status);
    return status != 0 && [text length] == 0;
}

static BOOL out_is(NSArray *args, NSString *expected, int expected_status)
{
    int status;
    NSString *text = run(args, &status);
    if (status != expected_status || (expected && ![text isEqualToString:expected]))
        printf("  got status %d, output \"%s\"\n", status, [text UTF8String]);
    return status == expected_status && (expected == nil || [text isEqualToString:expected]);
}

int main(void)
{
    @autoreleasepool {
        const char *env = getenv("PLUTIL");
        plutil = [NSString stringWithUTF8String:env ? env : "/usr/bin/plutil"];
        NSString *dir = [NSString stringWithFormat:@"/tmp/plutil-extract.%d", getpid()];
        [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:NULL];
        NSString *path = [dir stringByAppendingPathComponent:@"a.plist"];
        NSString *xml =
            @"<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n"
            "<!DOCTYPE plist PUBLIC \"-//Apple//DTD PLIST 1.0//EN\" \"http://www.apple.com/DTDs/PropertyList-1.0.dtd\">\n"
            "<plist version=\"1.0\"><dict>"
            "<key>name</key><string>hello</string><key>count</key><integer>42</integer>"
            "<key>ratio</key><real>1.5</real><key>flag</key><true/><key>off</key><false/>"
            "<key>blob</key><data>aGVsbG8=</data><key>when</key><date>2024-01-15T12:00:00Z</date>"
            "<key>list</key><array><string>x</string><integer>7</integer><dict><key>k</key><string>v</string></dict></array>"
            "<key>a.b</key><string>dotted</string>"
            "<key>nest</key><dict><key>inner</key><dict><key>leaf</key><integer>1</integer></dict></dict>"
            "</dict></plist>\n";
        [xml writeToFile:path atomically:NO encoding:NSUTF8StringEncoding error:NULL];
        NSString *json = [dir stringByAppendingPathComponent:@"j.plist"];
        [@"<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n"
          "<!DOCTYPE plist PUBLIC \"-//Apple//DTD PLIST 1.0//EN\" \"http://www.apple.com/DTDs/PropertyList-1.0.dtd\">\n"
          "<plist version=\"1.0\"><dict><key>t</key><true/><key>l</key><array><integer>1</integer><string>b</string></array></dict></plist>\n"
            writeToFile:json atomically:NO encoding:NSUTF8StringEncoding error:NULL];

        // -type
        report_check("type string", out_is(@[@"-type", @"name", path], @"string\n", 0));
        report_check("type integer", out_is(@[@"-type", @"count", path], @"integer\n", 0));
        report_check("type float", out_is(@[@"-type", @"ratio", path], @"float\n", 0));
        report_check("type bool", out_is(@[@"-type", @"flag", path], @"bool\n", 0));
        report_check("type data", out_is(@[@"-type", @"blob", path], @"data\n", 0));
        report_check("type date", out_is(@[@"-type", @"when", path], @"date\n", 0));
        report_check("type array", out_is(@[@"-type", @"list", path], @"array\n", 0));
        report_check("type dictionary", out_is(@[@"-type", @"nest", path], @"dictionary\n", 0));
        report_check("type through an array index", out_is(@[@"-type", @"list.1", path], @"integer\n", 0));
        report_check("type through nested dictionaries", out_is(@[@"-type", @"nest.inner.leaf", path], @"integer\n", 0));
        report_check("type of a key with an escaped dot", out_is(@[@"-type", @"a\\.b", path], @"string\n", 0));
        report_check("type of a missing key fails", out_fails(@[@"-type", @"missing", path]));
        report_check("type of an index past the end fails", out_fails(@[@"-type", @"list.9", path]));
        report_check("type below a string fails", out_fails(@[@"-type", @"name.x", path]));
        report_check("type -expect matching", out_is(@[@"-type", @"name", @"-expect", @"string", path], @"string\n", 0));
        report_check("type -expect not matching fails", out_fails(@[@"-type", @"name", @"-expect", @"integer", path]));

        // -extract raw: to standard output without -o, newline unless -n
        report_check("raw string", out_is(@[@"-extract", @"name", @"raw", @"-o", @"-", path], @"hello\n", 0));
        report_check("raw string without -o prints to standard output", out_is(@[@"-extract", @"name", @"raw", path], @"hello\n", 0));
        report_check("raw string -n has no newline", out_is(@[@"-extract", @"name", @"raw", @"-n", @"-o", @"-", path], @"hello", 0));
        report_check("raw integer", out_is(@[@"-extract", @"count", @"raw", @"-o", @"-", path], @"42\n", 0));
        report_check("raw float has six decimals", out_is(@[@"-extract", @"ratio", @"raw", @"-o", @"-", path], @"1.500000\n", 0));
        report_check("raw bool", out_is(@[@"-extract", @"flag", @"raw", @"-o", @"-", path], @"true\n", 0));
        report_check("raw data is base64", out_is(@[@"-extract", @"blob", @"raw", @"-o", @"-", path], @"aGVsbG8=\n", 0));
        report_check("raw date is ISO 8601", out_is(@[@"-extract", @"when", @"raw", @"-o", @"-", path], @"2024-01-15T12:00:00Z\n", 0));
        report_check("raw array is its count", out_is(@[@"-extract", @"list", @"raw", @"-o", @"-", path], @"3\n", 0));
        report_check("raw dictionary lists its keys", out_is(@[@"-extract", @"nest", @"raw", @"-o", @"-", path], @"inner\n", 0));
        report_check("raw -expect mismatch fails", out_fails(@[@"-extract", @"name", @"raw", @"-expect", @"integer", @"-o", @"-", path]));
        report_check("raw of a missing key fails", out_fails(@[@"-extract", @"missing", @"raw", @"-o", @"-", path]));
        report_check("unknown format fails", out_fails(@[@"-extract", @"name", @"bogus", @"-o", @"-", path]));
        NSString *rawFile = [dir stringByAppendingPathComponent:@"raw.out"];
        report_check("raw to a file", out_is(@[@"-extract", @"name", @"raw", @"-o", rawFile, path], @"", 0));
        report_check("raw in a file has no newline", [[NSString stringWithContentsOfFile:rawFile encoding:NSUTF8StringEncoding error:NULL] isEqualToString:@"hello"]);
        report_check("the input is left alone by raw", [[NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:NULL] isEqualToString:xml]);

        // -extract json / xml1 / binary1
        report_check("json of a dictionary", out_is(@[@"-extract", @"nest.inner", @"json", @"-o", @"-", path], @"{\"leaf\":1}", 0));
        report_check("json of an array", out_is(@[@"-extract", @"list", @"json", @"-o", @"-", path], @"[\"x\",7,{\"k\":\"v\"}]", 0));
        report_check("json of a nested dictionary", out_is(@[@"-extract", @"list.2", @"json", @"-o", @"-", path], @"{\"k\":\"v\"}", 0));
        report_check("json of a string fails", out_fails(@[@"-extract", @"name", @"json", @"-o", @"-", path]));
        report_check("json of a dictionary with data and dates fails", out_fails(@[@"-convert", @"json", @"-o", @"-", path]));
        report_check("xml1 of an integer", out_is(@[@"-extract", @"nest.inner.leaf", @"xml1", @"-o", @"-", path],
            @"<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n"
            "<!DOCTYPE plist PUBLIC \"-//Apple//DTD PLIST 1.0//EN\" \"http://www.apple.com/DTDs/PropertyList-1.0.dtd\">\n"
            "<plist version=\"1.0\">\n<integer>1</integer>\n</plist>\n", 0));
        NSString *bin = [dir stringByAppendingPathComponent:@"b.plist"];
        report_check("binary1 to a file", out_is(@[@"-extract", @"nest.inner", @"binary1", @"-o", bin, path], @"", 0));
        NSData *binData = [NSData dataWithContentsOfFile:bin];
        NSPropertyListFormat format = 0;
        id decoded = binData ? [NSPropertyListSerialization propertyListWithData:binData options:0 format:&format error:NULL] : nil;
        report_check("the file holds the extracted dictionary in binary format", format == NSPropertyListBinaryFormat_v1_0 && [decoded isEqual:@{ @"leaf": @1 }]);

        // -extract and -convert json replace the input
        report_check("convert json to standard output", out_is(@[@"-convert", @"json", @"-o", @"-", json], nil, 0));
        report_check("extract json replaces the input", out_is(@[@"-extract", @"l", @"json", json], @"", 0));
        report_check("the replaced input is the JSON text", [[NSString stringWithContentsOfFile:json encoding:NSUTF8StringEncoding error:NULL] isEqualToString:@"[1,\"b\"]"]);

        // -lint and usage
        report_check("lint of a good file", out_is(@[@"-lint", path], [NSString stringWithFormat:@"%@: OK\n", path], 0));
        report_check("lint of a missing file fails", out_fails(@[@"-lint", [dir stringByAppendingPathComponent:@"none"]]));
        report_check("no arguments is an error", out_fails(@[]));

        [[NSFileManager defaultManager] removeItemAtPath:dir error:NULL];
    }
    puts(failures ? "FAILED" : "ALL PASSED");
    return failures ? 1 : 0;
}
