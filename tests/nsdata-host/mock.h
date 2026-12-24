// SPDX-License-Identifier: GPL-3.0-or-later
#ifndef NSDATA_HOST_MOCK_H
#define NSDATA_HOST_MOCK_H

#include <limits.h>
#include <stdint.h>
#include <stddef.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>

#ifndef MAP_ANON
#define MAP_ANON MAP_ANONYMOUS
#endif
#ifndef PAGE_SIZE
#define PAGE_SIZE 4096
#endif

typedef signed char BOOL;
#define YES ((BOOL)1)
#define NO ((BOOL)0)
#define FALSE NO
#define TRUE YES
#define nil ((void *)0)
#define Nil ((Class)0)
typedef long NSInteger;
typedef unsigned long NSUInteger;
#define NSUIntegerMax (~(NSUInteger)0)
typedef unsigned long CFTypeID;
typedef void NSZone;
typedef void *dispatch_data_t;
static dispatch_data_t const dispatch_data_empty = NULL;
static void *const DISPATCH_DATA_DESTRUCTOR_DEFAULT = NULL;
static inline dispatch_data_t dispatch_data_create(const void *b, size_t s, void *q, void *d) { (void)b; (void)s; (void)q; (void)d; return NULL; }
static inline dispatch_data_t dispatch_data_create_concat(dispatch_data_t a, dispatch_data_t b) { (void)a; (void)b; return NULL; }
static inline void dispatch_release(dispatch_data_t d) { (void)d; }
typedef int compression_algorithm;

#define COMPRESSION_LZFSE 0
#define COMPRESSION_LZ4   1
#define COMPRESSION_LZMA  2
#define COMPRESSION_ZLIB  3

#ifndef MIN
#define MIN(a, b) ((a) < (b) ? (a) : (b))
#endif

typedef struct _NSRange {
    NSUInteger location;
    NSUInteger length;
} NSRange;

static inline NSRange NSMakeRange(NSUInteger loc, NSUInteger len) {
    NSRange r = { loc, len };
    return r;
}
static inline NSUInteger NSMaxRange(NSRange r) {
    return r.location + r.length;
}

extern Class objc_getClass(const char *name);
extern id class_createInstance(Class cls, size_t extraBytes);
extern id object_dispose(id obj);
extern Class class_getSuperclass(Class cls);
extern int g_obj_live;
extern id mock_allocate_object(Class cls, NSUInteger extra, NSZone *zone);
static inline id NSAllocateObject(Class cls, NSUInteger extra, NSZone *zone) {
    return mock_allocate_object(cls, extra, zone);
}

#define CF_PRIVATE
#define FOUNDATION_EXPORT
#define OBJC_PROTOCOL_IMPL_PUSH
#define OBJC_PROTOCOL_IMPL_POP
#define NSASCIIStringEncoding 1
#define NSNotFound ((NSUInteger)LONG_MAX)
#define NSDataWritingAtomic 1UL
#define NSDataReadingMappedAlways 8UL
#define NSDataSearchBackwards 1UL
#define NSDataSearchAnchored 2UL
#define NSDataBase64Encoding64CharacterLineLength (1UL << 0)
#define NSDataBase64Encoding76CharacterLineLength (1UL << 1)
#define NSDataBase64EncodingEndLineWithCarriageReturn (1UL << 4)
#define NSDataBase64EncodingEndLineWithLineFeed (1UL << 5)
#define NSDataBase64DecodingIgnoreUnknownCharacters (1UL << 0)
#define NSDataCompressionAlgorithmLZFSE 0
#define NSDataCompressionAlgorithmLZ4   1
#define NSDataCompressionAlgorithmLZMA  2
#define NSDataCompressionAlgorithmZlib  3
#define NSFileReadInvalidFileNameError  258
#define NSCocoaErrorDomain @"NSCocoaErrorDomain"
#define NSFilePathErrorKey @"NSFilePath"
#define NSLocalizedDescriptionKey @"NSLocalizedDescription"
#define NSURLErrorKey @"NSErrorFailingURLKey"
#define NSRangeException @"NSRangeException"
#define NSMallocException @"NSMallocException"
#define NSInvalidArgumentException @"NSInvalidArgumentException"
#define NSGenericException @"NSGenericException"

