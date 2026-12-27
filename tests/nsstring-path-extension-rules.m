// CFLAGS: -framework Foundation
// When a path has an extension, for plain strings and for the strings that hold paths (NSPathStore2).
#import <Foundation/Foundation.h>
#include <stdio.h>

static int failures;

static void same(NSString *path, const char *what, NSString *got, NSString *expected)
{
    if ([got isEqualToString:expected])
    {
        return;
    }
    printf("FAIL: %s of \"%s\" (%s) is \"%s\", not \"%s\"\n", what, [path UTF8String], object_getClassName(path), [got UTF8String], [expected UTF8String]);
    failures++;
}

static void checkPath(NSString *path, NSString *extension, NSString *rest)
{
    same(path, "extension", [path pathExtension], extension);
    same(path, "the path without extension", [path stringByDeletingPathExtension], rest);
}

int main(void)
{
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    // A name, its extension and the name without it
    static const unichar rightToLeft[] = { 'a', '.', 0x202e, 'b' }, mark[] = { 'a', '.', 'b', 0x200f }, isolate[] = { 'a', '.', 0x2066 };
    NSArray *names = @[
        @[ @"a", @"", @"a" ], @[ @"a.", @"", @"a." ], @[ @"a.b", @"b", @"a" ], @[ @"a.b.c", @"c", @"a.b" ], @[ @"a..b", @"b", @"a." ],
        @[ @".a", @"", @".a" ], @[ @".a.b", @"b", @".a" ], @[ @"..a", @"", @"..a" ], @[ @"...a", @"", @"...a" ], @[ @"....a", @"a", @"..." ],
        @[ @".", @"", @"." ], @[ @"..", @"", @".." ], @[ @"...", @"", @"..." ],
        @[ @"a.b c", @"", @"a.b c" ], @[ @"a. b", @"", @"a. b" ], @[ @"a b.c", @"c", @"a b" ], @[ @" .b", @"b", @" " ],
        @[ @"a.\u00e9", @"\u00e9", @"a" ], @[ @"a.b\tc", @"b\tc", @"a" ], @[ @"a.b:c", @"b:c", @"a" ],
    ];
    for (NSArray *name in names)
    {
        checkPath(name[0], name[1], name[2]);
        checkPath([name[0] stringByAppendingString:@"/"], name[1], name[2]);
        checkPath([name[0] stringByAppendingString:@"//"], name[1], name[2]);
        NSString *rest = [@"/x.y/" stringByAppendingString:name[2]];
        checkPath([@"/x.y/" stringByAppendingString:name[0]], name[1], rest);
        checkPath([@"/x.y//" stringByAppendingString:name[0]], name[1], rest);
        checkPath([@"/x.y" stringByAppendingPathComponent:name[0]], name[1], rest);
        NSString *stored = [NSString pathWithComponents:@[ @"/x.y", name[0] ]];
        same(stored, "class", [NSString stringWithUTF8String:object_getClassName(stored)], @"NSPathStore2");
        checkPath(stored, name[1], rest);
    }
    // Signs that change the direction of the text
    NSString *barred[] = { [NSString stringWithCharacters:rightToLeft length:4], [NSString stringWithCharacters:mark length:4],
        [NSString stringWithCharacters:isolate length:3] };
    for (int i = 0; i < 3; i++)
    {
        checkPath(barred[i], @"", barred[i]);
        checkPath([@"/x" stringByAppendingPathComponent:barred[i]], @"", [@"/x/" stringByAppendingString:barred[i]]);
        checkPath([NSString pathWithComponents:@[ @"/x", barred[i] ]], @"", [@"/x/" stringByAppendingString:barred[i]]);
    }
    checkPath(@"", @"", @"");
    checkPath(@"/", @"", @"/");
    checkPath(@"//", @"", @"/");

    puts(failures ? "FAILED" : "PASS");
    [pool drain];
    return failures != 0;
}
