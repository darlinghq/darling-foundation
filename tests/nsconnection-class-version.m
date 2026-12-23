// Copyright (C) 2026 Darling Team
//
// The class versions a port coder reads are recorded in its connection under the class name, so that
// -[NSCoder versionForClassName:] returns them, for the decoded class and for its versioned superclass.
// One process: an NSUnkeyedPortCoder encodes an object and a second one over the same ports decodes it. No ARC.
// Build: clang -target <arch>-apple-macos... -framework Foundation nsconnection-class-version.m
#import <Foundation/Foundation.h>
#include <stdio.h>

@interface NSPortCoder (ClassVersionTest)
- (NSArray *) finishedComponents;
@end

static int failures;
#define CHECK(cond, message) do { if (!(cond)) { printf("FAIL line %d: %s\n", __LINE__, message); failures++; } } while (0)

@interface VersionedParent : NSObject <NSCoding>
@end
@implementation VersionedParent
- (void) encodeWithCoder: (NSCoder *) coder {}
- (id) initWithCoder: (NSCoder *) coder { return self; }
// Send the object itself, not a distant object proxy.
- (id) replacementObjectForPortCoder: (NSPortCoder *) coder { return self; }
@end

@interface VersionedChild : VersionedParent
@end
@implementation VersionedChild
@end

int main(void) {
    @autoreleasepool {
        [VersionedParent setVersion: 4];
        [VersionedChild setVersion: 9];
        NSPort *port = [NSPort port];
        NSConnection *connection = [NSConnection connectionWithReceivePort: port sendPort: port];
        CHECK(connection != nil, "no connection");
        Class coderClass = NSClassFromString(@"NSUnkeyedPortCoder");
        CHECK(coderClass != nil, "NSUnkeyedPortCoder not found");

        NSPortCoder *encoder = [[coderClass alloc] initWithReceivePort: port sendPort: port components: nil];
        [encoder encodeObject: [[[VersionedChild alloc] init] autorelease]];
        NSPortCoder *decoder = [[coderClass alloc] initWithReceivePort: port sendPort: port components: [encoder finishedComponents]];
        id decoded = [decoder decodeObject];
        CHECK([decoded isKindOfClass: [VersionedChild class]], "the object did not decode");

        CHECK([decoder versionForClassName: @"VersionedChild"] == 9, "version of the decoded class is not 9");
        CHECK([decoder versionForClassName: @"VersionedParent"] == 4, "version of the superclass is not 4");
        CHECK([decoder versionForClassName: @"NeverSent"] == 0, "a class that was not sent has a version");

        [encoder release];
        [decoder release];
        [connection invalidate];
    }
    printf(failures ? "FAILED fails=%d\n" : "PASSED fails=%d\n", failures);
    return failures != 0;
}
