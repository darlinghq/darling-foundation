//
//  NSString.m
//  Foundation
//
//  Copyright (c) 2014 Apportable. All rights reserved.
//  Copyright (C) 2027 Marco Rolappe
//

#import <Foundation/NSString.h>
#include "CFOnce.h"

#import <Foundation/NSArray.h>
#import <Foundation/NSCache.h>
#import <Foundation/NSCharacterSet.h>
#import "NSCoderInternal.h"
#import <Foundation/NSPortCoder.h>
#import <Foundation/NSData.h>
#import <Foundation/NSError.h>
#import <Foundation/NSException.h>
#import <Foundation/NSKeyedArchiver.h>
#import <Foundation/NSLocale.h>
#include <Block.h>
#import <Foundation/NSRegularExpression.h>
#import "NSStringInternal.h"
#import <Foundation/NSURL.h>
#import "_NSFileIO.h"

#import "CFPriv.h"
#import "CFUnicodeDecomposition.h"
#import "CFString.h"
#import "CFStringTokenizer.h"
#import "NSBOMEncoding.h"
#import "NSRangeCheck.h"
#import "ForFoundationOnly.h"

#if !DARLING_NO_LIBDISPATCH
#import <dispatch/dispatch.h>
#endif
#import <unicode/uchar.h>
#import <unicode/ucsdet.h>

NSString* const NSStringEncodingDetectionAllowLossyKey = @"NSStringEncodingDetectionAllowLossyKey";
NSString* const NSStringEncodingDetectionDisallowedEncodingsKey = @"NSStringEncodingDetectionDisallowedEncodingsKey";
NSString* const NSStringEncodingDetectionFromWindowsKey = @"NSStringEncodingDetectionFromWindowsKey";
NSString* const NSStringEncodingDetectionLikelyLanguageKey = @"NSStringEncodingDetectionLikelyLanguageKey";
NSString* const NSStringEncodingDetectionLossySubstitutionKey = @"NSStringEncodingDetectionLossySubstitutionKey";
NSString* const NSStringEncodingDetectionSuggestedEncodingsKey = @"NSStringEncodingDetectionSuggestedEncodingsKey";
NSString* const NSStringEncodingDetectionUseOnlySuggestedEncodingsKey = @"NSStringEncodingDetectionUseOnlySuggestedEncodingsKey";

static NSUInteger NSStringEncodingConversionFailOnPartial = 4;

@interface __NSStringRegexPatternKey : NSObject {
    NSString *_pattern;
    NSStringCompareOptions _options;
}
@property (nonatomic, readonly) NSString *pattern;
@property (nonatomic, readonly) NSStringCompareOptions options;
@end

@implementation __NSStringRegexPatternKey

// Explicit: the i386 slice (legacy runtime) does not synthesize properties on its own, so the
// accessors used by -isEqual: were missing there.
@synthesize pattern = _pattern;
@synthesize options = _options;

- (id)initWithPattern:(NSString *)pattern options:(NSStringCompareOptions)options
{
    self = [super init];
    if (self)
    {
        _pattern = [pattern copy];
        _options = options;
    }
    return self;
}

- (BOOL)isEqual:(id)object
{
    if (self == object)
    {
        return YES;
    }
    return [_pattern isEqualToString:[object pattern]] && _options == [(__NSStringRegexPatternKey *)object options];
}

- (NSUInteger)hash
{
    return [_pattern hash] ^ _options;
}

@end

@implementation NSString (NSString)

OBJC_PROTOCOL_IMPL_PUSH
- (id)initWithCoder:(NSCoder *)coder
{
    NSUInteger length = 0;
    const void *bytes = NULL;

    if ([coder allowsKeyedCoding])
    {
        if ([coder isKindOfClass:[NSKeyedUnarchiver class]] || [coder containsValueForKey:@"NS.string"])
        {
            id string = [coder _decodePropertyListForKey:@"NS.string"];
            self = [self initWithString:string];
        }
        else
        {
            bytes = [coder decodeBytesForKey:@"NS.bytes" returnedLength:&length];
            self = [self initWithBytes:bytes length:length encoding:NSUTF8StringEncoding];
        }
    }
    else
    {
        if ([coder versionForClassName:@"NSString"] == 1)
        {
            bytes = [coder decodeBytesWithReturnedLength:&length];
            self = [self initWithBytes:bytes length:length encoding:NSUTF8StringEncoding];
        }
        else
        {
            [NSException raise:NSGenericException format:@"Bad string version in coder"];
        }
    }

    return self;
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    if ([coder allowsKeyedCoding] && [coder isKindOfClass:[NSKeyedArchiver class]])
    {
        [coder _encodePropertyList:self forKey:@"NS.string"];
        return;
    }

    NSUInteger length = [self lengthOfBytesUsingEncoding:NSUTF8StringEncoding];
    NSUInteger usedLength;

    // TODO use c99 dynamic array for small lengths to improve performance
    void *bytes = malloc(length);
    if (bytes == NULL)
    {
        // Sigh.
        return;
    }

    BOOL ret = [self getBytes:bytes maxLength:length usedLength:&usedLength encoding:NSUTF8StringEncoding
                     options:0 range:NSMakeRange(0, length) remainingRange:NULL];
    if (!ret)
    {
        [NSException raise:NSInternalInconsistencyException format:@"Failed to get bytes"];
    }

    if ([coder allowsKeyedCoding])
    {
        [coder encodeBytes:bytes length:usedLength forKey:@"NS.bytes"];
    }
    else
    {
        [coder encodeBytes:bytes length:usedLength];
    }

    free(bytes);

    return;
}
OBJC_PROTOCOL_IMPL_POP

@end

@implementation NSMutableString (NSMutableString)

- (NSUInteger)_replaceOccurrencesOfRegularExpressionPattern:(NSString *)pattern withTemplate:(NSString *)replacementTemplate options:(NSStringCompareOptions)options range:(NSRange)searchRange
{
    static __CFOnceToken once = 0L;
    static NSCache *regexCache = nil;
    CF_ONCE_BEGIN(once)
        regexCache = [[NSCache alloc] init];
    CF_ONCE_END(once);
    __NSStringRegexPatternKey *key = [[__NSStringRegexPatternKey alloc] initWithPattern:pattern options:options];
    NSRegularExpression *regex = [[regexCache objectForKey:key] retain];
    if (regex == nil)
    {
        NSRegularExpressionOptions regexOpts = 0;
        NSError *err = nil;
        if ((options & NSCaseInsensitiveSearch) != 0)
        {
            regexOpts |= NSRegularExpressionCaseInsensitive;
        }
        regex = [[NSRegularExpression alloc] initWithPattern:pattern options:regexOpts error:&err];
        [regexCache setObject:regex forKey:key];
    }
    NSMatchingOptions opts = 0;
    if ((options & NSAnchoredSearch) != 0)
    {
        opts |= NSMatchingAnchored;
    }
    NSUInteger found = [regex replaceMatchesInString:self options:opts range:searchRange withTemplate:replacementTemplate];
    [regex release];
    return found;
}

@end

NSString * const NSParseErrorException = @"NSParseErrorException";

static NSStringEncoding __NSDefaultCStringEncoding()
{
    static NSStringEncoding defaultEncoding = 0;
    if (defaultEncoding == 0)
    {

        CFStringEncoding encoding = CFStringGetSystemEncoding();
        defaultEncoding = CFStringConvertEncodingToNSStringEncoding(encoding);
    }
    return defaultEncoding;
}

// The format-taking initializers, class factories and appenders are reached through the
// NSString and NSMutableString placeholders and end in their -initWithFormat:locale:arguments:,
// so the documented nil-format check lives here once. The exception is the one macOS raises
// (observed on 10.14.4 and 26.7.3 for every one of these entry points), the text is ours. -[NSMutableString appendFormat:]
// on a CoreFoundation-backed string does not pass through them: it goes straight to CoreFoundation and, as
// on those macOS versions, crashes for a nil format.
static void __NSStringRequireFormat(id placeholder, NSString *format)
{
    if (format == nil)
    {
        [NSException raise:NSInvalidArgumentException
                    format:@"%@ cannot make a string without a format", NSStringFromClass([placeholder class])];
    }
}

@implementation NSString
// Declared in the header; the accessors are the methods of this class.
@dynamic length;

+ (id)allocWithZone:(NSZone *)zone
{
    if (self == [NSString class])
    {
        static NSPlaceholderString *placeholder = nil;
        static __CFOnceToken once = 0L;
        CF_ONCE_BEGIN(once)
            placeholder = [NSPlaceholderString allocWithZone:nil];
        CF_ONCE_END(once);
        return placeholder;
    }
    else
    {
        return [super allocWithZone:zone];
    }
}

+ (void)initialize
{
    [self setVersion:1];
}

- (NSUInteger)length
{
    NSRequestConcreteImplementation();
    return 0;
}

- (unichar)characterAtIndex:(NSUInteger)index
{
    NSRequestConcreteImplementation();
    return 0;
}

- (id)copyWithZone:(NSZone *)zone
{
    return [[NSString allocWithZone:zone] initWithString:self];
}

- (id)mutableCopyWithZone:(NSZone *)zone
{
    return [[NSMutableString allocWithZone:zone] initWithString:self];
}

+ (BOOL)supportsSecureCoding
{
    return YES;
}

- (void)encodeWithCoder:(NSCoder *)aCoder
{

}

- (id)initWithCoder:(NSCoder *)aDecoder
{
    if ([aDecoder allowsKeyedCoding])
    {
        NSString *string;

        if (object_getClass(aDecoder) == objc_getClass("NSKeyedArchiver") && [aDecoder containsValueForKey:@"NS.string"])
        {
            string = [aDecoder _decodePropertyListForKey:@"NS.string"];
        }
        else if ([aDecoder containsValueForKey:@"NS.bytes"])
        {
            string = [aDecoder decodeObjectForKey:@"NS.bytes"];
        }
        else
        {
            [NSException raise:NSInternalInconsistencyException format:@"Unexpected coder"];
            [self release];
            return nil;
        }
        return [self initWithString:string];
    }
    else
    {
        NSUInteger length;
        NSStringEncoding encoding;
        [aDecoder decodeValueOfObjCType:@encode(NSStringEncoding) at:&encoding];
        void *bytes = [aDecoder decodeBytesWithReturnedLength:&length];
        return [self initWithBytes:bytes length:length encoding:encoding];
    }
}

- (Class)classForCoder
{
    return [NSString self];
}

- (CFTypeID)_cfTypeID
{
    return CFStringGetTypeID();
}

- (NSUInteger)hash
{
    return CFStringHashNSString((CFStringRef)self);
}


- (BOOL)isNSString__
{
    return YES;
}

- (CFStringEncoding)_smallestEncodingInCFStringEncoding
{
    NSUInteger length = [self length];
    unichar *characters = malloc((length > 0 ? length : 1) * sizeof(unichar));
    [self getCharacters:characters range:NSMakeRange(0, length)];
    CFStringRef copy = CFStringCreateWithCharacters(kCFAllocatorDefault, characters, length);
    free(characters);
    CFStringEncoding encoding = CFStringGetSmallestEncoding(copy);
    CFRelease(copy);
    return encoding;
}

- (CFStringEncoding)_fastestEncodingInCFStringEncoding
{
    return CFStringConvertNSStringEncodingToEncoding([self fastestEncoding]);
}

- (NSString *)_createSubstringWithRange:(NSRange)r
{
    // used in CFStringCreateWithSubstring
    static IMP base = NULL;
    static __CFOnceToken once = 0L;
    CF_ONCE_BEGIN(once)
        base = class_getMethodImplementation([NSString class], @selector(substringWithRange:));
    CF_ONCE_END(once);
    
    NSString *substr = nil;
    if (class_getMethodImplementation([self class], @selector(substringWithRange:)) != base)
    {
        substr = [[self substringWithRange:r] retain];
    }
    else
    {
        NSUInteger len = [self length];
        if (NSMaxRange(r) > len)
        {
            [NSException raise:NSRangeException format:@"specified range is out of bounds of string"];
            return nil;
        }
        substr = [self _newSubstringWithRange:r zone:nil];
    }
    
    return substr;
}

- (NSString *)_newSubstringWithRange:(NSRange)range zone:(NSZone *)zone
{
    NSUInteger length = [self length];
    if (length == 0)
    {
        return @"";
    }
    else
    {
        const char *contents = [self _fastCStringContents:NO];
        if (contents != NULL)
        {
            CFStringEncoding encoding;
            if (__CFDefaultEightBitStringEncoding == kCFStringEncodingInvalidId)
            {
                __CFStringComputeEightBitStringEncoding();
            }
            encoding = __CFDefaultEightBitStringEncoding;
            return (NSString *)CFStringCreateWithBytes(kCFAllocatorDefault, (const UInt8 *)(contents + range.location), range.length, encoding, false);
        }
        else
        {
            unichar *buffer = calloc(range.length, sizeof(unichar));
            [self getCharacters:buffer range:range];
            return [[NSString alloc] initWithCharactersNoCopy:buffer length:range.length freeWhenDone:YES];
        }
    }
}

@end

@implementation NSMutableString

+ (id)allocWithZone:(NSZone *)zone
{
    if (self == [NSMutableString class])
    {
        static NSPlaceholderMutableString *placeholder = nil;
        static __CFOnceToken once = 0L;
        CF_ONCE_BEGIN(once)
            placeholder = [NSPlaceholderMutableString allocWithZone:nil];
        CF_ONCE_END(once);
        return placeholder;
    }
    else
    {
        return [super allocWithZone:zone];
    }
}

- (void)replaceCharactersInRange:(NSRange)range withString:(NSString *)str
{
    NSRequestConcreteImplementation();
}

- (Class)classForCoder
{
    return [NSMutableString self];
}

@end

@implementation NSPlaceholderString

- (NSUInteger)length
{
    NSRequestConcreteImplementation();
    return 0;
}

- (unichar)characterAtIndex:(NSUInteger)index
{
    NSRequestConcreteImplementation();
    return 0;
}

