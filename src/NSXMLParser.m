/* Copyright (c) 2007 Christopher J. W. Lloyd

Permission is hereby granted, free of charge, to any person obtaining a copy of
this software and associated documentation files (the "Software"), to deal in
the Software without restriction, including without limitation the rights to
use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of
the Software, and to permit persons to whom the Software is furnished to do so,
subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS
FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR
COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER
IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN
CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#import <Foundation/NSAutoreleasePool.h>
#import <Foundation/NSLegacyIvarAccess.h>
#import <Foundation/NSData.h>
#import <Foundation/NSMutableArray.h>
#import <Foundation/NSMutableDictionary.h>
#import <Foundation/NSRaise.h>
#import <Foundation/NSXMLParser.h>
#import <Foundation/NSError.h>
#import <string.h>

NSString * const NSXMLParserErrorDomain = @"NSXMLParserErrorDomain";

enum {
    STATE_content,
    STATE_ignoreable_content,
    STATE_Reference,
    STATE_CharRef,
    STATE_CharRef_hex,
    STATE_CharRef_decimal,
    STATE_EntityRef_Name,
    STATE_Tag,
    STATE_ignore_unhandled,
    STATE_STag,
    STATE_ETag,
    STATE_ETag_whitespace,
    STATE_Attributes,
    STATE_EmptyElementTag,
    STATE_Attribute_Name,
    STATE_Attribute_Name_whitespace,
    STATE_Attribute_Equal,
    STATE_Attribute_Value,
    STATE_Attribute_Value_DoubleQuote,
    STATE_Attribute_Value_SingleQuote,
    STATE_CDATA
};

@implementation NSXMLParser

- (void)recordParseFailure:(NSString *)reason code:(NSXMLParserError)code {
    if (NS_EXTRA(NSXMLParser, self)->_parserError != nil) return;
    NS_EXTRA(NSXMLParser, self)->_parserError = [[NSError alloc] initWithDomain:NSXMLParserErrorDomain
        code:code userInfo:[NSDictionary dictionaryWithObjects:(id[]){ reason } forKeys:(id[]){ NSLocalizedDescriptionKey } count:1]];
    if ([_delegate respondsToSelector:@selector(parser:parseErrorOccurred:)])
        [_delegate parser:self parseErrorOccurred:NS_EXTRA(NSXMLParser, self)->_parserError];
}

- (instancetype) initWithData: (NSData *) data {
    NS_EXTRA(NSXMLParser, self)->_data = [data retain];

    NS_EXTRA(NSXMLParser, self)->_bytes = [data bytes];
    NS_EXTRA(NSXMLParser, self)->_length = [data length];
    NS_EXTRA(NSXMLParser, self)->_range = NSMakeRange(0, 0);

    NS_EXTRA(NSXMLParser, self)->_entityRefContents = [NSMutableDictionary new];
    [NS_EXTRA(NSXMLParser, self)->_entityRefContents setObject: @"&" forKey: @"amp"];
    [NS_EXTRA(NSXMLParser, self)->_entityRefContents setObject: @"<" forKey: @"lt"];
    [NS_EXTRA(NSXMLParser, self)->_entityRefContents setObject: @">" forKey: @"gt"];
    [NS_EXTRA(NSXMLParser, self)->_entityRefContents setObject: @"\'" forKey: @"apos"];
    [NS_EXTRA(NSXMLParser, self)->_entityRefContents setObject: @"\"" forKey: @"quot"];

    NS_EXTRA(NSXMLParser, self)->_state = STATE_content;
    NS_EXTRA(NSXMLParser, self)->_elementNameStack = [[NSMutableArray alloc] init];
    NS_EXTRA(NSXMLParser, self)->_declarationNames = [[NSMutableArray alloc] init];
    NS_EXTRA(NSXMLParser, self)->_namespaceStack = [[NSMutableArray alloc] init];

    return self;
}

- (instancetype) initWithContentsOfURL: (NSURL *) url {
    NSData *data = [NSData dataWithContentsOfURL: url];

    if (data == nil) {
        [self dealloc];
        return nil;
    }

    return [self initWithData: data];
}

- (void) dealloc {
    [NS_EXTRA(NSXMLParser, self)->_parserError release];
    [NS_EXTRA(NSXMLParser, self)->_currentAttributeName release];
    [NS_EXTRA(NSXMLParser, self)->_data release];
    [NS_EXTRA(NSXMLParser, self)->_entityRefContents release];
    [NS_EXTRA(NSXMLParser, self)->_elementNameStack release];
    [NS_EXTRA(NSXMLParser, self)->_declarationNames release];
    [NS_EXTRA(NSXMLParser, self)->_namespaceStack release];
    [NS_EXTRA(NSXMLParser, self)->_currentAttributes release];
    NS_EXTRA_FREE(NSXMLParser, self);
    [super dealloc];
}

- delegate {
    return _delegate;
}

- (BOOL) shouldProcessNamespaces {
    return NS_EXTRA(NSXMLParser, self)->_shouldProcessNamespaces;
}

- (BOOL) shouldReportNamespacePrefixes {
    return NS_EXTRA(NSXMLParser, self)->_shouldReportNamespacePrefixes;
}

- (BOOL) shouldResolveExternalEntities {
    return NS_EXTRA(NSXMLParser, self)->_shouldResolveExternalEntities;
}

- (void) setDelegate: delegate {
    _delegate = delegate;
}

- (void) setShouldProcessNamespaces: (BOOL) flag {
    NS_EXTRA(NSXMLParser, self)->_shouldProcessNamespaces = flag;
}

- (void) setShouldReportNamespacePrefixes: (BOOL) flag {
    NS_EXTRA(NSXMLParser, self)->_shouldReportNamespacePrefixes = flag;
}

- (void) setShouldResolveExternalEntities: (BOOL) flag {
    NS_EXTRA(NSXMLParser, self)->_shouldResolveExternalEntities = flag;
}

- (NSString *) createCurrentString {
    return [[NSString alloc] initWithBytes: NS_EXTRA(NSXMLParser, self)->_bytes + NS_EXTRA(NSXMLParser, self)->_range.location
                                    length: NS_EXTRA(NSXMLParser, self)->_range.length
                                  encoding: NSUTF8StringEncoding];
}

- (void) content: (NSString *) string {
    if ([_delegate respondsToSelector: @selector(parser:foundCharacters:)])
        [_delegate parser: self foundCharacters: string];
}

- (void) ignoreableWhitespace: (NSString *) string {
    if ([_delegate respondsToSelector: @selector(parser:
                                               foundIgnorableWhitespace:)])
        [_delegate parser: self foundIgnorableWhitespace: string];
}

- (void) charRef: (NSString *) charRef {
    if ([_delegate respondsToSelector: @selector(parser:foundCharacters:)])
        [_delegate parser: self foundCharacters: charRef];
}

- (void) entityRef: (NSString *) entityRef {
    NSString *key = [self createCurrentString];
    NSString *contents = [NS_EXTRA(NSXMLParser, self)->_entityRefContents objectForKey: key];

    if (contents != nil) {
        if ([_delegate respondsToSelector: @selector(parser:foundCharacters:)])
            [_delegate parser: self foundCharacters: contents];
    } else
        NSLog(@"unknown entity=%@", key);

    [key release];
}

- (void) sTag: (NSString *) sTag {
    if ([NS_EXTRA(NSXMLParser, self)->_elementNameStack count] == 0) {
        if (NS_EXTRA(NSXMLParser, self)->_sawRootElement) {
            [self recordParseFailure:@"Document contains multiple root elements" code:NSXMLParserExtraContentError];
            return;
        }
        NS_EXTRA(NSXMLParser, self)->_sawRootElement = YES;
    }
    [NS_EXTRA(NSXMLParser, self)->_elementNameStack addObject: sTag];
}

// The URI the prefix ("" for the default namespace) stands for in the open elements; "" if none declares it
- (NSString *) namespaceURIForPrefix: (NSString *) prefix {
    for (NSArray *declarations in [NS_EXTRA(NSXMLParser, self)->_namespaceStack reverseObjectEnumerator]) {
        for (NSArray *declaration in declarations) {
            if ([[declaration objectAtIndex: 0] isEqualToString: prefix])
                return [declaration objectAtIndex: 1];
        }
    }
    return [prefix isEqualToString: @"xml"] ? @"http://www.w3.org/XML/1998/namespace" : @"";
}

// The name the delegate is given for the element, and with namespaces processed also its URI and qualified name
- (NSString *) reportedName: (NSString *) name namespaceURI: (NSString **) uri qualifiedName: (NSString **) qualified {
    *uri = nil;
    *qualified = nil;
    if (!NS_EXTRA(NSXMLParser, self)->_shouldProcessNamespaces)
        return name;

    NSRange colon = [name rangeOfString: @":"];
    NSString *prefix = colon.location == NSNotFound ? @"" : [name substringToIndex: colon.location];
    *uri = [self namespaceURIForPrefix: prefix];
    *qualified = name;
    return colon.location == NSNotFound ? name : [name substringFromIndex: NSMaxRange(colon)];
}

- (void) didStartElement {
    if (NS_EXTRA(NSXMLParser, self)->_parserError != nil) return;
    NSString *elementName = [NS_EXTRA(NSXMLParser, self)->_elementNameStack lastObject];

    NSMutableArray *declarations = [NSMutableArray array];
    for (NSString *name in NS_EXTRA(NSXMLParser, self)->_declarationNames) {
        NSString *prefix = [name length] > 6 ? [name substringFromIndex: 6] : @"";
        [declarations addObject: [NSArray arrayWithObjects: prefix,
                                  [NS_EXTRA(NSXMLParser, self)->_currentAttributes objectForKey: name], nil]];
    }
    [NS_EXTRA(NSXMLParser, self)->_namespaceStack addObject: declarations];
    // With namespaces processed, the declarations are not among the attributes
    if (NS_EXTRA(NSXMLParser, self)->_shouldProcessNamespaces)
        [NS_EXTRA(NSXMLParser, self)->_currentAttributes removeObjectsForKeys: NS_EXTRA(NSXMLParser, self)->_declarationNames];
    [NS_EXTRA(NSXMLParser, self)->_declarationNames removeAllObjects];

    if (NS_EXTRA(NSXMLParser, self)->_shouldReportNamespacePrefixes &&
        [_delegate respondsToSelector: @selector(parser:didStartMappingPrefix:toURI:)]) {
        for (NSArray *declaration in declarations)
            [_delegate parser: self didStartMappingPrefix: [declaration objectAtIndex: 0] toURI: [declaration objectAtIndex: 1]];
    }

    NSString *uri, *qualified;
    NSString *reported = [self reportedName: elementName namespaceURI: &uri qualifiedName: &qualified];
    if ([_delegate respondsToSelector: @selector
                   (parser:
                           didStartElement:namespaceURI:qualifiedName:attributes
                                          :)])
        [_delegate parser: self
                didStartElement: reported
                   namespaceURI: uri
                  qualifiedName: qualified
                     attributes: NS_EXTRA(NSXMLParser, self)->_currentAttributes];

    [NS_EXTRA(NSXMLParser, self)->_currentAttributes release];
    NS_EXTRA(NSXMLParser, self)->_currentAttributes = nil;
}

- (void) didEndElement {
    if (NS_EXTRA(NSXMLParser, self)->_parserError != nil) return;
    NSString *elementName = [NS_EXTRA(NSXMLParser, self)->_elementNameStack lastObject];
    NSString *uri, *qualified;
    NSString *reported = [self reportedName: elementName namespaceURI: &uri qualifiedName: &qualified];
    if ([_delegate respondsToSelector:@selector(parser:didEndElement:namespaceURI:qualifiedName:)])
        [_delegate parser: self
            didEndElement: reported
             namespaceURI: uri
            qualifiedName: qualified];
    if (NS_EXTRA(NSXMLParser, self)->_shouldReportNamespacePrefixes &&
        [_delegate respondsToSelector: @selector(parser:didEndMappingPrefix:)]) {
        for (NSArray *declaration in [NS_EXTRA(NSXMLParser, self)->_namespaceStack lastObject])
            [_delegate parser: self didEndMappingPrefix: [declaration objectAtIndex: 0]];
    }
    [NS_EXTRA(NSXMLParser, self)->_namespaceStack removeLastObject];
    [NS_EXTRA(NSXMLParser, self)->_elementNameStack removeLastObject];
}

- (void) eTag: (NSString *) eTag {
    if (![[NS_EXTRA(NSXMLParser, self)->_elementNameStack lastObject] isEqualToString:eTag]) {
        [self recordParseFailure:@"Closing tag does not match the open element" code:NSXMLParserTagNameMismatchError];
        return;
    }
    [self didEndElement];
}

- (void) attributeName: (NSString *) name {
    NS_EXTRA(NSXMLParser, self)->_currentAttributeName = [name copy];
}

- (void) attributeValue: (NSString *) value {
    if (NS_EXTRA(NSXMLParser, self)->_currentAttributes == nil)
        NS_EXTRA(NSXMLParser, self)->_currentAttributes = [[NSMutableDictionary alloc] init];

    [NS_EXTRA(NSXMLParser, self)->_currentAttributes setObject: value forKey: NS_EXTRA(NSXMLParser, self)->_currentAttributeName];
    if ([NS_EXTRA(NSXMLParser, self)->_currentAttributeName isEqualToString: @"xmlns"] ||
        [NS_EXTRA(NSXMLParser, self)->_currentAttributeName hasPrefix: @"xmlns:"])
        [NS_EXTRA(NSXMLParser, self)->_declarationNames addObject: NS_EXTRA(NSXMLParser, self)->_currentAttributeName];

    [NS_EXTRA(NSXMLParser, self)->_currentAttributeName release];
    NS_EXTRA(NSXMLParser, self)->_currentAttributeName = nil;
}

- (NSString *) currentString {
    return [[self createCurrentString] autorelease];
}

static inline BOOL codeIsIgnoreableWhitespace(uint8_t code) {
    if (code == 0x0A || code == 0x0D || code == 0x09)
        return YES;
    return NO;
}

static inline BOOL codeIsWhitespace(uint8_t code) {
    if (code == 0x20 || codeIsIgnoreableWhitespace(code))
        return YES;
    return NO;
}

static inline BOOL codeIsNameStart(uint8_t code) {
    if ((code >= 'A' && code <= 'Z') || (code >= 'a' && code <= 'z') ||
        code == ':' || code == '_')
        return YES;

    return NO;
}

static inline BOOL codeIsNameContinue(uint8_t code) {
    if ((code >= 'A' && code <= 'Z') || (code >= 'a' && code <= 'z') ||
        code == ':' || code == '_' || (code >= '0' && code <= '9') ||
        code == '.' || code == '-')
        return YES;

    return NO;
}

- (void) unexpectedIn: (NSString *) state {
    [self recordParseFailure:[NSString stringWithFormat:@"Unexpected character in %@", state] code:NSXMLParserNotWellBalancedError];
}

- (BOOL) parse {
    int createNewPool = 0;
    NSAutoreleasePool *pool = nil;

    @try {
    if ([_delegate respondsToSelector:@selector(parserDidStartDocument:)])
        [_delegate parserDidStartDocument:self];
    while (NS_EXTRA(NSXMLParser, self)->_parserError == nil && NSMaxRange(NS_EXTRA(NSXMLParser, self)->_range) < NS_EXTRA(NSXMLParser, self)->_length) {

        if (pool == nil)
            pool = [NSAutoreleasePool new];

        uint8_t code = NS_EXTRA(NSXMLParser, self)->_bytes[NSMaxRange(NS_EXTRA(NSXMLParser, self)->_range)];
        if ((NS_EXTRA(NSXMLParser, self)->_state == STATE_content || NS_EXTRA(NSXMLParser, self)->_state == STATE_ignoreable_content) &&
            [NS_EXTRA(NSXMLParser, self)->_elementNameStack count] == 0 && code != '<' && !codeIsWhitespace(code)) {
            [self recordParseFailure:@"Character data outside the root element"
                code:(NS_EXTRA(NSXMLParser, self)->_sawRootElement ? NSXMLParserExtraContentError : NSXMLParserDocumentStartError)];
            break;
        }
        enum {
            extendLength,
            advanceLocationToNext,
            advanceLocationToCurrent,
        } rangeAction = extendLength;

        switch (NS_EXTRA(NSXMLParser, self)->_state) {

        case STATE_content:
            if (code == '&') {
                if (NS_EXTRA(NSXMLParser, self)->_range.length > 0)
                    [self content: [self currentString]];
                NS_EXTRA(NSXMLParser, self)->_state = STATE_Reference;
                rangeAction = advanceLocationToNext;
            } else if (code == '<') {
                if (NS_EXTRA(NSXMLParser, self)->_range.length > 0)
                    [self content: [self currentString]];
                NS_EXTRA(NSXMLParser, self)->_state = STATE_Tag;
                rangeAction = advanceLocationToNext;
            } else if (codeIsIgnoreableWhitespace(code)) {
                if (NS_EXTRA(NSXMLParser, self)->_range.length > 0)
                    [self content: [self currentString]];
                NS_EXTRA(NSXMLParser, self)->_state = STATE_ignoreable_content;
                rangeAction = advanceLocationToCurrent;
            } else {
                NS_EXTRA(NSXMLParser, self)->_state = STATE_content;
            }
            break;

        case STATE_ignoreable_content:
            if (!codeIsIgnoreableWhitespace(code)) {
                if (NS_EXTRA(NSXMLParser, self)->_range.length > 0)
                    [self ignoreableWhitespace: [self currentString]];
                NS_EXTRA(NSXMLParser, self)->_state = STATE_content;
                rangeAction = advanceLocationToCurrent;
            }
            break;

        case STATE_Reference:
            if (code == '#') {
                NS_EXTRA(NSXMLParser, self)->_charRef = 0;
                NS_EXTRA(NSXMLParser, self)->_state = STATE_CharRef;
                rangeAction = advanceLocationToNext;
            } else if (codeIsNameStart(code)) {
                NS_EXTRA(NSXMLParser, self)->_state = STATE_EntityRef_Name;
                rangeAction = advanceLocationToCurrent;
            } else {
                [self unexpectedIn: @"Reference"];
                return NO;
            }
            break;

        case STATE_CharRef:
            if (code == 'x') {
                NS_EXTRA(NSXMLParser, self)->_state = STATE_CharRef_hex;
                rangeAction = advanceLocationToCurrent;
            } else if (code >= '0' && code <= '9') {
                NS_EXTRA(NSXMLParser, self)->_charRef = code - '0';
                NS_EXTRA(NSXMLParser, self)->_state = STATE_CharRef_decimal;
                rangeAction = advanceLocationToCurrent;
            } else {
                [self unexpectedIn: @"CharRef"];
                return NO;
            }
            break;

        case STATE_CharRef_hex:
            if (code >= '0' && code <= '9') {
                NS_EXTRA(NSXMLParser, self)->_charRef = NS_EXTRA(NSXMLParser, self)->_charRef * 16 + code - '0';
                NS_EXTRA(NSXMLParser, self)->_state = STATE_CharRef_hex;
            } else if (code >= 'a' && code <= 'z') {
                NS_EXTRA(NSXMLParser, self)->_charRef = NS_EXTRA(NSXMLParser, self)->_charRef * 16 + code - 'a' + 10;
                NS_EXTRA(NSXMLParser, self)->_state = STATE_CharRef_hex;
            } else if (code >= 'A' && code <= 'Z') {
                NS_EXTRA(NSXMLParser, self)->_charRef = NS_EXTRA(NSXMLParser, self)->_charRef * 16 + code - 'A' + 10;
                NS_EXTRA(NSXMLParser, self)->_state = STATE_CharRef_hex;
            } else if (code == ';') {
                [self charRef: [NSString stringWithCharacters: &NS_EXTRA(NSXMLParser, self)->_charRef
                                                       length: 1]];
                NS_EXTRA(NSXMLParser, self)->_state = STATE_content;
                rangeAction = advanceLocationToNext;
            } else {
                [self unexpectedIn: @"hexadecimal CharRef"];
                return NO;
            }
            break;

        case STATE_CharRef_decimal:
            if (code >= '0' && code <= '9') {
                NS_EXTRA(NSXMLParser, self)->_charRef = NS_EXTRA(NSXMLParser, self)->_charRef * 10 + code - '0';
                NS_EXTRA(NSXMLParser, self)->_state = STATE_CharRef_decimal;
            } else if (code == ';') {
                [self charRef: [NSString stringWithCharacters: &NS_EXTRA(NSXMLParser, self)->_charRef
                                                       length: 1]];
                NS_EXTRA(NSXMLParser, self)->_state = STATE_content;
                rangeAction = advanceLocationToNext;
            } else {
                [self unexpectedIn: @"decimal CharRef"];
                return NO;
            }
            break;

        case STATE_EntityRef_Name:
            if (codeIsNameContinue(code))
                NS_EXTRA(NSXMLParser, self)->_state = STATE_EntityRef_Name;
            else if (code == ';') {
                [self entityRef: [self currentString]];
                NS_EXTRA(NSXMLParser, self)->_state = STATE_content;
                rangeAction = advanceLocationToNext;
            } else {
                [self unexpectedIn: @"EntityRef Name"];
                return NO;
            }
            break;

        case STATE_Tag:
            if (code == '/') {
                NS_EXTRA(NSXMLParser, self)->_state = STATE_ETag;
                rangeAction = advanceLocationToNext;
            } else if (codeIsNameStart(code)) {
                NS_EXTRA(NSXMLParser, self)->_state = STATE_STag;
                rangeAction = advanceLocationToCurrent;
            } else if (code == '?') { // FIX, to just get through ?xml
                NS_EXTRA(NSXMLParser, self)->_state = STATE_ignore_unhandled;
                rangeAction = advanceLocationToNext;
            } else if (code == '!') {
                if (NSMaxRange(NS_EXTRA(NSXMLParser, self)->_range) + 8 < NS_EXTRA(NSXMLParser, self)->_length) {
                    if (0 ==
                        memcmp(NS_EXTRA(NSXMLParser, self)->_bytes + NSMaxRange(NS_EXTRA(NSXMLParser, self)->_range), "![CDATA[", 8)) {
                        NS_EXTRA(NSXMLParser, self)->_state = STATE_CDATA;
                        NS_EXTRA(NSXMLParser, self)->_range.length += 8;
                        rangeAction = advanceLocationToCurrent;
                    }
                }
                if (NS_EXTRA(NSXMLParser, self)->_state != STATE_CDATA) { // get through !DOCTYPE
                    NS_EXTRA(NSXMLParser, self)->_state = STATE_ignore_unhandled;
                    rangeAction = advanceLocationToNext;
                }
            } else {
                [self unexpectedIn: @"Tag"];
                return NO;
            }
            break;

        case STATE_CDATA:
            if (code == ']' && NSMaxRange(NS_EXTRA(NSXMLParser, self)->_range) + 3 < NS_EXTRA(NSXMLParser, self)->_length) {
                if (0 == memcmp(NS_EXTRA(NSXMLParser, self)->_bytes + NSMaxRange(NS_EXTRA(NSXMLParser, self)->_range), "]]>", 3)) {
                    if (NS_EXTRA(NSXMLParser, self)->_range.length > 0)
                        [self content: [self currentString]];

                    NS_EXTRA(NSXMLParser, self)->_state = STATE_content;
                    NS_EXTRA(NSXMLParser, self)->_range.length += 3;
                    rangeAction = advanceLocationToCurrent;
                }
            }
            break;

        case STATE_ignore_unhandled:
            rangeAction = advanceLocationToNext;
            if (code == '>')
                NS_EXTRA(NSXMLParser, self)->_state = STATE_content;
            break;

        case STATE_STag:
            if (codeIsNameContinue(code))
                NS_EXTRA(NSXMLParser, self)->_state = STATE_STag;
            else {
                [self sTag: [self currentString]];
                NS_EXTRA(NSXMLParser, self)->_state = STATE_Attributes;
                rangeAction = advanceLocationToCurrent;
            }
            break;

        case STATE_ETag:
            if (codeIsNameContinue(code))
                NS_EXTRA(NSXMLParser, self)->_state = STATE_ETag;
            else {
                [self eTag: [self currentString]];
                NS_EXTRA(NSXMLParser, self)->_state = STATE_ETag_whitespace;
                rangeAction = advanceLocationToCurrent;
            }
            break;

        case STATE_ETag_whitespace:
            if (codeIsWhitespace(code))
                NS_EXTRA(NSXMLParser, self)->_state = STATE_ETag_whitespace;
            else if (code == '>') {
                NS_EXTRA(NSXMLParser, self)->_state = STATE_content;
                rangeAction = advanceLocationToNext;
            } else {
                [self unexpectedIn: @"ETag"];
                return NO;
            }
            break;

        case STATE_Attributes:
            if (codeIsWhitespace(code))
                NS_EXTRA(NSXMLParser, self)->_state = STATE_Attributes;
            else if (code == '/')
                NS_EXTRA(NSXMLParser, self)->_state = STATE_EmptyElementTag;
            else if (code == '>') {
                [self didStartElement];
                NS_EXTRA(NSXMLParser, self)->_state = STATE_content;
                rangeAction = advanceLocationToNext;
            } else if (codeIsNameStart(code)) {
                NS_EXTRA(NSXMLParser, self)->_state = STATE_Attribute_Name;
                rangeAction = advanceLocationToCurrent;
            }
            break;

        case STATE_EmptyElementTag:
            if (code == '>') {
                [self didStartElement];
                [self didEndElement];
                NS_EXTRA(NSXMLParser, self)->_state = STATE_content;
                rangeAction = advanceLocationToNext;
            } else {
                [self unexpectedIn: @"EmptyElementTag"];
                return NO;
            }
            break;

        case STATE_Attribute_Name:
            if (codeIsNameContinue(code))
                NS_EXTRA(NSXMLParser, self)->_state = STATE_Attribute_Name;
            else {
                [self attributeName: [self currentString]];
                NS_EXTRA(NSXMLParser, self)->_state = STATE_Attribute_Name_whitespace;
                rangeAction = advanceLocationToCurrent;
            }
            break;

        case STATE_Attribute_Name_whitespace:
            if (codeIsWhitespace(code))
                NS_EXTRA(NSXMLParser, self)->_state = STATE_Attribute_Name_whitespace;
            else if (code == '=')
                NS_EXTRA(NSXMLParser, self)->_state = STATE_Attribute_Equal;
            break;

        case STATE_Attribute_Equal:
            if (codeIsWhitespace(code))
                NS_EXTRA(NSXMLParser, self)->_state = STATE_Attribute_Equal;
            else {
                rangeAction = advanceLocationToCurrent;
                NS_EXTRA(NSXMLParser, self)->_state = STATE_Attribute_Value;
            }
            break;

        case STATE_Attribute_Value:
            if (code == '\"') {
                NS_EXTRA(NSXMLParser, self)->_state = STATE_Attribute_Value_DoubleQuote;
                rangeAction = advanceLocationToNext;
            } else if (code == '\'') {
                NS_EXTRA(NSXMLParser, self)->_state = STATE_Attribute_Value_SingleQuote;
                rangeAction = advanceLocationToNext;
            } else {
                [self unexpectedIn: @"Attribute Value"];
                return NO;
            }
            break;

        case STATE_Attribute_Value_DoubleQuote:
            if (code == '\"') {
                [self attributeValue: [self currentString]];
                NS_EXTRA(NSXMLParser, self)->_state = STATE_Attributes;
                rangeAction = advanceLocationToNext;
            }
            break;

        case STATE_Attribute_Value_SingleQuote:
            if (code == '\'') {
                [self attributeValue: [self currentString]];
                NS_EXTRA(NSXMLParser, self)->_state = STATE_Attributes;
                rangeAction = advanceLocationToNext;
            }
            break;
        }

        switch (rangeAction) {
        case extendLength:
            NS_EXTRA(NSXMLParser, self)->_range.length++;
            break;

        case advanceLocationToNext:
            NS_EXTRA(NSXMLParser, self)->_range.location = NSMaxRange(NS_EXTRA(NSXMLParser, self)->_range) + 1;
            NS_EXTRA(NSXMLParser, self)->_range.length = 0;
            break;

        case advanceLocationToCurrent:
            NS_EXTRA(NSXMLParser, self)->_range.location = NSMaxRange(NS_EXTRA(NSXMLParser, self)->_range);
            NS_EXTRA(NSXMLParser, self)->_range.length = 0;
            break;
        }
        createNewPool++;

        if ((createNewPool % 1000) == 0) {
            [pool release];
            pool = nil;
        }
    }
    if (NS_EXTRA(NSXMLParser, self)->_parserError == nil && !NS_EXTRA(NSXMLParser, self)->_sawRootElement)
        [self recordParseFailure:@"Document has no root element" code:NSXMLParserEmptyDocumentError];
    if (NS_EXTRA(NSXMLParser, self)->_parserError == nil && ([NS_EXTRA(NSXMLParser, self)->_elementNameStack count] != 0 ||
        (NS_EXTRA(NSXMLParser, self)->_state != STATE_content && NS_EXTRA(NSXMLParser, self)->_state != STATE_ignoreable_content)))
        [self recordParseFailure:@"Document ended before markup was complete" code:NSXMLParserPrematureDocumentEndError];
    if (NS_EXTRA(NSXMLParser, self)->_parserError != nil) return NO;
    if ([_delegate respondsToSelector:@selector(parserDidEndDocument:)])
        [_delegate parserDidEndDocument:self];
    return NS_EXTRA(NSXMLParser, self)->_parserError == nil;
    }
    @finally {
        [pool release];
    }
}

- (void) abortParsing {
    [self recordParseFailure:@"Parsing aborted by delegate" code:NSXMLParserDelegateAbortedParseError];
}

- (NSError *) parserError {
    return NS_EXTRA(NSXMLParser, self)->_parserError;
}

- (NSString *) systemID {
    return NS_EXTRA(NSXMLParser, self)->_systemID;
}

- (NSString *) publicID {
    return NS_EXTRA(NSXMLParser, self)->_publicID;
}

- (NSInteger) columnNumber {
    return NS_EXTRA(NSXMLParser, self)->_columnNumber;
}

- (NSInteger) lineNumber {
    return NS_EXTRA(NSXMLParser, self)->_lineNumber;
}

@end
