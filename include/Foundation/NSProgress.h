#import <Foundation/NSObject.h>
#import <Foundation/NSString.h>
#import <Foundation/NSDictionary.h>

@class NSNumber;
@class NSMutableSet;
@class NSMutableDictionary;

typedef NSString * NSProgressKind NS_TYPED_EXTENSIBLE_ENUM;
typedef NSString * NSProgressUserInfoKey NS_TYPED_EXTENSIBLE_ENUM;
typedef NSString * NSProgressFileOperationKind NS_TYPED_EXTENSIBLE_ENUM;

NS_ASSUME_NONNULL_BEGIN

// Instance state of NSProgress; the layout is private. The variables live in the interface because
// 32-bit builds use the legacy runtime, which does not allow instance variables in an implementation.
typedef struct {
    int64_t completed;
    int64_t total;
    BOOL overflowed;
} NSProgressFraction;

@interface NSProgress : NSObject {
@private
    NSProgress *_parent; // weak, accessed with objc_loadWeak/objc_storeWeak
    NSMutableSet *_children;
    NSProgressFraction _selfFraction;
    NSProgressFraction _childFraction;
    int64_t _portionOfParent;
    NSMutableDictionary *_userInfo;
    NSProgressKind _kind;
    NSString *_localizedDescription;
    NSString *_localizedAdditionalDescription;
    void (^_cancellationHandler)(void);
    void (^_pausingHandler)(void);
    void (^_resumingHandler)(void);
    BOOL _cancelled;
    BOOL _paused;
    BOOL _cancellable;
    BOOL _pausable;
}

+ (nullable NSProgress *)currentProgress;
+ (NSProgress *)progressWithTotalUnitCount:(int64_t)unitCount;
+ (NSProgress *)discreteProgressWithTotalUnitCount:(int64_t)unitCount;
+ (NSProgress *)progressWithTotalUnitCount:(int64_t)unitCount parent:(NSProgress *)parent pendingUnitCount:(int64_t)portionOfParentTotalUnitCount;

- (instancetype)initWithParent:(nullable NSProgress *)parentProgressOrNil userInfo:(nullable NSDictionary<NSProgressUserInfoKey, id> *)userInfoOrNil NS_DESIGNATED_INITIALIZER;

- (void)becomeCurrentWithPendingUnitCount:(int64_t)unitCount;
- (void)resignCurrent;
- (void)performAsCurrentWithPendingUnitCount:(int64_t)unitCount usingBlock:(void (NS_NOESCAPE ^)(void))work NS_REFINED_FOR_SWIFT;
- (void)addChild:(NSProgress *)child withPendingUnitCount:(int64_t)inUnitCount;

@property int64_t totalUnitCount;
@property int64_t completedUnitCount;

@property (null_resettable, copy) NSString *localizedDescription;
@property (null_resettable, copy) NSString *localizedAdditionalDescription;

@property (getter=isCancellable) BOOL cancellable;
@property (getter=isPausable) BOOL pausable;
@property (readonly, getter=isCancelled) BOOL cancelled;
@property (readonly, getter=isPaused) BOOL paused;

@property (nullable, copy) void (^cancellationHandler)(void);
@property (nullable, copy) void (^pausingHandler)(void);
@property (nullable, copy) void (^resumingHandler)(void);

- (void)setUserInfoObject:(nullable id)objectOrNil forKey:(NSProgressUserInfoKey)key;

@property (readonly, getter=isIndeterminate) BOOL indeterminate;
@property (readonly) double fractionCompleted;
@property (readonly, getter=isFinished) BOOL finished;

- (void)cancel;
- (void)pause;
- (void)resume;

@property (readonly, copy) NSDictionary<NSProgressUserInfoKey, id> *userInfo;
@property (nullable, copy) NSProgressKind kind;
@property (nullable, copy) NSNumber *estimatedTimeRemaining NS_REFINED_FOR_SWIFT;
@property (nullable, copy) NSNumber *throughput NS_REFINED_FOR_SWIFT;
@property (nullable, copy) NSNumber *fileTotalCount NS_REFINED_FOR_SWIFT;
@property (nullable, copy) NSNumber *fileCompletedCount NS_REFINED_FOR_SWIFT;
@property (nullable, copy) NSProgressFileOperationKind fileOperationKind;
@property (nullable, copy) NSURL *fileURL;

@end

// An object that reports its progress with an NSProgress.
@protocol NSProgressReporting <NSObject>
@property (readonly) NSProgress *progress;
@end

FOUNDATION_EXPORT NSProgressUserInfoKey const NSProgressEstimatedTimeRemainingKey;
FOUNDATION_EXPORT NSProgressUserInfoKey const NSProgressThroughputKey;
FOUNDATION_EXPORT NSProgressKind const NSProgressKindFile;
FOUNDATION_EXPORT NSProgressUserInfoKey const NSProgressFileOperationKindKey;
FOUNDATION_EXPORT NSProgressFileOperationKind const NSProgressFileOperationKindDownloading;
FOUNDATION_EXPORT NSProgressFileOperationKind const NSProgressFileOperationKindDecompressingAfterDownloading;
FOUNDATION_EXPORT NSProgressFileOperationKind const NSProgressFileOperationKindReceiving;
FOUNDATION_EXPORT NSProgressFileOperationKind const NSProgressFileOperationKindCopying;
FOUNDATION_EXPORT NSProgressUserInfoKey const NSProgressFileURLKey;
FOUNDATION_EXPORT NSProgressUserInfoKey const NSProgressFileTotalCountKey;
FOUNDATION_EXPORT NSProgressUserInfoKey const NSProgressFileCompletedCountKey;
FOUNDATION_EXPORT NSProgressUserInfoKey const NSProgressFileAnimationImageKey;
FOUNDATION_EXPORT NSProgressUserInfoKey const NSProgressFileAnimationImageOriginalRectKey;
FOUNDATION_EXPORT NSProgressUserInfoKey const NSProgressFileIconKey;

typedef void (^NSProgressUnpublishingHandler)(void);
typedef _Nullable NSProgressUnpublishingHandler (^NSProgressPublishingHandler)(NSProgress *progress);

@interface NSProgress (NSProgressPublishing)
@property (readonly, getter=isOld) BOOL old;
- (void)publish;
- (void)unpublish;
+ (id)addSubscriberForFileURL:(NSURL *)url withPublishingHandler:(NSProgressPublishingHandler)publishingHandler;
+ (void)removeSubscriber:(id)subscriber;
@end

NS_ASSUME_NONNULL_END