- (id)init
{
    return (NSPlaceholderString *)@"";
}

- (id)initWithBytes:(const void *)bytes length:(NSUInteger)len encoding:(NSStringEncoding)encoding
{
    return (id)CFStringCreateWithBytes(kCFAllocatorDefault, bytes, len, CFStringConvertNSStringEncodingToEncoding(encoding), true);
}

- (id)initWithData:(NSData *)data encoding:(NSStringEncoding)encoding
{
    return [self initWithBytes:[data bytes] length:[data length] encoding:encoding];
}

- (id)initWithFormat:(NSString *)format locale:(id)locale arguments:(va_list)argList
{
    __NSStringRequireFormat(self, format);
    return (id)_CFStringCreateWithFormatAndArgumentsAux(kCFAllocatorDefault, &_NSCFCopyDescription2, (CFDictionaryRef)locale, (CFStringRef)format, argList);
}

- (id)initWithString:(NSString *)str
{
    if (str == nil)
    {
        @throw [NSException exceptionWithName:NSInvalidArgumentException reason:@"***" userInfo:nil];
    }
    // Note: we cant use isKindOfClass here since NSString lies about it's parentage in some cases
    if (object_getClass(str) == objc_getClass("__NSCFString"))
    {
        return (id)CFStringCreateCopy(kCFAllocatorDefault, (CFStringRef)str);
    }
    else
    {
        NSUInteger length = [str length];
        if (length > (NSUIntegerMax / sizeof(unichar)))
        {
            return nil;
        }
        unichar *buffer = CFAllocatorAllocate(kCFAllocatorMalloc, MAX(length, 1) * sizeof(unichar), 0);
        [str getCharacters:buffer];

        return (id)CFStringCreateWithCharactersNoCopy(kCFAllocatorDefault, buffer, length, kCFAllocatorMalloc);
    }
}

- (id)initWithCString:(const char *)str
{
    return (id)CFStringCreateWithCString(kCFAllocatorDefault, str, CFStringGetSystemEncoding());
}

- (id)initWithCString:(const char *)str length:(NSUInteger)length
{
    return (id)CFStringCreateWithBytes(kCFAllocatorDefault, (const UInt8 *)str, length, CFStringGetSystemEncoding(), false);
}

- (id)initWithBytesNoCopy:(void *)bytes length:(NSUInteger)len encoding:(NSStringEncoding)encoding freeWhenDone:(BOOL)freeBuffer
{
    return (id)CFStringCreateWithBytesNoCopy(kCFAllocatorDefault, bytes, len, CFStringConvertNSStringEncodingToEncoding(encoding), true, freeBuffer ? kCFAllocatorMalloc : kCFAllocatorNull);
}

- (id)initWithCStringNoCopy:(char *)str length:(NSUInteger)length freeWhenDone:(BOOL)freeBuffer
{
    return (id)CFStringCreateWithBytesNoCopy(kCFAllocatorDefault, (const UInt8 *)str, length, CFStringGetSystemEncoding(), false, freeBuffer ? kCFAllocatorMalloc : kCFAllocatorNull);
}

- (id)initWithCString:(const char *)str encoding:(NSStringEncoding)encoding
{
    return (id)CFStringCreateWithCString(kCFAllocatorDefault, str, CFStringConvertNSStringEncodingToEncoding(encoding));
}
- (id)initWithCharacters:(const unichar *)characters length:(NSUInteger)length
{
    return (id)CFStringCreateWithCharacters(kCFAllocatorDefault, characters, length);
}

- (id)initWithCharactersNoCopy:(unichar *)characters length:(NSUInteger)length freeWhenDone:(BOOL)freeBuffer
{
    return (id)CFStringCreateWithCharactersNoCopy(kCFAllocatorDefault, characters, length, freeBuffer ? kCFAllocatorMalloc : kCFAllocatorNull);
}

SINGLETON_RR()

@end

@implementation NSPlaceholderMutableString

- (void)replaceCharactersInRange:(NSRange)range withString:(NSString *)replacement
{
    NSRequestConcreteImplementation();
}

- (unichar)characterAtIndex:(NSUInteger)index
{
    NSRequestConcreteImplementation();
    return 0;
}

- (NSUInteger)length
{
    NSRequestConcreteImplementation();
    return 0;
}

- (id)initWithFormat:(NSString *)format locale:(id)locale arguments:(va_list)argList
{
    __NSStringRequireFormat(self, format);
    CFMutableStringRef str = CFStringCreateMutable(kCFAllocatorDefault, 0);
    _CFStringAppendFormatAndArgumentsAux(str, &_NSCFCopyDescription2, (CFDictionaryRef)locale, (CFStringRef)format, argList);
    return (id)str;
}

- (id)initWithCStringNoCopy:(char *)str length:(NSUInteger)length freeWhenDone:(BOOL)freeBuffer
{
    CFStringRef string = CFStringCreateWithBytes(kCFAllocatorDefault, (const UInt8 *)str, length, CFStringGetSystemEncoding(), false);
    if (freeBuffer)
    {
        free(str);
    }
    CFMutableStringRef mutableString = CFStringCreateMutableCopy(kCFAllocatorDefault, 0, string);
    CFRelease(string);
    return (id)mutableString;
}

- (id)initWithCString:(const char *)str encoding:(NSStringEncoding)encoding
{
    CFMutableStringRef string = CFStringCreateMutable(kCFAllocatorDefault, 0);
    CFStringAppendCString(string, str, CFStringConvertNSStringEncodingToEncoding(encoding));
    return (id)string;
}

- (id)initWithCharactersNoCopy:(unichar *)characters length:(NSUInteger)length freeWhenDone:(BOOL)freeBuffer
{
    CFMutableStringRef string = CFStringCreateMutable(kCFAllocatorDefault, 0);
    CFStringAppendCharacters(string, characters, length);
    if (freeBuffer)
    {
        free(characters);
    }
    return (id)string;
}

- (id)initWithBytesNoCopy:(void *)bytes length:(NSUInteger)len encoding:(NSStringEncoding)encoding freeWhenDone:(BOOL)freeBuffer
{
    CFStringRef string = CFStringCreateWithBytes(kCFAllocatorDefault, bytes, len, CFStringConvertNSStringEncodingToEncoding(encoding), true);
    if (freeBuffer)
    {
        free(bytes);
    }
    CFMutableStringRef mutableString = CFStringCreateMutableCopy(kCFAllocatorDefault, 0, string);
    CFRelease(string);
    return (id)mutableString;
}

- (id)initWithUTF8String:(const char *)str
{
    CFStringRef string = CFStringCreateWithBytes(kCFAllocatorDefault, (const UInt8 *)str, strlen(str), kCFStringEncodingUTF8, false);
    CFMutableStringRef mutableString = CFStringCreateMutableCopy(kCFAllocatorDefault, 0, string);
    CFRelease(string);
    return (id)mutableString;
}

- (id)initWithBytes:(const void *)bytes length:(NSUInteger)len encoding:(NSStringEncoding)encoding
{
    CFStringRef string = CFStringCreateWithBytes(kCFAllocatorDefault, bytes, len, CFStringConvertNSStringEncodingToEncoding(encoding), true);
    CFMutableStringRef mutableString = CFStringCreateMutableCopy(kCFAllocatorDefault, 0, string);
    CFRelease(string);
    return (id)mutableString;
}

- (id)initWithString:(NSString *)string
{
    if ([string class] == objc_getClass("__NSCFString"))
    {
        return (id)CFStringCreateMutableCopy(kCFAllocatorDefault, 0, (CFStringRef)string);
    }
    else
    {
        CFMutableStringRef str = CFStringCreateMutable(kCFAllocatorDefault, 0);
        CFStringAppend(str, (CFStringRef)string);
        return (id)str;
    }
}

- (id)initWithCapacity:(NSUInteger)capacity
{
    return (id)CFStringCreateMutable(kCFAllocatorDefault, capacity);
}

- (id)init
{
    return (id)CFStringCreateMutable(kCFAllocatorDefault, 0);
}

- (NSUInteger)retainCount
{
    return NSUIntegerMax;
}

- (oneway void)release
{
    // placeholders are singletons and cannot be relased.
}

- (void)dealloc
{
    [NSException raise:NSInternalInconsistencyException format:@"placeholder object cannot be released"];
    [super dealloc];
}

- (id)retain
{
    return self;
}

@end

@implementation NSString (NSStringExtensionMethods)

+ (NSStringEncoding)defaultCStringEncoding
{
#warning TODO https://code.google.com/p/apportable/issues/detail?id=269
    return NSUTF8StringEncoding;
}

// The encodings CoreFoundation can convert, in its order, ending with 0.
+ (const NSStringEncoding *)availableStringEncodings
{
    static NSStringEncoding *encodings;
    static __CFOnceToken once;
    CF_ONCE_BEGIN(once)
        const CFStringEncoding *list = CFStringGetListOfAvailableEncodings();
        NSUInteger count = 0;
        while (list && list[count] != kCFStringEncodingInvalidId)
            count++;
        encodings = calloc(count + 1, sizeof(NSStringEncoding));
        for (NSUInteger i = 0; i < count; i++)
            encodings[i] = CFStringConvertEncodingToNSStringEncoding(list[i]);
    CF_ONCE_END(once);
    return encodings;
}

// CoreFoundation's name of the encoding, or an empty string for an encoding it does not know.
+ (NSString *)localizedNameOfStringEncoding:(NSStringEncoding)encoding
{
    CFStringRef name = CFStringGetNameOfEncoding(CFStringConvertNSStringEncodingToEncoding(encoding));
    return name ? (NSString *)name : @"";
}

+ (id)string
{
    return [[[self alloc] init] autorelease];
}

+ (id)stringWithString:(NSString *)string
{
    return [[[self alloc] initWithString:string] autorelease];
}

+ (id)stringWithCharacters:(const unichar *)characters length:(NSUInteger)length
{
    return [[[self alloc] initWithCharacters:characters length:length] autorelease];
}

+ (id)stringWithUTF8String:(const char *)nullTerminatedCString
{
    return [[[self alloc] initWithUTF8String:nullTerminatedCString] autorelease];
}

+ (id)stringWithFormat:(NSString *)format, ...
{
    va_list args;
    va_start(args, format);
    NSString *str = [[self alloc] initWithFormat:format locale:nil arguments:args];
    va_end(args);
    return [str autorelease];
}

+ (id)localizedStringWithFormat:(NSString *)format, ...
{
    va_list args;
    va_start(args, format);
    NSString *str = [[self alloc] initWithFormat:format locale:[NSLocale currentLocale] arguments:args];
    va_end(args);
    return [str autorelease];
}

+ (id)stringWithCString:(const char *)cString encoding:(NSStringEncoding)enc
{
    return [[[self alloc] initWithCString:cString encoding:enc] autorelease];
}

+ (id)stringWithContentsOfURL:(NSURL *)url encoding:(NSStringEncoding)enc error:(NSError **)error
{
    return [[[self alloc] initWithContentsOfURL:url encoding:enc error:error] autorelease];
}

+ (id)stringWithContentsOfFile:(NSString *)path encoding:(NSStringEncoding)enc error:(NSError **)error
{
    return [[[self alloc] initWithContentsOfFile:path encoding:enc error:error] autorelease];
}

+ (id)stringWithContentsOfURL:(NSURL *)url usedEncoding:(NSStringEncoding *)enc error:(NSError **)error
{
    return [[[self alloc] initWithContentsOfURL:url usedEncoding:enc error:error] autorelease];
}

+ (id)stringWithContentsOfFile:(NSString *)path usedEncoding:(NSStringEncoding *)enc error:(NSError **)error
{
    return [[[self alloc] initWithContentsOfFile:path usedEncoding:enc error:error] autorelease];
}

- (id)initWithCharactersNoCopy:(unichar *)characters length:(NSUInteger)length freeWhenDone:(BOOL)freeBuffer
{
    NSRequestConcreteImplementation();
    [self release];
    return nil;
}

- (id)initWithCharacters:(const unichar *)characters length:(NSUInteger)length
{
    return [self initWithCharactersNoCopy:(unichar *)characters length:length freeWhenDone:NO];
}

- (id)initWithUTF8String:(const char *)nullTerminatedCString
{
    if (nullTerminatedCString == NULL)
    {
        [self release];
        [NSException raise:NSInvalidArgumentException format:@"null terminated c strings should not be NULL"];
        return nil;
    }
    return [self initWithBytes:nullTerminatedCString length:strlen(nullTerminatedCString) encoding:NSUTF8StringEncoding];
}

- (id)initWithString:(NSString *)str
{
    NSUInteger length = [str length];
    unichar *buffer = malloc(sizeof(unichar) * length);
    [str getCharacters:buffer];
    return [self initWithCharactersNoCopy:buffer length:length freeWhenDone:YES];
}

- (id)initWithFormat:(NSString *)format, ...
{
    va_list args;
    va_start(args, format);
    NSString *string = [self initWithFormat:format locale:nil arguments:args];
    va_end(args);
    return string;
}

- (id)initWithFormat:(NSString *)format arguments:(va_list)argList
{
    return [self initWithFormat:format locale:nil arguments:argList];
}

- (id)initWithFormat:(NSString *)format locale:(id)locale, ...
{
    va_list args;
    va_start(args, locale);
    NSString *string = [self initWithFormat:format locale:locale arguments:args];
    va_end(args);
    return string;
}

- (id)initWithFormat:(NSString *)format locale:(id)locale arguments:(va_list)argList
{
    NSRequestConcreteImplementation();
    [self release];
    return nil;
}

- (id)initWithData:(NSData *)data encoding:(NSStringEncoding)encoding
{
    return [self initWithBytes:[data bytes] length:[data length] encoding:encoding];
}

- (id)initWithBytes:(const void *)bytes length:(NSUInteger)len encoding:(NSStringEncoding)encoding
{
    NSRequestConcreteImplementation();
    [self release];
    return nil;
}

