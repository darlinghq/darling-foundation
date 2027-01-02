//
//  NSURL.m
//  Foundation
//
//  Copyright (c) 2014 Apportable. All rights reserved.
//

#import <Foundation/NSURL.h>
#import <Foundation/NSURLHandle.h>
#import <Foundation/NSFileManager.h>
#import <Foundation/NSException.h>
#import "NSObjectInternal.h"
#import "NSURLInternal.h"
#import <Foundation/NSCoder.h>
#import <Foundation/NSData.h>
#import "ForFoundationOnly.h"
#import <CoreFoundation/CFNumber.h>
#import <CoreFoundation/CFURL.h>
#import <objc/runtime.h>
#include "CFOnce.h"

NSString *const NSURLFileScheme = @"file";

#ifndef __OBJC2__
@interface NSObject (NSCFURLRetention)
- (BOOL)_isDeallocating;
- (BOOL)_tryRetain;
@end
#endif

@interface _NSPlaceholderURL : NSURL
+ (id)_placeholderURL;
@end

@implementation _NSPlaceholderURL
SINGLETON_RR()
- (BOOL)_isDeallocating { return NO; }
- (BOOL)_tryRetain { return YES; }
+ (id)_placeholderURL
{
    return [super allocWithZone:NULL];
}
@end

static NSURL *_NSURLPlaceholder(void)
{
    static NSURL *placeholder = nil;
    static __CFOnceToken once = 0L;
    CF_ONCE_BEGIN(once)
        placeholder = [_NSPlaceholderURL _placeholderURL];
    CF_ONCE_END(once);
    return placeholder;
}

// Private classes
@interface NSURLFileTypeMappingsInternal : NSObject
@end

@implementation NSURLFileTypeMappingsInternal
@end

@implementation NSURL (NSURL)

- (id)_initWithOwnedCFURL:(CFURLRef)url
{
    if (self == _NSURLPlaceholder() || object_getClass(self) == [NSURL class])
    {
        [self release];
        return (NSURL *)url;
    }
    if (url == NULL)
    {
        [self release];
        return nil;
    }
    self = [super init];
    if (self)
    {
        _reserved = (void *)url;
    }
    else
    {
        CFRelease(url);
    }
    return self;
}

OBJC_PROTOCOL_IMPL_PUSH
- (id)initFileURLWithPath:(NSString *)path isDirectory:(BOOL)isDir
{
    NSUInteger length = [path length];
    if (length != 0)
    {
        if (![path isAbsolutePath])
        {
            path = [path stringByStandardizingPath];
            length = [path length];
        }
#if 0 // we're supposed to blindly trust the input
        if ([path characterAtIndex:length - 1] == '/')
        {
            isDir = YES;
        }
#endif

#if 0 // nope, we're not supposed to "catch the dirty lies from the user"
        BOOL isDirectory = NO;
        BOOL exists = [[NSFileManager defaultManager] fileExistsAtPath:path isDirectory:&isDirectory];
        if (exists && isDir != isDirectory) // catch the dirty lies from the user?
        {
            [self release];
            return nil;
        }
#endif

        return [self _initWithOwnedCFURL:CFURLCreateWithFileSystemPath(kCFAllocatorDefault, (CFStringRef)path, kCFURLPOSIXPathStyle, isDir)];
    }
    else
    {
        [self release];
        return nil;
    }
}

- (id)initFileURLWithPath:(NSString *)path
{
    if (path == nil)
    {
        [self release];
        [NSException raise:NSInvalidArgumentException format:@"path cannot be nil"];
        return nil;
    }
    // macOS returns nil for an empty path, as -initFileURLWithPath:isDirectory: does, rather than raising from
    // the file system check below (tests/file-url-empty-path.m).
    if ([path length] == 0)
    {
        [self release];
        return nil;
    }
    BOOL isDir = NO;
    [[NSFileManager defaultManager] fileExistsAtPath:path isDirectory:&isDir];
    
    return [self _initWithOwnedCFURL:CFURLCreateWithFileSystemPath(kCFAllocatorDefault, (CFStringRef)path, kCFURLPOSIXPathStyle, isDir)];
}
OBJC_PROTOCOL_IMPL_POP

- (id)initFileURLWithPath:(NSString *)path isDirectory:(BOOL)isDir relativeToURL:(NSURL *)baseURL
{
    if (path == nil)
    {
        [self release];
        [NSException raise:NSInvalidArgumentException format:@"path cannot be nil"];
        return nil;
    }

    CFURLRef url = CFURLCreateWithFileSystemPathRelativeToBase(kCFAllocatorDefault, (CFStringRef)path, kCFURLPOSIXPathStyle, isDir, [baseURL _cfurl]);
    return [self _initWithOwnedCFURL:url];
}

