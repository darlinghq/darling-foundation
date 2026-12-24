/* SPDX-License-Identifier: GPL-3.0-or-later */
/* Minimal host ObjC mock header for testing real src/NSBundle.m. */
#ifndef NSBUNDLE_PERF_HOST_MOCK_H
#define NSBUNDLE_PERF_HOST_MOCK_H

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

typedef signed char BOOL;
typedef unsigned char Boolean;
typedef uint32_t UInt32;
#define YES ((BOOL)1)
#define NO ((BOOL)0)
#define true 1
#define false 0
#define nil ((void *)0)
#define Nil ((Class)0)
typedef uintptr_t NSUInteger;
typedef intptr_t NSInteger;
typedef void NSZone;
typedef long NSComparisonResult;
#define NSOrderedSame ((NSComparisonResult)0)
typedef long __CFOnceToken;
#define CF_ONCE_BEGIN(t) if (!(t)) { (t) = 1;
#define CF_ONCE_END(t) }
#define NS_AUTORELEASEPOOL_BEGIN {
#define NS_AUTORELEASEPOOL_END }
#define RELEASE_LOG(...) ((void)0)
#define RTLD_LAZY 1
#define RTLD_NOLOAD 2
#define kCFAllocatorDefault NULL

typedef const void *CFTypeRef;
typedef const void *CFStringRef;
typedef const void *CFURLRef;
typedef const void *CFDictionaryRef;
typedef void *CFMutableDictionaryRef;
typedef const void *CFArrayRef;
typedef const void *CFErrorRef;
@class MockCFBundleObj;
typedef MockCFBundleObj *CFBundleRef;

typedef enum {
    NSBundleIsLoadedFlag = 0x01,
    NSBundleIsRegisteredFlag = 0x02,
} NSBundleFlags;

extern id class_createInstance(Class cls, size_t extra);
extern void object_dispose(id obj);
static inline Class object_getClass(id obj) { return obj ? *(Class *)(void *)obj : Nil; }
extern BOOL class_respondsToSelector(Class cls, SEL sel);
extern Class objc_lookUpClass(const char *name);

typedef struct { const void *a; } CFDictionaryValueCallBacks;
static const CFDictionaryValueCallBacks kCFTypeDictionaryValueCallBacks = { NULL };

static long g_symlink_resolves = 0, g_cfbundle_creates = 0;
static long g_cfurl_live = 0, g_cferror_live = 0, g_cferror_autoreleased = 0;
static long g_dead_messages = 0, g_notifs_posted = 0, g_last_loaded_classes = 0;
static long g_fail_load = 0, g_fail_preflight = 0, g_exec_in_process = 0;
static long g_return_null_urls = 0, g_return_null_bundle = 0;
static long g_class_names_count = 0, g_return_null_class_names = 0;
static UInt32 g_package_type = 'FMWK';
static const char *g_custom_image = NULL;
static const char *g_last_dlopen_path = NULL;
static const char *g_mock_dev_region = "en";
static id g_dev_region_obj = nil;
static long g_dev_region_rc_start = 0;
static long g_dlopen_returns_handle = 0;
static const char *g_mock_principal_name = NULL;
static const char *g_mock_first_class_name = NULL;
static const char *g_mock_bundle_id = NULL;
static const char *g_mock_exec_path = NULL;
static const char *g_mock_canonical_path = NULL;

static void reset_counters(void) {
    g_symlink_resolves = 0; g_cfbundle_creates = 0;
    g_cfurl_live = 0; g_cferror_live = 0; g_cferror_autoreleased = 0;
    g_dead_messages = 0; g_notifs_posted = 0; g_last_loaded_classes = 0;
    g_fail_load = 0; g_fail_preflight = 0; g_exec_in_process = 0;
    g_return_null_urls = 0; g_return_null_bundle = 0;
    g_class_names_count = 0; g_return_null_class_names = 0;
    g_package_type = 'FMWK'; g_dlopen_returns_handle = 0;
    g_mock_principal_name = NULL; g_mock_first_class_name = NULL;
    g_mock_bundle_id = NULL; g_mock_exec_path = NULL; g_mock_canonical_path = NULL;
}

typedef struct { unsigned long state; id *itemsPtr; unsigned long *mutationsPtr; unsigned long extra[5]; } NSFastEnumerationState;

@interface NSObject {
@public
    Class isa;
    int _rc;
    int _isCFURL;
    int _isCFError;
    int _isDevRegion;
    int _autoreleaseCount;
}
+ (id)alloc; + (id)allocWithZone:(NSZone *)z; + (Class)class;
- (id)init; - (id)retain; - (oneway void)release; - (id)autorelease; - (void)dealloc;
- (BOOL)isEqual:(id)other; - (NSUInteger)hash;
- (id)self;
- (id)copy;
- (id)description;
@end

@class NSBundle;
@interface NSObject (MockUnrec)
- (void)doesNotRecognizeSelector:(SEL)cmd;
@end
@interface NSObject (MockBundleHook)
+ (NSBundle *)bundleForClass;
@end