- (id)initWithBytesNoCopy:(void *)bytes length:(NSUInteger)len encoding:(NSStringEncoding)encoding freeWhenDone:(BOOL)freeBuffer
{
    NSRequestConcreteImplementation();
    [self release];
    return nil;
}

- (id)initWithCString:(const char *)nullTerminatedCString encoding:(NSStringEncoding)encoding
{
    return [self initWithBytes:nullTerminatedCString length:strlen(nullTerminatedCString) encoding:encoding];
}

// QUIRK: reading a string from a nil URL returns nil with this error and raises nothing, although NSData raises
// NSInvalidArgumentException for a nil URL. Not documented. Evidence: black-box observation on macOS 15.8.3, arm64 and
// x86_64 (tier 2); the user info was not observed. Test: tests/nsstring-contents-of-nil-url.m
static void _NSStringSetNilURLError(NSError **error)
{
    if (error != NULL)
    {
        *error = [NSError errorWithDomain:NSCocoaErrorDomain code:NSFileReadUnsupportedSchemeError userInfo:nil];
    }
}

- (id)initWithContentsOfURL:(NSURL *)url encoding:(NSStringEncoding)enc error:(NSError **)error
{
    if (url == nil)
    {
        _NSStringSetNilURLError(error);
        [self release];
        return nil;
    }
    if ([url isFileURL])
    {
        return [self initWithContentsOfFile:[url path] encoding:enc error:error];
    }
    else
    {
        NSData *data = [[[NSData alloc] initWithContentsOfURL:url options:0 error:error] autorelease];
        if (data == nil)
        {
            [self release];
            return nil;
        }
        return [self initWithData:data encoding:enc];
    }
}

- (id)initWithContentsOfFile:(NSString *)path encoding:(NSStringEncoding)enc error:(NSError **)error
{
    NSUInteger length = 0;
    void *bytes = _NSReadBytesFromFile(path, 0, &length, NULL, error);
    if (bytes == NULL)
    {
        [self release];
        return nil;
    }
    NSString *result = [self initWithBytesNoCopy:bytes length:length encoding:enc freeWhenDone:YES];
    if (result == nil && error != NULL)
    {
        // The contents are not valid in that encoding.
        *error = [NSError errorWithDomain:NSCocoaErrorDomain code:NSFileReadInapplicableStringEncodingError
                                 userInfo:[NSDictionary dictionaryWithObjects:(id[]){ path, [NSNumber numberWithUnsignedInt:enc] } forKeys:(id[]){ NSFilePathErrorKey, NSStringEncodingErrorKey } count:2]];
    }
    return result;
}

- (id)_initWithBytesOfUnknownEncoding:(void *)bytes length:(NSUInteger)length copy:(BOOL)shouldCopy usedEncoding:(NSStringEncoding *)usedEncoding
{
    NSStringEncoding encoding = 0;
    NSUInteger BOMLength = 0;
    _NSDetectEncodingFromBOM(bytes, length, &encoding, &BOMLength);
    if (BOMLength > 0)
    {
        if (usedEncoding != NULL)
        {
            // As on macOS, not the encoding that names the byte order.
            *usedEncoding = encoding == NSUTF8StringEncoding ? encoding : BOMLength == 2 ? NSUTF16StringEncoding : NSUTF32StringEncoding;
        }
        self = [self initWithBytes:(const char *)bytes + BOMLength length:length - BOMLength encoding:encoding];
        if (!shouldCopy)
        {
            free(bytes);
        }
        return self;
    }

    if (encoding == 0)
    {
        UCharsetDetector *csd;
        const UCharsetMatch *ucm;
        UErrorCode status = U_ZERO_ERROR;
        const char *matchName = NULL;
        do {
            csd = ucsdet_open(&status);
            if (csd == NULL || status != U_ZERO_ERROR)
            {
                break;
            }

            ucsdet_setText(csd, bytes, length, &status);
            if (status != U_ZERO_ERROR) {
                break;
            }

            ucsdet_enableInputFilter(csd, TRUE);

            ucm = ucsdet_detect(csd, &status);
            if (ucm == NULL || status != U_ZERO_ERROR)
            {
                break;
            }

            matchName = ucsdet_getName(ucm, &status);
            if (matchName == NULL || status != U_ZERO_ERROR)
            {
                break;
            }

            if (strcmp(matchName, "UTF-8") == 0)
            {
                encoding = NSUTF8StringEncoding;
            }
            else if (strcmp(matchName, "UTF-16BE") == 0)
            {
                encoding = NSUTF16BigEndianStringEncoding;
            }
            else if (strcmp(matchName, "UTF-16LE") == 0)
            {
                encoding = NSUTF16LittleEndianStringEncoding;
            }
            else if (strcmp(matchName, "UTF-32BE") == 0)
            {
                encoding = NSUTF32BigEndianStringEncoding;
            }
            else if (strcmp(matchName, "UTF-32LE") == 0)
            {
                encoding = NSUTF32LittleEndianStringEncoding;
            }
            else if (strcmp(matchName, "Shift_JIS") == 0)
            {
                encoding = NSShiftJISStringEncoding;
            }
            else if (strcmp(matchName, "ISO-2022-JP") == 0)
            {
                encoding = NSISO2022JPStringEncoding;
            }
            else if (strcmp(matchName, "ISO-8859-1") == 0)
            {
                encoding = NSISOLatin1StringEncoding;
            }
            else if (strcmp(matchName, "ISO-8859-2") == 0)
            {
                encoding = NSISOLatin2StringEncoding;
            }
            else if (strcmp(matchName, "windows-1250") == 0)
            {
                encoding = NSWindowsCP1250StringEncoding;
            }
            else if (strcmp(matchName, "windows-1251") == 0)
            {
                encoding = NSWindowsCP1251StringEncoding;
            }
            else if (strcmp(matchName, "windows-1252") == 0)
            {
                encoding = NSWindowsCP1252StringEncoding;
            }
            else if (strcmp(matchName, "windows-1253") == 0)
            {
                encoding = NSWindowsCP1253StringEncoding;
            }
            else if (strcmp(matchName, "windows-1254") == 0)
            {
                encoding = NSWindowsCP1254StringEncoding;
            }
            /*
            The following encodings need homes?
            ISO-2022-CN
            ISO-2022-KR
            GB18030
            Big5
            EUC-JP
            EUC-KR
            ISO-8859-5
            ISO-8859-6
            ISO-8859-7
            ISO-8859-8
            ISO-8859-9
            windows-1255
            windows-1256
            KOI8-R
            IBM420
            IBM424
            */
        } while (0);
        if (csd != NULL)
        {
            ucsdet_close(csd);
        }
    }

    if (encoding == 0)
    {
        encoding = NSNonLossyASCIIStringEncoding; // well I guess it might work?
        // perhaps this is an error and forces a nil return, worth further testing
    }

    if (usedEncoding != NULL)
    {
        *usedEncoding = encoding;
    }
    if (shouldCopy)
    {
        // The caller keeps the bytes: they are the storage of its NSData.
        return [self initWithBytes:bytes length:length encoding:encoding];
    }
    else
    {
        return [self initWithBytesNoCopy:bytes length:length encoding:encoding freeWhenDone:YES];
    }
}

- (id)_initWithDataOfUnknownEncoding:(NSData *)data
{
    NSStringEncoding usedEncoding;
    return [self _initWithBytesOfUnknownEncoding:(void *)[data bytes] length:[data length] copy:YES usedEncoding:&usedEncoding];
}

- (id)initWithContentsOfURL:(NSURL *)url usedEncoding:(NSStringEncoding *)enc error:(NSError **)error
{
    if (url == nil)
    {
        _NSStringSetNilURLError(error);
        [self release];
        return nil;
    }
    if ([url isFileURL])
    {
        NSUInteger length = 0;
        void *bytes = _NSReadBytesFromFile([url path], 0, &length, NULL, error);
        if (bytes == NULL)
        {
            [self release];
            return nil;
        }
        return [self _initWithBytesOfUnknownEncoding:bytes length:length copy:NO usedEncoding:enc];
    }
    else
    {
        NSData *data = [[[NSData alloc] initWithContentsOfURL:url options:0 error:error] autorelease];
        if (data == nil)
        {
            [self release];
            return nil;
        }
        return [self _initWithBytesOfUnknownEncoding:(void *)[data bytes] length:[data length] copy:YES usedEncoding:enc];
    }
}

- (id)initWithContentsOfFile:(NSString *)path usedEncoding:(NSStringEncoding *)enc error:(NSError **)error
{
    NSUInteger length = 0;
    void *bytes = _NSReadBytesFromFile(path, 0, &length, NULL, error);
    if (bytes == NULL)
    {
        [self release];
        return nil;
    }
    return [self _initWithBytesOfUnknownEncoding:bytes length:length copy:NO usedEncoding:enc];
}

- (void)getCharacters:(unichar *)buffer range:(NSRange)aRange
{
    NSUInteger idx = 0;
    for (NSUInteger location = aRange.location; location < NSMaxRange(aRange); location++)
    {
        buffer[idx] = [self characterAtIndex:location];
        idx++;
    }
}

- (NSString *)substringFromIndex:(NSUInteger)from
{
    return [self substringWithRange:NSMakeRange(from, [self length] - from)];
}

- (NSString *)substringToIndex:(NSUInteger)to
{
    return [self substringWithRange:NSMakeRange(0, to)];
}

- (NSString *)substringWithRange:(NSRange)range
{
    unichar *buffer = malloc(sizeof(unichar) * range.length);
    [self getCharacters:buffer range:range];
    return [[[NSString alloc] initWithCharactersNoCopy:buffer length:range.length freeWhenDone:YES] autorelease];
}

// The NSStringCompareOptions that CoreFoundation also knows have the values of its flags. Canonical equivalence is
// kCFCompareNonliteral there, and Foundation applies it unless NSLiteralSearch is given.
static CFStringCompareFlags _NSStringCanonicalCompareFlags(NSStringCompareOptions mask)
{
    CFStringCompareFlags flags = (CFStringCompareFlags)mask;
    if ((mask & NSLiteralSearch) == 0)
    {
        flags |= kCFCompareNonliteral;
    }
    return flags;
}

// The same for a search. When both strings are stored as eight-bit ASCII, which is known without reading them, there
// is nothing for canonical equivalence to match differently, and the much faster literal search gives the answer.
// Both have to qualify: a combining mark after a match in the searched string changes the result.
static CFStringCompareFlags _NSStringCanonicalSearchFlags(NSStringCompareOptions mask, NSString *string, NSString *target)
{
    CFStringCompareFlags flags = _NSStringCanonicalCompareFlags(mask);
    if ((flags & kCFCompareNonliteral) && target != nil
        && CFStringGetCStringPtr((CFStringRef)string, kCFStringEncodingASCII) != NULL
        && CFStringGetCStringPtr((CFStringRef)target, kCFStringEncodingASCII) != NULL)
    {
        flags &= ~kCFCompareNonliteral;
    }
    return flags;
}

- (NSComparisonResult)compare:(NSString *)string
{
    return [self compare:string options:0 range:NSMakeRange(0, [self length]) locale:nil];
}

- (NSComparisonResult)compare:(NSString *)string options:(NSStringCompareOptions)mask
{
    return [self compare:string options:mask range:NSMakeRange(0, [self length]) locale:nil];
}

- (NSComparisonResult)compare:(NSString *)string options:(NSStringCompareOptions)mask range:(NSRange)compareRange
{
    return [self compare:string options:mask range:compareRange locale:nil];
}

- (NSComparisonResult)compare:(NSString *)string options:(NSStringCompareOptions)mask range:(NSRange)compareRange locale:(id)locale
{
    if (!string)
    {
        // NOTE : "If the value is nil, the behavior is undefined and may change in future versions of OS X."
        return NSOrderedDescending;
    }
    return (NSComparisonResult)CFStringCompareWithOptionsAndLocale((CFStringRef)self, (CFStringRef)string, CFRangeMake(compareRange.location, compareRange.length), _NSStringCanonicalCompareFlags(mask), (CFLocaleRef)locale);
}

- (NSComparisonResult)caseInsensitiveCompare:(NSString *)string
{
    return [self compare:string options:NSCaseInsensitiveSearch range:NSMakeRange(0, [self length]) locale:nil];
}

- (NSComparisonResult)localizedCompare:(NSString *)string
{
    return [self compare:string options:0 range:NSMakeRange(0, [self length]) locale:[NSLocale currentLocale]];
}

- (NSComparisonResult)localizedCaseInsensitiveCompare:(NSString *)string
{
    return [self compare:string options:NSCaseInsensitiveSearch range:NSMakeRange(0, [self length]) locale:[NSLocale currentLocale]];
}

- (NSComparisonResult)localizedStandardCompare:(NSString *)string
{
    return [self compare:string options:NSCaseInsensitiveSearch|NSNumericSearch|NSWidthInsensitiveSearch|NSForcedOrderingSearch range:NSMakeRange(0, [self length]) locale:[NSLocale currentLocale]];
}

- (BOOL)isEqual:(id)other
{
    if ([other isNSString__])
    {
        return [self isEqualToString:other];
    }
    else
    {
        return NO;
    }
}

- (BOOL)isEqualToString:(NSString *)str
{
    if (self == str)
    {
        return YES;
    }
    NSUInteger len1 = [self length];
    NSUInteger len2 = [str length];
    if (len1 != len2)
    {
        return NO;
    }
    return [self compare:str options:NSLiteralSearch range:NSMakeRange(0, len1) locale:nil] == kCFCompareEqualTo;
}

- (BOOL)hasPrefix:(NSString *)str
{
    if ([str length] > [self length])
    {
        return NO;
    }

    return [self rangeOfString:str options:NSLiteralSearch range:NSMakeRange(0, [str length])].location != NSNotFound;
}

- (BOOL)hasSuffix:(NSString *)str
{
    NSUInteger len1 = [self length];
    NSUInteger len2 = [str length];
    if (len1 < len2)
    {
        return NO;
    }
    return [self rangeOfString:str options:NSLiteralSearch range:NSMakeRange(len1 - len2, len2)].location != NSNotFound;
}

