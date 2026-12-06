// A tree whose nodes were built bottom-up (child added to an element, then the element made the root of a document) while
// the test still references the nodes must be freed with its document: no retain cycle between the document and its nodes.
// Also: detach and re-insert of a subtree whose inner node is referenced. MRC (-fno-objc-arc).
#import <Foundation/Foundation.h>
#include <stdio.h>
#define printf(...) fprintf(stderr, __VA_ARGS__)

static int deallocs;
@interface CountedDoc : NSXMLDocument
@end
@implementation CountedDoc
- (void)dealloc { deallocs++; [super dealloc]; }
@end

static int fails;
#define CHECK(c, ...) do { if (!(c)) { fails++; printf("FAIL line %d: ", __LINE__); printf(__VA_ARGS__); printf("\n"); } } while (0)

int main(void) {
    @autoreleasepool {
        CountedDoc *doc = [[CountedDoc alloc] init];
        @autoreleasepool {
            NSXMLElement *a = [NSXMLElement elementWithName:@"a"];
            NSXMLElement *b = [NSXMLElement elementWithName:@"b"];
            [a addChild:b];
            [doc setRootElement:a];
            CHECK([[[doc rootElement] childAtIndex:0] parent] == a, "tree intact");
        }
        [doc release];
        CHECK(deallocs == 1, "document leaked after bottom-up build (deallocs=%d)", deallocs);

        deallocs = 0;
        doc = [[CountedDoc alloc] init];
        @autoreleasepool {
            NSXMLElement *a = [NSXMLElement elementWithName:@"a"];
            NSXMLElement *b = [NSXMLElement elementWithName:@"b"];
            NSXMLElement *c = [NSXMLElement elementWithName:@"c"];
            [a addChild:b];
            [b addChild:c];
            [doc setRootElement:a];
            [b detach];
            [a addChild:b];
            [[doc rootElement] addAttribute:[NSXMLNode attributeWithName:@"k" stringValue:@"v"]];
        }
        [doc release];
        CHECK(deallocs == 1, "document leaked after detach and re-insert (deallocs=%d)", deallocs);

        // a node that outlives the document keeps working and frees its tree afterwards
        deallocs = 0;
        doc = [[CountedDoc alloc] init];
        NSXMLElement *kept = nil;
        @autoreleasepool {
            NSXMLElement *a = [NSXMLElement elementWithName:@"a"];
            NSXMLElement *b = [NSXMLElement elementWithName:@"b"];
            [a addChild:b];
            [doc setRootElement:a];
            kept = [b retain];
        }
        [doc release];
        CHECK([[kept name] isEqual:@"b"], "node outlives its document");
        CHECK(deallocs == 0, "document freed while a node of it is referenced (deallocs=%d)", deallocs);
        [kept release];
        CHECK(deallocs == 1, "document leaked after the last node was released (deallocs=%d)", deallocs);
    }
    printf("%s fails=%d\n", fails ? "FAILED" : "PASSED", fails);
    return fails != 0;
}
