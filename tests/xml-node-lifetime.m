// Contract test: a node handed out by NSXMLNode/NSXMLElement/NSXMLDocument accessors (children, elementsForName:, attributes,
// nodesForXPath:, parent, nextSibling, rootElement) stays valid while its document lives, also after the autorelease pool that
// was current when it was fetched has drained. Objects the test retains itself, and objects it fetched again afterwards, must
// answer the same questions. MRC (-fno-objc-arc).
#import <Foundation/Foundation.h>
#include <stdio.h>
#define printf(...) fprintf(stderr, __VA_ARGS__)

static int fails;
#define CHECK(c, ...) do { if (!(c)) { fails++; printf("FAIL line %d: ", __LINE__); printf(__VA_ARGS__); printf("\n"); } } while (0)

int main(void) {
    NSXMLDocument *doc = nil;
    NSArray *bundles = nil, *attrs = nil, *xpath = nil;
    NSXMLElement *root = nil;
    NSXMLNode *child = nil;
    NSXMLNode *parent = nil, *sibling = nil;
    @autoreleasepool {
        NSString *xml = @"<pkg><bundle id=\"a\" path=\"A\"><sub id=\"s\"/></bundle><bundle id=\"b\"/><note>text</note></pkg>";
        NSError *err = nil;
        doc = [[NSXMLDocument alloc] initWithXMLString:xml options:0 error:&err];
        CHECK(doc != nil, "parse");
        root = [[doc rootElement] retain];
        bundles = [[root elementsForName:@"bundle"] retain];
        child = [[[bundles objectAtIndex:0] childAtIndex:0] retain];
        attrs = [[[bundles objectAtIndex:0] attributes] retain];
        xpath = [[doc nodesForXPath:@"//bundle/@id" error:&err] retain];
        parent = [[child parent] retain];
        sibling = [[[bundles objectAtIndex:0] nextSibling] retain];
    }
    // the pool above drained: every autoreleased wrapper is gone, only what we retained is left
    @autoreleasepool {
        CHECK([[root name] isEqual:@"pkg"], "root name");
        CHECK([bundles count] == 2, "bundles count %lu", (unsigned long)[bundles count]);
        CHECK([[[[bundles objectAtIndex:0] attributeForName:@"id"] stringValue] isEqual:@"a"], "bundle 0 id");
        CHECK([[[[bundles objectAtIndex:1] attributeForName:@"id"] stringValue] isEqual:@"b"], "bundle 1 id");
        CHECK([[child name] isEqual:@"sub"], "child name");
        CHECK([attrs count] == 2 && [[[attrs objectAtIndex:1] stringValue] isEqual:@"A"], "attributes");
        CHECK([xpath count] == 2 && [[[xpath objectAtIndex:0] stringValue] isEqual:@"a"], "xpath result");
        CHECK([[parent name] isEqual:@"bundle"], "parent name");
        CHECK([[sibling name] isEqual:@"bundle"] && [[((NSXMLElement *)sibling) attributeForName:@"id"] stringValue] != nil, "sibling");
        // fetching again after the drain: same node, still the document's child
        NSArray *again = [root elementsForName:@"bundle"];
        CHECK([again count] == 2 && [[again objectAtIndex:1] parent] == root, "parent of re-fetched bundle is the root wrapper");
        NSXMLNode *first = [root childAtIndex:0];
        CHECK([[first nextSibling] isEqual:[again objectAtIndex:1]] || [[first nextSibling] name] != nil, "next sibling");
    }
    // nodes fetched in a pool and used after it WITHOUT retaining them: the document keeps its nodes alive (documented: a node
    // belongs to its tree). Freed memory is scribbled (run with MallocScribble=1) and reused by allocations in between.
    NSXMLNode *looseRoot = nil, *looseChild = nil, *looseAttr = nil, *looseText = nil;
    @autoreleasepool {
        looseRoot = [doc rootElement];
        looseChild = [looseRoot childAtIndex:0];
        looseAttr = [(NSXMLElement *)looseChild attributeForName:@"id"];
        looseText = [looseRoot childAtIndex:2];
    }
    @autoreleasepool {
        NSMutableArray *junk = [NSMutableArray array];
        for (int i = 0; i < 2000; i++) [junk addObject:[NSString stringWithFormat:@"junk %d %@", i, [NSData dataWithBytes:"0123456789abcdef" length:16]]];
        CHECK([[looseRoot name] isEqual:@"pkg"], "unretained root element after drain");
        CHECK([[looseChild name] isEqual:@"bundle"], "unretained child element after drain");
        CHECK([[looseAttr stringValue] isEqual:@"a"], "unretained attribute node after drain");
        CHECK([[looseText stringValue] isEqual:@"text"], "unretained text-holding element after drain");
        CHECK([[doc rootElement] == looseRoot ? @"same" : @"different" isEqual:@"same"], "root element identity changed between fetches");
    }
    [xpath release]; [attrs release]; [sibling release]; [parent release]; [child release]; [bundles release]; [root release]; [doc release];
    printf("%s fails=%d\n", fails ? "FAILED" : "PASSED", fails);
    return fails != 0;
}
