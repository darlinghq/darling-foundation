// SPDX-License-Identifier: GPL-3.0-or-later
#ifndef NSPROCESSINFO_HOST_MOCK_H
#define NSPROCESSINFO_HOST_MOCK_H

#include <stddef.h>
#include <stdint.h>
#include <stdlib.h>
#include <stdio.h>
#include <string.h>
#include <strings.h>
#include <pthread.h>

typedef signed char BOOL;
typedef unsigned long NSUInteger;
typedef long NSInteger;
typedef double NSTimeInterval;
typedef void *NSZone;
typedef const void *CFTypeRef;
typedef const void *CFAllocatorRef;
typedef const struct __CFString *CFStringRef;
typedef struct __CFUUID *CFUUIDRef;
typedef unsigned long NSStringEncoding;

#define YES ((BOOL)1)
#define NO ((BOOL)0)
#define TRUE 1
#define FALSE 0
#define nil ((void *)0)
#define Nil ((Class)0)
#define kCFAllocatorDefault ((CFAllocatorRef)NULL)
#define kCFStringEncodingASCII 0x0600U
#define NSUTF8StringEncoding 4
#define NSISOLatin1StringEncoding 5
#define KERN_SUCCESS 0
#define NSEC_PER_SEC 1000000000ULL
#define MAXHOSTNAMELEN 256

enum {
    NSWindowsNTOperatingSystem = 1,
    NSWindows95OperatingSystem,
    NSSolarisOperatingSystem,
    NSHPUXOperatingSystem,
    NSMACHOperatingSystem,
    NSSunOSOperatingSystem,
    NSOSF1OperatingSystem,
    NSAndroidOperatingSystem
};

typedef enum : NSInteger {
    NSProcessInfoThermalStateNominal = 0
} NSProcessInfoThermalState;

typedef struct {
    NSInteger majorVersion;
    NSInteger minorVersion;
    NSInteger patchVersion;
} NSOperatingSystemVersion;

typedef uint64_t NSActivityOptions;

typedef struct {
    uint32_t numer;
    uint32_t denom;
} mach_timebase_info_data_t;

struct utsname {
    char sysname[65];
    char version[65];
};

#define FOUNDATION_EXPORT
#define SINGLETON_RR() \
_Pragma("clang diagnostic push") \
_Pragma("clang diagnostic ignored \"-Wobjc-missing-super-calls\"") \
- (void)dealloc {} \
_Pragma("clang diagnostic pop") \
- (NSUInteger)retainCount { return (NSUInteger)-1; } \
- (oneway void)release {} \
- (id)retain { return self; } \
- (id)autorelease { return self; }

#if DARLING_NO_LIBDISPATCH
typedef volatile int32_t __CFOnceToken;
#define CF_ONCE_BEGIN(tok) if (__atomic_compare_exchange_n(&(tok), &(int32_t){0}, 1, 0, __ATOMIC_ACQ_REL, __ATOMIC_RELAXED)) {
#define CF_ONCE_END(tok) __atomic_store_n(&(tok), 2, __ATOMIC_RELEASE); } else { while (__atomic_load_n(&(tok), __ATOMIC_ACQUIRE) != 2) {} }
#else
typedef long __CFOnceToken;
static inline void mock_dispatch_once(long *tok, void (^blk)(void)) {
    if (!*tok) { *tok = 1; blk(); }
}
#define CF_ONCE_BEGIN(tok) mock_dispatch_once(&(tok), ^{
#define CF_ONCE_END(tok) })
#endif

extern id class_createInstance(Class cls, size_t extraBytes);
extern id object_dispose(id obj);
extern Class class_getSuperclass(Class cls);

@protocol NSObject
@end

