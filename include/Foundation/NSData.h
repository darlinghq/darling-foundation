#import <Foundation/NSObject.h>
#import <Foundation/NSRange.h>

@class NSString, NSURL, NSError;

typedef NS_OPTIONS(NSUInteger, NSDataReadingOptions) {
    NSDataReadingMappedIfSafe = 1UL << 0,
    NSDataReadingUncached     = 1UL << 1,
    NSDataReadingMappedAlways = 1UL << 3,
    NSDataReadingMapped       = NSDataReadingMappedIfSafe,

    // Legacy spellings, kept for existing Objective-C callers. NS_SWIFT_UNAVAILABLE takes them out of
    // the Clang importer's common-prefix computation, which would otherwise shrink to "NS" and import
    // the options above as .dataReadingMappedIfSafe rather than macOS's .mappedIfSafe.
    NSMappedRead   NS_SWIFT_UNAVAILABLE("Use NSDataReadingMappedIfSafe") = NSDataReadingMapped,
    NSUncachedRead NS_SWIFT_UNAVAILABLE("Use NSDataReadingUncached")     = NSDataReadingUncached
};

typedef NS_OPTIONS(NSUInteger, NSDataWritingOptions) {
    NSDataWritingAtomic                                             = 1UL << 0,
    NSDataWritingWithoutOverwriting                                 = 1UL << 1,
    NSDataWritingFileProtectionNone                                 = 0x10000000,
    NSDataWritingFileProtectionComplete                             = 0x20000000,
    NSDataWritingFileProtectionCompleteUnlessOpen                   = 0x30000000,
    NSDataWritingFileProtectionCompleteUntilFirstUserAuthentication = 0x40000000,
    NSDataWritingFileProtectionMask                                 = 0xf0000000,

    // Legacy spelling; see the note on NSMappedRead above.
    NSAtomicWrite NS_SWIFT_UNAVAILABLE("Use NSDataWritingAtomic") = NSDataWritingAtomic
};

typedef NS_OPTIONS(NSUInteger, NSDataSearchOptions) {
    NSDataSearchBackwards = 1UL << 0,
    NSDataSearchAnchored  = 1UL << 1
};

typedef NS_OPTIONS(NSUInteger, NSDataBase64EncodingOptions) {
    NSDataBase64Encoding64CharacterLineLength = 1UL << 0,
    NSDataBase64Encoding76CharacterLineLength = 1UL << 1,
    NSDataBase64EncodingEndLineWithCarriageReturn = 1UL << 4,
    NSDataBase64EncodingEndLineWithLineFeed = 1UL << 5,
};

typedef NS_OPTIONS(NSUInteger, NSDataBase64DecodingOptions) {
    NSDataBase64DecodingIgnoreUnknownCharacters = 1UL << 0
};

@interface NSData : NSObject <NSCopying, NSMutableCopying, NSSecureCoding>

@property (readonly) NSUInteger length;

@end

@interface NSData (NSExtendedData)

// Declared here, not on the primary @interface above: NSData's real storage lives in a private
// __NSCFData subclass and this accessor is implemented in a category (src/NSData.m), so declaring
// the property in a category too keeps Clang from auto-synthesizing a shadowing ivar/getter on the
// empty primary @implementation NSData in CoreFoundation's NSData.m.
@property (readonly) const void * _Nonnull bytes NS_RETURNS_INNER_POINTER;
- (NSString *)description;
- (void)getBytes:(void *)buffer length:(NSUInteger)length;
- (void)getBytes:(void *)buffer range:(NSRange)range;
- (BOOL)isEqualToData:(NSData *)other;
- (NSData *)subdataWithRange:(NSRange)range;
- (BOOL)writeToFile:(NSString *)path atomically:(BOOL)atomically;
- (BOOL)writeToURL:(NSURL *)url atomically:(BOOL)atomically;
- (BOOL)writeToFile:(NSString *)path options:(NSDataWritingOptions)writeOptionsMask error:(NSError **)errorPtr;
- (BOOL)writeToURL:(NSURL *)url options:(NSDataWritingOptions)writeOptionsMask error:(NSError **)errorPtr;
- (NSRange)rangeOfData:(NSData *)dataToFind options:(NSDataSearchOptions)mask range:(NSRange)searchRange NS_AVAILABLE(10_6, 4_0);

#if NS_BLOCKS_AVAILABLE
#if __BLOCKS__
- (void) enumerateByteRangesUsingBlock:(void (^)(const void *bytes, NSRange byteRange, BOOL *stop))block;
#endif /* __BLOCKS__ */
#endif

@end

@interface NSData (NSDataCreation)