typedef NSUInteger NSDataReadingOptions;
typedef NSUInteger NSDataWritingOptions;
typedef NSUInteger NSDataSearchOptions;
typedef NSUInteger NSDataBase64EncodingOptions;
typedef NSUInteger NSDataBase64DecodingOptions;
typedef NSInteger NSDataCompressionAlgorithm;
#if __BLOCKS__
typedef void (^NSDataDeallocator)(void *bytes, NSUInteger length);
#endif

typedef int __CFOnceToken;
#define CF_ONCE_BEGIN(tok) do { if (!(tok)) { (tok) = 1;
#define CF_ONCE_END(tok) } } while (0)

#define SINGLETON_RR() \
- (void)dealloc {} \
- (NSUInteger)retainCount { return (NSUInteger)-1; } \
- (oneway void)release {} \
- (id)retain { return self; } \
- (id)autorelease { return self; }

static inline int mock_memset_s(void *s, size_t smax, int c, size_t n) {
    if (n > smax) n = smax;
    if (n > 0) memset(s, c, n);
    return 0;
}
#define memset_s mock_memset_s

static inline size_t compression_encode_buffer(uint8_t *dst, size_t dst_size, const uint8_t *src, size_t src_size, void *scratch, compression_algorithm alg) {
    (void)dst; (void)dst_size; (void)src; (void)src_size; (void)scratch; (void)alg; return 0;
}
static inline size_t compression_decode_buffer(uint8_t *dst, size_t dst_size, const uint8_t *src, size_t src_size, void *scratch, compression_algorithm alg) {
    (void)dst; (void)dst_size; (void)src; (void)src_size; (void)scratch; (void)alg; return 0;
}

typedef enum {
    NSPurgeableDataStorageMapped = 0x1,
    NSPurgeableDataStorageAvailable = 0x2,
    NSPurgeableDataStorageStored = 0x4,
    NSPurgeableDataStorageNeedsFree = 0x8,
} NSPurgeableDataBackingFlags;

typedef struct {
    void *data;
    NSPurgeableDataBackingFlags flags;
    NSUInteger capacity;
} NSPurgeableDataStorage;

@interface NSObject {
    Class isa;
@public
    int _rc;
}
+ (id)alloc;
+ (id)allocWithZone:(NSZone *)zone;
+ (id)new;
+ (id)self;
+ (Class)class;
- (id)self;
- (id)init;
- (id)retain;
- (oneway void)release;
- (id)autorelease;
- (NSUInteger)retainCount;
- (void)dealloc;
- (Class)class;
- (BOOL)isKindOfClass:(Class)cls;
- (BOOL)isEqual:(id)other;
- (BOOL)isNSData__;
- (id)copy;
- (id)copyWithZone:(NSZone *)zone;
- (id)mutableCopy;
- (id)mutableCopyWithZone:(NSZone *)zone;
- (id)description;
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
- (NSUInteger)length;
- (const char *)UTF8String;
- (BOOL)isEqual:(id)other;
- (BOOL)isEqualToString:(id)other;
- (id)dataUsingEncoding:(NSUInteger)enc;
@end

@interface NSString : NSObject {
@public
    char *_buf;
    NSUInteger _len;
}
+ (id)stringWithFormat:(id)fmt, ...;
- (id)initWithBytesNoCopy:(void *)bytes length:(NSUInteger)len encoding:(NSUInteger)enc freeWhenDone:(BOOL)fwd;
- (id)initWithData:(id)data encoding:(NSUInteger)enc;
- (NSUInteger)length;
- (const char *)UTF8String;
- (BOOL)isEqualToString:(id)other;
- (BOOL)hasSuffix:(id)suffix;
- (id)dataUsingEncoding:(NSUInteger)enc;
@end

