#import <Foundation/NSObject.h>
#import <Foundation/NSError.h>
#import <Foundation/NSFileVersion.h>
#import <Foundation/NSOperation.h>
#import <Foundation/NSURL.h>
#import <Foundation/NSSet.h>

@protocol NSFilePresenter<NSObject>
@required

@property (nullable, readonly, copy) NSURL *presentedItemURL;
@property (readonly, retain) NSOperationQueue *presentedItemOperationQueue;

@optional

@property(nullable, readonly, copy) NSURL *primaryPresentedItemURL;
@property(readonly, strong) NSSet<NSURLResourceKey> *observedPresentedItemUbiquityAttributes;

#if NS_BLOCKS_AVAILABLE
#if __BLOCKS__
- (void)relinquishPresentedItemToReader:(void (^)(void (^reacquirer)(void)))reader;
#endif /* __BLOCKS__ */
#if __BLOCKS__
- (void)relinquishPresentedItemToWriter:(void (^)(void (^reacquirer)(void)))writer;
#endif /* __BLOCKS__ */
#if __BLOCKS__
- (void)savePresentedItemChangesWithCompletionHandler:(void (^)(NSError *errorOrNil))completionHandler;
#endif /* __BLOCKS__ */
#if __BLOCKS__
- (void)accommodatePresentedItemDeletionWithCompletionHandler:(void (^)(NSError *errorOrNil))completionHandler;
#endif /* __BLOCKS__ */
#endif
- (void)presentedItemDidMoveToURL:(NSURL *)newURL;
- (void)presentedItemDidChange;
- (void)presentedItemDidGainVersion:(NSFileVersion *)version;
- (void)presentedItemDidLoseVersion:(NSFileVersion *)version;
- (void)presentedItemDidResolveConflictVersion:(NSFileVersion *)version;
#if NS_BLOCKS_AVAILABLE
#if __BLOCKS__
- (void)accommodatePresentedSubitemDeletionAtURL:(NSURL *)url completionHandler:(void (^)(NSError *errorOrNil))completionHandler;
#endif /* __BLOCKS__ */
#endif
- (void)presentedSubitemDidAppearAtURL:(NSURL *)url;
- (void)presentedSubitemAtURL:(NSURL *)oldURL didMoveToURL:(NSURL *)newURL;
- (void)presentedSubitemDidChangeAtURL:(NSURL *)url;
- (void)presentedSubitemAtURL:(NSURL *)url didGainVersion:(NSFileVersion *)version;
- (void)presentedSubitemAtURL:(NSURL *)url didLoseVersion:(NSFileVersion *)version;
- (void)presentedSubitemAtURL:(NSURL *)url didResolveConflictVersion:(NSFileVersion *)version;
- (void)presentedItemDidChangeUbiquityAttributes:(NSSet<NSURLResourceKey> *)attributes;

@end
