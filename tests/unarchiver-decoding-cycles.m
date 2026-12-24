#import <Foundation/Foundation.h>
#include <stdio.h>

static int gFailures = 0;
static const char *gFormatLabel = "";

#define expect_true(cond, msg) do { \
    if (!(cond)) { \
        fprintf(stderr, "FAIL [%s]: %s\n", gFormatLabel, (msg)); \
        gFailures++; \
    } \
} while (0)

@interface CycleNode : NSObject <NSSecureCoding>
@property (nonatomic, retain) NSString *name;
@property (nonatomic, retain) CycleNode *peer;
@end

@implementation CycleNode

+ (BOOL)supportsSecureCoding
{
    return YES;
}

- (instancetype)initWithName:(NSString *)name
{
    self = [super init];
    if (self != nil)
    {
        _name = [name copy];
    }
    return self;
}

- (void)dealloc
{
    [_name release];
    [_peer release];
    [super dealloc];
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    [coder encodeObject:_name forKey:@"name"];
    if (_peer != nil)
    {
        [coder encodeObject:_peer forKey:@"peer"];
    }
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
    self = [super init];
    if (self != nil)
    {
        _name = [[coder decodeObjectOfClass:[NSString class] forKey:@"name"] copy];
        _peer = [[coder decodeObjectOfClass:[CycleNode class] forKey:@"peer"] retain];
    }
    return self;
}

@end

@interface NSKeyedUnarchiver (TestingCycles)
- (void)_allowDecodingCyclesInSecureMode;
@end

static NSString *const kCycleReason = @"Decoding cycles in secure coding mode is not allowed.";

static NSData *archiveObject(id root, NSPropertyListFormat format)
{
    NSMutableData *buf = [[NSMutableData alloc] init];
    NSKeyedArchiver *archiver = [[NSKeyedArchiver alloc] initForWritingWithMutableData:buf];
    [archiver setOutputFormat:format];
    [archiver encodeObject:root forKey:@"root"];
    [archiver finishEncoding];
    NSData *copy = [buf copy];
    [archiver release];
    [buf release];
    return [copy autorelease];
}

static NSData *makeCycleArchive(NSPropertyListFormat format)
{
    CycleNode *a = [[CycleNode alloc] initWithName:@"a"];
    CycleNode *b = [[CycleNode alloc] initWithName:@"b"];
    a.peer = b;
    b.peer = a;
    NSData *data = archiveObject(a, format);
    b.peer = nil;
    a.peer = nil;
    [b release];
    [a release];
    return data;
}

static NSData *makeSelfCycleArchive(NSPropertyListFormat format)
{
    CycleNode *a = [[CycleNode alloc] initWithName:@"self"];
    a.peer = a;
    NSData *data = archiveObject(a, format);
    a.peer = nil;
    [a release];
    return data;
}

static NSData *makeSharedDAGArchive(NSPropertyListFormat format)
{
    CycleNode *leaf = [[CycleNode alloc] initWithName:@"leaf"];
    CycleNode *left = [[CycleNode alloc] initWithName:@"left"];
    CycleNode *right = [[CycleNode alloc] initWithName:@"right"];
    left.peer = leaf;
    right.peer = leaf;
    NSArray *pair = [NSArray arrayWithObjects:left, right, nil];
    NSData *data = archiveObject(pair, format);
    left.peer = nil;
    right.peer = nil;
    [right release];
    [left release];
    [leaf release];
    return data;
}

