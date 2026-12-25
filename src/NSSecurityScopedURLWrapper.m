// On macOS 26.1 this is an NSObject subclass that conforms to NSSecureCoding but not to NSCopying and has -initWithURL:
// and -url. On macOS 26.7.3 -init gives no URL, two wrappers of one URL are not equal (10.14.4 too), and an archive
// has the keys "url" and "readonly", the latter NO after -initWithURL:. GUESS: the description. The native class is
// larger; this one keeps only the URL and no security scope.
#import <Foundation/NSObject.h>
#import <Foundation/NSURL.h>
#import <Foundation/NSCoder.h>

@interface NSSecurityScopedURLWrapper : NSObject <NSSecureCoding>
{
    NSURL *_url;
}
- (instancetype)initWithURL:(NSURL *)url;
- (NSURL *)url;
@end

@implementation NSSecurityScopedURLWrapper

+ (BOOL)supportsSecureCoding
{
    return YES;
}

- (instancetype)init
{
    return [self initWithURL:nil];
}

- (instancetype)initWithURL:(NSURL *)url
{
    if ((self = [super init]))
    {
        _url = [url copy];
    }
    return self;
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
    return [self initWithURL:[coder decodeObjectOfClass:[NSURL class] forKey:@"url"]];
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    [coder encodeObject:_url forKey:@"url"];
    [coder encodeBool:NO forKey:@"readonly"];
}

- (NSURL *)url
{
    return _url;
}

// GUESS: the native description format was not probed.
- (NSString *)description
{
    return [NSString stringWithFormat:@"<%@: %p url=%@>", [self class], self, _url];
}

- (void)dealloc
{
    [_url release];
    [super dealloc];
}

@end
