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

@interface NSCache : NSObject {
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

- (void)setName:(NSString *)n;
- (NSString *)name;
- (void)setDelegate:(id <NSCacheDelegate>)delegate;
- (id <NSCacheDelegate>)delegate;
- (id)objectForKey:(id)key;
- (void)setObject:(id)obj forKey:(id)key;
- (void)setObject:(id)obj forKey:(id)key cost:(NSUInteger)cost;
- (void)removeObjectForKey:(id)key;
- (void)removeAllObjects;
- (void)setTotalCostLimit:(NSUInteger)limit;
- (NSUInteger)totalCostLimit;
- (void)setCountLimit:(NSUInteger)limit;
- (NSUInteger)countLimit;
- (BOOL)evictsObjectsWithDiscardedContent;
- (void)setEvictsObjectsWithDiscardedContent:(BOOL)evicts;

@end
