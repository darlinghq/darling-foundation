// Expected values come from reading NSKeyedPortCoder.m (a short is stored as a signed number), not from a macOS probe.
/* NSKeyedPortCoder: a short is encoded as a signed short and an unsigned short as an unsigned short. The coder stores
   numbers as property list values, so the stored value shows which type was used: -5 stays -5, 65531 stays 65531. */
#import <Foundation/Foundation.h>

@interface NSObject (KeyedPortCoderSPI)
- (NSArray *)finishedComponents;
@end

static int failures;
#define CHECK(c, ...) do { if (!(c)) { printf("FAIL: line %d: ", __LINE__); printf(__VA_ARGS__); printf("\n"); failures++; } } while (0)

static NSDictionary *encodeOne(const char *type, const void *value)
{
    id coder = [[NSClassFromString(@"NSKeyedPortCoder") alloc] initWithReceivePort:nil sendPort:nil components:nil];
    [coder encodeValueOfObjCType:type at:value];
    NSArray *components = [coder finishedComponents];
    NSDictionary *root = [NSPropertyListSerialization propertyListWithData:[components objectAtIndex:0] options:0 format:NULL error:NULL];
    return root;
}

int main(void) {
    @autoreleasepool {
        CHECK(NSClassFromString(@"NSKeyedPortCoder") != nil, "NSKeyedPortCoder not found");

        short s = -5;
        NSDictionary *root = encodeOne("s", &s);
        NSNumber *stored = [[root objectForKey:@"$g"] objectAtIndex:0];
        CHECK([stored longLongValue] == -5, "short -5 stored as %lld, want -5", [stored longLongValue]);

        unsigned short u = 65531;
        root = encodeOne("S", &u);
        stored = [[root objectForKey:@"$g"] objectAtIndex:0];
        CHECK([stored longLongValue] == 65531, "unsigned short 65531 stored as %lld, want 65531", [stored longLongValue]);

        /* smoke test of the decode path: it passes with and without the fall-through (both stores write the same bits) */
        id coder = [[NSClassFromString(@"NSKeyedPortCoder") alloc] initWithReceivePort:nil sendPort:nil components:nil];
        [coder encodeValueOfObjCType:"s" at:&s];
        id reader = [[NSClassFromString(@"NSKeyedPortCoder") alloc] initWithReceivePort:nil sendPort:nil components:[coder finishedComponents]];
        short back = 0;
        [reader decodeValueOfObjCType:"s" at:&back];
        CHECK(back == -5, "short -5 decoded as %d", back);
    }
    printf(failures ? "FAILED fails=%d\n" : "PASSED fails=%d\n", failures);
    return failures != 0;
}
