#ifndef NSINDEXPATH_HOST_MOCK_H
#define NSINDEXPATH_HOST_MOCK_H

#include <limits.h>
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

typedef signed char BOOL;
#define YES ((BOOL)1)
#define NO ((BOOL)0)
#define nil ((void *)0)
#define Nil ((Class)0)
typedef long NSInteger;
typedef unsigned long NSUInteger;
typedef long NSComparisonResult;
typedef void NSZone;
#ifndef NSIntegerMax
#define NSIntegerMax LONG_MAX
#endif
#ifndef NSUIntegerMax
#define NSUIntegerMax ULONG_MAX
#endif
#ifndef NSNotFound
#define NSNotFound ((NSUInteger)NSIntegerMax)
#endif
#define NSOrderedAscending ((NSComparisonResult)-1)
#define NSOrderedSame ((NSComparisonResult)0)
#define NSOrderedDescending ((NSComparisonResult)1)
#ifndef MIN
#define MIN(a, b) ((a) < (b) ? (a) : (b))
#endif

extern Class objc_getClass(const char *name);
static inline Class object_getClass(id obj) { return obj ? *(Class *)(void *)obj : Nil; }
extern id class_createInstance(Class cls, size_t extraBytes);
extern id object_dispose(id obj);

static int g_live_mallocs = 0;
static int g_fail_malloc = 0;
static int g_fail_data_cap = 0;
static int g_append_bytes_calls = 0;
static int g_index_at_pos_calls = 0;
static int g_ip_index_at_pos_calls = 0;
static int g_sub_init_calls = 0;
static int g_throw_unkeyed_decode = 0;
static int g_live_objs = 0;

static inline void *mock_malloc(size_t n) {
    if (g_fail_malloc) return NULL;
    void *p = malloc(n);
    if (p) g_live_mallocs++;
    return p;
}
static inline void *mock_calloc(size_t cnt, size_t sz) {
    if (g_fail_malloc) return NULL;
    void *p = calloc(cnt, sz);
    if (p) g_live_mallocs++;
    return p;
}
static inline void mock_free(void *p) {
    if (p) { g_live_mallocs--; free(p); }
}

@interface NSObject {
    Class isa;
    int32_t _rc;
}
+ (id)alloc;
+ (Class)class;
- (Class)class;
- (BOOL)isKindOfClass:(Class)cls;
- (id)init;
- (id)retain;
- (oneway void)release;
- (id)autorelease;
- (void)dealloc;
- (BOOL)isEqual:(id)other;
@end

@interface MockConstString {
    Class isa;
    const char *_bytes;
    unsigned int _len;
}
- (id)retain;
- (oneway void)release;
- (const char *)UTF8String;
- (BOOL)isEqualToString:(id)other;
- (BOOL)isEqual:(id)other;
- (BOOL)isKindOfClass:(Class)cls;
@end

@interface NSString : NSObject
- (const char *)UTF8String;
@end

@interface NSData : NSObject {
@public
    uint8_t *_bytes;
    NSUInteger _len;
    NSUInteger _cap;
}
+ (id)dataWithBytes:(const void *)b length:(NSUInteger)n;
- (const void *)bytes;
- (NSUInteger)length;
@end

@interface NSMutableData : NSData
+ (id)data;
+ (id)dataWithCapacity:(NSUInteger)cap;
- (void)appendBytes:(const void *)b length:(NSUInteger)n;
@end

@interface NSCoder : NSObject {
@public
    BOOL _keyed;
    int64_t _lengthVal;
    int64_t _singleVal;
    id _dataObj;
    NSUInteger _unkeyedLen;
    NSUInteger _unkeyedVals[8];
    NSUInteger _unkeyedPos;
    BOOL _unkeyedHasLen;
    uint8_t _encBuf[128];
    NSUInteger _encLen;
}
- (BOOL)allowsKeyedCoding;
- (void)encodeInt64:(int64_t)v forKey:(NSString *)k;
- (void)encodeObject:(id)o forKey:(NSString *)k;
- (void)encodeValueOfObjCType:(const char *)t at:(const void *)p;
- (int64_t)decodeInt64ForKey:(NSString *)k;
- (id)decodeObjectOfClass:(Class)cls forKey:(NSString *)k;
- (void)decodeValueOfObjCType:(const char *)t at:(void *)p;
@end

@interface NSException : NSObject
+ (void)raise:(NSString *)name format:(NSString *)fmt, ...;
@end
static NSString *NSMallocException = (NSString *)@"NSMallocException";

@interface NSIndexPath : NSObject {
@public
    NSUInteger *_indexes;
    NSUInteger _hash;
    NSUInteger _length;
}
+ (id)indexPathWithIndex:(NSUInteger)index;
+ (id)indexPathWithIndexes:(const NSUInteger [])indexes length:(NSUInteger)length;
- (id)initWithIndex:(NSUInteger)index;
- (id)initWithIndexes:(const NSUInteger [])indexes length:(NSUInteger)length;
- (id)_initWithIndexesNoCopy:(NSUInteger *)indexes length:(NSUInteger)length;
- (NSIndexPath *)indexPathByAddingIndex:(NSUInteger)index;
- (NSIndexPath *)indexPathByRemovingLastIndex;
- (NSUInteger)indexAtPosition:(NSUInteger)position;
- (NSUInteger)length;
- (void)getIndexes:(NSUInteger *)indexes;
- (NSComparisonResult)compare:(NSIndexPath *)otherObject;
- (NSUInteger)hash;
- (BOOL)isEqual:(id)other;
- (id)initWithCoder:(NSCoder *)aDecoder;
- (void)encodeWithCoder:(NSCoder *)aCoder;
- (id)copyWithZone:(NSZone *)zone;
@end

#endif
