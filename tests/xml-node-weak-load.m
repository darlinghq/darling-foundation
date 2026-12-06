// ARC: a weak-reference load retains the node without -retain; the node must count it, otherwise the matching release drops
// the node's hold on its document while a strong reference remains. Build with -fobjc-arc.
#import <Foundation/Foundation.h>
#include <stdio.h>
#define printf(...) fprintf(stderr, __VA_ARGS__)

static int fails;
#define CHECK(c, ...) do { if (!(c)) { fails++; printf("FAIL line %d: ", __LINE__); printf(__VA_ARGS__); printf("\n"); } } while (0)

int main(void) {
    NSXMLElement *strong = nil;
    @autoreleasepool {
        NSXMLDocument *doc = [[NSXMLDocument alloc] initWithXMLString:@"<r><c id=\"1\"/></r>" options:0 error:NULL];
        strong = (NSXMLElement *)[[doc rootElement] childAtIndex:0];
        __weak NSXMLElement *weak = strong;
        for (int i = 0; i < 3; i++) {
            @autoreleasepool {
                NSXMLElement *again = weak;
                CHECK(again == strong, "weak load");
            }
        }
        doc = nil;
    }
    @autoreleasepool {
        CHECK([[strong name] isEqual:@"c"], "strong reference lost its tree after weak loads (name %s)", [[strong name] UTF8String]);
        CHECK([[[strong attributeForName:@"id"] stringValue] isEqual:@"1"], "attribute after weak loads");
    }
    printf("%s fails=%d\n", fails ? "FAILED" : "PASSED", fails);
    return fails != 0;
}