- (NSRange)rangeOfString:(NSString *)str
{
    return [self rangeOfString:str options:0 range:NSMakeRange(0, [self length]) locale:nil];
}

- (NSRange)rangeOfString:(NSString *)str options:(NSStringCompareOptions)mask
{
    return [self rangeOfString:str options:mask range:NSMakeRange(0, [self length]) locale:nil];
}

- (NSRange)rangeOfString:(NSString *)str options:(NSStringCompareOptions)mask range:(NSRange)searchRange
{
    return [self rangeOfString:str options:mask range:searchRange locale:nil];
}

- (NSRange)rangeOfString:(NSString *)str options:(NSStringCompareOptions)mask range:(NSRange)searchRange locale:(NSLocale *)locale
{
    if (!NSRangeCheckException(searchRange, [self length]))
    {
        return NSMakeRange(NSNotFound, 0);
    }

    if (mask & NSRegularExpressionSearch)
    {
        // The regular expression search honours the search range, and (as documented) the case-insensitive and
        // anchored options; the match is reported in the coordinates of the whole string.
        NSError  *error  = NULL;
        NSRegularExpressionOptions regexOpts = (mask & NSCaseInsensitiveSearch) ? NSRegularExpressionCaseInsensitive : 0;
        NSRegularExpression *regex = [NSRegularExpression regularExpressionWithPattern:str options:regexOpts error:&error];
        if (error)
        {
            return NSMakeRange(NSNotFound, 0);
        }
        NSMatchingOptions matchOpts = (mask & NSAnchoredSearch) ? NSMatchingAnchored : 0;
        return [regex rangeOfFirstMatchInString:self options:matchOpts range:searchRange];
    }

    CFRange found;
    if (CFStringFindWithOptionsAndLocale((CFStringRef)self, (CFStringRef)str, CFRangeMake(searchRange.location, searchRange.length), _NSStringCanonicalSearchFlags(mask, self, str), (CFLocaleRef)locale, &found))
    {
        return NSMakeRange(found.location, found.length);
    }
    else
    {
        return NSMakeRange(NSNotFound, 0);
    }
}

- (NSRange)rangeOfCharacterFromSet:(NSCharacterSet *)aSet
{
    return [self rangeOfCharacterFromSet:aSet options:0 range:NSMakeRange(0, [self length])];
}

- (NSRange)rangeOfCharacterFromSet:(NSCharacterSet *)aSet options:(NSStringCompareOptions)mask
{
    return [self rangeOfCharacterFromSet:aSet options:mask range:NSMakeRange(0, [self length])];
}

- (NSRange)rangeOfCharacterFromSet:(NSCharacterSet *)aSet options:(NSStringCompareOptions)mask range:(NSRange)searchRange
{
    CFRange found;
    if (CFStringFindCharacterFromSet((CFStringRef)self, (CFCharacterSetRef)aSet, CFRangeMake(searchRange.location, searchRange.length), (CFStringCompareFlags)mask, &found))
    {
        return NSMakeRange(found.location, found.length);
    }
    else
    {
        return NSMakeRange(NSNotFound, 0);
    }
}

- (NSRange)rangeOfComposedCharacterSequenceAtIndex:(NSUInteger)index
{
    CFRange r = CFStringGetRangeOfCharacterClusterAtIndex((CFStringRef)self, index, kCFStringComposedCharacterCluster);
    return NSMakeRange(r.location, r.length);
}

- (NSRange)rangeOfComposedCharacterSequencesForRange:(NSRange)range
{
    NSRange composed = NSMakeRange(NSNotFound, 0);
    NSRange minRange = [self rangeOfComposedCharacterSequenceAtIndex:range.location];
    if (minRange.location == NSNotFound)
    {
        return composed;
    }
    composed.location = minRange.location;

    // the sequence containing the last character of the range (not the one after it)
    NSUInteger lastIndex = range.length > 0 ? NSMaxRange(range) - 1 : range.location;
    NSRange maxRange = [self rangeOfComposedCharacterSequenceAtIndex:lastIndex];
    composed.length = NSMaxRange(maxRange) - minRange.location;

    return composed;
}

- (NSString *)description
{
    return self;
}

- (NSString *)stringByResolvingSymlinksInPath
{
    NSString* rv;
    const char* path = [self UTF8String];
    char* resolved = realpath(path, NULL);

    if (resolved == NULL)
        return self;

    rv = [NSString stringWithUTF8String: resolved];
    free(resolved);

    return rv ?: self;
}

- (NSString *)_stringByResolvingSymlinksInPathUsingCache:(BOOL)shouldCache
{
    (void)shouldCache;
    return [self stringByResolvingSymlinksInPath];
}

- (NSString *)stringByAppendingString:(NSString *)str
{
    NSUInteger len1 = [self length];
    NSUInteger len2 = [str length];
    NSUInteger length = len1 + len2;
    if (length == 0)
    {
        return @"";
    }

    unichar *buffer = malloc(length * sizeof(unichar));
    [self getCharacters:buffer range:NSMakeRange(0, len1)];
    [str getCharacters:buffer + len1 range:NSMakeRange(0, len2)];
    return [[[NSString alloc] initWithCharactersNoCopy:buffer length:length freeWhenDone:YES] autorelease];
}

- (NSString *)stringByAppendingFormat:(NSString *)format, ...
{
    va_list args;
    va_start(args, format);
    NSString *str = [[NSString alloc] initWithFormat:format arguments:args];
    va_end(args);
    NSString *ret = [self stringByAppendingString:str];
    [str release];
    return ret;
}

- (NSUInteger)maximumLengthOfBytesUsingEncoding:(NSStringEncoding)enc
{
    return CFStringGetMaximumSizeForEncoding([self length], CFStringConvertNSStringEncodingToEncoding(enc));
}

/*!
 @note     Returns mutable
 */
- (NSArray *)componentsSeparatedByString:(NSString *)separator
{
    if (separator == nil)
    {
        @throw [NSException exceptionWithName:NSInvalidArgumentException reason:@"Passed a nil separator to componentsSeparatedByString" userInfo:nil];
        return nil;
    }
    NSRange search = NSMakeRange(0, [self length]);
    NSMutableArray *array = [[NSMutableArray alloc] init];
    while (YES)
    {
        NSRange found = [self rangeOfString:separator options:0 range:search];
        if (found.location == NSNotFound)
        {
            if ([array count] == 0)
            {
                NSString *copyHolder = [self copy];
                [array addObject:copyHolder];
                [copyHolder release];
            }
            else
            {
                [array addObject:[self substringWithRange:search]];
            }
            break;
        }
        NSRange subRange = NSMakeRange(search.location, found.location - search.location);
        [array addObject:[self substringWithRange:subRange]];
        search = NSMakeRange(NSMaxRange(found), NSMaxRange(search) - NSMaxRange(found));
    }
    return [array autorelease];
}

/*!
 @note     Returns mutable
 */
- (NSArray *)componentsSeparatedByCharactersInSet:(NSCharacterSet *)separator
{
    if (separator == nil)
    {
        @throw [NSException exceptionWithName:NSInvalidArgumentException reason:@"Passed a nil separator to componentsSeparatedByCharactersInSet" userInfo:nil];
        return nil;
    }
    NSRange search = NSMakeRange(0, [self length]);
    NSMutableArray *array = [[NSMutableArray alloc] init];
    while (YES)
    {
        NSRange found = [self rangeOfCharacterFromSet:separator options:0 range:search];
        if (found.location == NSNotFound)
        {
            if ([array count] == 0)
            {
                NSString *copyHolder = [self copy];
                [array addObject:copyHolder];
                [copyHolder release];
            }
            else
            {
                [array addObject:[self substringWithRange:search]];
            }
            break;
        }
        NSRange subRange = NSMakeRange(search.location, found.location - search.location);
        if (subRange.length > 0)
        {
            [array addObject:[self substringWithRange:subRange]];
        }
        else
        {
            [array addObject:@""];
        }
        search = NSMakeRange(NSMaxRange(found), NSMaxRange(search) - NSMaxRange(found));
    }
    return [array autorelease];
}

/*!
 @note     Returns mutable
 */
- (NSString *)uppercaseStringWithLocale:(NSLocale *)locale
{
    CFMutableStringRef str = CFStringCreateMutable(kCFAllocatorDefault, 0);
    CFStringReplaceAll(str, (CFStringRef)self);
    CFStringUppercase(str, (CFLocaleRef)locale);
    return [(NSString *)str autorelease];
}

/*!
 @note     Returns mutable
 */
- (NSString *)uppercaseString
{
    return [self uppercaseStringWithLocale:nil];
}

/*!
 @note     Returns mutable
 */
- (NSString *)lowercaseStringWithLocale:(NSLocale *)locale
{
    CFMutableStringRef str = CFStringCreateMutable(kCFAllocatorDefault, 0);
    CFStringReplaceAll(str, (CFStringRef)self);
    CFStringLowercase(str, (CFLocaleRef)locale);
    return [(NSString *)str autorelease];
}

/*!
 @note     Returns mutable
 */
- (NSString *)lowercaseString
{
    return [self lowercaseStringWithLocale:nil];
}

/*!
 @note     Returns mutable
 */
- (NSString *)capitalizedStringWithLocale:(NSLocale *)locale
{
    CFMutableStringRef str = CFStringCreateMutable(kCFAllocatorDefault, 0);
    CFStringReplaceAll(str, (CFStringRef)self);
    CFStringCapitalize(str, (CFLocaleRef)locale);
    return [(NSString *)str autorelease];
}

/*!
 @note     Returns mutable
 */
- (NSString *)capitalizedString
{
    return [self capitalizedStringWithLocale:nil];
}

- (NSString *)stringByTrimmingCharactersInSet:(NSCharacterSet *)set
{
    if (set == nil)
    {
        [NSException raise:NSInvalidArgumentException format:@"nil set"];
        return nil;
    }
    NSUInteger len = [self length];
    NSUInteger i;
    NSUInteger j;
    for (i = 0; i < len; i++)
    {
        if (![set characterIsMember:[self characterAtIndex:i]]) {
            break;
        }
    }
    if (i == len)
    {
        return @"";
    }
    for (j = len - 1; j > i; j--)
    {
        if (![set characterIsMember:[self characterAtIndex:j]]) {
            break;
        }
    }
    return [self substringWithRange:NSMakeRange(i, j - i + 1)];
}

- (NSString *)stringByPaddingToLength:(NSUInteger)newLength withString:(NSString *)padString startingAtIndex:(NSUInteger)padIndex
{
    NSUInteger length = [self length];
    NSUInteger padLength = [padString length];
    if (padLength == 0)
    {
        [NSException raise:NSInvalidArgumentException format:@"nil or empty pad string"];
        return nil;
    }

    if (padIndex > padLength - 1)
    {
        [NSException raise:NSInvalidArgumentException format:@"out of range padIndex"];
        return nil;
    }

    if (newLength == length)
    {
        return self;
    }

    CFMutableStringRef str = CFStringCreateMutableCopy(kCFAllocatorDefault, 0, (CFStringRef)self);
    CFStringPad(str, (CFStringRef)padString, newLength, padIndex);
    return (NSString *)str;
}

#define CarriageReturn '\r'    /* 0x0d */
#define NewLine '\n'        /* 0x0a */
#define NextLine 0x0085
#define LineSeparator 0x2028
#define ParaSeparator 0x2029

CF_INLINE Boolean isALineSeparatorTypeCharacter(UniChar ch, Boolean includeLineEndings) {
    if (ch > CarriageReturn && ch < NextLine) return false;
    return (ch == NewLine || ch == CarriageReturn || ch == ParaSeparator || (includeLineEndings && (ch == NextLine || ch == LineSeparator))) ? true : false;
}

- (void)_getBlockStart:(NSUInteger *)startPtr end:(NSUInteger *)blockEndPtr contentsEnd:(NSUInteger *)contentsEndPtr forRange:(NSRange)range stopAtLineSeparators:(BOOL)stopOnLines
{
    NSUInteger len = [self length];
    unichar ch;

    if (range.location > len || range.length > len - range.location)
    {
        [NSException raise:NSRangeException format:@"specified range is out of bounds of string"];
        return;
    }


    if (startPtr)
    {
        NSUInteger start = 0;
        if (range.location > 0)
        {
            NSUInteger idx = range.location - 1;
            BOOL hitStart = NO;
            if (range.location < len &&
                [self characterAtIndex:range.location] == NewLine &&
                [self characterAtIndex:idx] == CarriageReturn)
            {
                if (idx == 0)
                {
                    hitStart = YES;
                }
                else
                {
                    idx--;
                }
            }
            while (!hitStart)
            {
                if (isALineSeparatorTypeCharacter([self characterAtIndex:idx], stopOnLines))
                {
                    start = idx + 1;
                    break;
                }
                if (idx == 0)
                {
                    start = 0;
                    break;
                }
                idx--;
            }
        }
        *startPtr = start;
    }

    if (blockEndPtr || contentsEndPtr)
    {
        NSUInteger endOfContents, lineSeparatorLength = 1;    /* 1 by default */

        NSUInteger idx = range.location + (range.length ? range.length - 1 : 0);

        if (idx >= len)
        {
            endOfContents = idx;
            lineSeparatorLength = 0;
        }
        else if ((ch = [self characterAtIndex:idx]) == NewLine)
        {
            endOfContents = idx;
            if ((idx > 0) && ([self characterAtIndex:idx - 1] == CarriageReturn))
            {
                lineSeparatorLength = 2;
                endOfContents--;
            }
        }
        else
        {
            while (true)
            {
                if (isALineSeparatorTypeCharacter(ch, stopOnLines))
                {
                    endOfContents = idx;
                    idx++;
                    if ((ch == CarriageReturn) && (idx < len) && ([self characterAtIndex:idx] == NewLine))
                    {
                        lineSeparatorLength = 2;
                    }
                    break;
                }
                idx++;
                if (idx >= len)
                {
                    endOfContents = len;
                    lineSeparatorLength = 0;
                    break;
                }
                ch = [self characterAtIndex:idx];
            }
        }
        if (contentsEndPtr) *contentsEndPtr = endOfContents;
        if (blockEndPtr) *blockEndPtr = endOfContents + lineSeparatorLength;
    }
}

