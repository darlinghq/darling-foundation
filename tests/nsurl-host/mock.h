// SPDX-License-Identifier: GPL-3.0-or-later
#ifndef NSURL_HOST_MOCK_H
#define NSURL_HOST_MOCK_H

#include <stddef.h>
#include <stdint.h>
#include <stdlib.h>
#include <stdio.h>
#include <string.h>
#include <stdarg.h>

typedef signed char BOOL;
typedef unsigned char Boolean;
typedef unsigned char UInt8;
typedef int32_t SInt32;
typedef unsigned long NSUInteger;
typedef long NSInteger;
typedef long CFIndex;
typedef unsigned long CFTypeID;
typedef unsigned long CFStringEncoding;
typedef unsigned long NSStringEncoding;
typedef void *NSZone;
typedef const void *CFTypeRef;
typedef const void *CFAllocatorRef;
typedef const struct __CFString *CFStringRef;
typedef const struct __CFArray *CFArrayRef;
typedef const struct __CFDictionary *CFDictionaryRef;
typedef const struct __CFData *CFDataRef;
typedef struct __CFURL *CFURLRef;
typedef const struct __CFNumber *CFNumberRef;

#define YES ((BOOL)1)
#define NO ((BOOL)0)
#define true ((Boolean)1)
#define false ((Boolean)0)
#define nil ((void *)0)
#define Nil ((Class)0)
#define NSNotFound ((NSUInteger)-1)
#define kCFAllocatorDefault ((CFAllocatorRef)NULL)
#define kCFURLPOSIXPathStyle 0
#define kCFStringEncodingUTF8 0x08000100U
#define NSUTF8StringEncoding 4
#define kCFURLComponentDecompositionRFC1808 2
#define kCFNumberIntType 9
#define CFSTR(s) ((CFStringRef)@s)
#define out
#define NS_RETURNS_INNER_POINTER

extern id class_createInstance(Class cls, size_t extraBytes);
extern id object_dispose(id obj);
extern Class class_getSuperclass(Class cls);
extern Class object_getClass(id obj);

typedef struct _NSRange { NSUInteger location; NSUInteger length; } NSRange;
static inline NSRange NSMakeRange(NSUInteger loc, NSUInteger len) { NSRange r = { loc, len }; return r; }

typedef struct {
    CFStringRef scheme;
    CFStringRef user;
    CFStringRef password;
    CFStringRef host;
    CFIndex port;
    CFArrayRef pathComponents;
    CFStringRef parameterString;
    CFStringRef query;
    CFStringRef fragment;
    CFURLRef baseURL;
} CFURLComponentsRFC1808;

#define SINGLETON_RR() \
_Pragma("clang diagnostic push") \
_Pragma("clang diagnostic ignored \"-Wobjc-missing-super-calls\"") \
- (void)dealloc {} \
_Pragma("clang diagnostic pop") \
- (NSUInteger)retainCount { return (NSUInteger)-1; } \
- (oneway void)release {} \
- (id)retain { return self; } \
- (id)autorelease { return self; }

#define OBJC_PROTOCOL_IMPL_PUSH
#define OBJC_PROTOCOL_IMPL_POP

#if DARLING_NO_LIBDISPATCH
typedef volatile int32_t __CFOnceToken;
#define CF_ONCE_BEGIN(tok) if (!__atomic_exchange_n(&(tok), 1, __ATOMIC_ACQ_REL)) {
#define CF_ONCE_END(tok) }
#else
typedef long __CFOnceToken;
#define CF_ONCE_BEGIN(tok) if (!(tok)) { (tok) = 1;
#define CF_ONCE_END(tok) }
#endif

@interface NSObject {
@public
    Class isa;
    int _rc;
}
+ (id)alloc;
+ (id)allocWithZone:(NSZone *)zone;
+ (id)new;
+ (Class)class;
- (id)init;
- (id)retain;
- (oneway void)release;
- (id)autorelease;
- (NSUInteger)retainCount;
- (void)dealloc;
- (Class)class;
- (BOOL)isKindOfClass:(Class)cls;
- (BOOL)isEqual:(id)other;
- (NSUInteger)hash;
- (BOOL)_isDeallocating;
- (BOOL)_tryRetain;
- (id)copy;
- (id)copyWithZone:(NSZone *)zone;
@end