@interface NSString : NSObject { @public char *_utf8; }
+ (NSString *)stringWithUTF8String:(const char *)s;
- (NSString *)stringByResolvingSymlinksInPath;
- (NSString *)stringByDeletingLastPathComponent;
- (NSString *)lastPathComponent;
- (NSString *)pathExtension;
- (NSString *)stringByAppendingFormat:(NSString *)fmt, ...;
- (NSComparisonResult)compare:(NSString *)other;
- (NSComparisonResult)caseInsensitiveCompare:(NSString *)other;
- (NSString *)stringByAppendingPathComponent:(NSString *)comp;
- (BOOL)isEqualToString:(NSString *)other;
- (NSUInteger)length;
- (const char *)UTF8String;
- (const char *)fileSystemRepresentation;
@end

@interface NSException : NSObject { @public NSString *_name; }
+ (void)raise:(NSString *)name format:(NSString *)format, ...;
- (NSString *)name;
@end

@interface MockConstString { Class isa; const char *c_string; unsigned int c_len; }
- (id)retain; - (oneway void)release; - (id)autorelease;
- (NSString *)stringByResolvingSymlinksInPath;
- (NSString *)stringByDeletingLastPathComponent;
- (NSString *)lastPathComponent;
- (NSString *)pathExtension;
- (NSComparisonResult)compare:(NSString *)other;
- (NSComparisonResult)caseInsensitiveCompare:(NSString *)other;
- (NSString *)stringByAppendingPathComponent:(NSString *)comp;
- (BOOL)isEqualToString:(NSString *)other;
- (BOOL)isEqual:(id)other;
- (NSUInteger)hash;
- (NSUInteger)length;
- (const char *)UTF8String;
- (const char *)fileSystemRepresentation;
@end

@interface NSURL : NSObject { @public NSString *_path; int _nonFile; }
- (id)initFileURLWithPath:(NSString *)path isDirectory:(BOOL)isDir;
- (BOOL)isFileURL;
- (NSString *)path;
- (NSURL *)URLByDeletingLastPathComponent;
- (NSURL *)URLByAppendingPathComponent:(NSString *)c isDirectory:(BOOL)isDir;
@end

@interface NSArray : NSObject { @public id *_items; NSUInteger _count; }
- (NSUInteger)count;
- (id)objectAtIndex:(NSUInteger)i;
- (NSUInteger)countByEnumeratingWithState:(NSFastEnumerationState *)state objects:(id __unsafe_unretained [])buf count:(NSUInteger)len;
@end

@interface NSMutableArray : NSArray { @public NSUInteger _cap; }
+ (NSMutableArray *)array;
+ (NSMutableArray *)arrayWithCapacity:(NSUInteger)cap;
- (void)addObject:(id)o;
@end

@interface NSDictionary : NSObject { @public id *_keys; id *_vals; NSUInteger _count; NSUInteger _cap; }
+ (NSDictionary *)dictionaryWithObject:(id)v forKey:(id)k;
- (id)objectForKey:(id)k;
- (NSArray *)allKeys;
- (NSArray *)allValues;
- (NSUInteger)count;
@end

@interface NSMutableDictionary<KeyType, ObjectType> : NSDictionary
+ (id)new;
- (void)setObject:(id)v forKey:(id)k;
- (void)setObject:(id)v forKeyedSubscript:(id)k;
- (void)removeObjectForKey:(id)k;
@end

@interface NSError : NSObject
@end

@interface NSFileManager : NSObject
+ (NSFileManager *)defaultManager;
- (NSString *)stringWithFileSystemRepresentation:(const char *)s length:(NSUInteger)len;
- (NSArray *)contentsOfDirectoryAtPath:(NSString *)p error:(NSError **)e;
@end

@interface NSNotificationCenter : NSObject
+ (NSNotificationCenter *)defaultCenter;
- (void)postNotificationName:(NSString *)name object:(id)obj userInfo:(NSDictionary *)info;
@end

@interface NSBundle : NSObject {
    NSBundleFlags _flags;
    CFBundleRef _cfBundle;
    Class _principalClass;
}
+ (NSBundle *)mainBundle;
+ (NSBundle *)bundleWithPath:(NSString *)path;
+ (NSBundle *)bundleWithURL:(NSURL *)url;
+ (NSBundle *)bundleForClass:(Class)aClass;
+ (NSBundle *)bundleWithIdentifier:(NSString *)identifier;
+ (NSArray *)allBundles;
+ (NSArray *)allFrameworks;
- (id)initWithPath:(NSString *)path;
- (id)initWithURL:(NSURL *)url;
- (NSString *)bundlePath;
- (NSString *)executablePath;
- (NSString *)pathForAuxiliaryExecutable:(NSString *)executableName;
- (NSString *)privateFrameworksPath;
- (NSString *)sharedFrameworksPath;
- (NSString *)sharedSupportPath;
- (NSString *)builtInPlugInsPath;
- (NSString *)bundleIdentifier;
- (NSDictionary *)infoDictionary;
- (BOOL)load;
- (BOOL)isLoaded;
- (BOOL)preflightAndReturnError:(NSError **)error;
- (BOOL)loadAndReturnError:(NSError **)error;
- (Class)principalClass;
- (NSString *)developmentLocalization;
- (void)_addToGlobalTables;
- (void)_removeFromGlobalTables;
- (void)_postDidLoadNotification;
- (const char **)_copyExecutableClassNames:(unsigned int *)classCount;
- (void)_setIsLoaded:(BOOL)isLoaded;
- (void)_setIsRegistered:(BOOL)isRegistered;
- (BOOL)_isRegistered;
@end