- (id)initFileURLWithPath:(NSString *)path relativeToURL:(NSURL *)baseURL
{
    if (path == nil)
    {
        [self release];
        [NSException raise:NSInvalidArgumentException format:@"path cannot be nil"];
        return nil;
    }

    // Whether the path names a directory is decided by the file system, after
    // resolving a relative path against the base URL (not the current directory).
    NSString *fullPath = path;
    if (![path isAbsolutePath] && baseURL != nil)
    {
        NSString *basePath = [baseURL path];
        if (basePath != nil)
        {
            fullPath = [basePath stringByAppendingPathComponent:path];
        }
    }

    BOOL isDir = NO;
    [[NSFileManager defaultManager] fileExistsAtPath:fullPath isDirectory:&isDir];
    return [self initFileURLWithPath:path isDirectory:isDir relativeToURL:baseURL];
}

- (id)initFileURLWithFileSystemRepresentation:(const char *)path isDirectory:(BOOL)isDir relativeToURL:(NSURL *)baseURL
{
    if (path == NULL)
    {
        [self release];
        [NSException raise:NSInvalidArgumentException format:@"path cannot be NULL"];
        return nil;
    }
    CFURLRef url = CFURLCreateFromFileSystemRepresentationRelativeToBase(kCFAllocatorDefault, (const UInt8 *)path, strlen(path), isDir, [baseURL _cfurl]);
    return [self _initWithOwnedCFURL:url];
}

+ (id)allocWithZone:(NSZone *)zone
{
    if (self == [NSURL class])
    {
        return _NSURLPlaceholder();
    }
    else
    {
        return [super allocWithZone:zone];
    }
}

OBJC_PROTOCOL_IMPL_PUSH
+ (id)fileURLWithFileSystemRepresentation:(const char *)path isDirectory:(BOOL)isDir relativeToURL:(NSURL *)baseURL
{
    return [[[self alloc] initFileURLWithFileSystemRepresentation:path isDirectory:isDir relativeToURL:baseURL] autorelease];
}

+ (id)fileURLWithPath:(NSString *)path isDirectory:(BOOL)isDir
{
    return [[[self alloc] initFileURLWithPath:path isDirectory:isDir] autorelease];
}

+ (id)fileURLWithPath:(NSString *)path
{
    return [[[self alloc] initFileURLWithPath:path] autorelease];
}

+ (id)fileURLWithPath:(NSString *)path isDirectory:(BOOL)isDir relativeToURL:(NSURL *)baseURL
{
    return [[[self alloc] initFileURLWithPath:path isDirectory:isDir relativeToURL:baseURL] autorelease];
}

+ (id)fileURLWithPath:(NSString *)path relativeToURL:(NSURL *)baseURL
{
    return [[[self alloc] initFileURLWithPath:path relativeToURL:baseURL] autorelease];
}

+ (id)URLWithString:(NSString *)str relativeToURL:(NSURL *)url
{
    if (str == nil)
    {
        return nil; 
        // See initWithString:relativeToURL:
        // This is the lack of consistency Gotham needs right now, not the consistency Gotham deserves. 
    }
    return [[[self alloc] initWithString:str relativeToURL:url] autorelease];
}

+ (id)URLWithString:(NSString *)str
{
    return [self URLWithString:str relativeToURL:nil];
}

- (BOOL)isFileURL
{
    CFURLRef cfurl = [self _cfurl];
    return cfurl != NULL && _CFURLIsFileURL(cfurl);
}

- (BOOL)hasDirectoryPath
{
    return CFURLHasDirectoryPath([self _cfurl]);
}

- (NSString *)fragment
{
    return [(NSString *)CFURLCopyFragment([self _cfurl], NULL) autorelease];
}

- (NSString *)query
{
    return [(NSString *)CFURLCopyQueryString([self _cfurl], NULL) autorelease];
}

- (NSString *)parameterString
{
    return [(NSString *)CFURLCopyParameterString([self _cfurl], NULL) autorelease];
}

- (NSString *)path
{
    CFURLRef cfurl = [self _cfurl];
    if (cfurl == NULL)
    {
        return nil;
    }
    CFURLRef absolute = CFURLCopyAbsoluteURL(cfurl);
    if (absolute == NULL)
    {
        return nil;
    }
    NSString *path = (NSString *)CFURLCopyFileSystemPath(absolute, kCFURLPOSIXPathStyle);
    CFRelease(absolute);
    return [path autorelease];
}

- (NSString *)relativePath
{
    return [(NSString *)CFURLCopyFileSystemPath([self _cfurl], kCFURLPOSIXPathStyle) autorelease];
}

