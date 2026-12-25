// CFLAGS: -framework Foundation
// NSBOOLFromString and NSSecurityScopedURLWrapper. The expected values are those of macOS 26.1.
//   clang -framework Foundation bool-from-string-and-url-wrapper.m -o t && ./t
#import <Foundation/Foundation.h>
#include <stdio.h>

extern BOOL NSBOOLFromString(NSString *string);

@interface NSSecurityScopedURLWrapper : NSObject <NSSecureCoding>
- (instancetype)initWithURL:(NSURL *)url;
- (NSURL *)url;
@end

static int failures;
#define CHECK(x) do { if (!(x)) { failures++; printf("line %d: %s\n", __LINE__, #x); } } while (0)

int main(void)
{
    @autoreleasepool
    {
        for (NSString *yes in @[@"YES", @"yes", @"Yes", @"y", @"1", @"2", @"-1"])
        {
            CHECK(NSBOOLFromString(yes) == YES);
        }
        for (NSString *no in @[@"NO", @"no", @"TRUE", @"true", @"FALSE", @"0", @"n", @"", @" YES", @"YES ", @"abc", @"ON", @"off"])
        {
            CHECK(NSBOOLFromString(no) == NO);
        }
        CHECK(NSBOOLFromString(nil) == YES);

        Class class = NSClassFromString(@"NSSecurityScopedURLWrapper");
        CHECK([class superclass] == [NSObject class]);
        CHECK([class conformsToProtocol:@protocol(NSSecureCoding)]);
        CHECK(![class conformsToProtocol:@protocol(NSCopying)]);
        CHECK([class supportsSecureCoding]);

        // The rest follows from the names; only their presence was seen on macOS.
        NSURL *url = [NSURL fileURLWithPath:@"/tmp/a"];
        NSSecurityScopedURLWrapper *wrapper = [[class alloc] initWithURL:url];
        NSSecurityScopedURLWrapper *same = [[class alloc] initWithURL:[NSURL fileURLWithPath:@"/tmp/a"]];
        NSSecurityScopedURLWrapper *other = [[class alloc] initWithURL:[NSURL fileURLWithPath:@"/tmp/b"]];
        CHECK([[wrapper url] isEqual:url]);
        CHECK([wrapper isEqual:same] && [wrapper hash] == [same hash]);
        CHECK(![wrapper isEqual:other]);
        CHECK(![wrapper isEqual:url]);
        CHECK([[class alloc] init] != nil && [[[class alloc] init] url] == nil);

        NSData *data = [NSKeyedArchiver archivedDataWithRootObject:wrapper requiringSecureCoding:YES error:NULL];
        CHECK(data != nil);
        CHECK(data && [[NSKeyedUnarchiver unarchivedObjectOfClass:class fromData:data error:NULL] isEqual:wrapper]);
    }
    printf("%s\n", failures ? "FAIL" : "PASS");
    return failures != 0;
}
