#if !defined(__ppc__) /* WHOLE-FILE: NSURLComponents is Mac OS X 10.9 and later, built on CFURLComponents (which uses Blocks) */
#import <Foundation/NSURLComponents.h>
#import <Foundation/NSLegacyIvarAccess.h>
#import <Foundation/NSArray.h>
#import <Foundation/NSDictionary.h>
#import <Foundation/NSNull.h>
#import <Foundation/NSException.h>
#import <CoreFoundation/CFURLComponents.h>

@implementation NSURLComponents

- (instancetype)init
{
    self = [super init];
    if (self) {
        NS_EXTRA(NSURLComponents, self)->_components = _CFURLComponentsCreate(kCFAllocatorDefault);
        if (!NS_EXTRA(NSURLComponents, self)->_components) { [self release]; return nil; }
    }
    return self;
}

- (instancetype)initWithString:(NSString *)string
{
    self = [super init];
    if (self) {
        NS_EXTRA(NSURLComponents, self)->_components = _CFURLComponentsCreateWithString(kCFAllocatorDefault, (CFStringRef)string);
        if (!NS_EXTRA(NSURLComponents, self)->_components) { [self release]; return nil; }
    }
    return self;
}

+ (instancetype)componentsWithString:(NSString *)string
{
    return [[[self alloc] initWithString:string] autorelease];
}

- (instancetype)initWithURL:(NSURL *)url resolvingAgainstBaseURL:(BOOL)resolve
{
    if (url == nil) {
        [self release];
        [NSException raise:NSInvalidArgumentException format:@"*** -[NSURLComponents initWithURL:resolvingAgainstBaseURL:]: nil URL parameter"];
    }
    self = [super init];
    if (self) {
        NS_EXTRA(NSURLComponents, self)->_components = _CFURLComponentsCreateWithURL(kCFAllocatorDefault, (CFURLRef)url, resolve);
        if (!NS_EXTRA(NSURLComponents, self)->_components) { [self release]; return nil; }
    }
    return self;
}

+ (instancetype)componentsWithURL:(NSURL *)url resolvingAgainstBaseURL:(BOOL)resolve
{
    return [[[self alloc] initWithURL:url resolvingAgainstBaseURL:resolve] autorelease];
}

- (NSString *)scheme
{
    return [(NSString *)_CFURLComponentsCopyScheme(NS_EXTRA(NSURLComponents, self)->_components) autorelease];
}

- (void)setScheme:(NSString *)value
{
    if (!_CFURLComponentsSetScheme(NS_EXTRA(NSURLComponents, self)->_components, (CFStringRef)value))
        [NSException raise:NSInvalidArgumentException format:@"invalid URL component for scheme"];
}

- (NSString *)user
{
    return [(NSString *)_CFURLComponentsCopyUser(NS_EXTRA(NSURLComponents, self)->_components) autorelease];
}

- (void)setUser:(NSString *)value
{
    if (!_CFURLComponentsSetUser(NS_EXTRA(NSURLComponents, self)->_components, (CFStringRef)value))
        [NSException raise:NSInvalidArgumentException format:@"invalid URL component for user"];
}

- (NSString *)password
{
    return [(NSString *)_CFURLComponentsCopyPassword(NS_EXTRA(NSURLComponents, self)->_components) autorelease];
}

- (void)setPassword:(NSString *)value
{
    if (!_CFURLComponentsSetPassword(NS_EXTRA(NSURLComponents, self)->_components, (CFStringRef)value))
        [NSException raise:NSInvalidArgumentException format:@"invalid URL component for password"];
}

- (NSString *)host
{
    return [(NSString *)_CFURLComponentsCopyHost(NS_EXTRA(NSURLComponents, self)->_components) autorelease];
}

- (void)setHost:(NSString *)value
{
    if (!_CFURLComponentsSetHost(NS_EXTRA(NSURLComponents, self)->_components, (CFStringRef)value))
        [NSException raise:NSInvalidArgumentException format:@"invalid URL component for host"];
}

- (NSString *)path
{
    return [(NSString *)_CFURLComponentsCopyPath(NS_EXTRA(NSURLComponents, self)->_components) autorelease] ?: @"";
}

- (void)setPath:(NSString *)value
{
    if (!_CFURLComponentsSetPath(NS_EXTRA(NSURLComponents, self)->_components, (CFStringRef)value))
        [NSException raise:NSInvalidArgumentException format:@"invalid URL component for path"];
}

- (NSString *)query
{
    return [(NSString *)_CFURLComponentsCopyQuery(NS_EXTRA(NSURLComponents, self)->_components) autorelease];
}

- (void)setQuery:(NSString *)value
{
    if (!_CFURLComponentsSetQuery(NS_EXTRA(NSURLComponents, self)->_components, (CFStringRef)value))
        [NSException raise:NSInvalidArgumentException format:@"invalid URL component for query"];
}

- (NSString *)fragment
{
    return [(NSString *)_CFURLComponentsCopyFragment(NS_EXTRA(NSURLComponents, self)->_components) autorelease];
}