- (NSString *)password
{
    return [(NSString *)CFURLCopyPassword([self _cfurl]) autorelease];
}

- (NSString *)user
{
    return [(NSString *)CFURLCopyUserName([self _cfurl]) autorelease];
}

- (NSNumber *)port
{
    SInt32 port = CFURLGetPortNumber([self _cfurl]);
    if (port != -1) // NOTE: it seems that a url as such http://www.apportable.com:-2 is a valid port according to tests
    {
        id num = (id)CFNumberCreate(kCFAllocatorDefault, kCFNumberIntType, &port);
        return [num autorelease];
    }
    else
    {
        return nil;
    }
}

- (NSString *)host
{
    return [(NSString *)CFURLCopyHostName([self _cfurl]) autorelease];
}
OBJC_PROTOCOL_IMPL_POP

- (id)standardizedURL
{
    CFURLRef cfurl = [self _cfurl];
    if (cfurl == NULL)
    {
        return [[self retain] autorelease];
    }
    NSURL *standardized = nil;
    CFURLComponentsRFC1808 comps = {0};
    if (_CFURLCopyComponents(cfurl, kCFURLComponentDecompositionRFC1808, &comps) && comps.pathComponents != NULL)
    {
        NSArray *orig = (NSArray *)comps.pathComponents;
        NSUInteger count = [orig count];
        BOOL needsWork = NO;
        for (NSUInteger i = 0; i < count; i++)
        {
            NSString *seg = [orig objectAtIndex:i];
            if ([seg isEqualToString:@"."] || [seg isEqualToString:@".."])
            {
                needsWork = YES;
                break;
            }
        }
        if (needsWork)
        {
            NSMutableArray *resolved = [[NSMutableArray alloc] initWithCapacity:count];
            if (resolved != nil)
            {
                BOOL isAbsPath = (count > 0 && [[orig objectAtIndex:0] length] == 0);
                NSUInteger startIdx = 0;
                NSUInteger minPop = 0;
                if (isAbsPath)
                {
                    [resolved addObject:[orig objectAtIndex:0]];
                    startIdx = 1;
                    minPop = 1;
                }
                for (NSUInteger i = startIdx; i < count; i++)
                {
                    NSString *seg = [orig objectAtIndex:i];
                    BOOL isLast = (i == count - 1);
                    if ([seg isEqualToString:@"."])
                    {
                        // A final "." leaves the slash before it: "a/." is "a/".
                        if (isLast && [resolved count] > 0)
                        {
                            [resolved addObject:@""];
                        }
                        continue;
                    }
                    if ([seg isEqualToString:@".."])
                    {
                        // A ".." with nothing to remove is dropped, for relative paths too (as on macOS 10.14).
                        if ([resolved count] > minPop)
                        {
                            [resolved removeLastObject];
                        }
                        else if (isLast && isAbsPath)
                        {
                            // "/.." stays "/", while "/a/.." below becomes empty.
                            [resolved addObject:@""];
                        }
                        continue;
                    }
                    [resolved addObject:seg];
                }
                CFRelease(comps.pathComponents);
                comps.pathComponents = (CFArrayRef)resolved;
                standardized = (NSURL *)_CFURLCreateFromComponents(kCFAllocatorDefault, kCFURLComponentDecompositionRFC1808, &comps);
            }
        }
    }

    if (comps.scheme)
    {
        CFRelease(comps.scheme);
    }
    if (comps.user)
    {
        CFRelease(comps.user);
    }
    if (comps.password)
    {
        CFRelease(comps.password);
    }
    if (comps.host)
    {
        CFRelease(comps.host);
    }
    if (comps.pathComponents)
    {
        CFRelease(comps.pathComponents);
    }
    if (comps.parameterString)
    {
        CFRelease(comps.parameterString);
    }
    if (comps.query)
    {
        CFRelease(comps.query);
    }
    if (comps.fragment)
    {
        CFRelease(comps.fragment);
    }
    if (comps.baseURL)
    {
        CFRelease(comps.baseURL);
    }

    // A URL that cannot be standardized comes back as the same object, never nil (observed on macOS 26.1).
    return standardized ? [standardized autorelease] : [[self retain] autorelease];
}

OBJC_PROTOCOL_IMPL_PUSH
- (NSURL *)absoluteURL
{
    return [(NSURL *)CFURLCopyAbsoluteURL([self _cfurl]) autorelease];
}