@interface MockCFBundleObj : NSObject {
@public
    NSString *_path;
    NSString *_execPath;
    NSString *_id;
    int _loaded;
    int _failLoad;
    int _failPreflight;
    int _nullURLs;
    UInt32 _pkgType;
    NSString *_principalName;
    NSString *_devRegion;
}
@end

static inline CFTypeRef CFRetain(CFTypeRef p) { return p ? (CFTypeRef)[(id)p retain] : NULL; }
static inline void CFRelease(CFTypeRef p) { if (p) [(id)p release]; }
static inline CFBundleRef CFBundleGetMainBundle(void);
static inline CFBundleRef CFBundleCreate(void *alloc, CFURLRef url);
static inline CFBundleRef CFBundleGetBundleWithIdentifier(CFStringRef ident);
static inline CFURLRef CFBundleCopyBundleURL(CFBundleRef b);
static inline CFURLRef CFBundleCopyExecutableURL(CFBundleRef b);
static inline CFURLRef CFBundleCopyAuxiliaryExecutableURL(CFBundleRef b, CFStringRef name);
static inline CFURLRef CFBundleCopyPrivateFrameworksURL(CFBundleRef b);
static inline CFURLRef CFBundleCopySharedFrameworksURL(CFBundleRef b);
static inline CFURLRef CFBundleCopySharedSupportURL(CFBundleRef b);
static inline CFURLRef CFBundleCopyBuiltInPlugInsURL(CFBundleRef b);
static inline CFURLRef CFBundleCopyResourcesDirectoryURL(CFBundleRef b);
static inline CFURLRef CFBundleCopyResourceURL(CFBundleRef b, CFStringRef n, CFStringRef e, CFStringRef s);
static inline CFURLRef CFBundleCopyResourceURLForLocalization(CFBundleRef b, CFStringRef n, CFStringRef e, CFStringRef s, CFStringRef l);
static inline CFArrayRef CFBundleCopyResourceURLsOfTypeForLocalization(CFBundleRef b, CFStringRef e, CFStringRef s, CFStringRef l);
static inline CFDictionaryRef CFBundleGetInfoDictionary(CFBundleRef b);
static inline CFDictionaryRef CFBundleGetLocalInfoDictionary(CFBundleRef b);
static inline CFStringRef CFBundleCopyLocalizedString(CFBundleRef b, CFStringRef k, CFStringRef v, CFStringRef t);
static inline CFDictionaryRef CFBundleCopyLocalizedStringTableForLocalization(CFBundleRef b, CFStringRef t, CFStringRef l);
static inline CFTypeRef CFBundleGetValueForInfoDictionaryKey(CFBundleRef b, CFStringRef k);
static inline Boolean CFBundlePreflightExecutable(CFBundleRef b, CFErrorRef *err);
static inline Boolean CFBundleIsExecutableLoaded(CFBundleRef b);
static inline Boolean CFBundleLoadExecutableAndReturnError(CFBundleRef b, CFErrorRef *err);
static inline void CFBundleGetPackageInfo(CFBundleRef b, UInt32 *type, UInt32 *creator);
static inline CFArrayRef CFBundleCopyBundleLocalizations(CFBundleRef b);
static inline CFArrayRef CFBundleCopyPreferredLocalizationsFromArray(CFArrayRef a);
static inline CFStringRef CFBundleGetDevelopmentRegion(CFBundleRef b);
static inline CFArrayRef CFBundleCopyExecutableArchitectures(CFBundleRef b);
static inline CFMutableDictionaryRef CFDictionaryCreateMutable(void *alloc, long cap, const void *kcb, const void *vcb);
static inline const void *CFDictionaryGetValue(CFDictionaryRef d, const void *k);
static inline void CFDictionarySetValue(CFMutableDictionaryRef d, const void *k, const void *v);
static inline const char *class_getImageName(Class cls);
static inline const char **objc_copyImageNames(unsigned int *count);
static inline const char **objc_copyClassNamesForImage(const char *image, unsigned int *count);
static inline void *dlopen(const char *path, int mode);
static inline int dlclose(void *h);
static inline Class NSClassFromString(NSString *name);

#define NSInvalidArgumentException @"NSInvalidArgumentException"
#include "mock-impl.inc"

#endif