- (void)getLineStart:(NSUInteger *)startPtr end:(NSUInteger *)lineEndPtr contentsEnd:(NSUInteger *)contentsEndPtr forRange:(NSRange)range
{
    [self _getBlockStart:startPtr end:lineEndPtr contentsEnd:contentsEndPtr forRange:range stopAtLineSeparators:YES];
}

- (NSRange)lineRangeForRange:(NSRange)range
{
    NSRange found = NSMakeRange(NSNotFound, 0);
    NSUInteger start = NSNotFound;
    NSUInteger end = NSNotFound;
    [self getLineStart:&start end:&end contentsEnd:NULL forRange:range];
    if (start != NSNotFound && end != NSNotFound)
    {
        found = NSMakeRange(start, end - start);
    }
    return found;
}

- (void)getParagraphStart:(NSUInteger *)startPtr end:(NSUInteger *)parEndPtr contentsEnd:(NSUInteger *)contentsEndPtr forRange:(NSRange)range
{
    [self _getBlockStart:startPtr end:parEndPtr contentsEnd:contentsEndPtr forRange:range stopAtLineSeparators:NO];
}

- (NSRange)paragraphRangeForRange:(NSRange)range
{
    NSRange found = NSMakeRange(NSNotFound, 0);
    NSUInteger start = NSNotFound;
    NSUInteger end = NSNotFound;
    [self getParagraphStart:&start end:&end contentsEnd:NULL forRange:range];
    if (start != NSNotFound && end != NSNotFound)
    {
        found = NSMakeRange(start, end - start);
    }
    return found;
}

- (NSStringEncoding)fastestEncoding
{
    return NSUnicodeStringEncoding;
}

- (NSStringEncoding)smallestEncoding
{
    if (![self canBeConvertedToEncoding:NSASCIIStringEncoding])
    {
        return __NSDefaultCStringEncoding();
    }
    else
    {
        return NSASCIIStringEncoding;
    }
}

- (BOOL)_encodingCantBeStoredInEightBitCFString
{
    // CoreFoundation asks this (via CFStrIsUnicode) before copying a string that isn't a CFString
    // into a mutable CFString: NO makes it use an eight-bit buffer, and CFStringGetBytes then stops
    // at the first character the eight-bit encoding can't hold. Anything outside ASCII needs Unicode
    // storage, since the default eight-bit encoding isn't necessarily Latin-1.
    NSUInteger length = [self length];
    unichar buffer[256];
    for (NSUInteger location = 0; location < length; location += sizeof(buffer) / sizeof(buffer[0]))
    {
        NSUInteger count = MIN(length - location, sizeof(buffer) / sizeof(buffer[0]));
        [self getCharacters:buffer range:NSMakeRange(location, count)];
        for (NSUInteger i = 0; i < count; i++)
        {
            if (buffer[i] > 0x7F)
            {
                return YES;
            }
        }
    }
    return NO;
}

/*!
 @note     Returns mutable
 */
- (NSData *)dataUsingEncoding:(NSStringEncoding)encoding allowLossyConversion:(BOOL)lossy
{
    NSUInteger length = [self length];
    CFStringEncoding enc = CFStringConvertNSStringEncodingToEncoding(encoding);
    CFIndex byteLength = 0;
    CFIndex converted = __CFStringEncodeByteStream((CFStringRef)self, 0, length, true, enc, lossy ? '?' : 0, NULL, 0, &byteLength);
    if (converted != length)
    {
        return nil;
    }

    NSMutableData *data = [[NSMutableData alloc] initWithLength:byteLength];
    converted = __CFStringEncodeByteStream((CFStringRef)self, 0, length, true, enc, lossy ? '?' : 0, [data mutableBytes], byteLength, NULL);
    if (converted != length)
    {
        [NSException raise:NSInternalInconsistencyException format:@"Unable to convert all of the characters expected"];
        return nil;
    }

    return [data autorelease];
}

/*!
 @note     Returns mutable
 */
- (NSData *)dataUsingEncoding:(NSStringEncoding)encoding
{
    return [self dataUsingEncoding:encoding allowLossyConversion:NO];
}

- (NSUInteger)lengthOfBytesUsingEncoding:(NSStringEncoding)encoding
{
    CFIndex len = [self length];
    CFIndex usedLen = 0;
    if (__CFStringEncodeByteStream((CFStringRef)self, 0, len, false, CFStringConvertNSStringEncodingToEncoding(encoding), 0, NULL, 0, &usedLen) == len)
    {
        return (NSUInteger)usedLen;
    }
    else
    {
        return 0;
    }
}

static const char* bytesInEncoding(NSString *string, BOOL externalRep, NSStringEncoding encoding, BOOL lossy, BOOL raiseOnError)
{
    NSUInteger byteLength = 0;
    NSStringEncodingConversionOptions options = NSStringEncodingConversionFailOnPartial;
    if (lossy)
    {
        options |= NSStringEncodingConversionAllowLossy;
    }
    if (externalRep)
    {
        options |= NSStringEncodingConversionExternalRepresentation;
    }
    NSUInteger stringLength = [string length];
    NSRange range = NSMakeRange(0, stringLength);
    
    const int stackBufferSize = 1000;
    // 6 corresponds to the largest multiplier in CFStringGetMaximumSizeForEncoding
    if (stringLength < stackBufferSize / 6)
    {
        char buffer[stackBufferSize];
        
        if ([string getBytes:buffer maxLength:sizeof(buffer) usedLength:&byteLength encoding:encoding options:options range:range remainingRange:NULL])
        {
            buffer[byteLength] = '\0';
            
            CFDataRef data = CFDataCreate(NULL, (const UInt8 *)buffer, byteLength+1);
            const char *bytes = (const char *)CFDataGetBytePtr(data);
            CFBridgingRelease(data);
            
            if (bytes)
            {
                return bytes;
            }
        }
    }
    
    if (![string getBytes:NULL maxLength:0 usedLength:&byteLength encoding:encoding options:options range:range remainingRange:NULL])
    {
        if (raiseOnError)
        {
            [NSException raise:NSCharacterConversionException format:@"Conversion to encoding %ld failed for string \"%@\"",
             (long)encoding, string];
        }
        return NULL;
    }
    
    NSUInteger usedLength = 0;
    NSMutableData *data = [NSMutableData dataWithLength:byteLength + 1];
    char *bytes = (char*)[data mutableBytes];
    [string getBytes:bytes maxLength:byteLength usedLength:&usedLength encoding:encoding options:options range:range remainingRange:NULL];
    if (usedLength != byteLength)
    {
        // Should never happen
        [NSException raise:NSInternalInconsistencyException format:@"Unable to convert all of the characters expected"];
        return NULL;
    }
    
    bytes[byteLength] = '\0';
    return [data bytes];
}

- (__strong const char *)cStringUsingEncoding:(NSStringEncoding)encoding NS_RETURNS_INNER_POINTER
{
    return bytesInEncoding(self, NO, encoding, NO, NO);
}

/*!
 @note     Returns mutable
 */
- (NSString *)stringByFoldingWithOptions:(NSStringCompareOptions)options locale:(NSLocale *)locale
{
    CFMutableStringRef str = CFStringCreateMutable(kCFAllocatorDefault, 0);
    CFStringReplaceAll(str, (CFStringRef)self);
    CFStringFold(str, (CFStringCompareFlags)options, (CFLocaleRef)locale);
    return [(NSString *)str autorelease];
}

/*!
 @note     Returns mutable
 */
- (NSString *)decomposedStringWithCanonicalMapping
{
    CFMutableStringRef str = CFStringCreateMutable(kCFAllocatorDefault, 0);
    CFStringReplaceAll(str, (CFStringRef)self);
    CFStringNormalize(str, kCFStringNormalizationFormD);
    return [(NSString *)str autorelease];
}

/*!
 @note     Returns mutable
 */
- (NSString *)precomposedStringWithCanonicalMapping
{
    CFMutableStringRef str = CFStringCreateMutable(kCFAllocatorDefault, 0);
    CFStringReplaceAll(str, (CFStringRef)self);
    CFStringNormalize(str, kCFStringNormalizationFormC);
    return [(NSString *)str autorelease];
}

/*!
 @note     Returns mutable
 */
- (NSString *)decomposedStringWithCompatibilityMapping
{
    CFMutableStringRef str = CFStringCreateMutable(kCFAllocatorDefault, 0);
    CFStringReplaceAll(str, (CFStringRef)self);
    CFStringNormalize(str, kCFStringNormalizationFormKD);
    return [(NSString *)str autorelease];
}

/*!
 @note     Returns mutable
 */
- (NSString *)precomposedStringWithCompatibilityMapping
{
    CFMutableStringRef str = CFStringCreateMutable(kCFAllocatorDefault, 0);
    CFStringReplaceAll(str, (CFStringRef)self);
    CFStringNormalize(str, kCFStringNormalizationFormKC);
    return [(NSString *)str autorelease];
}

- (NSString *)stringByReplacingOccurrencesOfString:(NSString *)target withString:(NSString *)replacement options:(NSStringCompareOptions)options range:(NSRange)searchRange
{
    if (target == nil || replacement == nil)
    {
        [NSException raise:NSInvalidArgumentException format:@"replacement cannot be nil"];
        return nil;
    }

    NSMutableString *str = [self mutableCopy];
    [str replaceOccurrencesOfString:target withString:replacement options:options range:searchRange];

    return [str autorelease];
}

- (NSString *)stringByReplacingOccurrencesOfString:(NSString *)target withString:(NSString *)replacement
{
    return [self stringByReplacingOccurrencesOfString:target withString:replacement options:0 range:NSMakeRange(0, [self length])];
}

- (NSString *)stringByReplacingCharactersInRange:(NSRange)range withString:(NSString *)replacement
{
    if (replacement == nil)
    {
        [NSException raise:NSInvalidArgumentException format:@"replacement cannot be nil"];
        return nil;
    }

    NSMutableString *str = [self mutableCopy];
    [str replaceCharactersInRange:range withString:replacement];

    return [str autorelease];
}

- (__strong const char *)UTF8String
{
    return bytesInEncoding(self, NO, NSUTF8StringEncoding, NO, YES);
}

- (const unichar*)_fastCharacterContents
{
    return NULL;
}

- (const char *)_fastCStringContents:(BOOL)unused
{
    return NULL;
}

- (BOOL)canBeConvertedToEncoding:(NSStringEncoding)encoding
{
    CFIndex len = [self length];
    return __CFStringEncodeByteStream((CFStringRef)self, 0, len, false, CFStringConvertNSStringEncodingToEncoding(encoding), 0, NULL, 0, NULL) == len;
}

- (BOOL)getCString:(char *)buffer maxLength:(NSUInteger)maxBufferCount encoding:(NSStringEncoding)encoding
{
    if (maxBufferCount > 0)
    {
        NSUInteger usedLength = 0;
        BOOL result = [self getBytes:buffer maxLength:maxBufferCount-1 usedLength:&usedLength encoding:encoding options:NSStringEncodingConversionFailOnPartial range:NSMakeRange(0, [self length]) remainingRange:NULL];
        buffer[usedLength] = '\0';
        return result;
    }
    else
    {
        return NO;
    }
}

- (BOOL)_getCString:(char *)buffer maxLength:(NSUInteger)maxBufferCount encoding:(CFStringEncoding)encoding
{
    return [self getCString:buffer maxLength:maxBufferCount + 1 encoding:CFStringConvertEncodingToNSStringEncoding(encoding)];
}

// The prefix is measured in composed character sequences, so a surrogate pair or a base letter with its combining
// marks is never split. Without NSLiteralSearch sequences are compared as canonically equivalent strings (a precomposed
// letter equals its decomposed form), and the prefix is returned as it is spelled in the receiver; with it the
// UTF-16 units have to be identical. NSCaseInsensitiveSearch and NSDiacriticInsensitiveSearch are honoured as in
// -compare:options:range:; other options are ignored. QUIRK: the documentation names only NSLiteralSearch and
// NSCaseInsensitiveSearch; NSDiacriticInsensitiveSearch and NSWidthInsensitiveSearch are also honoured, each
// independently of the case option (the previous implementation applied diacritic insensitivity only together with
// case insensitivity). Evidence tier: inference. Test: tests/nsstring-common-prefix.m
- (NSString *)commonPrefixWithString:(NSString *)str options:(NSStringCompareOptions)mask
{
    CFStringCompareFlags flags = _NSStringCanonicalCompareFlags(mask & (NSCaseInsensitiveSearch | NSDiacriticInsensitiveSearch | NSWidthInsensitiveSearch | NSLiteralSearch));
    NSUInteger length1 = [self length];
    NSUInteger length2 = [str length];
    NSUInteger i = 0;
    NSUInteger j = 0;
    while (i < length1 && j < length2)
    {
        NSRange r1 = [self rangeOfComposedCharacterSequenceAtIndex:i];
        NSRange r2 = [str rangeOfComposedCharacterSequenceAtIndex:j];
        NSString *s1 = [self substringWithRange:r1];
        NSString *s2 = [str substringWithRange:r2];
        if (CFStringCompareWithOptions((CFStringRef)s1, (CFStringRef)s2, CFRangeMake(0, [s1 length]), flags) != kCFCompareEqualTo)
        {
            break;
        }
        i = NSMaxRange(r1);
        j = NSMaxRange(r2);
    }
    return [self substringToIndex:i];
}


#if __BLOCKS__
// One item of -enumerateSubstringsInRange:options:usingBlock:, collected before the block runs so that Reverse is
// the same walk read backwards.
typedef struct
{
    NSRange substringRange;
    NSRange enclosingRange;
} _NSStringEnumerationItem;

