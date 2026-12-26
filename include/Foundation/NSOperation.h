#import <Foundation/NSObject.h>
#import <Foundation/NSProgress.h>
#import <Foundation/NSLegacyIvarLayout.h>
#import <pthread.h>
#if !DARLING_NO_LIBDISPATCH
#import <dispatch/dispatch.h>
#endif

@class NSArray, NSSet;

typedef NS_ENUM(NSInteger, NSOperationQueuePriority) {
    NSOperationQueuePriorityVeryLow = -8L,
    NSOperationQueuePriorityLow = -4L,
    NSOperationQueuePriorityNormal = 0,
    NSOperationQueuePriorityHigh = 4,
    NSOperationQueuePriorityVeryHigh = 8
};

enum {
    NSOperationQueueDefaultMaxConcurrentOperationCount = -1
};

FOUNDATION_EXPORT NSString * const NSInvocationOperationVoidResultException;
FOUNDATION_EXPORT NSString * const NSInvocationOperationCancelledException;

@class _NSOperationInternal;
@interface NSOperation : NSObject
{
    _NSOperationInternal *_internal;
}

@property NSQualityOfService qualityOfService;
@property (copy) NSString *name;

- (id)init;
- (void)start;
- (void)main;
@property (readonly, getter=isCancelled) BOOL cancelled;
- (void)cancel;
@property (readonly, getter=isExecuting) BOOL executing;
@property (readonly, getter=isFinished) BOOL finished;
@property (readonly, getter=isConcurrent) BOOL concurrent;
@property (readonly, getter=isAsynchronous) BOOL asynchronous;
@property (readonly, getter=isReady) BOOL ready;
- (void)addDependency:(NSOperation *)op;
- (void)removeDependency:(NSOperation *)op;
@property (readonly, copy) NSArray *dependencies;
@property NSOperationQueuePriority queuePriority;
#if NS_BLOCKS_AVAILABLE
#if __BLOCKS__
- (void (^)(void))completionBlock;
#endif /* __BLOCKS__ */
#if __BLOCKS__
- (void)setCompletionBlock:(void (^)(void))block;
#endif /* __BLOCKS__ */
#endif
- (void)waitUntilFinished;
@property double threadPriority;

@end

@class NSMutableArray;
@interface NSBlockOperation : NSOperation
{
#if !DARLING_NO_LIBDISPATCH
    dispatch_block_t _block;
#endif /* !DARLING_NO_LIBDISPATCH */
    NSMutableArray *_blocks;
}

#if NS_BLOCKS_AVAILABLE
// Implemented by NSBlockOperation; expose it to Swift as BlockOperation(block:).
#if __BLOCKS__
- (instancetype)initWithBlock:(void (^)(void))block;
#endif /* __BLOCKS__ */
#if __BLOCKS__
+ (id)blockOperationWithBlock:(void (^)(void))block;
#endif /* __BLOCKS__ */
#if __BLOCKS__
- (void)addExecutionBlock:(void (^)(void))block;
#endif /* __BLOCKS__ */
- (NSArray *)executionBlocks;
#endif

@end

@interface NSInvocationOperation : NSOperation
{
    NSInvocation *_inv;
}

- (id)initWithTarget:(id)target selector:(SEL)sel object:(id)arg;
- (id)initWithInvocation:(NSInvocation *)inv;
- (NSInvocation *)invocation;
- (id)result;

@end

@class NSMutableArray, _NSOperationQueueInternal;

@interface NSOperationQueue : NSObject <NSProgressReporting>
{
    NS_EXTRA_IVARS_BEGIN(NSOperationQueue)
    BOOL _suspended;
    NSString *_name;
    NSInteger _maxConcurrentOperationCount;
    pthread_mutex_t _queuelock;
    pthread_mutexattr_t _mta;

    NSMutableArray *_pendingOperations;
    NSMutableArray *_operations;
    NSMutableArray *_operationsToStart;

    _NSOperationQueueInternal *_internal;

    BOOL _isMainQueue;
    NSQualityOfService _qualityOfService;
    NS_EXTRA_IVARS_END(NSOperationQueue)
    NS_LEGACY_IVAR_PAD(_NSOperationQueueReserved, 4)
}

@property NSQualityOfService qualityOfService;

@property (class, readonly, strong) NSOperationQueue *currentQueue;
@property (class, readonly, strong) NSOperationQueue *mainQueue;
- (void)addOperation:(NSOperation *)op;
- (void)addOperations:(NSArray *)ops waitUntilFinished:(BOOL)wait;
#if NS_BLOCKS_AVAILABLE
#if __BLOCKS__
- (void)addOperationWithBlock:(void (^)(void))block;
#endif /* __BLOCKS__ */
#endif
@property (readonly, copy) NSArray *operations;
@property (readonly) NSUInteger operationCount;
@property NSInteger maxConcurrentOperationCount;
@property (getter=isSuspended) BOOL suspended;
@property (copy) NSString *name;
// The dispatch queue the operations run on (the main queue's for the main
// operation queue); it can be set only while the queue has no operations.
#if !DARLING_NO_LIBDISPATCH
@property (assign) dispatch_queue_t underlyingQueue;
#endif /* !DARLING_NO_LIBDISPATCH */
- (void)cancelAllOperations;
- (void)waitUntilAllOperationsAreFinished;
#if __BLOCKS__
- (void)addBarrierBlock:(void (^)(void))barrier;
#endif /* __BLOCKS__ */
@property (readonly, strong) NSProgress *progress;

@end
