// Copyright (C) 2026 Darling Team
//
// Guest test: -[NSString completePathIntoString:caseSensitive:matchesIntoArray:filterTypes:] and the deprecated
// +[NSMutableString] C-string initialisers.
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
        NSFileManager *fm = [NSFileManager defaultManager];
        NSString *dir = [NSTemporaryDirectory() stringByAppendingPathComponent:@"nsstring-complete"];
        [fm removeItemAtPath:dir error:NULL];
        [fm createDirectoryAtPath:[dir stringByAppendingPathComponent:@"only-dir"] withIntermediateDirectories:YES attributes:nil error:NULL];
        [@"" writeToFile:[dir stringByAppendingPathComponent:@"alpha.txt"] atomically:NO encoding:NSUTF8StringEncoding error:NULL];
        [@"" writeToFile:[dir stringByAppendingPathComponent:@"alpine.dat"] atomically:NO encoding:NSUTF8StringEncoding error:NULL];
        NSString *out = nil;
        NSArray *all = nil;
        NSString *base = [dir stringByAppendingPathComponent:@"alp"];
        NSUInteger n = [base completePathIntoString:&out caseSensitive:YES matchesIntoArray:&all filterTypes:nil];
        report("two matches", n == 2 && [all count] == 2);
        report("longest common prefix", [out isEqualToString:base]);
        report("matches are full paths in the receiver's spelling", [all[0] isEqualToString:[dir stringByAppendingPathComponent:@"alpha.txt"]] && [all[1] isEqualToString:[dir stringByAppendingPathComponent:@"alpine.dat"]]);
        n = [base completePathIntoString:&out caseSensitive:YES matchesIntoArray:&all filterTypes:@[@"txt"]];
        report("extension filter", n == 1 && [[out lastPathComponent] isEqualToString:@"alpha.txt"]);
        n = [[dir stringByAppendingPathComponent:@"ALPH"] completePathIntoString:&out caseSensitive:NO matchesIntoArray:NULL filterTypes:nil];
        report("case insensitive", n == 1);
        n = [[dir stringByAppendingPathComponent:@"ALPH"] completePathIntoString:&out caseSensitive:YES matchesIntoArray:NULL filterTypes:nil];
        report("case sensitive does not match other case", n == 0 && out == nil);
        n = [[dir stringByAppendingPathComponent:@"only"] completePathIntoString:&out caseSensitive:YES matchesIntoArray:NULL filterTypes:nil];
        report("a single directory match gets a trailing slash", n == 1 && [out hasSuffix:@"only-dir/"]);
        n = [[dir stringByAppendingString:@"/"] completePathIntoString:&out caseSensitive:YES matchesIntoArray:&all filterTypes:nil];
        report("a trailing slash lists the directory", n == 3);
        NSString *saved = [fm currentDirectoryPath];
        [fm changeCurrentDirectoryPath:dir];
        n = [@"alph" completePathIntoString:&out caseSensitive:YES matchesIntoArray:&all filterTypes:nil];
        report("a bare name completes in the working directory without './'", n == 1 && [all[0] isEqualToString:@"alpha.txt"] && [out isEqualToString:@"alpha.txt"]);
        [fm changeCurrentDirectoryPath:saved];
        NSMutableString *m = [[NSMutableString alloc] initWithCString:"hello world" length:5];
        report("NSMutableString initWithCString:length:", [m isEqualToString:@"hello"]);
        [m appendString:@"!"];
        report("the result is mutable", [m isEqualToString:@"hello!"]);
        report("NSMutableString initWithCString:", [[[NSMutableString alloc] initWithCString:"abc"] isEqualToString:@"abc"]);
    }
    printf("%s\n", failures ? "FAIL" : "PASS");
    return failures != 0;
}