@interface NSException : NSObject {
@public
    NSString *_name;
    NSString *_reason;
}
+ (id)exceptionWithName:(NSString *)name reason:(NSString *)reason userInfo:(id)info;
+ (void)raise:(NSString *)name format:(NSString *)fmt, ...;
- (NSString *)name;
@end

@interface NSError : NSObject
+ (id)errorWithDomain:(id)domain code:(NSInteger)code userInfo:(id)info;
@end

@interface NSDictionary : NSObject
+ (id)dictionaryWithObjects:(id *)objs forKeys:(id *)keys count:(NSUInteger)cnt;
@end

@interface NSURL : NSObject
+ (id)fileURLWithPath:(id)path;
- (BOOL)isFileURL;
- (id)path;
@end

@interface NSURLRequest : NSObject
- (id)initWithURL:(id)url;
@end

@interface NSHTTPURLResponse : NSObject
+ (BOOL)isErrorStatusCode:(NSInteger)code;
+ (id)localizedStringForStatusCode:(NSInteger)code;
- (NSInteger)statusCode;
@end

@interface NSURLConnection : NSObject
+ (id)sendSynchronousRequest:(id)req returningResponse:(id *)resp error:(NSError **)err;
@end

@interface NSCoder : NSObject
- (BOOL)allowsKeyedCoding;
- (BOOL)containsValueForKey:(id)k;
- (id)_decodePropertyListForKey:(id)k;
- (const void *)decodeBytesForKey:(id)k returnedLength:(NSUInteger *)len;
- (id)decodeDataObject;
- (void)_encodePropertyList:(id)o forKey:(id)k;
- (void)encodeBytes:(const void *)b length:(NSUInteger)len forKey:(id)k;
- (void)encodeDataObject:(id)o;
@end

@interface NSKeyedArchiver : NSCoder @end
@interface NSKeyedUnarchiver : NSCoder @end
@interface NSPortCoder : NSCoder @end
@protocol NSObjCTypeSerializationCallBack @end

@interface NSData : NSObject
- (NSUInteger)length;
- (const void *)bytes;
- (BOOL)isNSData__;
@end

@interface NSData (MockNSDataDecls)
- (NSString *)description;
- (void)getBytes:(void *)buffer;
- (void)getBytes:(void *)buffer length:(NSUInteger)length;
- (void)getBytes:(void *)buffer range:(NSRange)range;
- (BOOL)isEqualToData:(NSData *)other;
- (NSData *)subdataWithRange:(NSRange)range;
- (NSRange)rangeOfData:(NSData *)dataToFind options:(NSDataSearchOptions)mask range:(NSRange)searchRange;
+ (id)data;
+ (id)dataWithBytes:(const void *)bytes length:(NSUInteger)length;
+ (id)dataWithBytesNoCopy:(void *)bytes length:(NSUInteger)length;
+ (id)dataWithBytesNoCopy:(void *)bytes length:(NSUInteger)length freeWhenDone:(BOOL)b;
+ (id)dataWithData:(NSData *)data;
- (id)initWithBytes:(const void *)bytes length:(NSUInteger)length;
- (id)initWithBytes:(void *)bytes length:(NSUInteger)length copy:(BOOL)shouldCopy freeWhenDone:(BOOL)shouldFree bytesAreVM:(BOOL)vm;
- (id)initWithBytesNoCopy:(void *)bytes length:(NSUInteger)length;
- (id)initWithBytesNoCopy:(void *)bytes length:(NSUInteger)length freeWhenDone:(BOOL)b;
- (id)initWithData:(NSData *)data;
#if __BLOCKS__
- (void)enumerateByteRangesUsingBlock:(void (^)(const void *bytes, NSRange byteRange, BOOL *stop))block;
- (id)initWithBase64EncodedString:(NSString *)s options:(NSDataBase64DecodingOptions)opts;
- (NSString *)base64EncodedStringWithOptions:(NSDataBase64EncodingOptions)opts;
- (id)initWithBase64EncodedData:(NSData *)d options:(NSDataBase64DecodingOptions)opts;
- (NSData *)base64EncodedDataWithOptions:(NSDataBase64EncodingOptions)opts;
#endif
@end