static void _NSStringEnumerationAppend(NSMutableData *items, NSRange substringRange, NSRange enclosingRange)
{
    _NSStringEnumerationItem item = { substringRange, enclosingRange };
    [items appendBytes:&item length:sizeof(item)];
}

// Lines and paragraphs: substringRange is the contents without the terminator, enclosingRange includes it.
static void _NSStringEnumerationCollectBlocks(NSString *string, NSRange range, BOOL paragraphs, NSMutableData *items)
{
    NSUInteger end = NSMaxRange(range);
    NSUInteger i = range.location;
    while (i < end)
    {
        NSUInteger blockStart = 0;
        NSUInteger blockEnd = 0;
        NSUInteger contentsEnd = 0;
        NSRange probe = NSMakeRange(i, 0);
        if (paragraphs)
        {
            [string getParagraphStart:&blockStart end:&blockEnd contentsEnd:&contentsEnd forRange:probe];
        }
        else
        {
            [string getLineStart:&blockStart end:&blockEnd contentsEnd:&contentsEnd forRange:probe];
        }
        NSRange enclosing = NSIntersectionRange(NSMakeRange(blockStart, blockEnd - blockStart), range);
        NSRange contents = NSIntersectionRange(NSMakeRange(blockStart, contentsEnd - blockStart), range);
        if (contents.length == 0)
        {
            contents.location = enclosing.location;
        }
        _NSStringEnumerationAppend(items, contents, enclosing);
        i = blockEnd > i ? blockEnd : i + 1;
    }
}

// Composed character sequences (also used for caret positions and deletion clusters, which Darling does not
// distinguish): both ranges are the sequence.
static void _NSStringEnumerationCollectSequences(NSString *string, NSRange range, NSMutableData *items)
{
    NSUInteger end = NSMaxRange(range);
    NSUInteger i = range.location;
    while (i < end)
    {
        NSRange sequence = NSIntersectionRange([string rangeOfComposedCharacterSequenceAtIndex:i], range);
        if (sequence.length > 0)
        {
            _NSStringEnumerationAppend(items, sequence, sequence);
        }
        i = NSMaxRange(sequence) > i ? NSMaxRange(sequence) : i + 1;
    }
}

// Words and sentences: one CFStringTokenizer unit over a copy of the range, so every tokenizer implementation
// reports offsets relative to the copy. The enclosing ranges tile the enumerated range (macOS probe P42): each runs
// from its token to the start of the next token, or the end of the range for the last one, and the first one also
// takes the filler before it, starting at the range start.
static void _NSStringEnumerationCollectTokens(NSString *string, NSRange range, CFOptionFlags unit, BOOL localized, NSMutableData *items)
{
    if (range.length == 0)
    {
        return;
    }
    NSString *text = [string substringWithRange:range];
    // The pinned CFStringTokenizer uses CFLocaleCopyCurrent itself when given a NULL locale, so Localized changes
    // nothing today; it is passed explicitly so a tokenizer that treats NULL as locale-independent still honours it.
    CFLocaleRef locale = localized ? CFLocaleCopyCurrent() : NULL;
    CFStringTokenizerRef tokenizer = CFStringTokenizerCreate(kCFAllocatorDefault, (CFStringRef)text, CFRangeMake(0, [text length]), unit, locale);
    if (locale != NULL)
    {
        CFRelease(locale);
    }
    if (tokenizer == NULL)
    {
        [NSException raise:NSInternalInconsistencyException format:@"-enumerateSubstringsInRange:options:usingBlock: could not create a string tokenizer"];
        return;
    }

    NSUInteger textLength = [text length];
    NSUInteger first = [items length] / sizeof(_NSStringEnumerationItem);
    CFCharacterSetRef alphaNumeric = CFCharacterSetGetPredefined(kCFCharacterSetAlphaNumeric);
    while (kCFStringTokenizerTokenNone != CFStringTokenizerAdvanceToNextToken(tokenizer))
    {
        CFRange token = CFStringTokenizerGetCurrentTokenRange(tokenizer);
        if (token.location < 0 || token.length <= 0 || (NSUInteger)token.location >= textLength)
        {
            continue;
        }
        if ((NSUInteger)token.length > textLength - (NSUInteger)token.location)
        {
            token.length = textLength - token.location;
        }
        // The pinned tokenizer already skips non-word segments; this guards older tokenizer copies whose word unit
        // also yields the spaces and punctuation between words, which Apple's enumeration does not.
        if (unit == kCFStringTokenizerUnitWord && !CFStringFindCharacterFromSet((CFStringRef)text, alphaNumeric, token, 0, NULL))
        {
            continue;
        }
        NSRange tokenRange = NSMakeRange(range.location + token.location, token.length);
        _NSStringEnumerationAppend(items, tokenRange, tokenRange);
    }
    CFRelease(tokenizer);

    NSUInteger count = [items length] / sizeof(_NSStringEnumerationItem);
    _NSStringEnumerationItem *all = [items mutableBytes];
    for (NSUInteger n = first; n < count; n++)
    {
        NSUInteger enclosingStart = (n == first) ? range.location : all[n].substringRange.location;
        NSUInteger enclosingEnd = (n + 1 < count) ? all[n + 1].substringRange.location : NSMaxRange(range);
        all[n].enclosingRange = NSMakeRange(enclosingStart, enclosingEnd - enclosingStart);
    }
}

// The low byte of NSStringEnumerationOptions is the unit (an enumeration, not flags); the bits above it are flags.
// Documented by Apple, see NSString.h. NSStringEnumerationByCaretPositions (5) and ByDeletionClusters (6) enumerate
// composed character sequences here.
- (void)enumerateSubstringsInRange:(NSRange)range options:(NSStringEnumerationOptions)opts usingBlock:(void (^)(NSString *substring, NSRange substringRange, NSRange enclosingRange, BOOL *stop))block
{
    if (block == nil)
    {
        // macOS crashes on a nil block (probe P42); returning silently is more lenient.
        return;
    }
    if (!NSRangeCheckException(range, [self length]))
    {
        return;
    }

    NSMutableData *items = [NSMutableData data];
    switch (opts & 0xFF)
    {
        case NSStringEnumerationByLines:
            _NSStringEnumerationCollectBlocks(self, range, NO, items);
            break;
        case NSStringEnumerationByParagraphs:
            _NSStringEnumerationCollectBlocks(self, range, YES, items);
            break;
        case NSStringEnumerationByComposedCharacterSequences:
        case NSStringEnumerationByCaretPositions:
        case NSStringEnumerationByDeletionClusters:
            _NSStringEnumerationCollectSequences(self, range, items);
            break;
        case NSStringEnumerationByWords:
            _NSStringEnumerationCollectTokens(self, range, kCFStringTokenizerUnitWord, (opts & NSStringEnumerationLocalized) != 0, items);
            break;
        case NSStringEnumerationBySentences:
            _NSStringEnumerationCollectTokens(self, range, kCFStringTokenizerUnitSentence, (opts & NSStringEnumerationLocalized) != 0, items);
            break;
        default:
            [NSException raise:NSInvalidArgumentException format:@"-enumerateSubstringsInRange:options:usingBlock: unknown enumeration unit %lu", (unsigned long)(opts & 0xFF)];
            return;
    }

    NSUInteger count = [items length] / sizeof(_NSStringEnumerationItem);
    BOOL reverse = (opts & NSStringEnumerationReverse) != 0;
    BOOL needsSubstring = (opts & NSStringEnumerationSubstringNotRequired) == 0;
    BOOL stop = NO;
    for (NSUInteger n = 0; n < count && !stop; n++)
    {
        _NSStringEnumerationItem item = ((const _NSStringEnumerationItem *)[items bytes])[reverse ? count - 1 - n : n];
        NSString *substring = needsSubstring ? [self substringWithRange:item.substringRange] : nil;
        block(substring, item.substringRange, item.enclosingRange, &stop);
    }
}
#endif /* __BLOCKS__ */

#if __BLOCKS__
- (void)enumerateLinesUsingBlock:(void (^)(NSString *line, BOOL *stop))block
{
    [self enumerateSubstringsInRange:NSMakeRange(0, [self length]) options:NSStringEnumerationByLines usingBlock:^(NSString *substring, NSRange substringRange, NSRange enclosingRange, BOOL *stop) {
        block(substring, stop);
    }];
}
#endif /* __BLOCKS__ */

- (BOOL)writeToURL:(NSURL *)url atomically:(BOOL)useAuxiliaryFile encoding:(NSStringEncoding)enc error:(NSError **)error
{
    if (![url isFileURL])
    {
        if (error)
        {
            *error = [NSError errorWithDomain:NSCocoaErrorDomain code:NSFileWriteUnsupportedSchemeError
                                     userInfo:[NSDictionary dictionaryWithObjects:(id[]){ url } forKeys:(id[]){ NSURLErrorKey } count:1]];
        }
        return NO;
    }
    NSData *data = [self dataUsingEncoding:enc];
    if (data == nil)
    {
        if (error)
        {
            *error = [NSError errorWithDomain:NSCocoaErrorDomain code:NSFileWriteInapplicableStringEncodingError
                                     userInfo:[NSDictionary dictionaryWithObjects:(id[]){ [url path], [NSNumber numberWithUnsignedInteger:enc] } forKeys:(id[]){ NSFilePathErrorKey, NSStringEncodingErrorKey } count:2]];
        }
        return NO;
    }
    return [data writeToURL:url options:useAuxiliaryFile ? NSDataWritingAtomic : 0 error:error];
}

- (BOOL)writeToFile:(NSString *)path atomically:(BOOL)useAuxiliaryFile encoding:(NSStringEncoding)enc error:(NSError **)error
{
    return [self writeToURL:[NSURL fileURLWithPath:path] atomically:useAuxiliaryFile encoding:enc error:error];
}

// This is partially cribbed from CoreFoundation/CFStringScanner.c
static const unsigned char __NSNumberSet[16] = {
    0X00, // 0, 0, 0, 0, 0, 0, 0, 0, //  nul soh stx etx eot enq ack bel
    0X00, // 0, 0, 0, 0, 0, 0, 0, 0, //  bs  ht  nl  vt  np  cr  so  si
    0X00, // 0, 0, 0, 0, 0, 0, 0, 0, //  dle dc1 dc2 dc3 dc4 nak syn etb
    0X00, // 0, 0, 0, 0, 0, 0, 0, 0, //  can em  sub esc fs  gs  rs  us
    0X00, // 0, 0, 0, 0, 0, 0, 0, 0, //  sp   !   "   #   $   %   &   '
    0X68, // 0, 0, 0, 1, 0, 1, 1, 0, //  (   )   *   +   ,   -   .   /
    0xFF, // 1, 1, 1, 1, 1, 1, 1, 1, //  0   1   2   3   4   5   6   7
    0X03, // 1, 1, 0, 0, 0, 0, 0, 0, //  8   9   :   ;   <   =   >   ?
    0X20, // 0, 0, 0, 0, 0, 1, 0, 0, //  @   A   B   C   D   E   F   G
    0X00, // 0, 0, 0, 0, 0, 0, 0, 0, //  H   I   J   K   L   M   N   O
    0X00, // 0, 0, 0, 0, 0, 0, 0, 0, //  P   Q   R   S   T   U   V   W
    0X00, // 0, 0, 0, 0, 0, 0, 0, 0, //  X   Y   Z   [   \   ]   ^   _
    0X20, // 0, 0, 0, 0, 0, 1, 0, 0, //  `   a   b   c   d   e   f   g
    0X00, // 0, 0, 0, 0, 0, 0, 0, 0, //  h   i   j   k   l   m   n   o
    0X00, // 0, 0, 0, 0, 0, 0, 0, 0, //  p   q   r   s   t   u   v   w
    0X00, // 0, 0, 0, 0, 0, 0, 0, 0  //  x   y   z   {   |   }   ~  del
};

static NSCharacterSet *invertedWhitespaceSet = nil;
#define STACK_BUFFER_SIZE 256
#define ALLOC_CHUNK_SIZE 256
typedef enum {
    NSNumericLongValue,
    NSNumericLongLongValue,
    NSNumericFloatValue,
    NSNumericDoubleValue
} NSNumericValueType;

typedef union {
    long l;
    long long ll;
    float f;
    double d;
} NSNumericValue;

static BOOL _NSScanStringValue(NSString *self, NSNumericValueType type, NSNumericValue *resultValue)
{
    char localCharBuffer[STACK_BUFFER_SIZE];
    char *charPtr = localCharBuffer;
    char *endCharPtr = NULL;
    SInt32 numChars = 0;
    SInt32 capacity = STACK_BUFFER_SIZE;
    unichar ch;
    if (invertedWhitespaceSet == nil)
    {
        invertedWhitespaceSet = [[[NSCharacterSet whitespaceCharacterSet] invertedSet] retain];
    }

    NSRange found = [self rangeOfCharacterFromSet:invertedWhitespaceSet];
    if (found.location == NSNotFound)
    {
        // is this the correct fault case?
        return NO;
    }
    NSUInteger index = found.location;
    NSUInteger length = [self length];

    while (index < length && (ch = [self characterAtIndex:index]) < 127 && __NSNumberSet[ch >> 3] & (1 << (ch & 7)))
    {
        if (numChars >= capacity - 1)
        {
            capacity += ALLOC_CHUNK_SIZE;
            if (charPtr == localCharBuffer)
            {
                charPtr = (char *)malloc(capacity * sizeof(char));
                memmove(charPtr, localCharBuffer, numChars * sizeof(char));
            }
            else
            {
                charPtr = (char *)realloc(charPtr, capacity * sizeof(char));
            }
        }
        charPtr[numChars++] = (char)ch;
        index++;
    }
    charPtr[numChars++] = 0;
    if (type == NSNumericLongValue)
    {
        resultValue->l = strtol(charPtr, &endCharPtr, 10);
    }
    else if (type == NSNumericLongLongValue)
    {
        resultValue->ll = strtoll(charPtr, &endCharPtr, 10);
    }
    else if (type == NSNumericFloatValue)
    {
        resultValue->f = strtof(charPtr, &endCharPtr);
    }
    else if (type == NSNumericDoubleValue)
    {
        resultValue->d = strtod(charPtr, &endCharPtr);
    }
    if (charPtr != localCharBuffer)
    {
        free(charPtr);
    }
    return YES;
}

