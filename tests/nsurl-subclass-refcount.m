// Tests that NSURL subclasses preserve their class across initializers, use
// NSObject refcounting rather than forwarding to _reserved, and return nil
// cleanly when CFURL creation fails.
#import <Foundation/Foundation.h>
#include <stdio.h>

static int deallocCount = 0;

@interface CustomURL : NSURL
@end

@implementation CustomURL
- (void)dealloc {
    deallocCount++;
    [super dealloc];
}
@end

static int failures = 0;
#define CHECK(cond, msg) do { \
    if (!(cond)) { \
        fprintf(stderr, "FAIL line %d: %s\n", __LINE__, (msg)); \
        failures++; \
    } \
} while (0)

int main(void) {
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];

    deallocCount = 0;
    CustomURL *u = [[CustomURL alloc] initFileURLWithPath:@"/tmp/example.txt"];
    CHECK(u != nil && [u isKindOfClass:[CustomURL class]], "CustomURL initFileURLWithPath preserves subclass");
    CHECK(deallocCount == 0, "subclass not deallocated during initFileURLWithPath");
    CHECK([u retainCount] == 1, "initial retainCount is 1");
    [u retain];
    CHECK([u retainCount] == 2, "retainCount after retain is 2");
    [u release];
    CHECK([u retainCount] == 1, "retainCount after first release is 1");
    CHECK(deallocCount == 0, "subclass not deallocated while retainCount == 1");
    [u retain];
    CHECK([[u path] isEqualToString:@"/tmp/example.txt"], "path remains valid after retain/release cycle");
    [u release];
    CustomURL *copied = [u copy];
    CHECK(copied == u && [u retainCount] == 2, "copyWithZone retains subclass");
    [copied release];
    CFRetain((CFTypeRef)u);
    CHECK(CFGetRetainCount((CFTypeRef)u) == 2 && [u retainCount] == 2, "CFRetain bridges to NSObject refcount");
    CFRelease((CFTypeRef)u);
    [u release];
    CHECK(deallocCount == 1, "subclass deallocated when final release drops retainCount to 0");

    deallocCount = 0;
    CustomURL *dir = [[CustomURL alloc] initFileURLWithPath:@"/tmp" isDirectory:YES];
    CHECK(dir != nil && [dir isKindOfClass:[CustomURL class]], "initFileURLWithPath:isDirectory: preserves subclass");
    CustomURL *rel = [[CustomURL alloc] initFileURLWithPath:@"sub/file.txt" isDirectory:NO relativeToURL:dir];
    CHECK(rel != nil && [rel isKindOfClass:[CustomURL class]], "initFileURLWithPath:isDirectory:relativeToURL: preserves subclass");
    CHECK([[rel path] isEqualToString:@"/tmp/sub/file.txt"], "relative file URL resolves against subclass baseURL");
    CustomURL *fsRel = [[CustomURL alloc] initFileURLWithFileSystemRepresentation:"fs.txt" isDirectory:NO relativeToURL:dir];
    CHECK(fsRel != nil && [fsRel isKindOfClass:[CustomURL class]], "initFileURLWithFileSystemRepresentation:isDirectory:relativeToURL: preserves subclass");
    CHECK([[fsRel path] isEqualToString:@"/tmp/fs.txt"], "fsRep resolves against subclass baseURL");
    [fsRel release];
    [rel release];
    [dir release];
    CHECK(deallocCount == 3, "all three file-URL subclasses deallocated on final release");

    deallocCount = 0;
    CustomURL *u2 = [[CustomURL alloc] initWithString:@"https://example.com/a"];
    CHECK(u2 != nil && [u2 isKindOfClass:[CustomURL class]], "initWithString preserves subclass");
    [u2 retain];
    [u2 release];
    CHECK([[u2 absoluteString] isEqualToString:@"https://example.com/a"], "absoluteString valid after retain/release");
    [u2 release];
    CHECK(deallocCount == 1, "initWithString subclass deallocated on final release");

    // Failing CFURL creation on subclasses must release self and return nil.
    // (A nil string is not a failed creation: both macOS 10.14 and 26 raise
    // NSInvalidArgumentException for it, so it is not part of this check.)
    deallocCount = 0;
    CHECK([[CustomURL alloc] initWithString:@"bad url"] == nil, "invalid string returns nil");
    CHECK([[CustomURL alloc] initFileURLWithPath:@"" isDirectory:NO] == nil, "empty file path returns nil");
    CHECK(deallocCount == 2, "failed subclass initializers deallocate self");

    // Plain NSURL non-regression.
    NSURL *plain = [[NSURL alloc] initFileURLWithPath:@"/tmp/plain.txt"];
    CHECK(plain != nil && [[plain path] isEqualToString:@"/tmp/plain.txt"], "plain NSURL works");
    [plain release];

    [pool drain];
    if (failures == 0)
        printf("PASS: nsurl-subclass-refcount\n");
    return failures != 0;
}
