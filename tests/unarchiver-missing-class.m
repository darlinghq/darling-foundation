/*
 * Copyright (C) 2026 Lubos Dolezel
 *
 * NSUnarchiver and a class the process does not have. An archive that names
 * such a class stops decoding with NSArchiverArchiveInconsistency and a reason
 * that names the class and says it was not loaded, instead of leaving the
 * caller's variables unset. Observed on Mac OS X 10.14.4 with a typedstream
 * archive of a view that holds an object of a class that does not exist:
 * "*** class error for 'NSNoSuchClassAbcdef': class not loaded".
 *
 * Usage: unarchiver-missing-class
 */
#import <Foundation/Foundation.h>
#include <stdio.h>

static int failures;

static void expect(BOOL ok, const char *what)
{
    if (!ok) {
        fprintf(stderr, "FAIL: %s\n", what);
        failures++;
    }
}

@interface ArchivedThing : NSObject <NSCoding>
@end

@implementation ArchivedThing
- (id) initWithCoder: (NSCoder *) coder
{
    return [super init];
}
- (void) encodeWithCoder: (NSCoder *) coder
{
}
@end

int main(void)
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    NSData *data = [NSArchiver archivedDataWithRootObject: [[[ArchivedThing alloc] init] autorelease]];

    // The class the archive names exists: it decodes.
    id thing = [NSUnarchiver unarchiveObjectWithData: data];
    expect([thing isKindOfClass: [ArchivedThing class]], "an archive of a known class decodes");

    // An archive of an object of a class the process does not have: the header,
    // the type "@", a new object of a new class named NSNoSuchClassAbcdef
    // (version 0, no superclass) and the end of the object.
    static const unsigned char bytes[] = {
        0x04, 0x0b, 't', 'y', 'p', 'e', 'd', 's', 't', 'r', 'e', 'a', 'm', 0x81, 0x03, 0xe8,
        0x84, 0x01, '@',
        0x84, 0x84, 0x84, 19, 'N', 'S', 'N', 'o', 'S', 'u', 'c', 'h', 'C', 'l', 'a', 's', 's', 'A', 'b', 'c', 'd', 'e', 'f',
        0x00, 0x85,
        0x86,
    };
    NSUnarchiver *unarchiver = [[[NSUnarchiver alloc] initForReadingWithData: [NSData dataWithBytes: bytes length: sizeof bytes]] autorelease];
    BOOL raised = NO;
    NSString *name = nil, *reason = nil;
    @try {
        [unarchiver decodeObject];
    } @catch (NSException *e) {
        raised = YES;
        name = [e name];
        reason = [e reason];
    }
    expect(raised, "an archive naming a class the process does not have raises");
    expect([name isEqualToString: @"NSArchiverArchiveInconsistency"], "the exception is NSArchiverArchiveInconsistency");
    expect(reason != nil && [reason rangeOfString: @"class not loaded"].location != NSNotFound, "the reason says the class is not loaded");
    expect(reason != nil && [reason rangeOfString: @"NSNoSuchClassAbcdef"].location != NSNotFound, "the reason names the class");

    [pool release];
    if (failures == 0) {
        printf("PASS\n");
    }
    return failures != 0;
}
