#import <Foundation/NSAttributedString.h>
#import <Foundation/NSCoder.h>
#import <Foundation/NSData.h>
#import <Foundation/NSError.h>
#import <Foundation/NSException.h>
#import <Foundation/FoundationErrors.h>
#import <Foundation/NSURL.h>
#import <objc/runtime.h>

const NSAttributedStringKey NSMarkdownSourcePositionAttributeName = @"NSMarkdownSourcePosition";

@implementation NSAttributedStringMarkdownParsingOptions

@synthesize allowsExtendedAttributes = _allowsExtendedAttributes;
@synthesize interpretedSyntax = _interpretedSyntax;
@synthesize failurePolicy = _failurePolicy;
@synthesize languageCode = _languageCode;
@synthesize appliesSourcePositionAttributes = _appliesSourcePositionAttributes;

- (instancetype)init {
    if ((self = [super init])) {
        _interpretedSyntax = NSAttributedStringMarkdownInterpretedSyntaxFull;
        _failurePolicy = NSAttributedStringMarkdownParsingFailureReturnError;
    }
    return self;
}

- (id)copyWithZone:(NSZone *)zone {
    NSAttributedStringMarkdownParsingOptions *copy = [[[self class] allocWithZone:zone] init];
    copy.allowsExtendedAttributes = self.allowsExtendedAttributes;
    copy.interpretedSyntax = self.interpretedSyntax;
    copy.failurePolicy = self.failurePolicy;
    copy.languageCode = self.languageCode;
    copy.appliesSourcePositionAttributes = self.appliesSourcePositionAttributes;
    return copy;
}

- (void)dealloc {
    [_languageCode release];
    [super dealloc];
}

@end

// The source-built Swift overlay supplies the parser when present. Looking
// it up by name keeps the Objective-C framework independent of Swift at link time.
@protocol DarlingFoundationMarkdownParser
+ (NSAttributedString *)parseData:(NSData *)data
                           syntax:(NSInteger)syntax
                    failurePolicy:(NSInteger)failurePolicy
                     languageCode:(NSString *)languageCode
         allowsExtendedAttributes:(NSInteger)allowsExtendedAttributes
  appliesSourcePositionAttributes:(NSInteger)appliesSourcePositionAttributes
                          baseURL:(NSURL *)baseURL
                            error:(NSError **)error;
+ (NSRange)sourceRangeStartingAtLine:(NSInteger)startLine
                              column:(NSInteger)startColumn
                        endingAtLine:(NSInteger)endLine
                              column:(NSInteger)endColumn
                            inString:(NSString *)string;
@end

@implementation NSAttributedStringMarkdownSourcePosition

@synthesize startLine = _startLine;
@synthesize startColumn = _startColumn;
@synthesize endLine = _endLine;
@synthesize endColumn = _endColumn;

- (instancetype)initWithStartLine:(NSInteger)startLine
                      startColumn:(NSInteger)startColumn
                          endLine:(NSInteger)endLine
                        endColumn:(NSInteger)endColumn {
    if ((self = [super init])) {
        _startLine = startLine;
        _startColumn = startColumn;
        _endLine = endLine;
        _endColumn = endColumn;
    }
    return self;
}

- (NSRange)rangeInString:(NSString *)string {
    Class<DarlingFoundationMarkdownParser> parser = (Class)objc_lookUpClass("_DarlingFoundationMarkdownParser");
    if (!parser || !class_getClassMethod(parser, @selector(sourceRangeStartingAtLine:column:endingAtLine:column:inString:))) {
        return NSMakeRange(NSNotFound, NSNotFound);
    }
    return [parser sourceRangeStartingAtLine:_startLine column:_startColumn
                                endingAtLine:_endLine column:_endColumn inString:string];
}

- (id)copyWithZone:(NSZone *)zone {
    return [self retain];
}

