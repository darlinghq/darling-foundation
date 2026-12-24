#ifndef NSUUID_HOST_MOCK_H
#define NSUUID_HOST_MOCK_H

#include <limits.h>
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <strings.h>

typedef signed char BOOL;
#define YES ((BOOL)1)
#define NO ((BOOL)0)
#define nil ((void *)0)
#define Nil ((Class)0)
typedef long NSInteger;
typedef unsigned long NSUInteger;
typedef unsigned short unichar;
typedef unsigned long CFTypeID;
typedef unsigned long CFHashCode;
typedef uint8_t uuid_t[16];
typedef void NSZone;
typedef const void *CFAllocatorRef;
typedef const void *CFStringRef;
typedef const void *CFTypeRef;
typedef struct { NSUInteger location; NSUInteger length; } NSRange;
static inline NSRange NSMakeRange(NSUInteger l, NSUInteger n) { NSRange r = { l, n }; return r; }
typedef struct {
    uint8_t byte0, byte1, byte2, byte3, byte4, byte5, byte6, byte7;
    uint8_t byte8, byte9, byte10, byte11, byte12, byte13, byte14, byte15;
} CFUUIDBytes;
typedef struct MockCFUUID *CFUUIDRef;
#define kCFAllocatorDefault NULL
#define FOUNDATION_INSTANCETYPE id

extern Class class_getSuperclass(Class cls);
extern Class objc_getClass(const char *name);
extern Class objc_lookUpClass(const char *name);
extern id class_createInstance(Class cls, size_t extraBytes);
extern id object_dispose(id obj);
extern const char *object_getClassName(id obj);

static int g_cfuuid_live = 0;
static int g_obj_live = 0;
static int g_fail_cfuuid_create = 0;
static int g_cfuuid_from_string_calls = 0;
static int g_lookup_class_calls = 0;
static int g_intern_cfuuid = 0;
static int g_cfrelease_null = 0;

static inline void NSRequestConcreteImplementation(void) {}

struct MockCFUUID {
    int32_t rc;
    CFUUIDBytes bytes;
};

static CFUUIDRef g_intern_cfuuid_slot = NULL;

static inline Class mock_object_getClass(id obj) {
    return obj ? ((struct { Class isa; } *)obj)->isa : Nil;
}
static inline Class mock_lookup_class(const char *name) {
    g_lookup_class_calls++;
    return objc_getClass(name);
}
static inline int uuid_compare(const uuid_t a, const uuid_t b) { return memcmp(a, b, 16); }
static inline CFTypeID CFUUIDGetTypeID(void) { return 77; }
static inline CFUUIDBytes CFUUIDGetUUIDBytes(CFUUIDRef u) {
    if (u == NULL) { fprintf(stderr, "ABORT: CFUUIDGetUUIDBytes(NULL)\n"); abort(); }
    return u->bytes;
}
static inline CFUUIDRef make_cfuuid(const uint8_t b[16]) {
    if (g_fail_cfuuid_create) return NULL;
    CFUUIDRef u = (CFUUIDRef)calloc(1, sizeof(*u));
    u->rc = 1;
    memcpy(&u->bytes, b, 16);
    g_cfuuid_live++;
    return u;
}
static inline CFUUIDRef CFUUIDCreate(CFAllocatorRef a) {
    (void)a;
    static uint8_t seq = 1;
    uint8_t b[16] = { 0 };
    b[15] = seq++;
    return make_cfuuid(b);
}
static inline CFUUIDRef CFUUIDCreateWithBytes(CFAllocatorRef a,
    uint8_t b0, uint8_t b1, uint8_t b2, uint8_t b3, uint8_t b4, uint8_t b5, uint8_t b6, uint8_t b7,
    uint8_t b8, uint8_t b9, uint8_t b10, uint8_t b11, uint8_t b12, uint8_t b13, uint8_t b14, uint8_t b15) {
    (void)a;
    uint8_t b[16] = { b0, b1, b2, b3, b4, b5, b6, b7, b8, b9, b10, b11, b12, b13, b14, b15 };
    if (g_intern_cfuuid && g_intern_cfuuid_slot != NULL && memcmp(&g_intern_cfuuid_slot->bytes, b, 16) == 0) {
        g_intern_cfuuid_slot->rc++;
        return g_intern_cfuuid_slot;
    }
    CFUUIDRef u = make_cfuuid(b);
    if (g_intern_cfuuid && u != NULL) g_intern_cfuuid_slot = u;
    return u;
}
static inline CFUUIDRef CFUUIDCreateFromString(CFAllocatorRef a, CFStringRef s) {
    (void)a; (void)s;
    g_cfuuid_from_string_calls++;
    fprintf(stderr, "ABORT: unexpected CFUUIDCreateFromString call\n");
    abort();
}
static inline void CFRelease(CFTypeRef p) {
    if (p == NULL) { g_cfrelease_null++; fprintf(stderr, "ABORT: CFRelease(NULL)\n"); abort(); }
    CFUUIDRef u = (CFUUIDRef)p;
    if (--u->rc <= 0) {
        if (u == g_intern_cfuuid_slot) g_intern_cfuuid_slot = NULL;
        g_cfuuid_live--;
        free(u);
    }
}
static inline CFHashCode CFHash(CFTypeRef p) {
    if (p == NULL) { fprintf(stderr, "ABORT: CFHash(NULL)\n"); abort(); }
    return (CFHashCode)((CFUUIDRef)p)->bytes.byte0;
}