@class NSArray;

@interface NSString : NSObject {
@public
    char *_buf;
    NSUInteger _len;
}
+ (id)stringWithUTF8String:(const char *)s;
+ (id)stringWithFormat:(NSString *)fmt, ...;
- (id)initWithUTF8String:(const char *)s;
- (NSUInteger)length;
- (const char *)UTF8String;
- (BOOL)isAbsolutePath;
- (BOOL)hasSuffix:(NSString *)suffix;
- (NSString *)stringByStandardizingPath;
- (NSString *)stringByResolvingSymlinksInPath;
- (NSString *)stringByAppendingPathComponent:(NSString *)s;
- (NSString *)stringByAddingPercentEscapesUsingEncoding:(NSStringEncoding)enc;
- (NSArray *)pathComponents;
- (NSString *)lastPathComponent;
- (NSString *)pathExtension;
- (NSString *)componentsJoinedByString:(NSString *)sep;
- (BOOL)isEqualToString:(NSString *)other;
- (id)copyWithZone:(NSZone *)zone;
@end

@interface MockConstString {
    Class isa;
    const char *_bytes;
    unsigned int _len;
}
- (Class)class;
- (BOOL)isKindOfClass:(Class)cls;
- (id)retain;
- (oneway void)release;
- (id)autorelease;
- (id)copy;
- (id)copyWithZone:(NSZone *)zone;
- (NSUInteger)length;
- (const char *)UTF8String;
- (BOOL)isAbsolutePath;
- (BOOL)hasSuffix:(NSString *)suffix;
- (NSString *)stringByStandardizingPath;
- (NSString *)stringByResolvingSymlinksInPath;
- (NSString *)stringByAppendingPathComponent:(NSString *)s;
- (NSString *)stringByAddingPercentEscapesUsingEncoding:(NSStringEncoding)enc;
- (BOOL)isEqual:(id)other;
- (BOOL)isEqualToString:(NSString *)other;
- (NSUInteger)hash;
@end

@interface NSArray : NSObject {
@public
    id *_items;
    NSUInteger _count;
}
- (NSUInteger)count;
- (id)objectAtIndex:(NSUInteger)idx;
- (id)lastObject;
- (NSUInteger)indexOfObject:(id)obj;
- (NSString *)componentsJoinedByString:(NSString *)sep;
@end

@interface NSMutableArray : NSArray {
@public
    NSUInteger _cap;
}
- (id)initWithCapacity:(NSUInteger)cap;
- (void)addObject:(id)obj;
- (void)removeLastObject;
- (void)removeObjectAtIndex:(NSUInteger)idx;
@end

@interface NSData : NSObject {
@public
    void *_bytes;
    NSUInteger _len;
    int _freeOnDealloc;
}
+ (id)dataWithBytesNoCopy:(void *)bytes length:(NSUInteger)len;
+ (id)dataWithBytes:(const void *)bytes length:(NSUInteger)len;
- (const void *)bytes;
- (NSUInteger)length;
@end

@interface NSNumber : NSObject {
@public
    int _val;
}
+ (id)numberWithBool:(BOOL)b;
- (BOOL)boolValue;
@end

@interface NSError : NSObject
@end

@interface NSException : NSObject {
@public
    NSString *_name;
}
+ (void)raise:(NSString *)name format:(NSString *)fmt, ...;
- (NSString *)name;
@end

@interface NSCoder : NSObject
- (BOOL)allowsKeyedCoding;
- (id)decodeObjectOfClass:(Class)cls forKey:(NSString *)key;
- (void)encodeObject:(id)obj forKey:(NSString *)key;
- (void)decodeValueOfObjCType:(const char *)type at:(void *)data;
- (void)encodeValueOfObjCType:(const char *)type at:(const void *)data;
- (id)decodeObject;
- (void)encodeObject:(id)obj;
@end

@interface NSFileManager : NSObject
+ (id)defaultManager;
- (BOOL)fileExistsAtPath:(NSString *)path isDirectory:(BOOL *)isDir;
@end