- (NSString *)absoluteString
{
    CFURLRef cfurl = [self _cfurl];
    if (cfurl == NULL)
    {
        return nil;
    }
    CFURLRef url = CFURLCopyAbsoluteURL(cfurl);
    if (url == NULL)
    {
        return nil;
    }
    CFStringRef raw = CFURLGetString(url);
    CFStringRef str = raw != NULL ? CFRetain(raw) : NULL;
    CFRelease(url);
    return [(NSString *)str autorelease];
}

- (id)copyWithZone:(NSZone *)zone
{
    return [self retain];
}
OBJC_PROTOCOL_IMPL_POP

- (id)description
{
    NSURL *base = [self baseURL];

    if (base != nil)
    {
        return [NSString stringWithFormat:@"%@ -- %@", [self relativeString], base];
    }
    else
    {
        return [self absoluteString];
    }
}

OBJC_PROTOCOL_IMPL_PUSH
- (id)initWithCoder:(NSCoder *)coder
{
    NSURL *base = nil;
    NSString *relative = nil;
    if ([coder allowsKeyedCoding])
    {
        base = [coder decodeObjectOfClass:[NSURL class] forKey:@"NS.base"];
        relative = [coder decodeObjectOfClass:[NSString class] forKey:@"NS.relative"];
    }
    else
    {
        BOOL hasBase = NO;
        [coder decodeValueOfObjCType:@encode(BOOL) at:&hasBase];
        if (hasBase)
        {
            base = [coder decodeObject];
        }
        relative = [coder decodeObject];
    }
    if (![relative isKindOfClass:[NSString class]] || (base != nil && ![base isKindOfClass:[NSURL class]]))
    {
        [self release];
        return nil;
    }
    return [self initWithString:relative relativeToURL:base];
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    // A file reference URL names an object for as long as the system runs, so what is
    // archived is the path it stands for now.
    NSURL *url = self;
    if ([self isFileReferenceURL])
    {
        url = [self filePathURL] ?: [NSURL URLWithString:@"com-apple-unresolvable-file-reference-url:"];
    }

    if ([coder allowsKeyedCoding])
    {
        [coder encodeObject:[url baseURL] forKey:@"NS.base"];
        [coder encodeObject:[url relativeString] forKey:@"NS.relative"];
    }
    else
    {
        NSURL *baseURL = [url baseURL];
        BOOL hasBase = baseURL != nil;
        [coder encodeValueOfObjCType:@encode(BOOL) at:&hasBase];
        if (hasBase)
        {
            [coder encodeObject:baseURL];
        }
        [coder encodeObject:[url relativeString]];
    }
}
OBJC_PROTOCOL_IMPL_POP

- (NSUInteger)hash
{
    CFURLRef cfurl = [self _cfurl];
    return cfurl != NULL ? CFHash(cfurl) : [super hash];
}

- (BOOL)isEqual:(id)other
{
    if (other == self)
    {
        return YES;
    }
    if (other == nil || ![other isKindOfClass:[NSURL class]])
    {
        return NO;
    }
    CFURLRef a = [self _cfurl];
    CFURLRef b = [(NSURL *)other _cfurl];
    if (a == NULL || b == NULL)
    {
        return NO;
    }
    return CFEqual(a, b);
}

OBJC_PROTOCOL_IMPL_PUSH
- (id)initWithScheme:(NSString *)scheme host:(NSString *)host path:(NSString *)path
{
    if (path == nil || ![path isAbsolutePath])
    {
        [self release];
        [NSException raise:NSInvalidArgumentException format:@"path must be absolute %@", path];
        return nil;
    }
    NSString *escapedHost = host != nil ? [host stringByAddingPercentEscapesUsingEncoding:NSUTF8StringEncoding] : @"";
    NSString *standardizedPath = [path stringByStandardizingPath];
    if (scheme == nil)
    {
        scheme = @"http";
    }

    return [self initWithString:[NSString stringWithFormat:@"%@://%@%@", scheme, escapedHost, standardizedPath]];
}

- (id)initWithString:(NSString *)string
{
    return [self initWithString:string relativeToURL:nil];
}
OBJC_PROTOCOL_IMPL_POP

- (id)init
{
    [self release]; // this is a silent failure on iOS
    return nil;
}

