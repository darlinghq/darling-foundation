#import <Foundation/NSError.h>
#import <Foundation/NSCoder.h>
#import <Foundation/NSPropertyList.h>
#import <Foundation/NSSet.h>
#import <CoreFoundation/CFDictionary.h>
#import <CoreFoundation/CFNumber.h>
#import <CoreFoundation/CFSet.h>

@class NSArray, NSMutableArray, NSMutableData, NSData, NSKeyedArchiver, NSKeyedUnarchiver;

@protocol NSKeyedArchiverDelegate <NSObject>
@optional

- (id)archiver:(NSKeyedArchiver *)archiver willEncodeObject:(id)object;
- (void)archiver:(NSKeyedArchiver *)archiver didEncodeObject:(id)object;
- (void)archiver:(NSKeyedArchiver *)archiver willReplaceObject:(id)object withObject:(id)newObject;
- (void)archiverWillFinish:(NSKeyedArchiver *)archiver;
- (void)archiverDidFinish:(NSKeyedArchiver *)archiver;

@end

@protocol NSKeyedUnarchiverDelegate <NSObject>
@optional

- (Class)unarchiver:(NSKeyedUnarchiver *)unarchiver cannotDecodeObjectOfClassName:(NSString *)name originalClasses:(NSArray *)classNames;
- (id)unarchiver:(NSKeyedUnarchiver *)unarchiver didDecodeObject:(id) NS_RELEASES_ARGUMENT object NS_RETURNS_RETAINED;
- (void)unarchiver:(NSKeyedUnarchiver *)unarchiver willReplaceObject:(id)object withObject:(id)newObject;
- (void)unarchiverWillFinish:(NSKeyedUnarchiver *)unarchiver;
- (void)unarchiverDidFinish:(NSKeyedUnarchiver *)unarchiver;

@end

FOUNDATION_EXPORT NSString * const NSInvalidArchiveOperationException;
FOUNDATION_EXPORT NSString * const NSInvalidUnarchiveOperationException;
FOUNDATION_EXPORT NSString * const NSKeyedArchiveRootObjectKey;

typedef const struct __CFKeyedArchiverUID* CFKeyedArchiverUIDRef;

@interface NSKeyedArchiver : NSCoder
{
    CFTypeRef _stream;
    unsigned int _flags;
    id<NSKeyedArchiverDelegate> _delegate;
    NSMutableArray *_containers;
    NSMutableArray *_objects;
    CFMutableDictionaryRef _objRefMap;
    CFMutableDictionaryRef _replacementMap;
    id _classNameMap;
    CFMutableDictionaryRef _conditionals;
    id _classes;
    NSUInteger _genericKey;
    CFKeyedArchiverUIDRef *_cache;
    unsigned int _cacheSize;
    unsigned int _estimatedCount;
    CFMutableSetRef _visited;
}

+ (NSData *)archivedDataWithRootObject:(id)object requiringSecureCoding:(BOOL)requiresSecureCoding error:(NSError **)error;
+ (NSData *)archivedDataWithRootObject:(id)rootObject;
+ (BOOL)archiveRootObject:(id)rootObject toFile:(NSString *)path;
+ (void)setClassName:(NSString *)codedName forClass:(Class)cls;
+ (NSString *)classNameForClass:(Class)cls;

- (id)init;
- (id)initForWritingWithMutableData:(NSMutableData *)data;
- (nonnull instancetype)initRequiringSecureCoding:(BOOL)requiresSecureCoding;
- (void)setDelegate:(id <NSKeyedArchiverDelegate>)delegate;
- (id <NSKeyedArchiverDelegate>)delegate;
- (void)setOutputFormat:(NSPropertyListFormat)format;
- (NSPropertyListFormat)outputFormat;
- (void)finishEncoding;
@property(readonly, strong) NSData *encodedData;
- (void)setClassName:(NSString *)codedName forClass:(Class)cls;
- (NSString *)classNameForClass:(Class)cls;
- (void)encodeObject:(id)objv forKey:(NSString *)key;
- (void)encodeConditionalObject:(id)objv forKey:(NSString *)key;
- (void)encodeBool:(BOOL)boolv forKey:(NSString *)key;
- (void)encodeInt:(int)intv forKey:(NSString *)key;
- (void)encodeInt32:(int32_t)intv forKey:(NSString *)key;
- (void)encodeInt64:(int64_t)intv forKey:(NSString *)key;
- (void)encodeFloat:(float)realv forKey:(NSString *)key;
- (void)encodeDouble:(double)realv forKey:(NSString *)key;
- (void)encodeBytes:(const uint8_t *)bytesp length:(NSUInteger)lenv forKey:(NSString *)key;

