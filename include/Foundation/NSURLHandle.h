#import <Foundation/NSObject.h>
#import <Foundation/NSLegacyIvarLayout.h>

@class NSData, NSString, NSMutableArray, NSMutableData, NSURLHandle, NSURL;

// Keys for -propertyForKey: / -propertyForKeyIfAvailable: of HTTP handles.
FOUNDATION_EXPORT NSString * const NSHTTPPropertyStatusCodeKey;
FOUNDATION_EXPORT NSString * const NSHTTPPropertyStatusReasonKey;
FOUNDATION_EXPORT NSString * const NSHTTPPropertyServerHTTPVersionKey;
FOUNDATION_EXPORT NSString * const NSHTTPPropertyRedirectionHeadersKey;
FOUNDATION_EXPORT NSString * const NSHTTPPropertyErrorPageDataKey;
FOUNDATION_EXPORT NSString * const NSHTTPPropertyHTTPProxy;

// Keys for FTP handles.
FOUNDATION_EXPORT NSString * const NSFTPPropertyUserLoginKey;
FOUNDATION_EXPORT NSString * const NSFTPPropertyUserPasswordKey;
FOUNDATION_EXPORT NSString * const NSFTPPropertyActiveTransferModeKey;
FOUNDATION_EXPORT NSString * const NSFTPPropertyFileOffsetKey;
FOUNDATION_EXPORT NSString * const NSFTPPropertyFTPProxy;

enum {
    NSURLHandleNotLoaded = 0,
    NSURLHandleLoadSucceeded,
    NSURLHandleLoadInProgress,
    NSURLHandleLoadFailed
};
typedef NSUInteger NSURLHandleStatus;

@protocol NSURLHandleClient

- (void)URLHandle:(NSURLHandle *)sender resourceDataDidBecomeAvailable:(NSData *)newBytes;
- (void)URLHandleResourceDidBeginLoading:(NSURLHandle *)sender;
- (void)URLHandleResourceDidFinishLoading:(NSURLHandle *)sender;
- (void)URLHandleResourceDidCancelLoading:(NSURLHandle *)sender;
- (void)URLHandle:(NSURLHandle *)sender resourceDidFailLoadingWithReason:(NSString *)reason;

@end

// Abstract: subclasses register themselves with +registerURLHandleClass: and override
// +canInitWithURL: and -beginLoadInBackground (and the write methods when they support writing).
@interface NSURLHandle : NSObject
{
@protected
    NSMutableArray *_clients;
    id _data;
    NSURLHandleStatus _status;
    NS_EXTRA_SLOT_FOR_SUBCLASS(NSURLHandle)
    NS_EXTRA_IVARS_BEGIN(NSURLHandle)
    NSString *_failure;
    NSURL *_url;
    NS_EXTRA_IVARS_END_IN_SUPER(NSURLHandle)
}

+ (void)registerURLHandleClass:(Class)anURLHandleSubclass;
+ (Class)URLHandleClassForURL:(NSURL *)anURL;
+ (BOOL)canInitWithURL:(NSURL *)anURL;
+ (NSURLHandle *)cachedHandleForURL:(NSURL *)anURL;

- (id)initWithURL:(NSURL *)anURL cached:(BOOL)willCache;
- (NSURLHandleStatus)status;
- (NSString *)failureReason;
- (void)addClient:(id <NSURLHandleClient>)client;
- (void)removeClient:(id <NSURLHandleClient>)client;
- (void)loadInBackground;
- (void)cancelLoadInBackground;
- (NSData *)resourceData;
- (NSData *)availableResourceData;
- (long long)expectedResourceDataSize;
- (void)flushCachedData;
- (void)backgroundLoadDidFailWithReason:(NSString *)reason;
- (void)didLoadBytes:(NSData *)newBytes loadComplete:(BOOL)yorn;

- (id)propertyForKey:(NSString *)propertyKey;
- (id)propertyForKeyIfAvailable:(NSString *)propertyKey;
- (BOOL)writeProperty:(id)propertyValue forKey:(NSString *)propertyKey;
- (BOOL)writeData:(NSData *)data;
- (NSData *)loadInForeground;
- (void)beginLoadInBackground;
- (void)endLoadInBackground;

@end