- (id)resourceSpecifier
{
    if (![self _isAbsolute])
    {
        return [self relativeString];
    }
    else
    {
        CFURLRef url = [self _cfurl];

        if (url == NULL)
        {
            return nil; // how can this happen in the wild?
        }
        
        if (!CFURLCanBeDecomposed(url))
        {
            return [(NSString *)CFURLCopyResourceSpecifier(url) autorelease];
        }
        else
        {
            if (CFURLGetBaseURL(url) == NULL)
            {
                NSString *loc = [(NSString *)CFURLCopyNetLocation(url) autorelease];
                NSString *path = [(NSString *)CFURLCopyPath(url) autorelease];
                NSString *res = [(NSString *)CFURLCopyResourceSpecifier(url) autorelease];
                if (loc == nil)
                {
                    // lots of stuff here!
                    if (path == nil)
                    {
                        return nil;
                    }
                    
                    if (res == nil)
                    {
                        return path;
                    }
                    
                    return [NSString stringWithFormat:@"%@%@", path, res];
                }
                else if (path == nil)
                {
                    return [NSString stringWithFormat:@"//%@", loc];
                }
                else if (res != nil)
                {
                    return [NSString stringWithFormat:@"//%@%@%@", loc, path, res];
                }
                else
                {
                    return [NSString stringWithFormat:@"//%@%@", loc, path];
                }
            }
            else
            {
                return (NSString *)CFURLGetString(url);
            }
        }
    }
}

- (BOOL)_isAbsolute
{
    if ([self baseURL] == nil)
    {
        return [self scheme] != nil;
    }
    return YES;
}

- (id)_relativeURLPath
{
    return [(NSString *)CFURLCopyPath([self _cfurl]) autorelease];
}

- (id)scheme
{
    return [(NSString *)CFURLCopyScheme([self _cfurl]) autorelease];
}

- (id)baseURL
{
    return (NSURL *)CFURLGetBaseURL([self _cfurl]);
}

- (id)relativeString
{
    return (NSString *)CFURLGetString([self _cfurl]);
}

- (void)dealloc
{
    [self _freeClients];
    if (object_getClass(self) != [NSURL class])
    {
        [(id)_reserved release];
    }
    [super dealloc];
}

- (void)_freeClients
{
    CFURLRef url = [self _cfurl];
    if (url == NULL)
    {
        return;
    }
    CFDictionaryRef reserved = __CFURLReservedPtr(url);
    if (reserved != NULL)
    {
        CFRelease(reserved);
        __CFURLSetReservedPtr(url, NULL);
    }
}

- (CFDictionaryRef)_clientsCreatingIfNecessary:(BOOL)create
{
    CFURLRef url = [self _cfurl];
    if (url == NULL)
    {
        return NULL;
    }
    CFDictionaryRef reserved = __CFURLReservedPtr(url);
    if (reserved == NULL && create)
    {
        reserved = CFDictionaryCreateMutable(kCFAllocatorDefault, 0, NULL, NULL);
        __CFURLSetReservedPtr(url, (void *)reserved);
    }
    return reserved;
}

- (CFURLRef)_cfurl
{
    if (object_getClass(self) == [NSURL class])
    {
        return (CFURLRef)self;
    }
    else
    {
        return _reserved;
    }
}

OBJC_PROTOCOL_IMPL_PUSH
- (id)initWithString:(NSString *)string relativeToURL:(NSURL *)url
{
    if (string == nil)
    {
        [self release];
        [NSException raise:NSInvalidArgumentException format:@"nil string parameter"];
        return nil;
    }
    CFURLRef cfurl = CFURLCreateWithString(kCFAllocatorDefault, (CFStringRef)string, [url _cfurl]);
    return [self _initWithOwnedCFURL:cfurl];
}
OBJC_PROTOCOL_IMPL_POP

OBJC_PROTOCOL_IMPL_PUSH
- (id)initWithDataRepresentation:(NSData *)data relativeToURL:(NSURL *)url
{
    return [self _initWithDataRepresentation:data relativeToURL:url absolute:NO];
}

- (id)initAbsoluteURLWithDataRepresentation:(NSData *)data relativeToURL:(NSURL *)url
{
    return [self _initWithDataRepresentation:data relativeToURL:url absolute:YES];
}
OBJC_PROTOCOL_IMPL_POP

// The data is the URL string in UTF-8. The absolute form resolves it against the base
// and keeps no base URL.
- (id)_initWithDataRepresentation:(NSData *)data relativeToURL:(NSURL *)url absolute:(BOOL)absolute
{
    CFURLRef created = NULL;
    if (data != nil)
    {
        CFURLRef base = url != nil ? [url _cfurl] : NULL;
        if (absolute)
        {
            created = CFURLCreateAbsoluteURLWithBytes(kCFAllocatorDefault, (const UInt8 *)[data bytes], [data length], kCFStringEncodingUTF8, base, false);
        }
        else
        {
            created = CFURLCreateWithBytes(kCFAllocatorDefault, (const UInt8 *)[data bytes], [data length], kCFStringEncodingUTF8, base);
        }
    }
    return [self _initWithOwnedCFURL:created];
}