- (BOOL)isEqual:(id)object {
    if (![object isKindOfClass:[NSAttributedStringMarkdownSourcePosition class]]) {
        return NO;
    }
    NSAttributedStringMarkdownSourcePosition *other = object;
    return self.startLine == other.startLine && self.startColumn == other.startColumn &&
        self.endLine == other.endLine && self.endColumn == other.endColumn;
}

- (NSUInteger)hash {
    NSUInteger hash = (NSUInteger)self.startLine;
    hash = 31 * hash + (NSUInteger)self.startColumn;
    hash = 31 * hash + (NSUInteger)self.endLine;
    return 31 * hash + (NSUInteger)self.endColumn;
}

+ (BOOL)supportsSecureCoding {
    return YES;
}

- (void)encodeWithCoder:(NSCoder *)coder {
    if (![coder allowsKeyedCoding]) {
        [NSException raise:NSInvalidArgumentException format:@"Markdown source positions require keyed coding"];
        return;
    }
    [coder encodeInteger:_startLine forKey:@"startLine"];
    [coder encodeInteger:_startColumn forKey:@"startColumn"];
    [coder encodeInteger:_endLine forKey:@"endLine"];
    [coder encodeInteger:_endColumn forKey:@"endColumn"];
}

- (instancetype)initWithCoder:(NSCoder *)coder {
    if (![coder allowsKeyedCoding]) {
        [self release];
        [NSException raise:NSInvalidArgumentException format:@"Markdown source positions require keyed coding"];
        return nil;
    }
    return [self initWithStartLine:[coder decodeIntegerForKey:@"startLine"]
                      startColumn:[coder decodeIntegerForKey:@"startColumn"]
                          endLine:[coder decodeIntegerForKey:@"endLine"]
                        endColumn:[coder decodeIntegerForKey:@"endColumn"]];
}

@end

@implementation NSAttributedString (NSAttributedStringMarkdown)

- (instancetype)initWithMarkdownString:(NSString *)markdown
                                 options:(NSAttributedStringMarkdownParsingOptions *)options
                                 baseURL:(NSURL *)baseURL
                                   error:(NSError **)error {
    NSData *data = [markdown dataUsingEncoding:NSUTF8StringEncoding];
    if (!data) {
        if (error) {
            *error = [NSError errorWithDomain:NSCocoaErrorDomain
                                        code:NSFileReadInapplicableStringEncodingError userInfo:nil];
        }
        [self release];
        return nil;
    }
    return [self initWithMarkdown:data options:options baseURL:baseURL error:error];
}

- (instancetype)initWithMarkdown:(NSData *)markdown
                           options:(NSAttributedStringMarkdownParsingOptions *)options
                           baseURL:(NSURL *)baseURL
                             error:(NSError **)error {
    Class<DarlingFoundationMarkdownParser> parser = (Class)objc_lookUpClass("_DarlingFoundationMarkdownParser");
    if (!parser) {
        if (error) {
            *error = [NSError errorWithDomain:NSCocoaErrorDomain code:NSFeatureUnsupportedError userInfo:nil];
        }
        [self release];
        return nil;
    }
    NSAttributedString *result = [parser parseData:markdown
                                          syntax:options.interpretedSyntax
                                   failurePolicy:options.failurePolicy
                                    languageCode:options.languageCode
                        allowsExtendedAttributes:options.allowsExtendedAttributes
                 appliesSourcePositionAttributes:options.appliesSourcePositionAttributes
                                         baseURL:baseURL
                                           error:error];
    if (!result) {
        [self release];
        return nil;
    }
    return [self initWithAttributedString:result];
}

- (instancetype)initWithContentsOfMarkdownFileAtURL:(NSURL *)url
                                               options:(NSAttributedStringMarkdownParsingOptions *)options
                                               baseURL:(NSURL *)baseURL
                                                 error:(NSError **)error {
    NSData *data = [NSData dataWithContentsOfURL:url options:0 error:error];
    if (!data) {
        [self release];
        return nil;
    }
    return [self initWithMarkdown:data options:options baseURL:baseURL error:error];
}

@end