- (void)setFragment:(NSString *)value
{
    if (!_CFURLComponentsSetFragment(NS_EXTRA(NSURLComponents, self)->_components, (CFStringRef)value))
        [NSException raise:NSInvalidArgumentException format:@"invalid URL component for fragment"];
}

- (NSString *)percentEncodedUser
{
    return [(NSString *)_CFURLComponentsCopyPercentEncodedUser(NS_EXTRA(NSURLComponents, self)->_components) autorelease];
}

- (void)setPercentEncodedUser:(NSString *)value
{
    if (!_CFURLComponentsSetPercentEncodedUser(NS_EXTRA(NSURLComponents, self)->_components, (CFStringRef)value))
        [NSException raise:NSInvalidArgumentException format:@"invalid URL component for percentEncodedUser"];
}

- (NSString *)percentEncodedPassword
{
    return [(NSString *)_CFURLComponentsCopyPercentEncodedPassword(NS_EXTRA(NSURLComponents, self)->_components) autorelease];
}

- (void)setPercentEncodedPassword:(NSString *)value
{
    if (!_CFURLComponentsSetPercentEncodedPassword(NS_EXTRA(NSURLComponents, self)->_components, (CFStringRef)value))
        [NSException raise:NSInvalidArgumentException format:@"invalid URL component for percentEncodedPassword"];
}

- (NSString *)percentEncodedHost
{
    return [(NSString *)_CFURLComponentsCopyPercentEncodedHost(NS_EXTRA(NSURLComponents, self)->_components) autorelease];
}

- (void)setPercentEncodedHost:(NSString *)value
{
    if (!_CFURLComponentsSetPercentEncodedHost(NS_EXTRA(NSURLComponents, self)->_components, (CFStringRef)value))
        [NSException raise:NSInvalidArgumentException format:@"invalid URL component for percentEncodedHost"];
}

- (NSString *)percentEncodedPath
{
    return [(NSString *)_CFURLComponentsCopyPercentEncodedPath(NS_EXTRA(NSURLComponents, self)->_components) autorelease] ?: @"";
}

- (void)setPercentEncodedPath:(NSString *)value
{
    if (!_CFURLComponentsSetPercentEncodedPath(NS_EXTRA(NSURLComponents, self)->_components, (CFStringRef)value))
        [NSException raise:NSInvalidArgumentException format:@"invalid URL component for percentEncodedPath"];
}

- (NSString *)percentEncodedQuery
{
    return [(NSString *)_CFURLComponentsCopyPercentEncodedQuery(NS_EXTRA(NSURLComponents, self)->_components) autorelease];
}

- (void)setPercentEncodedQuery:(NSString *)value
{
    if (!_CFURLComponentsSetPercentEncodedQuery(NS_EXTRA(NSURLComponents, self)->_components, (CFStringRef)value))
        [NSException raise:NSInvalidArgumentException format:@"invalid URL component for percentEncodedQuery"];
}

- (NSString *)percentEncodedFragment
{
    return [(NSString *)_CFURLComponentsCopyPercentEncodedFragment(NS_EXTRA(NSURLComponents, self)->_components) autorelease];
}

- (void)setPercentEncodedFragment:(NSString *)value
{
    if (!_CFURLComponentsSetPercentEncodedFragment(NS_EXTRA(NSURLComponents, self)->_components, (CFStringRef)value))
        [NSException raise:NSInvalidArgumentException format:@"invalid URL component for percentEncodedFragment"];
}

- (NSNumber *)port
{
    return [(NSNumber *)_CFURLComponentsCopyPort(NS_EXTRA(NSURLComponents, self)->_components) autorelease];
}

- (void)setPort:(NSNumber *)port
{
    if (!_CFURLComponentsSetPort(NS_EXTRA(NSURLComponents, self)->_components, (CFNumberRef)port))
        [NSException raise:NSInvalidArgumentException format:@"invalid URL port"];
}

- (NSURL *)URL
{
    return [(NSURL *)_CFURLComponentsCopyURL(NS_EXTRA(NSURLComponents, self)->_components) autorelease];
}

- (NSURL *)URLRelativeToURL:(NSURL *)baseURL
{
    return [(NSURL *)_CFURLComponentsCopyURLRelativeToURL(NS_EXTRA(NSURLComponents, self)->_components, (CFURLRef)baseURL) autorelease];
}

- (NSString *)string
{
    return [(NSString *)_CFURLComponentsCopyString(NS_EXTRA(NSURLComponents, self)->_components) autorelease];
}

// A component that is not part of the string has no range, reported as NSNotFound.
static NSRange rangeFromCF(CFRange range)
{
    if (range.location == kCFNotFound)
        return NSMakeRange(NSNotFound, 0);
    return NSMakeRange((NSUInteger)range.location, (NSUInteger)range.length);
}

- (NSRange)rangeOfScheme
{
    return rangeFromCF(_CFURLComponentsGetRangeOfScheme(NS_EXTRA(NSURLComponents, self)->_components));
}

- (NSRange)rangeOfUser
{
    return rangeFromCF(_CFURLComponentsGetRangeOfUser(NS_EXTRA(NSURLComponents, self)->_components));
}