OBJC_PROTOCOL_IMPL_PUSH
+ (id)URLWithDataRepresentation:(NSData *)data relativeToURL:(NSURL *)url
{
    return [[[self alloc] initWithDataRepresentation:data relativeToURL:url] autorelease];
}

+ (id)absoluteURLWithDataRepresentation:(NSData *)data relativeToURL:(NSURL *)url
{
    return [[[self alloc] initAbsoluteURLWithDataRepresentation:data relativeToURL:url] autorelease];
}
OBJC_PROTOCOL_IMPL_POP

- (NSData *)dataRepresentation
{
    return [(NSData *)CFURLCreateData(kCFAllocatorDefault, [self _cfurl], kCFStringEncodingUTF8, NO) autorelease];
}

// What is this for?
#if 0
- (id)_initWithMinimalBookmarkData:(id)minimalBookmarkData
{

}
#endif

- (CFTypeID)_cfTypeID
{
    return CFURLGetTypeID();
}

- (BOOL)_isDeallocating
{
    if (object_getClass(self) == [NSURL class])
    {
        return _CFIsDeallocating((CFURLRef)self);
    }
    return [super _isDeallocating];
}

- (BOOL)_tryRetain
{
    if (object_getClass(self) == [NSURL class])
    {
        return _CFTryRetain((CFURLRef)self) != NULL;
    }
    return [super _tryRetain];
}

- (NSUInteger)retainCount
{
    if (object_getClass(self) == [NSURL class])
    {
        return CFGetRetainCount((CFURLRef)self);
    }
    return [super retainCount];
}

- (oneway void)release
{
    if (object_getClass(self) == [NSURL class])
    {
        CFRelease((CFURLRef)self);
        return;
    }
    [super release];
}

- (id)retain
{
    if (object_getClass(self) == [NSURL class])
    {
        CFRetain((CFURLRef)self);
        return self;
    }
    return [super retain];
}

@end

// The resource loader sends its callbacks with a handle. The deprecated URL
// API uses the original URL as the sender and a separate client for each call.
@interface _NSURLResourceLoad : NSObject <NSURLHandleClient> {
    NSURL *_URL;
    NSURLHandle *_handle;
    id _client;
}
- (id)initWithURL:(NSURL *)URL handle:(NSURLHandle *)handle client:(id)client;
@end

@implementation _NSURLResourceLoad

- (id)initWithURL:(NSURL *)URL handle:(NSURLHandle *)handle client:(id)client
{
    self = [super init];
    if (self != nil)
    {
        _URL = [URL retain];
        _handle = [handle retain];
        _client = [client retain];
    }
    return self;
}

- (void)dealloc
{
    [_client release];
    [_handle release];
    [_URL release];
    [super dealloc];
}

- (void)URLHandleResourceDidBeginLoading:(NSURLHandle *)handle
{
}

- (void)URLHandle:(NSURLHandle *)handle resourceDataDidBecomeAvailable:(NSData *)data
{
    if ([_client respondsToSelector:@selector(URL:resourceDataDidBecomeAvailable:)])
        [_client URL:_URL resourceDataDidBecomeAvailable:data];
}

- (void)URLHandleResourceDidFinishLoading:(NSURLHandle *)handle
{
    [handle removeClient:self];
    if ([_client respondsToSelector:@selector(URLResourceDidFinishLoading:)])
        [_client URLResourceDidFinishLoading:_URL];
}

- (void)URLHandleResourceDidCancelLoading:(NSURLHandle *)handle
{
    [handle removeClient:self];
    if ([_client respondsToSelector:@selector(URLResourceDidCancelLoading:)])
        [_client URLResourceDidCancelLoading:_URL];
}

- (void)URLHandle:(NSURLHandle *)handle resourceDidFailLoadingWithReason:(NSString *)reason
{
    [handle removeClient:self];
    if ([_client respondsToSelector:@selector(URL:resourceDidFailLoadingWithReason:)])
        [_client URL:_URL resourceDidFailLoadingWithReason:reason];
}

@end

#if defined(__clang__)
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
#endif
@implementation NSURL (NSURLLoading)

- (NSURLHandle *)URLHandleUsingCache:(BOOL)shouldUseCache
{
    if (shouldUseCache)
        return [NSURLHandle cachedHandleForURL:self];
    Class handleClass = [NSURLHandle URLHandleClassForURL:self];
    return [[[handleClass alloc] initWithURL:self cached:NO] autorelease];
}

