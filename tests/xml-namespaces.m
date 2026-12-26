// Copyright (C) 2026 Lubos Dolezel
//
// NSXMLParser with shouldProcessNamespaces and shouldReportNamespacePrefixes: the local name, namespace URI and qualified
// name of elements, the prefix mapping calls and their order, and the namespace declarations left out of the attributes.
// The expected events are what macOS 26.7.3 reports for the same documents (black-box observation).
#import <Foundation/Foundation.h>
#include <stdio.h>

@interface Events : NSObject <NSXMLParserDelegate> {
@public NSMutableString *log;
}
@end

@implementation Events
static NSString *text(NSString *s) { return s ? s : @"-"; }
- (void)parser:(NSXMLParser *)p didStartElement:(NSString *)e namespaceURI:(NSString *)u qualifiedName:(NSString *)q attributes:(NSDictionary *)a {
    [log appendFormat:@"start %@ %@ %@", e, text(u), text(q)];
    for (NSString *k in [[a allKeys] sortedArrayUsingSelector:@selector(compare:)])
        [log appendFormat:@" %@=%@", k, [a objectForKey:k]];
    [log appendString:@"\n"];
}
- (void)parser:(NSXMLParser *)p didEndElement:(NSString *)e namespaceURI:(NSString *)u qualifiedName:(NSString *)q {
    [log appendFormat:@"end %@ %@ %@\n", e, text(u), text(q)];
}
- (void)parser:(NSXMLParser *)p didStartMappingPrefix:(NSString *)x toURI:(NSString *)u { [log appendFormat:@"map '%@' %@\n", x, u]; }
- (void)parser:(NSXMLParser *)p didEndMappingPrefix:(NSString *)x { [log appendFormat:@"unmap '%@'\n", x]; }
@end

static int failures;

static void expectEvents(const char *document, BOOL process, BOOL report, NSString *expected)
{
    Events *events = [[Events alloc] init];
    events->log = [[NSMutableString alloc] init];
    NSXMLParser *parser = [[NSXMLParser alloc] initWithData:[NSData dataWithBytes:document length:strlen(document)]];
    [parser setShouldProcessNamespaces:process];
    [parser setShouldReportNamespacePrefixes:report];
    [parser setDelegate:events];
    if (![parser parse] || ![events->log isEqualToString:expected]) {
        printf("FAIL: process=%d report=%d %s\n%s", process, report, document, [events->log UTF8String]);
        failures++;
    }
    [parser release];
    [events->log release];
    [events release];
}

int main(void)
{
    @autoreleasepool {
        const char *document = "<a:r xmlns:a=\"urn:a\" xmlns=\"urn:d\" k=\"1\" a:l=\"2\"><c/>"
            "<a:c xmlns:b=\"urn:b\" b:m=\"3\"/><e xmlns=\"\"/></a:r>";

        expectEvents(document, NO, NO, @"start a:r - - a:l=2 k=1 xmlns=urn:d xmlns:a=urn:a\nstart c - -\nend c - -\n"
            @"start a:c - - b:m=3 xmlns:b=urn:b\nend a:c - -\nstart e - - xmlns=\nend e - -\nend a:r - -\n");
        expectEvents(document, YES, NO, @"start r urn:a a:r a:l=2 k=1\nstart c urn:d c\nend c urn:d c\n"
            @"start c urn:a a:c b:m=3\nend c urn:a a:c\nstart e  e\nend e  e\nend r urn:a a:r\n");
        expectEvents(document, YES, YES, @"map 'a' urn:a\nmap '' urn:d\nstart r urn:a a:r a:l=2 k=1\nstart c urn:d c\nend c urn:d c\n"
            @"map 'b' urn:b\nstart c urn:a a:c b:m=3\nend c urn:a a:c\nunmap 'b'\nmap '' \nstart e  e\nend e  e\nunmap ''\n"
            @"end r urn:a a:r\nunmap 'a'\nunmap ''\n");
        expectEvents("<z:r k=\"1\"/>", YES, NO, @"start r  z:r k=1\nend r  z:r\n");
        expectEvents("<r xml:lang=\"en\" xmlns:a=\"urn:a\"/>", NO, YES,
            @"map 'a' urn:a\nstart r - - xml:lang=en xmlns:a=urn:a\nend r - -\nunmap 'a'\n");
    }
    printf(failures ? "FAILED\n" : "PASS\n");
    return failures != 0;
}
