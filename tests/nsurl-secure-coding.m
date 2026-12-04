#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#include <stdio.h>

static int failures = 0;
#define CHECK(cond) do { \
    if (!(cond)) { \
        printf("FAIL line %d: %s\n", __LINE__, #cond); \
        failures++; \
    } \
} while (0)

int main(void) {
    @autoreleasepool {
        CHECK([NSURL conformsToProtocol:@protocol(NSSecureCoding)]);
        CHECK([NSURL respondsToSelector:@selector(supportsSecureCoding)]);
        CHECK([NSURL supportsSecureCoding] == YES);

        Method m = class_getClassMethod([NSURL class], @selector(supportsSecureCoding));
        CHECK(m != NULL);

        NSError *error = nil;
        NSURL *abs = [NSURL URLWithString:@"https://example.com/path/item?k=v#frag"];
        NSData *absData = [NSKeyedArchiver archivedDataWithRootObject:abs requiringSecureCoding:YES error:&error];
        CHECK(absData != nil);
        CHECK(error == nil);

        NSURL *absOut = [NSKeyedUnarchiver unarchivedObjectOfClass:[NSURL class] fromData:absData error:&error];
        CHECK(absOut != nil);
        CHECK(error == nil);
        CHECK([absOut isEqual:abs]);

        NSURL *base = [NSURL URLWithString:@"https://example.com/base/"];
        NSURL *rel = [NSURL URLWithString:@"sub/doc.txt" relativeToURL:base];
        NSData *relData = [NSKeyedArchiver archivedDataWithRootObject:rel requiringSecureCoding:YES error:&error];
        CHECK(relData != nil);
        CHECK(error == nil);

        NSURL *relOut = [NSKeyedUnarchiver unarchivedObjectOfClass:[NSURL class] fromData:relData error:&error];
        CHECK(relOut != nil);
        CHECK(error == nil);
        CHECK([relOut isEqual:rel]);
        CHECK([[relOut baseURL] isEqual:base]);
        CHECK([[relOut relativeString] isEqualToString:@"sub/doc.txt"]);

        NSData *wrongData = [NSKeyedUnarchiver unarchivedObjectOfClass:[NSData class] fromData:absData error:&error];
        CHECK(wrongData == nil);
        CHECK(error != nil);

        if (failures == 0) {
            printf("PASS: NSURL +supportsSecureCoding and secure coding round-trip\n");
        }
        return failures == 0 ? 0 : 1;
    }
}