- (void)loadResourceDataNotifyingClient:(id)client usingCache:(BOOL)shouldUseCache
{
    NSURLHandle *handle = [self URLHandleUsingCache:shouldUseCache];
    _NSURLResourceLoad *load = [[_NSURLResourceLoad alloc] initWithURL:self handle:handle client:client];
    if (handle == nil)
        [load URLHandle:nil resourceDidFailLoadingWithReason:@"No handle for this URL"];
    else if ([handle status] == NSURLHandleLoadSucceeded)
    {
        [load URLHandle:handle resourceDataDidBecomeAvailable:[handle availableResourceData]];
        [load URLHandleResourceDidFinishLoading:handle];
    }
    else
    {
        [handle addClient:load];
        [handle loadInBackground];
    }
    [load release];
}

- (id)propertyForKey:(NSString *)key
{
    return [[self URLHandleUsingCache:YES] propertyForKey:key];
}

- (NSData *)resourceDataUsingCache:(BOOL)shouldUseCache
{
    return [[self URLHandleUsingCache:shouldUseCache] resourceData];
}

- (BOOL)setProperty:(id)value forKey:(NSString *)key
{
    return [[self URLHandleUsingCache:YES] writeProperty:value forKey:key];
}

- (BOOL)setResourceData:(NSData *)data
{
    NSURLHandle *handle = [self URLHandleUsingCache:YES];
    if (data == nil || ![handle writeData:data])
        return NO;
    [handle flushCachedData];
    return YES;
}

@end

#if defined(__clang__)
#pragma clang diagnostic pop
#endif
@implementation NSURL (NSURLPathUtilities)

+ (NSURL *)fileURLWithPathComponents:(NSArray *)components
{
    return [NSURL fileURLWithPath:[components componentsJoinedByString:@"/"]];
}

- (NSArray *)pathComponents
{
    return [[self path] pathComponents];
}

- (NSString *)lastPathComponent
{
    return [[self path] lastPathComponent];
}

- (NSString *)pathExtension
{
    return [[self path] pathExtension];
}

- (NSURL *)URLByAppendingPathComponent:(NSString *)pathComponent
{
    if (pathComponent == nil)
    {
        [NSException raise:NSInvalidArgumentException format:@"cannot append nil path component"];
        return nil;
    }

    NSURL *result = [self URLByAppendingPathComponent:pathComponent isDirectory:NO];
    if (result == nil)
    {
        return nil;
    }
    if (![pathComponent hasSuffix:@"/"] && [self isFileURL])
    {
        // As on macOS, a result naming an existing directory gets a trailing slash.
        NSNumber *isDirectory = nil;
        if ([result getResourceValue:&isDirectory forKey:NSURLIsDirectoryKey error:NULL] && [isDirectory boolValue])
        {
            return [self URLByAppendingPathComponent:pathComponent isDirectory:YES];
        }
    }
    return result;
}

- (NSURL *)URLByAppendingPathComponent:(NSString *)pathComponent isDirectory:(BOOL)isDirectory
{
    if (pathComponent == nil)
    {
        [NSException raise:NSInvalidArgumentException format:@"cannot append nil path component"];
        return nil;
    }
    CFURLRef cfurl = [self _cfurl];
    if (cfurl == NULL)
    {
        return nil;
    }
    return [(NSURL *)CFURLCreateCopyAppendingPathComponent(kCFAllocatorDefault, cfurl, (CFStringRef)pathComponent, isDirectory) autorelease];
}

- (NSURL *)URLByDeletingLastPathComponent
{
    CFURLRef cfurl = [self _cfurl];
    if (cfurl == NULL)
    {
        return nil;
    }
    return [(NSURL *)CFURLCreateCopyDeletingLastPathComponent(kCFAllocatorDefault, cfurl) autorelease];
}

- (NSURL *)URLByAppendingPathExtension:(NSString *)pathExtension
{
    if (pathExtension == nil)
    {
        [NSException raise:NSInvalidArgumentException format:@"cannot append nil path extension"];
        return nil;
    }
    CFURLRef cfurl = [self _cfurl];
    if (cfurl == NULL)
    {
        return nil;
    }
    return [(NSURL *)CFURLCreateCopyAppendingPathExtension(kCFAllocatorDefault, cfurl, (CFStringRef)pathExtension) autorelease];
}

- (NSURL *)URLByDeletingPathExtension
{
    CFURLRef cfurl = [self _cfurl];
    if (cfurl == NULL)
    {
        return nil;
    }
    return [(NSURL *)CFURLCreateCopyDeletingPathExtension(kCFAllocatorDefault, cfurl) autorelease];
}

- (NSURL *)URLByStandardizingPath
{
    if ([self isFileURL])
    {
        if ([self isFileReferenceURL])
        {
            return [self filePathURL];
        }
        else
        {
            NSString *p = [self path];
            if (p == nil)
            {
                return self;
            }
            return [NSURL fileURLWithPath:[p stringByStandardizingPath]];
        }
    }
    return self;
}

