// Copyright (C) 2026 Darling Team
//
// Guest test: NSURL encodingInvalidCharacters initialisers and NSXMLParser stream initialiser.
#import <Foundation/Foundation.h>
static int fails, checks;
#define CK(c, ...) do { checks++; if (!(c)) { fails++; printf("FAIL line %d: ", __LINE__); printf(__VA_ARGS__); printf("\n"); } } while (0)
@interface Counter : NSObject <NSXMLParserDelegate> { @public int elements; } @end
@implementation Counter
- (void)parser:(NSXMLParser *)p didStartElement:(NSString *)n namespaceURI:(NSString *)u qualifiedName:(NSString *)q attributes:(NSDictionary *)a { elements++; }
@end

@interface FailingStream : NSInputStream { int _reads; } @end
@implementation FailingStream
- (void)open {}
- (void)close {}
- (NSInteger)read:(uint8_t *)buffer maxLength:(NSUInteger)len {
    if (_reads++ == 0 && len >= 7) {
        memcpy(buffer, "<a></a>", 7);
        return 7;
    }
    return -1;
}
- (NSError *)streamError { return [NSError errorWithDomain:@"TestErr" code:42 userInfo:nil]; }
@end

int main(void)
{
    setvbuf(stdout, NULL, _IONBF, 0);
    @autoreleasepool {
        NSURL *bURL = [NSURL fileURLWithPath:@"/tmp/selmisc-allowed"];
        // NSXMLParser
        Counter *counter = [[Counter alloc] init];
        NSXMLParser *xp = [[NSXMLParser alloc] initWithStream:[NSInputStream inputStreamWithData:[@"<a><b/><c/></a>" dataUsingEncoding:NSUTF8StringEncoding]]];
        [xp setDelegate:counter];
        CK([xp parse] && counter->elements == 3, "initWithStream parses (%d elements)", counter->elements);
        CK([xp externalEntityResolvingPolicy] == NSXMLParserResolveExternalEntitiesNever && ![xp shouldResolveExternalEntities], "default policy never");
        [xp setExternalEntityResolvingPolicy:NSXMLParserResolveExternalEntitiesAlways];
        CK([xp shouldResolveExternalEntities], "Always sets shouldResolveExternalEntities YES");
        [xp setExternalEntityResolvingPolicy:NSXMLParserResolveExternalEntitiesNever];
        CK(![xp shouldResolveExternalEntities], "Never sets shouldResolveExternalEntities NO");
        [xp setExternalEntityResolvingPolicy:NSXMLParserResolveExternalEntitiesNoNetwork];
        [xp setAllowedExternalEntityURLs:[NSSet setWithObject:bURL]];
        CK([xp externalEntityResolvingPolicy] == NSXMLParserResolveExternalEntitiesNoNetwork && [[xp allowedExternalEntityURLs] containsObject:bURL], "policy and allowed URLs are kept");
        [xp release];
        [counter release];
        FailingStream *fs = [[FailingStream alloc] init];
        NSXMLParser *badParse = [[NSXMLParser alloc] initWithStream:fs];
        CK(badParse != nil && ![badParse parse] && [[badParse parserError] code] == 42, "stream error fails parse cleanly");
        [badParse release];
        [fs release];
        // NSURL and NSURLComponents
        NSString *nilStr = nil;
        CK([NSURL URLWithString:nilStr encodingInvalidCharacters:YES] == nil, "NSURL nil string returns nil");
        CK([NSURLComponents componentsWithString:nilStr encodingInvalidCharacters:YES] == nil, "NSURLComponents nil string returns nil");
        CK([[[NSURLComponents alloc] initWithString:nilStr encodingInvalidCharacters:NO] autorelease] == nil, "NSURLComponents init nil string returns nil");
        CK([NSURL URLWithString:@"http://example.com/a b" encodingInvalidCharacters:NO] == nil, "encodingInvalidCharacters:NO rejects spaces");
        NSURL *enc = [NSURL URLWithString:@"http://example.com/a b/%41/%ZZ?q=é" encodingInvalidCharacters:YES];
        CK([[enc absoluteString] isEqualToString:@"http://example.com/a%20b/%41/%25ZZ?q=%C3%A9"], "encodingInvalidCharacters: %s", [[enc absoluteString] UTF8String]);
        NSURL *br = [NSURL URLWithString:@"http://[::1]/a[0]?q=[1]" encodingInvalidCharacters:YES];
        CK([[br absoluteString] isEqualToString:@"http://[::1]/a%5B0%5D?q=%5B1%5D"], "brackets encoded outside IPv6 host: %s", [[br absoluteString] UTF8String]);
        unichar badSurrogate = 0xD800;
        NSString *badUTF16 = [NSString stringWithCharacters:&badSurrogate length:1];
        CK([NSURL URLWithString:badUTF16 encodingInvalidCharacters:YES] == nil, "unpaired surrogate returns nil");
        NSURLComponents *comp = [NSURLComponents componentsWithString:@"http://exa mple.com/p" encodingInvalidCharacters:YES];
        CK([[comp encodedHost] isEqualToString:@"exa%20mple.com"], "encodedHost %s", [[comp encodedHost] UTF8String]);
        [comp setEncodedHost:@"other.org"];
        CK([[comp string] isEqualToString:@"http://other.org/p"], "setEncodedHost %s", [[comp string] UTF8String]);
        printf("%s: %d checks, %d failures\n%s\n", "nsurl-xml-completions", checks, fails, fails ? "FAIL" : "PASS");
    }
    return fails != 0;
}