static void runFormatTests(NSPropertyListFormat format, const char *label)
{
    gFormatLabel = label;
    NSData *cycleData = makeCycleArchive(format);
    NSData *selfCycleData = makeSelfCycleArchive(format);
    NSData *dagData = makeSharedDAGArchive(format);

    // 1. Secure mode rejects cycles by default with NSCoderReadCorruptError.
    {
        NSError *err = nil;
        NSKeyedUnarchiver *u = [[NSKeyedUnarchiver alloc] initForReadingFromData:cycleData error:&err];
        expect_true(u != nil && err == nil, "initForReadingFromData:error: succeeds");
        expect_true([u requiresSecureCoding], "requiresSecureCoding default YES");
        CycleNode *decoded = [u decodeObjectOfClass:[CycleNode class] forKey:@"root"];
        NSError *decodeErr = [u error];
        expect_true(decoded == nil, "cycle rejected in secure mode without opt-in");
        expect_true(decodeErr != nil, "error populated when cycle rejected");
        expect_true([[decodeErr domain] isEqualToString:NSCocoaErrorDomain], "error domain is NSCocoaErrorDomain");
        expect_true([decodeErr code] == NSCoderReadCorruptError, "error code is NSCoderReadCorruptError");
        expect_true([[[decodeErr userInfo] objectForKey:NSDebugDescriptionErrorKey] isEqualToString:kCycleReason],
                    "debug description matches cycle rejection reason");
        [u finishDecoding];
        [u release];
    }

    // 2. Secure mode allows 2-node cycle when _allowDecodingCyclesInSecureMode is called.
    {
        NSError *err = nil;
        NSKeyedUnarchiver *u = [[NSKeyedUnarchiver alloc] initForReadingFromData:cycleData error:&err];
        expect_true(u != nil && err == nil, "opt-in initForReadingFromData:error: succeeds");
        expect_true([u respondsToSelector:@selector(_allowDecodingCyclesInSecureMode)],
                    "respondsToSelector _allowDecodingCyclesInSecureMode");
        [u _allowDecodingCyclesInSecureMode];
        CycleNode *decodedA = [[u decodeObjectOfClass:[CycleNode class] forKey:@"root"] retain];
        expect_true([u error] == nil, "no error when cycles allowed");
        expect_true(decodedA != nil, "decodedA non-nil");
        expect_true(decodedA.peer != nil, "decodedA.peer non-nil");
        expect_true(decodedA.peer.peer == decodedA, "decodedA.peer.peer == decodedA");
        expect_true([decodedA.name isEqualToString:@"a"], "decodedA name matches");
        expect_true([decodedA.peer.name isEqualToString:@"b"], "decodedB name matches");
        decodedA.peer.peer = nil;
        decodedA.peer = nil;
        [decodedA release];
        [u finishDecoding];
        [u release];
    }

    // 3. Self-cycle rejected by default and accepted with opt-in.
    {
        NSError *err = nil;
        NSKeyedUnarchiver *u = [[NSKeyedUnarchiver alloc] initForReadingFromData:selfCycleData error:&err];
        expect_true(u != nil && err == nil, "self-cycle reject init succeeds");
        CycleNode *decoded = [u decodeObjectOfClass:[CycleNode class] forKey:@"root"];
        NSError *decodeErr = [u error];
        expect_true(decoded == nil && [decodeErr code] == NSCoderReadCorruptError, "self-cycle rejected");
        expect_true([[[decodeErr userInfo] objectForKey:NSDebugDescriptionErrorKey] isEqualToString:kCycleReason],
                    "self-cycle debug description matches");
        [u finishDecoding];
        [u release];

        err = nil;
        u = [[NSKeyedUnarchiver alloc] initForReadingFromData:selfCycleData error:&err];
        expect_true(u != nil && err == nil, "self-cycle opt-in init succeeds");
        [u _allowDecodingCyclesInSecureMode];
        decoded = [[u decodeObjectOfClass:[CycleNode class] forKey:@"root"] retain];
        expect_true([u error] == nil && decoded != nil && decoded.peer == decoded, "self-cycle preserved");
        decoded.peer = nil;
        [decoded release];
        [u finishDecoding];
        [u release];
    }

    // 4. RaiseException failure policy raises NSInvalidUnarchiveOperationException with cycle reason.
    {
        NSKeyedUnarchiver *u = [[NSKeyedUnarchiver alloc] initForReadingWithData:cycleData];
        expect_true(u != nil, "initForReadingWithData: succeeds");
        [u setRequiresSecureCoding:YES];
        BOOL caught = NO;
        @try {
            (void)[u decodeObjectOfClass:[CycleNode class] forKey:@"root"];
        }
        @catch (NSException *ex) {
            caught = [[ex name] isEqualToString:NSInvalidUnarchiveOperationException] &&
                     [[ex reason] isEqualToString:kCycleReason];
        }
        expect_true(caught, "RaiseException policy throws cycle exception");
        [u finishDecoding];
        [u release];
    }

    // 5. Opt-in still rejects disallowed classes.
    {
        NSError *err = nil;
        NSKeyedUnarchiver *u = [[NSKeyedUnarchiver alloc] initForReadingFromData:cycleData error:&err];
        expect_true(u != nil && err == nil, "disallowed class init succeeds");
        [u _allowDecodingCyclesInSecureMode];
        id decoded = [u decodeObjectOfClass:[NSString class] forKey:@"root"];
        expect_true(decoded == nil && [[u error] code] == NSCoderReadCorruptError,
                    "opt-in still enforces allowedClasses");
        [u finishDecoding];
        [u release];
    }

    // 6. Non-secure mode continues to allow cycles without opt-in.
    {
        NSError *err = nil;
        NSKeyedUnarchiver *u = [[NSKeyedUnarchiver alloc] initForReadingFromData:cycleData error:&err];
        expect_true(u != nil && err == nil, "non-secure init succeeds");
        [u setRequiresSecureCoding:NO];
        CycleNode *decodedA = [[u decodeObjectForKey:@"root"] retain];
        expect_true([u error] == nil, "no error in non-secure mode");
        expect_true(decodedA != nil && decodedA.peer != nil, "non-secure decoded cycle non-nil");
        expect_true(decodedA.peer.peer == decodedA, "non-secure cycle preserved");
        decodedA.peer.peer = nil;
        decodedA.peer = nil;
        [decodedA release];
        [u finishDecoding];
        [u release];
    }

    // 7. Shared non-cyclic DAG remains allowed in secure mode without opt-in.
    {
        NSError *err = nil;
        NSKeyedUnarchiver *u = [[NSKeyedUnarchiver alloc] initForReadingFromData:dagData error:&err];
        expect_true(u != nil && err == nil, "shared DAG init succeeds");
        NSSet *classes = [NSSet setWithObjects:[NSArray class], [CycleNode class], nil];
        NSArray *pair = [u decodeObjectOfClasses:classes forKey:@"root"];
        expect_true([u error] == nil, "shared DAG has no error in secure mode");
        expect_true(pair != nil && [pair count] == 2, "shared DAG array count == 2");
        CycleNode *left = [pair objectAtIndex:0];
        CycleNode *right = [pair objectAtIndex:1];
        expect_true(left.peer != nil && left.peer == right.peer, "shared DAG leaf identity preserved");
        expect_true([left.peer.name isEqualToString:@"leaf"], "shared DAG leaf name matches");
        [u finishDecoding];
        [u release];
    }
}

int main(void)
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    runFormatTests(NSPropertyListBinaryFormat_v1_0, "binary");
    runFormatTests(NSPropertyListXMLFormat_v1_0, "xml");
    [pool drain];

    if (gFailures == 0)
    {
        printf("PASS: 0 failure(s)\n");
        return 0;
    }
    fprintf(stderr, "FAIL: %d failure(s)\n", gFailures);
    return 1;
}