@interface NSObject {
    Class isa;
    int32_t _rc;
}
+ (id)alloc;
+ (id)allocWithZone:(NSZone *)zone;
+ (Class)class;
- (Class)class;
- (BOOL)isKindOfClass:(Class)cls;
- (id)init;
- (id)retain;
- (oneway void)release;
- (id)autorelease;
- (void)dealloc;
- (BOOL)isEqual:(id)other;
- (NSUInteger)hash;
@end

@interface MockConstString {
    Class isa;
    const char *_bytes;
    unsigned int _len;
}
- (id)retain;
- (oneway void)release;
- (id)autorelease;
- (const char *)UTF8String;
- (NSUInteger)length;
- (void)getCharacters:(unichar *)buf range:(NSRange)r;
- (BOOL)isEqualToString:(id)other;
- (BOOL)isEqual:(id)other;
- (Class)class;
- (BOOL)isKindOfClass:(Class)cls;
@end

@interface NSString : NSObject {
@public
    char *_buf;
}
+ (id)stringWithUTF8String:(const char *)s;
+ (id)stringWithFormat:(NSString *)fmt, ...;
- (const char *)UTF8String;
- (NSUInteger)length;
- (void)getCharacters:(unichar *)buf range:(NSRange)r;
- (BOOL)isEqualToString:(id)other;
@end

static inline CFStringRef CFUUIDCreateString(CFAllocatorRef a, CFUUIDRef u) {
    (void)a;
    if (u == NULL) { fprintf(stderr, "ABORT: CFUUIDCreateString(NULL)\n"); abort(); }
    const uint8_t *b = (const uint8_t *)&u->bytes;
    char buf[40];
    snprintf(buf, sizeof(buf),
             "%02X%02X%02X%02X-%02X%02X-%02X%02X-%02X%02X-%02X%02X%02X%02X%02X%02X",
             b[0], b[1], b[2], b[3], b[4], b[5], b[6], b[7],
             b[8], b[9], b[10], b[11], b[12], b[13], b[14], b[15]);
    return (CFStringRef)[NSString stringWithUTF8String:buf];
}

@interface NSException : NSObject
+ (void)raise:(NSString *)name format:(NSString *)fmt, ...;
@end
static NSString *NSInvalidArgumentException = (NSString *)@"NSInvalidArgumentException";

@interface NSCoder : NSObject {
@public
    BOOL _keyed;
    const uint8_t *_bytes;
    NSUInteger _len;
    BOOL _skipLenWrite;
    uint8_t _encBytes[16];
    NSUInteger _encLen;
}
- (BOOL)allowsKeyedCoding;
- (const uint8_t *)decodeBytesForKey:(NSString *)k returnedLength:(NSUInteger *)len;
- (void)encodeBytes:(const uint8_t *)b length:(NSUInteger)len forKey:(NSString *)k;
@end

@interface NSUUID : NSObject
+ (id)UUID;
- (id)init;
- (id)initWithUUIDString:(NSString *)string;
- (id)initWithUUIDBytes:(const uuid_t)bytes;
- (void)getUUIDBytes:(uuid_t)uuid;
- (NSString *)UUIDString;
- (id)copyWithZone:(NSZone *)zone;
- (id)initWithCoder:(NSCoder *)aDecoder;
- (void)encodeWithCoder:(NSCoder *)aCoder;
@end

@interface __NSConcreteUUID : NSUUID {
    CFUUIDRef _cfUUID;
}
@end

#endif