- (double)doubleValue
{
    NSNumericValue val;
    if (_NSScanStringValue(self, NSNumericDoubleValue, &val))
    {
        return val.d;
    }
    return 0.0;
}

- (float)floatValue
{
    NSNumericValue val;
    if (_NSScanStringValue(self, NSNumericFloatValue, &val))
    {
        return val.f;
    }
    return 0.0f;
}

- (int)intValue
{
    NSNumericValue val;
    if (_NSScanStringValue(self, NSNumericLongValue, &val))
    {
        return val.l;
    }
    return 0;
}

- (NSInteger)integerValue
{
    NSNumericValue val;
    if (_NSScanStringValue(self, NSNumericLongValue, &val))
    {
        return val.l;
    }
    return 0;
}

- (long long)longLongValue
{
    NSNumericValue val;
    if (_NSScanStringValue(self, NSNumericLongLongValue, &val))
    {
        return val.ll;
    }
    return 0LL;
}

// Undocumented method used by KVC when setting an NSUInteger property/ivar using an NSString.
- (unsigned int)unsignedIntValue
{
    // This seems unnecessary but is here for compatibility
    NSMutableString *trimmed = [self mutableCopy];
    CFStringTrimWhitespace ((CFMutableStringRef)trimmed);
    [trimmed autorelease];
    
    // intValue caps value on underflow & overflow whereas this function just truncates.
    return [trimmed longLongValue];
}

// Reads the receiver as the reference describes (https://developer.apple.com/documentation/foundation/nsstring/boolvalue):
// whitespace at the start is skipped, and the result is YES when the next character is one of Y, y, T, t or a digit 1
// to 9, whatever follows it; NO otherwise, including for a string that ends there. A sign and zeroes in front of a
// digit are skipped (the page says an optional sign followed by zeroes); once either was skipped only a digit 1 to 9
// can still give YES, a letter after them gives NO. The characters are read by index, so a short string cannot be read
// past its end.
// The public Foundation/NSString.h of the macOS 10.15 SDK says the initial characters skipped are those of the
// whitespace character set (not newlines), which is the set used here.
// Observed on macOS 26.7.3 and 10.14.4 (x86_64 and i386, identical): "-5" and "+5" are YES, "0Y", "00t", "-Y" and "+T"
// are NO, "01" is YES, and the whitespace character set is skipped (space, tab, no-break and other Unicode space
// separators) while a newline, carriage return, vertical tab and form feed are not.
// Test: tests/nsstring-bool-value.m
- (BOOL)boolValue
{
    NSUInteger length = [self length];
    NSUInteger index = 0;
    NSCharacterSet *whitespace = [NSCharacterSet whitespaceCharacterSet];
    while (index < length && [whitespace characterIsMember:[self characterAtIndex:index]])
        index++;
    NSUInteger start = index;
    if (index < length && ([self characterAtIndex:index] == '-' || [self characterAtIndex:index] == '+'))
        index++;
    while (index < length && [self characterAtIndex:index] == '0')
        index++;
    if (index == length)
        return NO;
    switch ([self characterAtIndex:index])
    {
        case 'Y': case 'y': case 'T': case 't':
            return index == start;
        case '1': case '2': case '3': case '4': case '5': case '6': case '7': case '8': case '9':
            return YES;
        default:
            return NO;
    }
}

- (BOOL)containsString:(NSString *)string
{
    NSRange range = [self rangeOfString: string];
    return range.location != NSNotFound;
}

- (BOOL)localizedCaseInsensitiveContainsString:(NSString *)string
{
    if ([string length] == 0)
    {
        return NO;
    }
    NSRange range = [self rangeOfString:string options:NSCaseInsensitiveSearch range:NSMakeRange(0, [self length]) locale:[NSLocale currentLocale]];
    return range.location != NSNotFound;
}

- (NSRange)localizedStandardRangeOfString:(NSString *)string
{
    if ([string length] == 0)
    {
        return NSMakeRange(NSNotFound, 0);
    }
    // Case and diacritic insensitive, using the user's locale
    NSRange range = [self rangeOfString:string options:NSCaseInsensitiveSearch|NSDiacriticInsensitiveSearch range:NSMakeRange(0, [self length]) locale:[NSLocale currentLocale]];
    if (range.location == NSNotFound)
    {
        return range;
    }
    // Do not end in the middle of a composed character sequence
    NSRange sequence = [self rangeOfComposedCharacterSequencesForRange:range];
    return sequence;
}

- (BOOL)localizedStandardContainsString:(NSString *)string
{
    return [self localizedStandardRangeOfString:string].location != NSNotFound;
}

- (NSString *)localizedUppercaseString
{
    return [self uppercaseStringWithLocale:[NSLocale currentLocale]];
}

- (NSString *)localizedLowercaseString
{
    return [self lowercaseStringWithLocale:[NSLocale currentLocale]];
}

- (NSString *)localizedCapitalizedString
{
    return [self capitalizedStringWithLocale:[NSLocale currentLocale]];
}

@end

@implementation NSMutableString (NSMutableStringExtensionMethods)

+ (id)stringWithCapacity:(NSUInteger)capacity
{
    return [[[self alloc] initWithCapacity:capacity] autorelease];
}

- (void)insertString:(NSString *)str atIndex:(NSUInteger)loc
{
    [self replaceCharactersInRange:NSMakeRange(loc, 0) withString:str];
}

- (void)deleteCharactersInRange:(NSRange)range
{
    [self replaceCharactersInRange:range withString:@""];
}

- (void)appendString:(NSString *)str
{
    [self replaceCharactersInRange:NSMakeRange([self length], 0) withString:str];
}

- (void)appendFormat:(NSString *)format, ...
{
    va_list args;
    va_start(args, format);
    NSString *str = [[NSString alloc] initWithFormat:format locale:nil arguments:args];
    va_end(args);
    [self replaceCharactersInRange:NSMakeRange([self length], 0) withString:str];
    [str release];
}

- (void)setString:(NSString *)str
{
    [self replaceCharactersInRange:NSMakeRange(0, [self length]) withString:str];
}

- (void)appendCharacters:(const unichar *)characters length:(NSUInteger)length
{
    NSString *str = [[NSString alloc] initWithCharacters:characters length:length];
    [self appendString:str];
    [str release];
}

/* What CoreFoundation calls for a mutable string that isn't its own, so that its functions work on every subclass. The
 * changes go through -replaceCharactersInRange:withString:, which a subclass has to implement. */

- (void)_cfAppendCString:(const unsigned char *)cString length:(NSInteger)length
{
    // only ASCII arrives here
    NSString *str = [[NSString alloc] initWithBytes:cString length:length encoding:NSASCIIStringEncoding];
    [self appendString:str];
    [str release];
}

/* CoreFoundation's own string with the same characters. */
- (CFMutableStringRef)_newCFMutableString
{
    NSUInteger length = [self length];
    unichar *characters = malloc((length > 0 ? length : 1) * sizeof(unichar));
    [self getCharacters:characters range:NSMakeRange(0, length)];
    CFMutableStringRef copy = CFStringCreateMutable(kCFAllocatorDefault, 0);
    CFStringAppendCharacters(copy, characters, length);
    free(characters);
    return copy;
}

- (void)_takeCFMutableString:(CFMutableStringRef)changed
{
    [self setString:(NSString *)changed];
    CFRelease(changed);
}

- (void)_cfLowercase:(const void *)locale
{
    CFMutableStringRef copy = [self _newCFMutableString];
    CFStringLowercase(copy, (CFLocaleRef)locale);
    [self _takeCFMutableString:copy];
}

- (void)_cfUppercase:(const void *)locale
{
    CFMutableStringRef copy = [self _newCFMutableString];
    CFStringUppercase(copy, (CFLocaleRef)locale);
    [self _takeCFMutableString:copy];
}

- (void)_cfCapitalize:(const void *)locale
{
    CFMutableStringRef copy = [self _newCFMutableString];
    CFStringCapitalize(copy, (CFLocaleRef)locale);
    [self _takeCFMutableString:copy];
}

- (void)_cfNormalize:(CFStringNormalizationForm)form
{
    CFMutableStringRef copy = [self _newCFMutableString];
    CFStringNormalize(copy, form);
    [self _takeCFMutableString:copy];
}

/* Cuts the ends only: what stays keeps its place in an attributed string. */
- (void)_cutToLength:(NSUInteger)kept from:(NSUInteger)start
{
    NSUInteger length = [self length];
    if (start + kept < length)
    {
        [self deleteCharactersInRange:NSMakeRange(start + kept, length - start - kept)];
    }
    if (start > 0)
    {
        [self deleteCharactersInRange:NSMakeRange(0, start)];
    }
}

- (void)_cfTrimWS
{
    NSCharacterSet *white = [NSCharacterSet whitespaceAndNewlineCharacterSet];
    NSUInteger start = 0, end = [self length];
    while (end > 0 && [white characterIsMember:[self characterAtIndex:end - 1]])
    {
        end--;
    }
    while (start < end && [white characterIsMember:[self characterAtIndex:start]])
    {
        start++;
    }
    [self _cutToLength:end - start from:start];
}

- (void)_cfTrim:(CFStringRef)trimmed
{
    CFMutableStringRef copy = [self _newCFMutableString];
    CFIndex length = CFStringGetLength(copy), cut = CFStringGetLength(trimmed), start = 0;
    CFRange found;
    if (cut > 0)
    {
        while (CFStringFindWithOptions(copy, trimmed, CFRangeMake(start, length - start), kCFCompareAnchored, &found))
        {
            start = found.location + found.length;
        }
        while (CFStringFindWithOptions(copy, trimmed, CFRangeMake(start, length - start), kCFCompareAnchored | kCFCompareBackwards, &found))
        {
            length = found.location;
        }
    }
    CFRelease(copy);
    [self _cutToLength:length - start from:start];
}

- (void)_cfPad:(CFStringRef)pad length:(uint32_t)length padIndex:(uint32_t)index
{
    NSUInteger old = [self length];
    if (length <= old)
    {
        [self deleteCharactersInRange:NSMakeRange(length, old - length)];
        return;
    }
    CFMutableStringRef added = CFStringCreateMutable(kCFAllocatorDefault, 0);
    CFStringPad(added, pad, length - old, index);
    [self appendString:(NSString *)added];
    CFRelease(added);
}

- (id)initWithCapacity:(NSUInteger)capacity
{
    NSRequestConcreteImplementation();
    [self release];
    return nil;
}

- (NSUInteger)replaceOccurrencesOfString:(NSString *)target withString:(NSString *)replacement options:(NSStringCompareOptions)options range:(NSRange)searchRange
{
    NSUInteger length = [self length];
    if (target == nil || replacement == nil)
    {
        [NSException raise:NSInvalidArgumentException format:@"nil target or replacement"];
        return 0;
    }
    if (searchRange.location > length || NSMaxRange(searchRange) > length)
    {
        [NSException raise:NSRangeException format:@"specified range is out of bounds of string"];
    }

    if ((options & NSRegularExpressionSearch) != 0)
    {
        return [self _replaceOccurrencesOfRegularExpressionPattern:target withTemplate:replacement options:options range:searchRange];
    }
    else
    {
        CFArrayRef found = CFStringCreateArrayWithFindResults(kCFAllocatorDefault, (CFStringRef)self, (CFStringRef)target, CFRangeMake(searchRange.location, searchRange.length), _NSStringCanonicalCompareFlags(options));
        // each replacement moves the occurrences after it by the difference of the lengths; a canonically
        // equivalent occurrence need not be as long as the target. Backwards results start with the last one,
        // so nothing still to be replaced has moved.
        NSInteger offset = 0;
        NSUInteger count = found != NULL ? CFArrayGetCount(found) : 0;
        for (CFIndex idx = 0; idx < count; idx++)
        {
            CFRange *range = (CFRange *)CFArrayGetValueAtIndex(found, idx);
            [self replaceCharactersInRange:NSMakeRange(range->location + offset, range->length) withString:replacement];
            if ((options & NSBackwardsSearch) == 0)
            {
                offset += (NSInteger)[replacement length] - (NSInteger)range->length;
            }
        }
        if (found != NULL)
        {
            CFRelease(found);
        }
        return count;
    }
}

@end

@implementation NSString (NSExtendedStringPropertyListParsing)

- (id)propertyList
{
    CFStringRef err = NULL;
    CFTypeRef plist = _CFPropertyListCreateFromXMLString(kCFAllocatorDefault, (CFStringRef)self, 0, &err, true, NULL);
    if (plist == NULL)
    {
        NSData *data = [self dataUsingEncoding:NSUTF8StringEncoding allowLossyConversion:NO];
        if (data != NULL)
        {
            plist = CFPropertyListCreateFromXMLData(kCFAllocatorDefault, (CFDataRef)data, 0, &err);
        }

        if (plist == NULL)
        {
            [NSException raise:NSParseErrorException format:@"unable to parse string into plist"];
            return nil;
        }
    }

    return [(id)plist autorelease];
}

- (NSDictionary *)propertyListFromStringsFileFormat
{
    id plist = [self propertyList];
    if (![plist isNSDictionary__])
    {
        return nil;
    }
    return plist;
}

@end

@implementation NSString (NSStringDeprecated)

+ (id)stringWithContentsOfFile:(NSString *)path
{
    return [[[self alloc] initWithContentsOfFile:path] autorelease];
}

+ (id)stringWithContentsOfURL:(NSURL *)url
{
    return [[[self alloc] initWithContentsOfURL:url] autorelease];
}

+ (id)stringWithCString:(const char *)bytes length:(NSUInteger)length
{
    return [[[self alloc] initWithCString:bytes length:length] autorelease];
}