- (NSRange)rangeOfPassword
{
    return rangeFromCF(_CFURLComponentsGetRangeOfPassword(NS_EXTRA(NSURLComponents, self)->_components));
}

- (NSRange)rangeOfHost
{
    return rangeFromCF(_CFURLComponentsGetRangeOfHost(NS_EXTRA(NSURLComponents, self)->_components));
}

- (NSRange)rangeOfPort
{
    return rangeFromCF(_CFURLComponentsGetRangeOfPort(NS_EXTRA(NSURLComponents, self)->_components));
}

- (NSRange)rangeOfPath
{
    return rangeFromCF(_CFURLComponentsGetRangeOfPath(NS_EXTRA(NSURLComponents, self)->_components));
}

- (NSRange)rangeOfQuery
{
    return rangeFromCF(_CFURLComponentsGetRangeOfQuery(NS_EXTRA(NSURLComponents, self)->_components));
}

- (NSRange)rangeOfFragment
{
    return rangeFromCF(_CFURLComponentsGetRangeOfFragment(NS_EXTRA(NSURLComponents, self)->_components));
}

- (NSArray *)queryItems
{
    NSArray *pairs = [(NSArray *)_CFURLComponentsCopyQueryItems(NS_EXTRA(NSURLComponents, self)->_components) autorelease];
    if (!pairs) return nil;
    NSMutableArray *items = [NSMutableArray arrayWithCapacity:[pairs count]];
    for (NSDictionary *pair in pairs) {
        [items addObject:[[[NSURLQueryItem alloc]
            initWithName:[pair objectForKey:(NSString *)_kCFURLComponentsNameKey]
            value:[pair objectForKey:(NSString *)_kCFURLComponentsValueKey]] autorelease]];
    }
    return [[items copy] autorelease];
}

- (void)setQueryItems:(NSArray *)items
{
    if (!items) {
        _CFURLComponentsSetPercentEncodedQuery(NS_EXTRA(NSURLComponents, self)->_components, NULL);
        return;
    }
    NSMutableArray *names = [NSMutableArray arrayWithCapacity:[items count]];
    NSMutableArray *values = [NSMutableArray arrayWithCapacity:[items count]];
    for (NSURLQueryItem *item in items) {
        [names addObject:[item name]];
        [values addObject:[item value] ?: [NSNull null]];
    }
    _CFURLComponentsSetQueryItems(NS_EXTRA(NSURLComponents, self)->_components, (CFArrayRef)names, (CFArrayRef)values);
}

- (NSArray *)percentEncodedQueryItems
{
    NSArray *pairs = [(NSArray *)_CFURLComponentsCopyPercentEncodedQueryItems(NS_EXTRA(NSURLComponents, self)->_components) autorelease];
    if (!pairs) return nil;
    NSMutableArray *items = [NSMutableArray arrayWithCapacity:[pairs count]];
    for (NSDictionary *pair in pairs) {
        [items addObject:[[[NSURLQueryItem alloc]
            initWithName:[pair objectForKey:(NSString *)_kCFURLComponentsNameKey]
            value:[pair objectForKey:(NSString *)_kCFURLComponentsValueKey]] autorelease]];
    }
    return [[items copy] autorelease];
}

- (void)setPercentEncodedQueryItems:(NSArray *)items
{
    if (!items) {
        _CFURLComponentsSetPercentEncodedQuery(NS_EXTRA(NSURLComponents, self)->_components, NULL);
        return;
    }
    NSMutableArray *names = [NSMutableArray arrayWithCapacity:[items count]];
    NSMutableArray *values = [NSMutableArray arrayWithCapacity:[items count]];
    for (NSURLQueryItem *item in items) {
        [names addObject:[item name]];
        [values addObject:[item value] ?: [NSNull null]];
    }
    if (!_CFURLComponentsSetPercentEncodedQueryItems(NS_EXTRA(NSURLComponents, self)->_components, (CFArrayRef)names, (CFArrayRef)values))
        [NSException raise:NSInvalidArgumentException format:@"invalid percent-encoded query item"];
}

- (id)copyWithZone:(NSZone *)zone
{
    NSURLComponents *copy = [[[self class] allocWithZone:zone] init];
    if (copy) {
        if (NS_EXTRA(NSURLComponents, copy)->_components) CFRelease(NS_EXTRA(NSURLComponents, copy)->_components);
        NS_EXTRA(NSURLComponents, copy)->_components = _CFURLComponentsCreateCopy(kCFAllocatorDefault, NS_EXTRA(NSURLComponents, self)->_components);
    }
    return copy;
}

- (BOOL)isEqual:(id)other
{
    if (self == other) return YES;
    if (![other isKindOfClass:[NSURLComponents class]]) return NO;
    NSString *a = [self string], *b = [other string];
    return a == b || [a isEqual:b];
}

- (NSUInteger)hash
{
    return [[self string] hash];
}

- (void)dealloc
{
    if (NS_EXTRA(NSURLComponents, self)->_components) CFRelease(NS_EXTRA(NSURLComponents, self)->_components);
    [super dealloc];
}

@end
#endif /* !__ppc__ */
