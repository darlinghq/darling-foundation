// Contract test (documented NSXMLNode -children and NSXMLElement -attributes: nil when there are none): an element without
// children answers nil from -children with -childCount 0, an element without attributes answers nil from -attributes; with
// them, the arrays hold the nodes. Fast enumeration and -count over the nil results work (nil messaging). MRC.
#import <Foundation/Foundation.h>
#include <stdio.h>
#define printf(...) fprintf(stderr, __VA_ARGS__)

static int fails;
#define CHECK(c, ...) do { if (!(c)) { fails++; printf("FAIL line %d: ", __LINE__); printf(__VA_ARGS__); printf("\n"); } } while (0)

int main(void) {
    @autoreleasepool {
        NSError *err = nil;
        NSXMLDocument *doc = [[NSXMLDocument alloc] initWithXMLString:@"<r a=\"1\"><empty/><full k=\"v\"><c/></full></r>" options:0 error:&err];
        NSXMLElement *r = [doc rootElement];
        NSXMLElement *empty = [[r elementsForName:@"empty"] firstObject];
        NSXMLElement *full = [[r elementsForName:@"full"] firstObject];
        CHECK([empty childCount] == 0, "empty childCount");
        CHECK([empty children] == nil, "empty element children is %s, not nil", [[[empty children] description] UTF8String]);
        CHECK([empty attributes] == nil, "empty element attributes is not nil");
        CHECK([[empty children] count] == 0, "count over nil");
        CHECK([[r attributes] count] == 1 && [[r children] count] == 2, "root attributes/children");
        CHECK([[full attributes] count] == 1 && [[full children] count] == 1, "full attributes/children");
        NSXMLElement *built = [NSXMLElement elementWithName:@"b"];
        CHECK([built children] == nil && [built attributes] == nil, "new element has neither");
        [built addAttribute:[NSXMLNode attributeWithName:@"x" stringValue:@"y"]];
        CHECK([[built attributes] count] == 1, "attribute added");
        [built removeAttributeForName:@"x"];
        CHECK([built attributes] == nil, "attributes nil again after removing the last one");
        [built addChild:[NSXMLElement elementWithName:@"c"]];
        [built removeChildAtIndex:0];
        CHECK([built children] == nil, "children nil again after removing the last child");
        [doc release];
    }
    printf("%s fails=%d\n", fails ? "FAILED" : "PASSED", fails);
    return fails != 0;
}
