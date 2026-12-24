// CFLAGS: -framework Foundation
#import <Foundation/Foundation.h>
#import <CoreFoundation/CoreFoundation.h>
#include <stdio.h>
#include <string.h>

static int failures;
#define expect(cond, what) do { if (!(cond)) { printf("FAIL: %s\n", what); failures++; } } while (0)

static void churn_heap(NSUInteger size)
{
    for (int i = 0; i < 16; i++)
    {
        NSMutableData *tmp = [[NSMutableData alloc] initWithLength:size];
        if (tmp != nil)
        {
            memset([tmp mutableBytes], 0x5A, size);
            [tmp release];
        }
    }
}

int main(void)
{
    NSNumber *num = [[NSNumber alloc] initWithInt:42];
    NSDictionary *payload = [[NSDictionary alloc] initWithObjectsAndKeys:
        @"value", @"key",
        num, @"num",
        nil];
    [num release];
    NSSet *classes = [[NSSet alloc] initWithObjects:
        [NSDictionary class], [NSString class], [NSNumber class], nil];

    // Case 1: encodedData is retained and autoreleased by the enclosing pool.
    @autoreleasepool {
        NSKeyedArchiver *archiver = [[NSKeyedArchiver alloc] initRequiringSecureCoding:YES];
        [archiver encodeObject:payload forKey:@"payload"];
        NSData *data = nil;
        @autoreleasepool {
            data = [archiver encodedData];
            expect(data != nil, "case1: encodedData non-nil");
            if (data != nil)
            {
                expect(CFGetRetainCount((CFTypeRef)data) == 2,
                    "case1: retain count is 2 inside inner pool (archiver + pool)");
            }
        }
        if (data != nil)
        {
            expect(CFGetRetainCount((CFTypeRef)data) == 1,
                "case1: retain count drops to 1 after inner pool drain");
        }
        [archiver release];
    }

    // Case 2: initRequiringSecureCoding:YES, release archiver before reading encodedData.
    @autoreleasepool {
        NSKeyedArchiver *archiver = [[NSKeyedArchiver alloc] initRequiringSecureCoding:YES];
        [archiver encodeObject:payload forKey:NSKeyedArchiveRootObjectKey];
        NSData *data = [archiver encodedData];
        NSUInteger expectedLen = [data length];
        [archiver release];
        churn_heap(expectedLen > 0 ? expectedLen : 64);
        expect(data != nil && [data length] == expectedLen && expectedLen > 0,
            "case2: encodedData survives archiver release");
        NSError *err = nil;
        id decoded = [NSKeyedUnarchiver unarchivedObjectOfClasses:classes fromData:data error:&err];
        expect(err == nil && [decoded isEqual:payload],
            "case2: secure unarchive matches payload after archiver release");
    }

    // Case 3: init (legacy), release archiver before unarchiveObjectWithData:.
    @autoreleasepool {
        NSKeyedArchiver *archiver = [[NSKeyedArchiver alloc] init];
        [archiver encodeObject:payload forKey:NSKeyedArchiveRootObjectKey];
        NSData *data = [archiver encodedData];
        NSUInteger expectedLen = [data length];
        [archiver release];
        churn_heap(expectedLen > 0 ? expectedLen : 64);
        expect(data != nil && [data length] == expectedLen && expectedLen > 0,
            "case3: legacy encodedData survives archiver release");
        id decoded = [NSKeyedUnarchiver unarchiveObjectWithData:data];
        expect([decoded isEqual:payload],
            "case3: legacy unarchiveObjectWithData matches payload after archiver release");
    }

    // Case 4: initForWritingWithMutableData:, release both buffer and archiver.
    @autoreleasepool {
        NSMutableData *buf = [[NSMutableData alloc] init];
        NSKeyedArchiver *archiver = [[NSKeyedArchiver alloc] initForWritingWithMutableData:buf];
        [archiver encodeObject:payload forKey:NSKeyedArchiveRootObjectKey];
        NSData *data = [archiver encodedData];
        NSUInteger expectedLen = [data length];
        expect(data == buf, "case4: encodedData returns the backing mutable data");
        [buf release];
        [archiver release];
        churn_heap(expectedLen > 0 ? expectedLen : 64);
        expect(data != nil && [data length] == expectedLen && expectedLen > 0,
            "case4: encodedData survives buf and archiver release");
        id decoded = [NSKeyedUnarchiver unarchiveObjectWithData:data];
        expect([decoded isEqual:payload],
            "case4: unarchive matches payload after buf and archiver release");
    }

    // Case 5: repeated encodedData returns same instance and survives pool drain when retained.
    {
        NSData *kept = nil;
        NSUInteger expectedLen = 0;
        @autoreleasepool {
            NSKeyedArchiver *archiver = [[NSKeyedArchiver alloc] initRequiringSecureCoding:YES];
            [archiver encodeObject:payload forKey:NSKeyedArchiveRootObjectKey];
            NSData *d1 = [archiver encodedData];
            NSData *d2 = [archiver encodedData];
            expect(d1 != nil && d1 == d2, "case5: repeated encodedData returns same object");
            expectedLen = [d1 length];
            kept = [d1 retain];
            [archiver release];
        }
        expect(CFGetRetainCount((CFTypeRef)kept) == 1,
            "case5: explicitly retained encodedData has retain count 1 after pool drain");
        churn_heap(expectedLen > 0 ? expectedLen : 64);
        @autoreleasepool {
            NSError *err = nil;
            id decoded = [NSKeyedUnarchiver unarchivedObjectOfClasses:classes fromData:kept error:&err];
            expect(err == nil && [decoded isEqual:payload],
                "case5: retained encodedData decodes cleanly after pool drain");
        }
        [kept release];
    }

    [classes release];
    [payload release];

    if (failures) return 1;
    printf("PASS\n");
    return 0;
}
