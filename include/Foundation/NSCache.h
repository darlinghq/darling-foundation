#import <Foundation/NSObject.h>
#import <Foundation/NSSet.h>
#import <Foundation/NSLegacyIvarLayout.h>
#import <libkern/OSAtomic.h>

@class NSString, NSCache;

@protocol NSCacheDelegate <NSObject>
@optional
- (void)cache:(NSCache *)cache willEvictObject:(id)obj;
@end

typedef struct __CFDictionary* CFMutableDictionaryRef;

@interface NSCache<KeyType, ObjectType> : NSObject {
    id _delegate;
    NS_EXTRA_SLOT_FOR_SUBCLASS(NSCache)
    NS_LEGACY_IVAR_PAD(_NSCacheReserved1, 20)
    NS_EXTRA_IVARS_BEGIN(NSCache)
    CFMutableDictionaryRef _objects;
    NSMutableSet *_discardableObjects;
    NSString *_cacheName;
    NSInteger _countLimit;
    NSInteger _costLimit;
    NSInteger _currentCost;
    BOOL _evictsContent;
    OSSpinLock _accessLock;
    
    struct {
        unsigned willEvictObject : 1;
    } _delegateHas;
    NS_EXTRA_IVARS_END_IN_SUPER(NSCache)
}

@property (copy) NSString *name;
@property (assign) id <NSCacheDelegate> delegate;
- (ObjectType)objectForKey:(KeyType)key;
- (void)setObject:(ObjectType)obj forKey:(KeyType)key;
- (void)setObject:(ObjectType)obj forKey:(KeyType)key cost:(NSUInteger)cost;
- (void)removeObjectForKey:(KeyType)key;
- (void)removeAllObjects;
@property NSUInteger totalCostLimit;
@property NSUInteger countLimit;
@property BOOL evictsObjectsWithDiscardedContent;

@end