@interface NSMutableData : NSData
@end

@interface NSMutableData (MockNSMutableDataDecls)
+ (id)dataWithCapacity:(NSUInteger)cap;
+ (id)dataWithLength:(NSUInteger)len;
- (id)initWithCapacity:(NSUInteger)cap;
- (id)initWithLength:(NSUInteger)len;
- (void *)mutableBytes;
- (void)setLength:(NSUInteger)length;
- (void)appendBytes:(const void *)bytes length:(NSUInteger)length;
- (void)appendData:(NSData *)other;
- (void)increaseLengthBy:(NSUInteger)extra;
- (void)replaceBytesInRange:(NSRange)range withBytes:(const void *)bytes;
- (void)replaceBytesInRange:(NSRange)range withBytes:(const void *)bytes length:(NSUInteger)len;
- (void)resetBytesInRange:(NSRange)range;
- (void)setData:(NSData *)data;
@end

@interface NSPurgeableData : NSMutableData {
    NSUInteger _length;
    int32_t _accessCount;
    uint8_t _private[32];
    NSPurgeableDataStorage *_dataStorage;
}
- (BOOL)beginContentAccess;
- (void)endContentAccess;
- (void)discardContentIfPossible;
- (BOOL)isContentDiscarded;
@end

#define NSRequestConcreteImplementation() do { [NSException raise:NSInvalidArgumentException format:@"abstract"]; } while (0)
#define NSCapacityCheck(c, lim, fmt, ...) do { if ((c) >= (lim)) { [self release]; [NSException raise:NSInvalidArgumentException format:(fmt), ##__VA_ARGS__]; return nil; } } while (0)
#define NSAssert(cond, fmt, ...) do { if (!(cond)) { fprintf(stderr, "NSASSERT_FAIL: %s\n", #cond); abort(); } } while (0)
#define NSLog(...) do {} while (0)

static inline BOOL NSRangeCheckOverflow(NSRange range) {
    if (NSMaxRange(range) < range.length) {
        [NSException raise:NSRangeException format:@"overflow"];
        return NO;
    }
    return YES;
}
static inline BOOL NSRangeCheckException(NSRange range, NSUInteger length) {
    if (!NSRangeCheckOverflow(range)) return NO;
    if (range.location > length || NSMaxRange(range) > length) {
        [NSException raise:NSRangeException format:@"oob"];
        return NO;
    }
    return YES;
}
static inline BOOL NSRangeLengthCheckException(NSRange range, NSUInteger length) {
    if (!NSRangeCheckOverflow(range)) return NO;
    if (range.location > length) {
        [NSException raise:NSRangeException format:@"oob"];
        return NO;
    }
    return YES;
}

static inline CFTypeID CFDataGetTypeID(void) { return 1; }
static inline NSUInteger CFHashBytes(uint8_t *b, NSUInteger len) {
    NSUInteger h = 5381; for (NSUInteger i = 0; i < len; i++) h = h * 33 + b[i]; return h;
}
static inline void *_NSReadBytesFromFile(id path, NSDataReadingOptions o, NSUInteger *l, BOOL *vm, NSError **e) {
    (void)path; (void)o; (void)l; (void)vm; (void)e; return NULL;
}
static inline BOOL _NSWriteBytesToFile(NSData *d, id p, NSDataWritingOptions o, NSError **e) {
    (void)d; (void)p; (void)o; (void)e; return NO;
}
static inline void bzero_stub_noop(void) {}

#endif