+ (id)_newZeroingDataWithBytes:(void const*)bytes length:(size_t)len;
+ (instancetype)data;
+ (instancetype)dataWithBytes:(const void *)bytes length:(NSUInteger)length;
+ (instancetype)dataWithBytesNoCopy:(void *)bytes length:(NSUInteger)length;
+ (instancetype)dataWithBytesNoCopy:(void *)bytes length:(NSUInteger)length freeWhenDone:(BOOL)b;
+ (instancetype)dataWithContentsOfFile:(NSString *)path options:(NSDataReadingOptions)readOptionsMask error:(NSError **)errorPtr;
+ (instancetype)dataWithContentsOfURL:(NSURL *)url options:(NSDataReadingOptions)readOptionsMask error:(NSError **)errorPtr;
+ (instancetype)dataWithContentsOfFile:(NSString *)path;
+ (instancetype)dataWithContentsOfURL:(NSURL *)url;
- (id)initWithBytes:(const void *)bytes length:(NSUInteger)length;
- (id)initWithBytesNoCopy:(void *)bytes length:(NSUInteger)length;
- (id)initWithBytesNoCopy:(void *)bytes length:(NSUInteger)length freeWhenDone:(BOOL)b;
- (id)initWithContentsOfFile:(NSString *)path options:(NSDataReadingOptions)readOptionsMask error:(NSError **)errorPtr;
- (id)initWithContentsOfURL:(NSURL *)url options:(NSDataReadingOptions)readOptionsMask error:(NSError **)errorPtr;
- (id)initWithContentsOfFile:(NSString *)path;
- (id)initWithContentsOfURL:(NSURL *)url;
- (id)initWithData:(NSData *)data;
+ (instancetype)dataWithData:(NSData *)data;

@end

@interface NSData (NSDataBase64Encoding)
- (id)initWithBase64EncodedString:(NSString *)base64String options:(NSDataBase64DecodingOptions)options NS_AVAILABLE(10_9, 7_0);
- (NSString *)base64EncodedStringWithOptions:(NSDataBase64EncodingOptions)options NS_AVAILABLE(10_9, 7_0);
- (id)initWithBase64EncodedData:(NSData *)base64Data options:(NSDataBase64DecodingOptions)options NS_AVAILABLE(10_9, 7_0);
- (NSData *)base64EncodedDataWithOptions:(NSDataBase64EncodingOptions)options NS_AVAILABLE(10_9, 7_0);
@end

// The documentation names the four algorithms and the NSInteger type but gives no values. An application built against the
// real SDK passes the raw integers. Values observed on macOS: LZFSE 0, LZ4 1, LZMA 2, Zlib 3 (a small program printing
// the public constants, run on a real Mac; evidence tier 2 black-box observation).
typedef NS_ENUM(NSInteger, NSDataCompressionAlgorithm) {
    NSDataCompressionAlgorithmLZFSE = 0,
    NSDataCompressionAlgorithmLZ4   = 1,
    NSDataCompressionAlgorithmLZMA  = 2,
    NSDataCompressionAlgorithmZlib  = 3
} API_AVAILABLE(macos(10.15), ios(13.0), watchos(6.0), tvos(13.0));

@interface NSData (NSDataCompression)

// Documented as optional (nil on failure); not marked nullable because this header has no nullability annotations at all.
- (instancetype)compressedDataUsingAlgorithm:(NSDataCompressionAlgorithm)algorithm error:(NSError **)error API_AVAILABLE(macos(10.15), ios(13.0), watchos(6.0), tvos(13.0));
- (instancetype)decompressedDataUsingAlgorithm:(NSDataCompressionAlgorithm)algorithm error:(NSError **)error API_AVAILABLE(macos(10.15), ios(13.0), watchos(6.0), tvos(13.0));

@end

@interface NSData (NSDeprecated)

+ (id)dataWithContentsOfMappedFile:(NSString *)path;
- (void)getBytes:(void *)buffer;
- (id)initWithContentsOfMappedFile:(NSString *)path;

@end

@interface NSMutableData : NSData

- (void *)mutableBytes NS_RETURNS_INNER_POINTER;
- (void)setLength:(NSUInteger)length;

@end

@interface NSMutableData (NSExtendedMutableData)

- (void)appendBytes:(const void *)bytes length:(NSUInteger)length;
- (void)appendData:(NSData *)other;
- (void)increaseLengthBy:(NSUInteger)extraLength;
- (void)replaceBytesInRange:(NSRange)range withBytes:(const void *)bytes;
- (void)resetBytesInRange:(NSRange)range;
- (void)setData:(NSData *)data;
- (void)replaceBytesInRange:(NSRange)range withBytes:(const void *)replacementBytes length:(NSUInteger)replacementLength;

@end

@interface NSMutableData (NSMutableDataCreation)

+ (instancetype)dataWithCapacity:(NSUInteger)aNumItems;
+ (instancetype)dataWithLength:(NSUInteger)length;
- (id)initWithCapacity:(NSUInteger)capacity;
- (id)initWithLength:(NSUInteger)length;

@end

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

@interface NSPurgeableData : NSMutableData <NSDiscardableContent>
{
    NSUInteger _length;
    int32_t _accessCount;
    uint8_t _private[32];
    NSPurgeableDataStorage *_dataStorage;
}
@end

@interface NSData (NSDataDeallocatorAndBase64Encoding)
#if __BLOCKS__
- (instancetype)initWithBytesNoCopy:(void *)bytes length:(NSUInteger)length deallocator:(void (^)(void *bytes, NSUInteger length))deallocator;
#endif /* __BLOCKS__ */
- (NSString *)base64Encoding;
- (instancetype)initWithBase64Encoding:(NSString *)base64String;
@end

@interface NSMutableData (NSMutableDataCompression)
- (BOOL)compressUsingAlgorithm:(NSDataCompressionAlgorithm)algorithm error:(NSError **)error API_AVAILABLE(macos(10.15), ios(13.0), watchos(6.0), tvos(13.0));
- (BOOL)decompressUsingAlgorithm:(NSDataCompressionAlgorithm)algorithm error:(NSError **)error API_AVAILABLE(macos(10.15), ios(13.0), watchos(6.0), tvos(13.0));
@end
