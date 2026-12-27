// Copyright (C) 2026 Darling contributors
//
// -[NSXMLElement resolveNamespaceForName:] and resolvePrefixForNamespaceURI: look for a namespace on the element, on those
// above it and among the predefined ones. Expected values are what macOS 26.7.3 returns for the same calls (black-box
// observation). MRC; runs on i386 too.
#import <Foundation/Foundation.h>
#include <objc/message.h>
#include <stdio.h>

static int failures;

// The calls have the types of macOS, whatever the header declares.
static NSXMLNode *resolve(NSXMLElement *element, NSString *name)
{
    return ((NSXMLNode *(*)(id, SEL, NSString *))objc_msgSend)(element, @selector(resolveNamespaceForName:), name);
}

static void expectNamespace(NSXMLElement *element, NSString *name, NSString *expected, NSXMLNode *owner)
{
    NSXMLNode *ns = resolve(element, name);
    NSString *got = nil;
    // A result that is not one of the namespaces is not sent a message: it may be no object at all.
    for (NSXMLNode *e = element; [e kind] == NSXMLElementKind; e = [e parent])
        for (NSXMLNode *declared in [(NSXMLElement *)e namespaces])
            if (declared == ns && e == owner)
                got = [NSString stringWithFormat:@"%@=%@", [ns name], [ns stringValue]];
    if (got == expected || [got isEqualToString:expected])
        return;
    printf("FAIL: %s, name '%s': got %s (%p), want %s\n", [[element name] UTF8String], [name UTF8String], got ? [got UTF8String] : "no namespace of it",
        ns, [expected UTF8String]);
    failures++;
}

static void expectNoNamespace(NSXMLElement *element, NSString *name)
{
    NSXMLNode *ns = resolve(element, name);
    if (ns == nil)
        return;
    printf("FAIL: %s, name '%s': got %p, want nil\n", [[element name] UTF8String], [name UTF8String], ns);
    failures++;
}

static void expectPrefix(NSXMLElement *element, NSString *uri, NSString *expected)
{
    NSString *prefix = ((NSString *(*)(id, SEL, NSString *))objc_msgSend)(element, @selector(resolvePrefixForNamespaceURI:), uri);
    if (prefix == expected || (expected != nil && [expected isEqual:prefix]))
        return;
    printf("FAIL: %s, URI '%s': got %p, want '%s'\n", [[element name] UTF8String], [uri UTF8String], prefix, expected ? [expected UTF8String] : "nil");
    failures++;
}

int main(void)
{
    @autoreleasepool {
        // The types first: without them the results are not looked at.
        Class element = [NSXMLElement class];
        const char *types[] = { [[element instanceMethodSignatureForSelector:@selector(resolveNamespaceForName:)] methodReturnType],
            [[element instanceMethodSignatureForSelector:@selector(resolvePrefixForNamespaceURI:)] methodReturnType] };
        if (types[0][0] != '@' || types[1][0] != '@') {
            printf("FAIL: the methods return '%s' and '%s', not objects\n", types[0], types[1]);
            return 1;
        }

        NSXMLDocument *document = [[NSXMLDocument alloc] initWithXMLString:@"<r xmlns='urn:def' xmlns:p='urn:p' xmlns:q='urn:q'>"
            @"<p:m xmlns:p='urn:p2' xmlns:s='urn:q'><leaf/></p:m><n xmlns=''><k/></n></r>" options:0 error:NULL];
        NSXMLElement *r = [document rootElement], *m = (NSXMLElement *)[r childAtIndex:0], *leaf = (NSXMLElement *)[m childAtIndex:0];
        NSXMLElement *n = (NSXMLElement *)[r childAtIndex:1], *k = (NSXMLElement *)[n childAtIndex:0];

        expectNamespace(leaf, @"p:x", @"p=urn:p2", m); // the nearest declaration
        expectNamespace(m, @"p:x", @"p=urn:p2", m);
        expectNamespace(r, @"p:x", @"p=urn:p", r);
        expectNamespace(leaf, @"q:x", @"q=urn:q", r);
        expectNamespace(leaf, @"x", @"=urn:def", r); // no prefix: the default namespace
        expectNamespace(leaf, @"p", @"=urn:def", r);
        expectNamespace(leaf, @"", @"=urn:def", r);
        expectNamespace(leaf, @":x", @"=urn:def", r);
        expectNamespace(leaf, @"p:", @"p=urn:p2", m);
        expectNamespace(k, @"x", @"=", n);
        expectNoNamespace(r, @"s:x"); // declared only below
        expectNoNamespace(leaf, @"none:x");
        expectNoNamespace(leaf, @"xmlns:p");
        for (NSString *prefix in @[ @"xml", @"xs", @"xsi" ]) {
            NSString *uri = [[NSXMLNode predefinedNamespaceForPrefix:prefix] stringValue];
            NSXMLNode *ns = resolve(leaf, [prefix stringByAppendingString:@":x"]);
            if (![[ns name] isEqualToString:prefix] || ![[ns stringValue] isEqualToString:uri]) {
                printf("FAIL: the predefined namespace of '%s'\n", [prefix UTF8String]);
                failures++;
            }
            expectPrefix(leaf, uri, prefix);
        }

        expectPrefix(leaf, @"urn:p2", @"p");
        expectPrefix(leaf, @"urn:p", @"p"); // although m declares the prefix again
        expectPrefix(r, @"urn:p2", nil);
        expectPrefix(leaf, @"urn:q", @"s");
        expectPrefix(r, @"urn:q", @"q");
        expectPrefix(leaf, @"urn:def", @"");
        expectPrefix(leaf, @"", nil);
        expectPrefix(k, @"", @"");
        expectPrefix(leaf, @"urn:none", nil);
        expectPrefix(leaf, @"http://www.w3.org/2000/xmlns/", nil);
        [document release];

        // Elements that are in no document
        NSXMLElement *a = [[NSXMLElement alloc] initWithName:@"w:a"], *b = [[NSXMLElement alloc] initWithName:@"b"];
        expectNoNamespace(a, @"w:a"); // a prefix that nothing declares
        expectPrefix(a, @"urn:w", nil);
        expectNoNamespace(b, @"b");
        [b addNamespace:[NSXMLNode namespaceWithName:@"z" stringValue:@"urn:z"]];
        [a addChild:b];
        expectNamespace(b, @"z:b", @"z=urn:z", b);
        expectNoNamespace(b, @"w:b");
        expectPrefix(b, @"urn:z", @"z");
        [b release];
        [a release];
    }
    if (!failures)
        printf("PASS nsxml-resolve-namespaces\n");
    return failures != 0;
}