+ (id)stringWithCString:(const char *)bytes
{
    return [[[self alloc] initWithCString:bytes] autorelease];
}

- (void)getCString:(char *)bytes
{
    NSUInteger len = [self length];
    NSUInteger maxLength = (NSUInteger)bytes ^ -1;
    if (maxLength > NSMaximumStringLength)
    {
        maxLength = NSMaximumStringLength;
    }
    [self getCString:bytes maxLength:maxLength range:NSMakeRange(0, len) remainingRange:NULL];
}

- (void)getCString:(char *)bytes maxLength:(NSUInteger)maxLength
{
    NSUInteger len = [self length];
    [self getCString:bytes maxLength:maxLength range:NSMakeRange(0, len) remainingRange:NULL];
}

- (void)getCString:(char *)bytes maxLength:(NSUInteger)maxLength range:(NSRange)aRange remainingRange:(NSRangePointer)leftoverRange
{
    NSUInteger filledLength = 0;
    if (![self getBytes:bytes maxLength:maxLength filledLength:&filledLength encoding:__NSDefaultCStringEncoding() allowLossyConversion:NO range:aRange remainingRange:leftoverRange])
    {
        [NSException raise:NSCharacterConversionException format:@"Could not covert \"%@\" to default C-string encoding", self];
        return;
    }
    
    // bytes buffer is expected to be at least maxLength + 1 bytes long.
    bytes[filledLength] = '\0';
}

- (void)getCharacters:(unichar *)buffer
{
    [self getCharacters:buffer range:NSMakeRange(0, [self length])];
}

- (BOOL)getBytes:(void *)buffer maxLength:(NSUInteger)maxBufferCount filledLength:(NSUInteger *)filledLength encoding:(NSStringEncoding)encoding allowLossyConversion:(BOOL)lossy range:(NSRange)range remainingRange:(NSRangePointer)leftover
{
    NSStringEncodingConversionOptions options = NSStringEncodingConversionExternalRepresentation | NSStringEncodingConversionFailOnPartial;
    if (lossy)
    {
        options |= NSStringEncodingConversionAllowLossy;
    }
    return [self getBytes:buffer maxLength:maxBufferCount usedLength:filledLength encoding:encoding options:options range:range remainingRange:leftover];
}

- (BOOL)getBytes:(void *)buffer maxLength:(NSUInteger)maxBufferCount usedLength:(NSUInteger *)usedBufferCount encoding:(NSStringEncoding)encoding options:(NSStringEncodingConversionOptions)options range:(NSRange)range remainingRange:(NSRangePointer)leftover
{
    if ([self length] == 0)
    {
        // Special case for empty string. Always succeeeds but won't read null,
        // but for non-empty strings will read past end of string!
        if (usedBufferCount)
        {
            *usedBufferCount = 0;
        }
        
        if (leftover)
        {
            *leftover = range;
        }
        
        return YES;
    }
    
    CFIndex used;
    uint8_t lossByte = (options & NSStringEncodingConversionAllowLossy) ? '?' : 0;
    Boolean externalRep = (options & NSStringEncodingConversionExternalRepresentation) != 0;
    CFIndex numCharsProcessed = __CFStringEncodeByteStream((CFStringRef)self, range.location, range.length, externalRep, CFStringConvertNSStringEncodingToEncoding(encoding), lossByte, buffer, maxBufferCount, &used);
    
    if (usedBufferCount != NULL)
    {
        *usedBufferCount = used;
    }

    if (leftover != NULL)
    {
        leftover->location = range.location + numCharsProcessed;
        leftover->length = range.length - numCharsProcessed;
    }
    
    if (options & NSStringEncodingConversionFailOnPartial)
    {
        return numCharsProcessed == range.length;
    }
    else
    {
        return numCharsProcessed > 0;
    }
}

- (const char *)cString
{
    return bytesInEncoding(self, YES, __NSDefaultCStringEncoding(), NO, YES);
}

- (const char *)lossyCString
{
    return bytesInEncoding(self, NO, __NSDefaultCStringEncoding(), YES, YES);
}

- (NSUInteger)cStringLength
{
    return [self lengthOfBytesUsingEncoding:__NSDefaultCStringEncoding()];
}

- (NSString *)stringByAddingPercentEncodingWithAllowedCharacters:(NSCharacterSet *)allowed
{
    if (!allowed)
        return nil;

    NSData *utf8 = [self dataUsingEncoding:NSUTF8StringEncoding allowLossyConversion:NO];
    if (!utf8)
        return nil;
    const unsigned char *bytes = [utf8 bytes];
    NSMutableString *result = [NSMutableString stringWithCapacity:[utf8 length]];
    for (NSUInteger i = 0; i < [utf8 length]; ++i)
    {
        // Only ASCII members of the allowed set may pass through. Processing
        // UTF-8 bytes keeps an allowed base character independent of combining
        // marks, and percent-encodes every byte of non-ASCII scalars.
        if (bytes[i] < 128 && [allowed characterIsMember:bytes[i]])
            [result appendFormat:@"%C", (unichar)bytes[i]];
        else
            [result appendFormat:@"%%%02X", (unsigned)bytes[i]];
    }
    return result;
}

- (NSString *) stringByRemovingPercentEncoding
{
    return [self stringByReplacingPercentEscapesUsingEncoding: NSUTF8StringEncoding];
}

- (NSString *)stringByAddingPercentEscapesUsingEncoding:(NSStringEncoding)enc
{
    CFStringEncoding cfEnc = CFStringConvertNSStringEncodingToEncoding(enc);
    NSString *escapedStr = (NSString *)CFURLCreateStringByAddingPercentEscapes(NULL, (CFStringRef)self, NULL, NULL, cfEnc);
    return [escapedStr autorelease];
}

- (NSString *)stringByReplacingPercentEscapesUsingEncoding:(NSStringEncoding)enc
{
    CFStringEncoding cfEnc = CFStringConvertNSStringEncodingToEncoding(enc);
    NSString *escapedStr = (NSString *)CFURLCreateStringByReplacingPercentEscapesUsingEncoding(NULL, (CFStringRef)self, (CFStringRef)@"", cfEnc);
    return [escapedStr autorelease];
}

- (BOOL)writeToFile:(NSString *)path atomically:(BOOL)atomically
{
    return [self writeToFile:path atomically:atomically encoding:__NSDefaultCStringEncoding() error:NULL];
}

- (BOOL)writeToURL:(NSURL *)url atomically:(BOOL)atomically
{
    return [self writeToURL:url atomically:atomically encoding:__NSDefaultCStringEncoding() error:NULL];
}


- (id)initWithContentsOfFile:(NSString *)path
{
    NSData *data = [[NSData alloc] initWithContentsOfMappedFile:path];
    self = [self _initWithDataOfUnknownEncoding:data];
    [data release];
    return self;
}

- (id)initWithContentsOfURL:(NSURL *)url
{
    NSData *data = [[NSData alloc] initWithContentsOfURL:url];
    self = [self _initWithDataOfUnknownEncoding:data];
    [data release];
    return self;
}

@end

@implementation NSString (NSStringPortCoding)

- (id) replacementObjectForPortCoder: (NSPortCoder *) portCoder {
    // Note: this is overriden for NSMutableString using NSMutableStringProxy.
    return self;
}

@end

@implementation NSSimpleCString

+ (id)allocWithZone:(NSZone *)zone
{
    return NSAllocateObject(self, 0, NSDefaultMallocZone());
}

- (id)initWithCStringNoCopy:(char *)cString length:(NSUInteger)length
{
    // super skipped purposefully
    bytes = cString;
    numBytes = length;
    return self;
}

- (void)dealloc
{
    if (bytes != NULL)
    {
        free(bytes);
    }
    [super dealloc];
}

- (NSUInteger)length
{
    return numBytes;
}

- (const char *)UTF8String
{
    return bytes;
}

- (const char *)_fastCStringContents:(BOOL)getContents
{
    if (getContents)
    {
        return NULL;
    }
    else
    {
        return bytes;
    }
}

- (unichar)characterAtIndex:(NSUInteger)index
{
    return bytes[index];
}
@end

@implementation NSConstantString

- (id)copyWithZone:(NSZone *)zone
{
    return self;
}

- (id)copy
{
    return self;
}

- (id)retain
{
    return self;
}

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wobjc-missing-super-calls"

- (void)dealloc
{

}

#pragma clang diagnostic pop

- (id)autorelease
{
    return self;
}

- (BOOL)_isDeallocating
{
    return NO;
}

- (BOOL)_tryRetain
{
    return YES;
}

@end


@implementation NSString (StringsFormat)
- (NSString *)quotedStringRepresentation
{
    const NSUInteger len = [self length];
    unichar* buf = (unichar*) malloc((len+1) * sizeof(unichar));
    unichar* out = (unichar*) malloc((len*6+3) * sizeof(unichar));
    NSUInteger outPos = 0;

    out[outPos++] = '"';

    [self getCharacters: buf range: NSMakeRange(0, len)];

    for (NSUInteger inPos = 0; inPos < len; inPos++)
    {
        const unichar c = buf[inPos];
        if (c == '"')
        {
            out[outPos++] = '\\';
            out[outPos++] = '"';
        }
        else if (c == '\\' || (c >= 0x07 && c <= 0x0c))
        {
            // The escapes macOS writes (checked on macOS 26.7.3 and 10.14.4): backslash, bell, backspace, tab, newline,
            // vertical tab and form feed. Other ASCII characters, including carriage return, are copied.
            static const char escaped[] = "abtnvf";
            out[outPos++] = '\\';
            out[outPos++] = (c == '\\') ? '\\' : escaped[c - 0x07];
        }
        else if (c < 0x80)
        {
            out[outPos++] = c;
        }
        else
        {
            static const char hex[] = "0123456789abcdef";

            out[outPos++] = '\\';
            out[outPos++] = 'U';

            out[outPos++] = hex[(c >> 12) & 0xf];
            out[outPos++] = hex[(c >> 8) & 0xf];
            out[outPos++] = hex[(c >> 4) & 0xf];
            out[outPos++] = hex[c & 0xf];
        }
    }
    out[outPos++] = '"';

    free(buf);
    return [[[NSString alloc] initWithCharactersNoCopy:out length:outPos freeWhenDone:YES] autorelease];
}
@end

// The NSStringTransform* identifiers are CoreFoundation symbols (aliases of kCFStringTransform*).

@implementation NSString (NSStringTransform)

- (NSString *)stringByApplyingTransform:(NSStringTransform)transform reverse:(BOOL)reverse
{
    NSMutableString *result = [[self mutableCopy] autorelease];
    if (!CFStringTransform((CFMutableStringRef)result, NULL, (CFStringRef)transform, reverse))
    {
        return nil;
    }
    return [[result copy] autorelease];
}

@end

@implementation NSMutableString (NSMutableStringTransform)

#if __BLOCKS__
- (BOOL)applyTransform:(NSStringTransform)transform reverse:(BOOL)reverse range:(NSRange)range updatedRange:(NSRangePointer)resultingRange
{
    CFRange cfRange = CFRangeMake(range.location, range.length);
    BOOL ok = CFStringTransform((CFMutableStringRef)self, &cfRange, (CFStringRef)transform, reverse);
    if (ok && resultingRange)
    {
        *resultingRange = NSMakeRange(cfRange.location, cfRange.length);
    }
    return ok;
}

@end

// Contents deallocator for the no-copy initializers that take a block: when the
// string is done with its buffer, the block is called with it and the length.
typedef struct {
    void *block;
    NSUInteger length;
    BOOL isCharacters;
} NSStringBlockDeallocatorInfo;

#if __BLOCKS__
static void NSStringBlockDeallocate(void *ptr, void *info)
{
    NSStringBlockDeallocatorInfo *details = info;
    if (details->isCharacters)
    {
        ((void (^)(unichar *, NSUInteger))details->block)(ptr, details->length);
    }
    else
    {
        ((void (^)(void *, NSUInteger))details->block)(ptr, details->length);
    }
    Block_release(details->block);
    free(details);
}
#endif /* __BLOCKS__ */
#endif /* __BLOCKS__ */

#if __BLOCKS__
static CFAllocatorRef NSStringCreateBlockDeallocator(id block, NSUInteger length, BOOL isCharacters)
{
    NSStringBlockDeallocatorInfo *details = malloc(sizeof(*details));
    details->block = Block_copy(block);
    details->length = length;
    details->isCharacters = isCharacters;
    CFAllocatorContext context = {0, details, NULL, NULL, NULL, NULL, NULL, NSStringBlockDeallocate, NULL};
    return CFAllocatorCreate(kCFAllocatorDefault, &context);
}
#endif /* __BLOCKS__ */

@implementation NSString (NSStringDeallocatorInit)

#if __BLOCKS__
- (instancetype)initWithCharactersNoCopy:(unichar *)chars length:(NSUInteger)len deallocator:(void (^)(unichar *, NSUInteger))deallocator
{
    CFAllocatorRef contents = deallocator ? NSStringCreateBlockDeallocator(deallocator, len, YES) : kCFAllocatorNull;
    CFStringRef string = CFStringCreateWithCharactersNoCopy(kCFAllocatorDefault, chars, len, contents);
    if (deallocator)
    {
        CFRelease(contents);
    }
    return (id)string;
}
#endif /* __BLOCKS__ */

#if __BLOCKS__
- (instancetype)initWithBytesNoCopy:(void *)bytes length:(NSUInteger)len encoding:(NSStringEncoding)encoding deallocator:(void (^)(void *, NSUInteger))deallocator
{
    CFAllocatorRef contents = deallocator ? NSStringCreateBlockDeallocator(deallocator, len, NO) : kCFAllocatorNull;
    CFStringRef string = CFStringCreateWithBytesNoCopy(kCFAllocatorDefault, bytes, len, CFStringConvertNSStringEncodingToEncoding(encoding), true, contents);
    if (deallocator)
    {
        CFRelease(contents);
    }
    return (id)string;
}
#endif /* __BLOCKS__ */

@end