@property (readwrite) BOOL requiresSecureCoding;
@end

typedef struct offsetDataStruct offsetDataStruct;
@class _NSKeyedUnarchiverHelper;

@interface NSKeyedUnarchiver : NSCoder
{
    id<NSKeyedUnarchiverDelegate> _delegate;
    unsigned int _flags;
    CFMutableDictionaryRef _objRefMap;
    id _replacementMap;
    CFMutableDictionaryRef _nameClassMap;
    CFMutableDictionaryRef _tmpRefObjMap;
    CFMutableDictionaryRef _refObjMap;
    int _genericKey;
    CFDataRef _data;
    offsetDataStruct *_offsetData;  // trailer info
    CFMutableArrayRef _containers;  // for xml unarchives
    CFArrayRef _objects;            // for xml unarchives
    const char *_bytes;
    unsigned long long _len;
    _NSKeyedUnarchiverHelper *_helper;
    CFMutableDictionaryRef _reservedDictionary;
}

+ (id)unarchivedObjectOfClass:(Class)cls fromData:(NSData *)data error:(NSError **)error
    NS_SWIFT_NAME(__unarchivedObject(ofClass:fromData:)) NS_REFINED_FOR_SWIFT;
+ (id)unarchivedObjectOfClasses:(NSSet<Class> *)classes fromData:(NSData *)data error:(NSError **)error
    NS_SWIFT_NAME(__unarchivedObject(ofClasses:fromData:)) NS_REFINED_FOR_SWIFT;
+ (id)unarchiveObjectWithData:(NSData *)data;
+ (id)unarchiveObjectWithFile:(NSString *)path;
- (id)initForReadingWithData:(NSData *)data;
- (id)initForReadingFromData:(NSData *)data error:(NSError **)error;
@property (readwrite) BOOL requiresSecureCoding;
@property NSDecodingFailurePolicy decodingFailurePolicy API_AVAILABLE(macos(10.11), ios(9.0), watchos(2.0), tvos(9.0));
@property (readonly, copy) NSError *error;
- (void)failWithError:(NSError *)error;
- (void)setDelegate:(id <NSKeyedUnarchiverDelegate>)delegate;
- (id <NSKeyedUnarchiverDelegate>)delegate;
- (void)finishDecoding;
+ (void)setClass:(Class)cls forClassName:(NSString *)codedName;
- (void)setClass:(Class)cls forClassName:(NSString *)codedName;
+ (Class)classForClassName:(NSString *)codedName;
- (Class)classForClassName:(NSString *)codedName;
- (BOOL)containsValueForKey:(NSString *)key;
- (id)decodeObjectForKey:(NSString *)key;
- (BOOL)decodeBoolForKey:(NSString *)key;
- (int)decodeIntForKey:(NSString *)key;
- (int32_t)decodeInt32ForKey:(NSString *)key;
- (int64_t)decodeInt64ForKey:(NSString *)key;
- (float)decodeFloatForKey:(NSString *)key;
- (double)decodeDoubleForKey:(NSString *)key;
- (const uint8_t *)decodeBytesForKey:(NSString *)key returnedLength:(NSUInteger *)lengthp NS_RETURNS_INNER_POINTER;

@end

@interface NSObject (NSKeyedArchiverObjectSubstitution)

+ (NSArray *)classFallbacksForKeyedArchiver;
- (Class)classForKeyedArchiver;
- (id)replacementObjectForKeyedArchiver:(NSKeyedArchiver *)archiver;

@end

@interface NSObject (NSKeyedUnarchiverObjectSubstitution)

+ (Class)classForKeyedUnarchiver;

@end

@interface NSKeyedUnarchiver (NSUnarchivingOfCollections)
+ (id)unarchiveTopLevelObjectWithData:(NSData *)data error:(NSError **)error;
+ (NSArray *)unarchivedArrayOfObjectsOfClass:(Class)cls fromData:(NSData *)data error:(NSError **)error;
+ (NSArray *)unarchivedArrayOfObjectsOfClasses:(NSSet *)classes fromData:(NSData *)data error:(NSError **)error;
+ (NSDictionary *)unarchivedDictionaryWithKeysOfClass:(Class)keyCls objectsOfClass:(Class)valueCls fromData:(NSData *)data error:(NSError **)error;
+ (NSDictionary *)unarchivedDictionaryWithKeysOfClasses:(NSSet *)keyClasses objectsOfClasses:(NSSet *)valueClasses fromData:(NSData *)data error:(NSError **)error;
@end
