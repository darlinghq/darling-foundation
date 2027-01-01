// CFLAGS: -framework Foundation
// Copyright (C) 2027 Darling contributors
//
// -encodeBytes:length: and -decodeBytesWithReturnedLength: on the keyed coders, among other values without keys
// (NSCoder reference), and damaged archives. Manual reference counting.
#import <Foundation/Foundation.h>
#include <stdio.h>
#include <string.h>

#define LARGE 100000

static int failures;
static unsigned char large[LARGE];

static void expect(BOOL ok, const char *what)
{
    if (!ok)
    {
        failures++;
        printf("FAIL %s\n", what);
    }
}

static BOOL same(const void *bytes, NSUInteger length, const void *wanted, NSUInteger wantedLength)
{
    return length == wantedLength && (wantedLength == 0 || (bytes != NULL && memcmp(bytes, wanted, wantedLength) == 0));
}

@interface Blob : NSObject <NSCoding> { @public BOOL ok; } @end
@implementation Blob
- (void)encodeWithCoder:(NSCoder *)coder
{
    int before = 1, after = 3;
    [coder encodeValueOfObjCType:@encode(int) at:&before];
    [coder encodeBytes:"bytes" length:5];
    [coder encodeObject:@"between"];
    [coder encodeBytes:"" length:0];
    [coder encodeBytes:large length:LARGE];
    [coder encodeBytes:NULL length:0];
    [coder encodeValueOfObjCType:@encode(int) at:&after];
}
- (id)initWithCoder:(NSCoder *)coder
{
    if ((self = [super init]))
    {
        int before = 0, after = 0;
        NSUInteger first = 99, empty = 99, big = 99, none = 99;
        [coder decodeValueOfObjCType:@encode(int) at:&before];
        void *bytes = [coder decodeBytesWithReturnedLength:&first];
        BOOL firstOk = same(bytes, first, "bytes", 5);
        id between = [coder decodeObject];
        void *nothing = [coder decodeBytesWithReturnedLength:&empty];
        void *block = [coder decodeBytesWithReturnedLength:&big];
        BOOL blockOk = same(block, big, large, LARGE);
        void *null = [coder decodeBytesWithReturnedLength:&none];
        [coder decodeValueOfObjCType:@encode(int) at:&after];
        (void)nothing;
        ok = before == 1 && firstOk && [between isEqual:@"between"] && empty == 0 && blockOk && null == NULL &&
             none == 0 && after == 3;
    }
    return self;
}
@end

static NSData *archive(id object, const void *bytes, NSUInteger length, NSPropertyListFormat format)
{
    NSMutableData *data = [NSMutableData data];
    NSKeyedArchiver *archiver = [[NSKeyedArchiver alloc] initForWritingWithMutableData:data];
    [archiver setOutputFormat:format];
    if (object != nil)
        [archiver encodeObject:object forKey:@"root"];
    else
        [archiver encodeBytes:bytes length:length];
    [archiver finishEncoding];
    [archiver release];
    return data;
}

static void testRoundTrip(NSPropertyListFormat format)
{
    Blob *blob = [[[Blob alloc] init] autorelease];
    Blob *result = [NSKeyedUnarchiver unarchiveObjectWithData:archive(blob, NULL, 0, format)];
    expect(result != nil && result->ok, "nested round trip");

    NSKeyedUnarchiver *unarchiver =
        [[NSKeyedUnarchiver alloc] initForReadingWithData:archive(nil, "top level", 9, format)];
    NSUInteger length = 0;
    void *bytes = [unarchiver decodeBytesWithReturnedLength:&length];
    [unarchiver release];
    expect(same(bytes, length, "top level", 9), "bytes outlive the unarchiver");
}

// Expects nil bytes and a zero length, with an error if the archive is damaged.
static void expectNothing(NSData *data, BOOL damaged, const char *what)
{
    NSKeyedUnarchiver *unarchiver = [[NSKeyedUnarchiver alloc] initForReadingFromData:data error:NULL];
    NSUInteger length = 99;
    void *bytes = [unarchiver decodeBytesWithReturnedLength:&length];
    expect(bytes == NULL && length == 0 && ([unarchiver error] != nil) == damaged, what);
    [unarchiver release];
}

static void testDamaged(NSPropertyListFormat format)
{
    NSData *data = archive(nil, "abc", 3, format);
    NSMutableDictionary *plist = [NSPropertyListSerialization propertyListWithData:data
        options:NSPropertyListMutableContainers format:NULL error:NULL];
    NSMutableDictionary *top = [plist objectForKey:@"$top"];
    [top setObject:@"text" forKey:@"$0"];
    expectNothing([NSPropertyListSerialization dataWithPropertyList:plist format:format options:0 error:NULL],
                  YES, "a string instead of bytes");
    [top setObject:[NSNumber numberWithInt:7] forKey:@"$0"];
    expectNothing([NSPropertyListSerialization dataWithPropertyList:plist format:format options:0 error:NULL],
                  YES, "a number instead of bytes");
    [top removeObjectForKey:@"$0"];
    expectNothing([NSPropertyListSerialization dataWithPropertyList:plist format:format options:0 error:NULL],
                  NO, "no entry");
}

static void testLength(void)
{
    // In a binary property list 20 bytes of data are 0x4f, then the integer 0x10 0x14, then the bytes.
    NSMutableData *data = [NSMutableData dataWithData:
        archive(nil, "01234567890123456789", 20, NSPropertyListBinaryFormat_v1_0)];
    unsigned char *all = [data mutableBytes];
    NSUInteger at = 0;
    while (at + 3 < [data length] && !(all[at] == 0x4f && all[at + 1] == 0x10 && all[at + 2] == 20))
        at++;
    expect(at + 3 < [data length] && [data length] < 255, "data object found");
    if (at + 3 >= [data length])
        return;
    all[at + 2] = 255;
    expectNothing(data, YES, "a length past the end");

    NSKeyedUnarchiver *unarchiver = [[NSKeyedUnarchiver alloc] initForReadingWithData:data];
    BOOL raised = NO;
    @try
    {
        NSUInteger length;
        [unarchiver decodeBytesWithReturnedLength:&length];
    }
    @catch (NSException *exception)
    {
        raised = [[exception name] isEqualToString:NSInvalidUnarchiveOperationException];
    }
#ifdef DARLING
    // macOS does not raise here; Darling checks every length against the archive.
    expect(raised, "a length past the end raises");
#endif
    [unarchiver release];

    all[at + 2] = 20;
    all[at + 1] = 0x1f; // not a size an integer can have
    expectNothing(data, YES, "a bad length integer");
}

int main(void)
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    for (int i = 0; i < LARGE; i++)
        large[i] = (unsigned char)(i * 7);
    testRoundTrip(NSPropertyListBinaryFormat_v1_0);
    testRoundTrip(NSPropertyListXMLFormat_v1_0);
    testDamaged(NSPropertyListBinaryFormat_v1_0);
    testDamaged(NSPropertyListXMLFormat_v1_0);
    testLength();
    [pool drain];
    printf(failures ? "%d FAILURES\n" : "PASS\n", failures);
    return failures != 0;
}