- (NSURL *)URLByResolvingSymlinksInPath
{
    if ([self isFileURL])
    {
        if ([self isFileReferenceURL])
        {
            return [self filePathURL];
        }
        else
        {
            NSString *p = [self path];
            if (p == nil)
            {
                return self;
            }
            return [NSURL fileURLWithPath:[p stringByResolvingSymlinksInPath]];
        }
    }
    return self;
}

OBJC_PROTOCOL_IMPL_PUSH
- (BOOL)getFileSystemRepresentation:(char *)buffer maxLength:(NSUInteger)maxBufferLength
{
    return CFURLGetFileSystemRepresentation([self _cfurl], true, (UInt8 *)buffer, maxBufferLength);
}

- (const char *)fileSystemRepresentation NS_RETURNS_INNER_POINTER
{
    CFURLRef url = [self _cfurl];
    if (url == NULL)
    {
        [NSException raise:NSInvalidArgumentException format:@"the url %p was not initialized", self];
        return NULL;
    }
    size_t sz = 1024;
    
    UInt8 *buffer = malloc(sz);
    if (buffer == NULL)
    {
        [NSException raise:NSMallocException format:@"Could not allocate 1024 bytes for file url"];
        return NULL;
    }

    if (CFURLGetFileSystemRepresentation(url, true, buffer, sz))
    {
        return (const char *)[[NSData dataWithBytesNoCopy:buffer length:sz] bytes];
    }

    CFStringRef path = CFURLCopyFileSystemPath(url, kCFURLPOSIXPathStyle);
    if (path == NULL)
    {
        free(buffer);
        [NSException raise:NSInvalidArgumentException format:@"Unable to convert url %@ to file system representation", self];
        return NULL;
    }
    sz = CFStringGetMaximumSizeOfFileSystemRepresentation(path);
    CFRelease(path);
    if (sz > 1024)
    {
        UInt8 *new_buffer = (UInt8 *)realloc(buffer, sz);
        if (new_buffer == NULL)
        {
            free(buffer);
            [NSException raise:NSMallocException format:@"Could not allocate %zu bytes for file url", sz];
            return NULL;
        }
        buffer = new_buffer;
    }

    if (!CFURLGetFileSystemRepresentation(url, true, buffer, sz))
    {
        free(buffer);
        [NSException raise:NSInvalidArgumentException format:@"Unable to convert url %@ to file system representation", self];
        return NULL;
    }
    
    return (const char *)[[NSData dataWithBytesNoCopy:buffer length:sz] bytes];
}
OBJC_PROTOCOL_IMPL_POP

@end

@implementation NSURLQueryItem

+ (instancetype)queryItemWithName:(NSString *)name value:(NSString *)value
{
    return [[[self alloc] initWithName:name value:value] autorelease];
}

- (instancetype)initWithName:(NSString *)name value:(NSString *)value
{
    self = [super init];
    if (self) {
        if (![name isKindOfClass:[NSString class]] ||
            (value != nil && ![value isKindOfClass:[NSString class]])) {
            [self release];
            [NSException raise:NSInvalidArgumentException format:@"query item requires a string name and optional string value"];
            return nil;
        }
        _name = [name copy];
        _value = [value copy];
    }
    return self;
}

- (NSString *)name
{
    return _name;
}

- (NSString *)value
{
    return _value;
}

- (id)copyWithZone:(NSZone *)zone
{
    return [self retain];
}

+ (BOOL)supportsSecureCoding
{
    return YES;
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
    if (![coder allowsKeyedCoding]) {
        [self release];
        [NSException raise:NSInvalidArgumentException format:@"query item requires keyed coding"];
        return nil;
    }
    NSString *name = [coder decodeObjectOfClass:[NSString class] forKey:@"NS.name"];
    NSString *value = [coder decodeObjectOfClass:[NSString class] forKey:@"NS.value"];
    return [self initWithName:name value:value];
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    if (![coder allowsKeyedCoding]) {
        [NSException raise:NSInvalidArgumentException format:@"query item requires keyed coding"];
        return;
    }
    [coder encodeObject:_name forKey:@"NS.name"];
    [coder encodeObject:_value forKey:@"NS.value"];
}

- (BOOL)isEqual:(id)object
{
    if (object == self) return YES;
    if (![object isKindOfClass:[NSURLQueryItem class]]) return NO;
    return [_name isEqual:[object name]] &&
        (_value == [object value] || [_value isEqual:[object value]]);
}

- (NSUInteger)hash
{
    return [_name hash] ^ [_value hash];
}

- (void)dealloc
{
    [_name release];
    [_value release];
    [super dealloc];
}

@end
