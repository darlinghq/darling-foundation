// Copyright (C) 2027 Cristian Magherusan-Stanciu
//
// A caller that catches an exception of a nested object reads its later keys from its own object again, in XML and in
// binary archives: when the object raises, when it is an element of a collection, and when -awakeAfterUsingCoder:
// raises.
#import <Foundation/Foundation.h>
#include <stdio.h>

static int failures;
static void expect(BOOL ok, const char *format, const char *what)
{
    printf("%s %s: %s\n", ok ? "PASS" : "FAIL", format, what);
    if (!ok)
        failures++;
}

@interface Raiser : NSObject <NSCoding>
@end
@implementation Raiser
- (void)encodeWithCoder:(NSCoder *)coder {}
- (instancetype)initWithCoder:(NSCoder *)coder
{
    [NSException raise:NSGenericException format:@"no value"];
    return nil;
}
@end

@interface LateRaiser : NSObject <NSCoding>
@end
@implementation LateRaiser
- (void)encodeWithCoder:(NSCoder *)coder {}
- (instancetype)initWithCoder:(NSCoder *)coder { return [super init]; }
- (id)awakeAfterUsingCoder:(NSCoder *)coder
{
    [NSException raise:NSGenericException format:@"no value"];
    return nil;
}
@end

@interface Holder : NSObject <NSCoding> {
@public
    id bad;
    NSString *after;
    BOOL raised;
}
@end
@implementation Holder
- (void)encodeWithCoder:(NSCoder *)coder
{
    [coder encodeObject:bad forKey:@"bad"];
    [coder encodeObject:@"after" forKey:@"after"];
}
- (instancetype)initWithCoder:(NSCoder *)coder
{
    if ((self = [super init]) != nil) {
        @try {
            [coder decodeObjectForKey:@"bad"];
        } @catch (NSException *exception) {
            raised = YES;
        }
        after = [[coder decodeObjectForKey:@"after"] retain];
    }
    return self;
}
- (void)dealloc
{
    [after release];
    [super dealloc];
}
@end

static void attempt(id bad, NSPropertyListFormat format, const char *what)
{
    const char *name = format == NSPropertyListXMLFormat_v1_0 ? "XML" : "binary";
    @autoreleasepool {
        Holder *holder = [[[Holder alloc] init] autorelease];
        holder->bad = bad;
        NSMutableData *data = [NSMutableData data];
        NSKeyedArchiver *archiver = [[[NSKeyedArchiver alloc] initForWritingWithMutableData:data] autorelease];
        [archiver setOutputFormat:format];
        [archiver encodeObject:holder forKey:@"root"];
        [archiver encodeObject:@"sibling" forKey:@"sibling"];
        [archiver finishEncoding];
        @try {
            NSKeyedUnarchiver *unarchiver = [[[NSKeyedUnarchiver alloc] initForReadingWithData:data] autorelease];
            Holder *copy = [unarchiver decodeObjectForKey:@"root"];
            expect(copy->raised && [copy->after isEqual:@"after"] &&
                       [[unarchiver decodeObjectForKey:@"sibling"] isEqual:@"sibling"],
                   name, what);
        } @catch (NSException *exception) {
            printf("  %s\n", [[exception description] UTF8String]);
            expect(NO, name, what);
        }
    }
}

int main(void)
{
    @autoreleasepool {
        NSPropertyListFormat formats[] = {NSPropertyListXMLFormat_v1_0, NSPropertyListBinaryFormat_v1_0};
        for (int i = 0; i < 2; i++) {
            Raiser *raiser = [[[Raiser alloc] init] autorelease];
            attempt(raiser, formats[i], "an object");
            attempt(@[ @"one", raiser ], formats[i], "an array element");
            attempt(@{ @"key" : raiser }, formats[i], "a dictionary value");
            attempt([[[LateRaiser alloc] init] autorelease], formats[i], "awakeAfterUsingCoder:");
        }
    }
    if (failures)
        printf("FAILED %d\n", failures);
    else
        printf("ALL PASSED\n");
    return failures != 0;
}
