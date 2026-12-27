// Copyright (C) 2026 Darling contributors
//
// The objects that -[NSXMLElement namespaces] and namespaceForPrefix: return do not own the declaration: the element keeps it
// when they go away, and they keep the tree while they are referenced, like the objects of all other nodes. The same holds on
// macOS 26.7.3. MRC; runs on i386 too.
#import <Foundation/Foundation.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static int failures;

static void expect(NSString *got, NSString *want, const char *what)
{
    if (got == want || [got isEqualToString:want])
        return;
    printf("FAIL: %s: got %s, want %s\n", what, [got UTF8String], [want UTF8String]);
    fflush(stdout);
    failures++;
}

// Memory that was freed too early gets other contents.
static void reuseFreedMemory(void)
{
    enum { count = 64, size = 48 }; // the size of libxml2's xmlNs on 64 bit
    void *blocks[count];
    for (int i = 0; i < count; i++)
        blocks[i] = memset(malloc(size), 0, size);
    for (int i = 0; i < count; i++)
        free(blocks[i]);
}

int main(void)
{
    @autoreleasepool {
        NSString *xml = @"<r xmlns:p=\"urn:p\"><c xmlns=\"urn:c\"></c></r>";

        // The declarations stay after their objects are gone.
        NSXMLDocument *document = [[NSXMLDocument alloc] initWithXMLString:xml options:0 error:NULL];
        NSXMLElement *root = [document rootElement];
        for (int i = 0; i < 3; i++) {
            @autoreleasepool {
                expect([[[root namespaces] lastObject] stringValue], @"urn:p", "namespaces");
            }
            reuseFreedMemory();
            expect([root XMLString], xml, "the element after its namespaces were read");
            @autoreleasepool {
                expect([[root namespaceForPrefix:@"p"] stringValue], @"urn:p", "namespaceForPrefix:");
            }
            reuseFreedMemory();
            expect([root XMLString], xml, "the element after namespaceForPrefix:");
        }

        // A namespace that is still referenced keeps the tree.
        NSXMLNode *kept;
        @autoreleasepool {
            kept = [[root namespaceForPrefix:@"p"] retain];
            if (kept != [[root namespaces] objectAtIndex:0]) {
                printf("FAIL: two objects for one namespace\n");
                failures++;
            }
        }
        [document release];
        reuseFreedMemory();
        expect([kept stringValue], @"urn:p", "a namespace after its document was released");
        [kept release];

        // An element without a document, released before the namespace is
        NSXMLElement *parent = [[NSXMLElement alloc] initWithName:@"a"], *child = [[NSXMLElement alloc] initWithName:@"b"];
        [child addNamespace:[NSXMLNode namespaceWithName:@"z" stringValue:@"urn:z"]];
        [parent addChild:child];
        kept = [[child namespaceForPrefix:@"z"] retain];
        [child release];
        [parent release];
        expect([kept stringValue], @"urn:z", "a namespace after its element was released");
        [kept release];

        // A declaration that is taken off its element lives as long as its object.
        NSXMLElement *element = [[NSXMLElement alloc] initWithXMLString:@"<e xmlns:x=\"urn:x\" xmlns:y=\"urn:y\"/>" error:NULL];
        kept = [[element namespaceForPrefix:@"x"] retain];
        [element removeNamespaceForPrefix:@"x"];
        expect([element XMLString], @"<e xmlns:y=\"urn:y\"></e>", "the element without the removed namespace");
        [element release];
        reuseFreedMemory();
        expect([kept stringValue], @"urn:x", "a removed namespace");
        [kept release];
    }
    if (!failures)
        printf("PASS nsxml-namespace-lifetime\n");
    return failures != 0;
}
