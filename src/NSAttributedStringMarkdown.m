#import <Foundation/NSAttributedString.h>
#import <Foundation/NSData.h>
#import <Foundation/NSError.h>
#import <Foundation/FoundationErrors.h>
#import <Foundation/NSURL.h>
#import <objc/runtime.h>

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
