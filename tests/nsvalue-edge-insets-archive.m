// Copyright (C) 2026 Lubos Dolezel
//
// An NSValue holding NSEdgeInsets in a keyed archive. macOS 10.14.4 and 26.7.3 (x86_64) write it with
// NS.special 12 and the four NS.edgeval keys, and read such an archive back as an NSEdgeInsets value
// (black-box observation; this test passes on 26.7.3). It covers a value archived here and one written
// the way macOS writes it.
#import <Foundation/Foundation.h>
#include <stdio.h>
#include <string.h>

static int failures;
#define CHECK(cond) do { if (!(cond)) { printf("FAIL line %d: %s\n", __LINE__, #cond); failures++; } } while (0)

// Writes the fields of an edge insets value as macOS archives them, under the class name NSValue.
@interface MacInsets : NSObject <NSCoding>
@end

@implementation MacInsets
- (void)encodeWithCoder:(NSCoder *)coder
{
    [coder encodeInteger:12 forKey:@"NS.special"];
    [coder encodeDouble:1 forKey:@"NS.edgeval.top"];
    [coder encodeDouble:2 forKey:@"NS.edgeval.left"];
    [coder encodeDouble:3 forKey:@"NS.edgeval.bottom"];
    [coder encodeDouble:4 forKey:@"NS.edgeval.right"];
}
- (id)initWithCoder:(NSCoder *)coder
{
    return [super init];
}
@end

static BOOL sameInsets(NSEdgeInsets a, NSEdgeInsets b)
{
    return a.top == b.top && a.left == b.left && a.bottom == b.bottom && a.right == b.right;
}

static id decode(NSData *data)
{
    @try {
        return [NSKeyedUnarchiver unarchiveObjectWithData:data];
    } @catch (NSException *e) {
        printf("decoding raised %s: %s\n", [[e name] UTF8String], [[e reason] UTF8String]);
        return nil;
    }
}

int main(void)
{
    @autoreleasepool {
        NSEdgeInsets insets = NSEdgeInsetsMake(1, 2, 3, 4);

        // A value archived here: NS.special 12 and the four keys
        NSValue *value = [NSValue valueWithEdgeInsets:insets];
        NSData *data = [NSKeyedArchiver archivedDataWithRootObject:value];
        NSDictionary *plist = [NSPropertyListSerialization propertyListWithData:data options:0 format:NULL error:NULL];
        NSDictionary *fields = nil;
        for (id object in plist[@"$objects"])
            if ([object isKindOfClass:[NSDictionary class]] && object[@"NS.special"] != nil)
                fields = object;
        CHECK(fields != nil);
        CHECK([fields[@"NS.special"] integerValue] == 12);
        CHECK([fields[@"NS.edgeval.top"] doubleValue] == 1 && [fields[@"NS.edgeval.left"] doubleValue] == 2);
        CHECK([fields[@"NS.edgeval.bottom"] doubleValue] == 3 && [fields[@"NS.edgeval.right"] doubleValue] == 4);

        NSValue *back = decode(data);
        CHECK([back isKindOfClass:[NSValue class]]);
        CHECK(back != nil && strcmp([back objCType], @encode(NSEdgeInsets)) == 0);
        CHECK(back != nil && sameInsets([back edgeInsetsValue], insets));
        CHECK(back != nil && [back isEqual:value]);

        // An archive written as macOS writes it
        NSMutableData *macData = [NSMutableData data];
        NSKeyedArchiver *archiver = [[NSKeyedArchiver alloc] initForWritingWithMutableData:macData];
        [archiver setClassName:@"NSValue" forClass:[MacInsets class]];
        [archiver encodeObject:[[[MacInsets alloc] init] autorelease] forKey:NSKeyedArchiveRootObjectKey];
        [archiver finishEncoding];
        [archiver release];
        NSValue *mac = decode(macData);
        CHECK([mac isKindOfClass:[NSValue class]]);
        CHECK(mac != nil && strcmp([mac objCType], @encode(NSEdgeInsets)) == 0);
        CHECK(mac != nil && sameInsets([mac edgeInsetsValue], insets));
    }
    if (failures == 0)
        printf("PASS: NSEdgeInsets values in keyed archives\n");
    return failures != 0;
}
