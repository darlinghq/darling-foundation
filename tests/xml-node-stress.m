// Copyright (C) 2026 Lubos Dolezel
// Stress test of NSXML node lifetime: trees are built, walked, edited (detach, insert, replace, setChildren, copies) and
// dropped in several orders, also on several threads at once (one tree per thread), with nodes kept past their pools and
// past their documents. Every document must be freed in the end (no leak), and nothing may touch freed memory (run with
// MallocScribble=1). MRC.
#import <Foundation/Foundation.h>
#include <stdio.h>
#include <pthread.h>

static volatile int docsAlive;
@interface CountedDoc : NSXMLDocument
@end
@implementation CountedDoc
- (id)initWithXMLString:(NSString *)s options:(NSUInteger)o error:(NSError **)e
{
    self = [super initWithXMLString:s options:o error:e];
    if (self) __atomic_add_fetch(&docsAlive, 1, __ATOMIC_SEQ_CST);
    return self;
}
- (void)dealloc { __atomic_sub_fetch(&docsAlive, 1, __ATOMIC_SEQ_CST); [super dealloc]; }
@end

static volatile int fails;
#define CHECK(c, ...) do { if (!(c)) { __atomic_add_fetch(&fails, 1, __ATOMIC_SEQ_CST); fprintf(stderr, "FAIL line %d: ", __LINE__); fprintf(stderr, __VA_ARGS__); fprintf(stderr, "\n"); } } while (0)

static NSString *makeXML(int n)
{
    NSMutableString *s = [NSMutableString stringWithString:@"<root xmlns:p=\"urn:p\" a=\"1\">"];
    for (int i = 0; i < n; i++)
        [s appendFormat:@"<item id=\"%d\" p:k=\"v%d\"><name>n%d</name><!-- c --><p:x>t</p:x>tail%d</item>", i, i, i, i];
    [s appendString:@"</root>"];
    return s;
}

static void round1(int seed)
{
    NSXMLElement *kept = nil, *keptAttrOwner = nil;
    NSXMLNode *keptAttr = nil, *keptText = nil;
    NSXMLDocument *doc = nil;
    @autoreleasepool {
        doc = [[CountedDoc alloc] initWithXMLString:makeXML(40) options:0 error:NULL];
        CHECK(doc != nil, "parse");
        NSXMLElement *root = [doc rootElement];
        NSArray *items = [root elementsForName:@"item"];
        CHECK([items count] == 40, "items %lu", (unsigned long)[items count]);
        // walk everything with nextNode
        int nodes = 0;
        for (NSXMLNode *n = doc; n != nil; n = [n nextNode]) nodes++;
        CHECK(nodes > 200, "walked %d nodes", nodes);
        NSArray *ids = [doc nodesForXPath:@"//item/@id" error:NULL];
        CHECK([ids count] == 40, "xpath ids");
        // edits
        NSXMLElement *third = [items objectAtIndex:3];
        [third detach];
        [root insertChild:third atIndex:0];
        NSXMLElement *fresh = [NSXMLElement elementWithName:@"fresh" stringValue:@"f"];
        [root replaceChildAtIndex:1 withNode:fresh];
        NSXMLElement *copy = [[[items objectAtIndex:5] copy] autorelease];
        [root addChild:copy];
        NSXMLElement *sub = [items objectAtIndex:7];
        [sub setChildren:[NSArray arrayWithObjects:[NSXMLNode textWithStringValue:@"x"], [NSXMLElement elementWithName:@"y"], nil]];
        [sub removeChildAtIndex:0];
        [(NSXMLElement *)[items objectAtIndex:9] removeAttributeForName:@"id"];
        kept = [[items objectAtIndex:(seed % 30) + 10] retain];
        keptAttrOwner = [items objectAtIndex:20];
        keptAttr = [[keptAttrOwner attributeForName:@"id"] retain];
        keptText = [[[[items objectAtIndex:21] childAtIndex:0] childAtIndex:0] retain];
        CHECK([[root childAtIndex:1] isEqual:fresh] || [[root childAtIndex:1] name] != nil, "replace");
    }
    @autoreleasepool {
        CHECK([[kept name] isEqual:@"item"], "kept name");
        CHECK([[keptAttr stringValue] isEqual:@"20"], "kept attribute %s", [[keptAttr stringValue] UTF8String]);
        CHECK([[keptText stringValue] isEqual:@"n21"], "kept text");
        CHECK([kept parent] == [doc rootElement], "kept parent");
    }
    // drop the document first or last depending on the seed
    if (seed & 1) {
        [doc release];
        @autoreleasepool {
            CHECK([[kept stringValue] length] > 0, "kept after document release");
            CHECK([[keptAttr stringValue] isEqual:@"20"], "attribute after document release");
        }
        [kept release]; [keptText release]; [keptAttr release];
    } else {
        [keptAttr release]; [kept release];
        [doc release];
        @autoreleasepool { CHECK([[keptText stringValue] isEqual:@"n21"], "text after document release"); }
        [keptText release];
    }
}

static void *worker(void *arg)
{
    int base = (int)(intptr_t)arg;
    for (int i = 0; i < 25; i++)
        @autoreleasepool { round1(base + i); }
    return NULL;
}

int main(void)
{
    @autoreleasepool {
        for (int i = 0; i < 20; i++)
            @autoreleasepool { round1(i); }
        CHECK(docsAlive == 0, "documents leaked on one thread: %d", docsAlive);
        pthread_t t[4];
        for (int i = 0; i < 4; i++)
            pthread_create(&t[i], NULL, worker, (void *)(intptr_t)(i * 100));
        for (int i = 0; i < 4; i++)
            pthread_join(t[i], NULL);
        CHECK(docsAlive == 0, "documents leaked on four threads: %d", docsAlive);
    }
    printf("%s fails=%d\n", fails ? "FAILED" : "PASSED", fails);
    return fails != 0;
}