@interface NSObject <NSObject> {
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
- (void)dealloc;
- (Class)class;
- (BOOL)isKindOfClass:(Class)cls;
- (BOOL)isEqual:(id)other;
- (NSUInteger)hash;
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
- (id)initWithUTF8String:(const char *)s;
- (id)initWithBytes:(const void *)bytes length:(NSUInteger)len encoding:(NSStringEncoding)enc;
- (id)initWithCString:(const char *)s encoding:(NSStringEncoding)enc;
- (NSUInteger)length;
- (const char *)UTF8String;
- (NSString *)lastPathComponent;
- (BOOL)isEqualToString:(NSString *)other;
- (NSInteger)integerValue;
- (NSArray *)componentsSeparatedByString:(NSString *)sep;
- (id)copyWithZone:(NSZone *)zone;
@end

@interface NSMutableString : NSString
- (void)setString:(NSString *)s;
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
- (NSString *)lastPathComponent;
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
- (id)copyWithZone:(NSZone *)zone;
@end

@interface NSMutableArray : NSArray {
@public
    NSUInteger _cap;
}
- (void)addObject:(id)obj;
@end

@interface NSDictionary : NSObject {
@public
    id *_keys;
    id *_vals;
    NSUInteger _count;
    NSUInteger _cap;
}
+ (id)dictionary;
- (id)initWithObjects:(NSArray *)objs forKeys:(NSArray *)keys;
- (id)objectForKey:(id)key;
- (NSUInteger)count;
- (id)copyWithZone:(NSZone *)zone;
@end

@interface NSMutableDictionary : NSDictionary
- (void)setObject:(id)obj forKey:(id)key;
@end

@interface NSProcessInfo : NSObject {
@public
    NSDictionary *environment;
    NSArray *arguments;
    NSString *hostName;
    NSString *name;
    NSInteger automaticTerminationOptOutCounter;
}
+ (NSProcessInfo *)processInfo;
- (NSDictionary *)environment;
- (NSArray *)arguments;
- (NSString *)hostName;
- (NSString *)processName;
- (void)setProcessName:(NSString *)newName;
- (int)processIdentifier;
- (NSString *)globallyUniqueString;
- (NSUInteger)operatingSystem;
- (NSString *)operatingSystemName;
- (NSString *)operatingSystemVersionString;
- (NSUInteger)processorCount;
- (NSUInteger)activeProcessorCount;
- (unsigned long long)physicalMemory;
- (NSTimeInterval)systemUptime;
- (NSOperatingSystemVersion)operatingSystemVersion;
- (BOOL)isOperatingSystemAtLeastVersion:(NSOperatingSystemVersion)version;
- (BOOL)isLowPowerModeEnabled;
- (NSProcessInfoThermalState)thermalState;
@end

static inline void NSLog(NSString *fmt, ...) { (void)fmt; }
static inline int mock_getpid(void) { return 4242; }
#define getpid mock_getpid
#define gethostname mock_gethostname
#define uname mock_uname
#define sysctlbyname mock_sysctlbyname
#define mach_timebase_info mock_mach_timebase_info
#define mach_absolute_time mock_mach_absolute_time
#define _NSGetArgv mock_NSGetArgv
#define _NSGetEnviron mock_NSGetEnviron
#define strndup mock_strndup

static int mock_gethostname(char *name, size_t len);
static int mock_uname(struct utsname *n);
static int mock_sysctlbyname(const char *name, void *oldp, size_t *oldlenp, void *newp, size_t newlen);
static int mock_mach_timebase_info(mach_timebase_info_data_t *info);
static unsigned long long mock_mach_absolute_time(void);
static char ***mock_NSGetArgv(void);
static char ***mock_NSGetEnviron(void);
static char *mock_strndup(const char *s, size_t n);
static CFUUIDRef CFUUIDCreate(CFAllocatorRef alloc);
static CFStringRef CFUUIDCreateString(CFAllocatorRef alloc, CFUUIDRef uuid);
static int CFStringGetCString(CFStringRef str, char *buf, long bufSize, unsigned long enc);
static void CFRelease(CFTypeRef cf);
static void *_CFCopySystemVersionDictionary(void);

#endif