@interface NSURL : NSObject {
@public
    NSString *_urlString;
    NSURL *_baseURL;
    void *_clients;
    void *_reserved;
}
- (BOOL)isFileReferenceURL;
- (NSURL *)filePathURL;
- (BOOL)getResourceValue:(out id *)value forKey:(NSString *)key error:(out NSError **)error;
@end

@interface NSURL (NSURL)
- (id)_initWithOwnedCFURL:(CFURLRef)url;
- (id)initFileURLWithPath:(NSString *)path isDirectory:(BOOL)isDir;
- (id)initFileURLWithPath:(NSString *)path;
- (id)initFileURLWithPath:(NSString *)path isDirectory:(BOOL)isDir relativeToURL:(NSURL *)baseURL;
- (id)initFileURLWithPath:(NSString *)path relativeToURL:(NSURL *)baseURL;
- (id)initFileURLWithFileSystemRepresentation:(const char *)path isDirectory:(BOOL)isDir relativeToURL:(NSURL *)baseURL;
+ (id)fileURLWithPath:(NSString *)path isDirectory:(BOOL)isDir;
+ (id)fileURLWithPath:(NSString *)path;
+ (id)URLWithString:(NSString *)str relativeToURL:(NSURL *)url;
+ (id)URLWithString:(NSString *)str;
+ (id)URLWithDataRepresentation:(NSData *)data relativeToURL:(NSURL *)url;
+ (id)absoluteURLWithDataRepresentation:(NSData *)data relativeToURL:(NSURL *)url;
- (BOOL)isFileURL;
- (NSString *)path;
- (NSURL *)absoluteURL;
- (NSString *)absoluteString;
- (id)standardizedURL;
- (id)initWithCoder:(NSCoder *)coder;
- (void)encodeWithCoder:(NSCoder *)coder;
- (id)initWithScheme:(NSString *)scheme host:(NSString *)host path:(NSString *)path;
- (id)initWithString:(NSString *)string;
- (id)initWithString:(NSString *)string relativeToURL:(NSURL *)url;
- (id)initWithDataRepresentation:(NSData *)data relativeToURL:(NSURL *)url;
- (id)initAbsoluteURLWithDataRepresentation:(NSData *)data relativeToURL:(NSURL *)url;
- (id)_initWithDataRepresentation:(NSData *)data relativeToURL:(NSURL *)url absolute:(BOOL)absolute;
- (void)_freeClients;
- (CFDictionaryRef)_clientsCreatingIfNecessary:(BOOL)create;
- (CFURLRef)_cfurl;
- (NSURL *)baseURL;
- (NSString *)relativeString;
- (NSString *)scheme;
- (NSString *)resourceSpecifier;
- (NSData *)dataRepresentation;
@end

@interface NSURL (NSURLPathUtilities)
- (NSURL *)URLByAppendingPathComponent:(NSString *)pathComponent;
- (NSURL *)URLByAppendingPathComponent:(NSString *)pathComponent isDirectory:(BOOL)isDirectory;
- (NSURL *)URLByDeletingLastPathComponent;
- (NSURL *)URLByAppendingPathExtension:(NSString *)pathExtension;
- (NSURL *)URLByDeletingPathExtension;
- (NSURL *)URLByStandardizingPath;
- (NSURL *)URLByResolvingSymlinksInPath;
- (BOOL)getFileSystemRepresentation:(char *)buffer maxLength:(NSUInteger)maxBufferLength;
- (const char *)fileSystemRepresentation NS_RETURNS_INNER_POINTER;
@end

@interface NSURLQueryItem : NSObject {
@public
    NSString *_name;
    NSString *_value;
}
+ (instancetype)queryItemWithName:(NSString *)name value:(NSString *)value;
- (instancetype)initWithName:(NSString *)name value:(NSString *)value;
- (NSString *)name;
- (NSString *)value;
@end

extern NSString * const NSInvalidArgumentException;
extern NSString * const NSMallocException;
extern NSString * const NSURLIsDirectoryKey;

#include "mock_cf.h"

#endif
