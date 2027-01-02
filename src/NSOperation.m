//
//  NSOperation.m
//  Foundation
//
//  Copyright (c) 2014 Apportable. All rights reserved.
//

#import <Foundation/NSOperation.h>
#import <Foundation/NSLegacyIvarAccess.h>
#include "CFOnce.h"
#import <Foundation/NSProgress.h>
#import <objc/runtime.h>
#import <Foundation/NSString.h>
#import <Foundation/NSArray.h>
#import <Foundation/NSLock.h>
#import <Foundation/NSSet.h>
#import <Foundation/NSKeyValueObserving.h>
#import <Foundation/NSDictionary.h>
#import <Foundation/NSThread.h>
#import <Foundation/NSInvocation.h>
#import <Foundation/NSException.h>
#import <Foundation/NSMethodSignature.h>
#import <pthread.h>
#if !DARLING_NO_LIBDISPATCH
#import <dispatch/dispatch.h>
#endif
#import <libkern/OSAtomic.h>

#import "CFSortFunctions.h"
#import "ForFoundationOnly.h"
#import "NSArrayInternal.h"
#import "NSProgressInternal.h"

enum __NSOperationState {
    NSOperationStateReady,
    NSOperationStateNotReady,
    NSOperationStateExecuting = 0x10,
    NSOperationStateFinished = 0xF4
};

typedef NSUInteger _NSOperationState;

#if !__BLOCKS__
// Without libdispatch the work that is handed to a queue of it runs on a thread of its own
struct NSOperationBackgroundWork {
    void (*function)(void *);
    void *argument;
};

static void *NSOperationBackgroundMain(void *info)
{
    struct NSOperationBackgroundWork *work = (struct NSOperationBackgroundWork *)info;
    NS_AUTORELEASEPOOL_BEGIN
        work->function(work->argument);
    NS_AUTORELEASEPOOL_END
    free(work);
    return NULL;
}

static void NSOperationRunInBackground(void (*function)(void *), void *argument)
{
    struct NSOperationBackgroundWork *work = malloc(sizeof(*work));
    if (work == NULL)
    {
        function(argument);
        return;
    }
    work->function = function;
    work->argument = argument;
    pthread_t thread;
    pthread_attr_t attr;
    pthread_attr_init(&attr);
    pthread_attr_setdetachstate(&attr, PTHREAD_CREATE_DETACHED);
    if (pthread_create(&thread, &attr, NSOperationBackgroundMain, work) != 0)
    {
        NSOperationBackgroundMain(work);
    }
    pthread_attr_destroy(&attr);
}
#endif

@interface NSOperation()

@property (nonatomic, readonly) _NSOperationInternal* _internal;

@end

@interface _NSOperationQueueInternal : NSObject {
@package
#if !DARLING_NO_LIBDISPATCH
    dispatch_queue_t _schedule_queue;
    // The queue set as underlyingQueue, or NULL.
    dispatch_queue_t _underlying_queue;
#endif
    NSString *_name;
    BOOL _overcommitsOperations;
}

@end

@interface _NSOperationInternal : NSObject {
@package
    NSOperationQueue *_queue;

    //THIS OPERATION IS NOT RETAINED.
    NSOperation *_operation;
    NSMutableArray *_dependencies;
    NSMutableSet *_inverse_dependencies;
    NSRecursiveLock *_dependencyLock;
    BOOL _hasExecuted;
    _NSOperationState _state;
    BOOL _cancelled;
    pthread_mutex_t _waitlock;
    pthread_cond_t _waitcondition;
    
#if __BLOCKS__
void (^_completionBlock)(void);
#endif /* __BLOCKS__ */

    double _threadPriority;
    NSOperationQueuePriority _queuePriority;
    int _waiting_deps;
    NSInteger _effectivePriorityValue;
    NSQualityOfService _qualityOfService;
}

@property (readonly) NSArray *dependencies;
@property NSQualityOfService qualityOfService;

- (id)initWithOperation:(NSOperation *)operation;

@end

static volatile int32_t _NSOperationQueueID = 0;

@interface NSOperationQueue()

- (void)_removeFinishedOperation:(_NSOperationInternal *)opi;
- (void)_queueSchedulerRun;

@end


static pthread_mutex_t _NSOperationLock = PTHREAD_RECURSIVE_MUTEX_INITIALIZER;

#if !__BLOCKS__
static void NSOperationTriggerReady(void *info)
{
    _NSOperationInternal *opi = (_NSOperationInternal *)info;
    pthread_mutex_lock(&_NSOperationLock);
    if (opi->_state >= NSOperationStateExecuting)
    {
        pthread_mutex_unlock(&_NSOperationLock);
        [opi release];
        return;
    }
    NSOperation *depOp = [opi->_operation retain];
    pthread_mutex_unlock(&_NSOperationLock);
    [depOp willChangeValueForKey:@"isReady"];
    [depOp didChangeValueForKey:@"isReady"];
    [depOp release];
    [opi release];
}

struct NSOperationRemoveWork {
    NSOperationQueue *queue;
    _NSOperationInternal *opi;
};

static void NSOperationRemoveFinishedOperation(void *info)
{
    struct NSOperationRemoveWork *work = (struct NSOperationRemoveWork *)info;
    [work->queue _removeFinishedOperation:work->opi];
    [work->queue release];
    [work->opi release];
    free(work);
}
#endif

@interface NSOperationQueue (DarlingProgressHooks)
- (void)_countOperationInProgress:(NSOperation *)operation;
@end

@implementation _NSOperationInternal

@synthesize dependencies=_dependencies;

// The value is stored and reported but not yet applied to scheduling.
@synthesize qualityOfService = _qualityOfService;

- (id)initWithOperation:(NSOperation *)operation
{
    self = [super init];
    if (self)
    {
        
#if __BLOCKS__
_completionBlock = nil;
#endif /* __BLOCKS__ */

        _operation = operation;
        _dependencies = nil;
        _inverse_dependencies = nil;
        _dependencyLock = nil;
        _hasExecuted = NO;
        _state = NSOperationStateReady; //every operation starts ready until you add a depedency to make it not ready
        _cancelled = NO;
        pthread_mutex_init(&_waitlock, NULL);
        pthread_cond_init(&_waitcondition, NULL);

        _threadPriority = 0.5;
        _queuePriority = NSOperationQueuePriorityNormal;
        _qualityOfService = NSQualityOfServiceDefault;
        _waiting_deps = 0;
        _effectivePriorityValue = 0;
        _queue = nil;
    }
    return self;
}

- (void)dealloc
{
    if (_state ==NSOperationStateExecuting)
    {
        DEBUG_BREAK();
    }
#if __BLOCKS__
    if (_completionBlock != NULL)
    {
        Block_release(_completionBlock);
        _completionBlock = NULL;
    }
#endif /* __BLOCKS__ */
    pthread_cond_destroy(&_waitcondition);
    pthread_mutex_destroy(&_waitlock);
    [_inverse_dependencies release];
    _inverse_dependencies = nil;
    [_dependencies release];
    _dependencies = nil;
    [_dependencyLock release];
    _dependencyLock = nil;
    _operation = nil;
    [super dealloc];
}

- (BOOL)isReady
{
    pthread_mutex_lock(&_NSOperationLock);
    if (_state >= NSOperationStateExecuting || _cancelled)
    {
        pthread_mutex_unlock(&_NSOperationLock);
        return YES;
    }
    if (_waiting_deps > 0)
    {
        pthread_mutex_unlock(&_NSOperationLock);
        return NO;
    }
    if (_dependencies == nil || [_dependencies count] == 0)
    {
        pthread_mutex_unlock(&_NSOperationLock);
        return YES;
    }
    NSArray *deps = [_dependencies copy];
    pthread_mutex_unlock(&_NSOperationLock);

    BOOL isReady = YES;
    for (NSOperation *oper in deps)
    {
        if ([oper isFinished] == NO)
        {
            isReady = NO;
            break;
        }
    }
    [deps release];
    return isReady;
}

- (BOOL)isExecuting
{
    return _state == NSOperationStateExecuting;
}

- (BOOL)isFinished
{
    return _state == NSOperationStateFinished;
}

- (BOOL)isCancelled
{
    return _cancelled;
}

- (void)cancel
{
    NSOperation *op = [_operation retain];
    NSOperationQueue *volatile queueToRun = nil;
    @try
    {
        pthread_mutex_lock(&_NSOperationLock);
        BOOL shouldCancel = !_cancelled;
        BOOL wasNotReady = (_state == NSOperationStateNotReady);
        pthread_mutex_unlock(&_NSOperationLock);
        if (shouldCancel)
        {
            [op willChangeValueForKey:@"isCancelled"];
            if (wasNotReady)
            {
                [op willChangeValueForKey:@"isReady"];
            }
            pthread_mutex_lock(&_NSOperationLock);
            if (_state == NSOperationStateNotReady)
            {
                _state = NSOperationStateReady;
                if (!wasNotReady)
                {
                    queueToRun = [_queue retain];
                }
            }
            _cancelled = YES;
            pthread_mutex_unlock(&_NSOperationLock);
            if (wasNotReady)
            {
                [op didChangeValueForKey:@"isReady"];
            }
            [op didChangeValueForKey:@"isCancelled"];
            if (queueToRun != nil)
            {
                [queueToRun _queueSchedulerRun];
            }
        }
    }
    @finally
    {
        [queueToRun release];
        [op release];
    }
}

- (double)threadPriority
{
    //TODO.. ignoring this.
    return _threadPriority;
}

- (void)setThreadPriority:(double)threadPriority
{
    //TODO.. ignoring this.
    _threadPriority = threadPriority;
}

- (void)addDependency:(NSOperation *)operation
{
    if (operation == nil || operation == _operation)
    {
        return;
    }
    NSOperation *op = [_operation retain];
    [operation retain];
    @try
    {
        [op willChangeValueForKey:@"dependencies"];
        [op willChangeValueForKey:@"isReady"];
        BOOL depActive = ![operation isFinished];
        pthread_mutex_lock(&_NSOperationLock);
        if (_dependencies == nil)
        {
            _dependencies = [[NSMutableArray alloc] initWithCapacity:2];
        }
        if ([_dependencies indexOfObjectIdenticalTo:operation] == NSNotFound)
        {
            [_dependencies addObject:operation];

            _NSOperationInternal *depInternal = operation._internal;
            if (depActive && depInternal != nil && depInternal->_state != NSOperationStateFinished)
            {
                if (depInternal->_inverse_dependencies == nil)
                {
                    depInternal->_inverse_dependencies = [[NSMutableSet alloc] initWithCapacity:2];
                }
                [depInternal->_inverse_dependencies addObject:self];
                _waiting_deps++;
                if (_state == NSOperationStateReady)
                {
                    _state = NSOperationStateNotReady;
                }
            }
        }
        pthread_mutex_unlock(&_NSOperationLock);
        [op didChangeValueForKey:@"isReady"];
        [op didChangeValueForKey:@"dependencies"];
    }
    @finally
    {
        [operation release];
        [op release];
    }
}

- (void)removeDependency:(NSOperation *)operation
{
    if (operation == nil)
    {
        return;
    }
    NSOperation *op = [_operation retain];
    [operation retain];
    @try
    {
        [op willChangeValueForKey:@"dependencies"];
        [op willChangeValueForKey:@"isReady"];
        pthread_mutex_lock(&_NSOperationLock);
        _NSOperationInternal *depInternal = operation._internal;
        if (depInternal != nil && depInternal->_inverse_dependencies != nil &&
            [depInternal->_inverse_dependencies member:self] != nil)
        {
            [depInternal->_inverse_dependencies removeObject:self];
            if (_waiting_deps > 0)
            {
                _waiting_deps--;
            }
            if (_waiting_deps == 0 && _state == NSOperationStateNotReady)
            {
                _state = NSOperationStateReady;
            }
        }
        [_dependencies removeObjectIdenticalTo:operation];
        pthread_mutex_unlock(&_NSOperationLock);
        [op didChangeValueForKey:@"isReady"];
        [op didChangeValueForKey:@"dependencies"];
    }
    @finally
    {
        [operation release];
        [op release];
    }
}

// QUIRK: the progress of the queue counts an operation as soon as -main returns: waiters, observers of isFinished,
// dependent operations and the completion block all see the new count. An operation cancelled before it ran is not
// counted, and neither is one whose class has a -start of its own. Not documented. Evidence: black-box observation on
// macOS 26.7.3 and 27.3 (tier 2). Test: tests/nsoperationqueue-progress-count.m
- (void)_countInProgressOfQueue
{
    pthread_mutex_lock(&_NSOperationLock);
    NSOperationQueue *queue = [_queue retain];
    pthread_mutex_unlock(&_NSOperationLock);
    [queue _countOperationInProgress:_operation];
    [queue release];
}

- (void)start
{
    NS_AUTORELEASEPOOL_BEGIN
        [_operation retain];
        @try
        {
            if ([_operation isExecuting])
            {
                [NSException raise:NSInvalidArgumentException format:@"Operation is already executing."];
                return;
            }

            if ([_operation isFinished])
            {
                return;
            }

            if (![_operation isReady])
            {
                [NSException raise:NSInvalidArgumentException format:@"Operation is not ready"];
                return;
            }

            if ([_operation isCancelled])
            {
                [_operation willChangeValueForKey:@"isFinished"];
                pthread_mutex_lock(&_NSOperationLock);
                _state = NSOperationStateFinished;
                pthread_mutex_unlock(&_NSOperationLock);
                [_operation didChangeValueForKey:@"isFinished"];
                return;
            }

            pthread_mutex_lock(&_NSOperationLock);
            BOOL needsExecuting = (_state != NSOperationStateExecuting);
            pthread_mutex_unlock(&_NSOperationLock);
            if (needsExecuting)
            {
                [_operation willChangeValueForKey:@"isExecuting"];
            }

            @try
            {
                if (needsExecuting)
                {
                    pthread_mutex_lock(&_NSOperationLock);
                    _state = NSOperationStateExecuting;
                    pthread_mutex_unlock(&_NSOperationLock);
                    [_operation didChangeValueForKey:@"isExecuting"];
                }
                [_operation main];
                [self _countInProgressOfQueue];
            }
            @finally
            {
                [_operation willChangeValueForKey:@"isFinished"];
                pthread_mutex_lock(&_NSOperationLock);
                BOOL wasExecuting = (_state == NSOperationStateExecuting);
                pthread_mutex_unlock(&_NSOperationLock);
                if (wasExecuting)
                {
                    [_operation willChangeValueForKey:@"isExecuting"];
                    pthread_mutex_lock(&_NSOperationLock);
                    _state = NSOperationStateFinished;
                    pthread_mutex_unlock(&_NSOperationLock);
                    [_operation didChangeValueForKey:@"isExecuting"];
                }
                else
                {
                    pthread_mutex_lock(&_NSOperationLock);
                    _state = NSOperationStateFinished;
                    pthread_mutex_unlock(&_NSOperationLock);
                }
                [_operation didChangeValueForKey:@"isFinished"];
            }
        }
        @finally
        {
            [_operation release];
        }
    NS_AUTORELEASEPOOL_END
}

- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object change:(NSDictionary *)change context:(void *)context
{
    if (object == _operation)
    {
        [_operation retain]; //retain because our actions may cause it to go away.
        if ([keyPath isEqualToString:@"isFinished"])
        {
            if (![_operation isFinished])
            {
                //not acutally finished. why did you call me?
                [_operation release];
                return;
            }
            
            pthread_mutex_lock(&_NSOperationLock);
            NSArray *dependents = nil;
            if (_inverse_dependencies != nil && [_inverse_dependencies count] > 0)
            {
                dependents = [[_inverse_dependencies allObjects] retain];
                [_inverse_dependencies removeAllObjects];
            }
            _state = NSOperationStateFinished;
            NSOperationQueue *queue = [_queue retain];
#if __BLOCKS__
            void (^block)(void) = _completionBlock != NULL ? Block_copy(_completionBlock) : NULL;
#endif /* __BLOCKS__ */
            pthread_mutex_unlock(&_NSOperationLock);

            for (_NSOperationInternal *_opi in dependents)
            {
                pthread_mutex_lock(&_NSOperationLock);
                BOOL shouldNotify = NO;
                if (_opi->_waiting_deps > 0)
                {
                    _opi->_waiting_deps--;
                }
                if (_opi->_waiting_deps == 0 && _opi->_state == NSOperationStateNotReady)
                {
                    _opi->_state = NSOperationStateReady;
                    shouldNotify = YES;
                }
                pthread_mutex_unlock(&_NSOperationLock);
                if (shouldNotify)
                {
#if __BLOCKS__
                    [_opi retain];
                    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_LOW, 0), ^{
                        pthread_mutex_lock(&_NSOperationLock);
                        if (_opi->_state >= NSOperationStateExecuting)
                        {
                            pthread_mutex_unlock(&_NSOperationLock);
                            [_opi release];
                            return;
                        }
                        NSOperation *depOp = [_opi->_operation retain];
                        pthread_mutex_unlock(&_NSOperationLock);
                        [depOp willChangeValueForKey:@"isReady"];
                        [depOp didChangeValueForKey:@"isReady"];
                        [depOp release];
                        [_opi release];
                    });
#else
                    [_opi retain];
                    NSOperationRunInBackground(NSOperationTriggerReady, _opi);
#endif /* __BLOCKS__ */
                }
            }
            [dependents release];

            // Let any thread in waitUntilFinished wake up.
            pthread_mutex_lock(&_waitlock);
            _state = NSOperationStateFinished;
            pthread_cond_broadcast(&_waitcondition);
            pthread_mutex_unlock(&_waitlock);

#if __BLOCKS__
            if (block)
            {
                dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_LOW, 0), ^{
                    block();
                    Block_release(block);
                });
            }
#endif /* __BLOCKS__ */

            if (queue != nil)
            {
#if __BLOCKS__
                dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
                    [queue _removeFinishedOperation:self];
                    [queue release];
                });
#else
                struct NSOperationRemoveWork *work = malloc(sizeof(*work));
                if (work != NULL)
                {
                    work->queue = queue;
                    work->opi = [self retain];
                    NSOperationRunInBackground(NSOperationRemoveFinishedOperation, work);
                }
                else
                {
                    [queue _removeFinishedOperation:self];
                    [queue release];
                }
#endif /* __BLOCKS__ */
            }


        }
        else if ([keyPath isEqualToString:@"isExecuting"])
        {
            pthread_mutex_lock(&_NSOperationLock);
            if (_state <= NSOperationStateExecuting && [_operation isExecuting])
            {
                _state = NSOperationStateExecuting;
            }
            pthread_mutex_unlock(&_NSOperationLock);
        }
        else if ([keyPath isEqualToString:@"isReady"])
        {
            pthread_mutex_lock(&_NSOperationLock);
            if (_state < NSOperationStateExecuting)
            {
                if ([_operation isReady])
                {
                    _state = NSOperationStateReady;

                    [_queue _queueSchedulerRun];
                }
                else
                {
                    _state = NSOperationStateNotReady;
                }
            }
            pthread_mutex_unlock(&_NSOperationLock);
        }
        [_operation release];
    }
}

#if __BLOCKS__
- (void (^)(void))completionBlock
{
    return _completionBlock;
}
#endif /* __BLOCKS__ */

#if __BLOCKS__
- (void)setCompletionBlock:(void (^)(void))block
{
    NSOperation *op = [_operation retain];
    void (^volatile newBlock)(void) = block != NULL ? Block_copy(block) : NULL;
    void (^volatile oldBlock)(void) = NULL;
    @try
    {
        [op willChangeValueForKey:@"completionBlock"];
        pthread_mutex_lock(&_NSOperationLock);
        oldBlock = _completionBlock;
        _completionBlock = newBlock;
        newBlock = NULL;
        pthread_mutex_unlock(&_NSOperationLock);
        Block_release(oldBlock);
        oldBlock = NULL;
        [op didChangeValueForKey:@"completionBlock"];
    }
    @finally
    {
        Block_release(newBlock);
        Block_release(oldBlock);
        [op release];
    }
}
#endif /* __BLOCKS__ */

- (NSOperationQueuePriority)queuePriority
{
    return _queuePriority;
}

- (void)setQueuePriority:(NSOperationQueuePriority)priority
{
    //CLAMPS!
    if (priority <= NSOperationQueuePriorityVeryLow)
    {
        _queuePriority = NSOperationQueuePriorityVeryLow;
    }
    else if (priority <= NSOperationQueuePriorityLow)
    {
        _queuePriority = NSOperationQueuePriorityLow;
    }
    else if (priority < NSOperationQueuePriorityHigh)
    {
        _queuePriority = NSOperationQueuePriorityNormal;
    }
    else if (priority < NSOperationQueuePriorityVeryHigh)
    {
        _queuePriority = NSOperationQueuePriorityHigh;
    }
    else
    {
        _queuePriority = NSOperationQueuePriorityVeryHigh;
    }
}

- (NSArray *)dependencies
{
    pthread_mutex_lock(&_NSOperationLock);
    NSArray *deps = _dependencies != nil ? [NSArray arrayWithArray:_dependencies] : [NSArray array];
    pthread_mutex_unlock(&_NSOperationLock);
    return deps;
}

- (void)waitUntilFinished
{
    if (_operation)
    {
        pthread_mutex_lock(&_waitlock);

        // Ensures thread actually waits
        while (![_operation isFinished])
        {
            pthread_cond_wait(&_waitcondition, &_waitlock);
        }

        pthread_mutex_unlock(&_waitlock);
        return;
    }
}

@end

static NSString const *NSOperationQueueKey = @"NSOperationQueue";
static char NSOperationNameKey;

@implementation NSOperation
// Declared in the header; the accessors are the methods of this class.
@dynamic cancelled, executing, finished, concurrent, dependencies, queuePriority, threadPriority;

@synthesize _internal=_internal;

- (NSString *)name
{
    return objc_getAssociatedObject(self, &NSOperationNameKey);
}

- (void)setName:(NSString *)name
{
    // Use automatic KVO and copy ownership without changing the public layout.
    objc_setAssociatedObject(self, &NSOperationNameKey, name, OBJC_ASSOCIATION_COPY);
}

+ (BOOL)automaticallyNotifiesObserversForKey:(NSString *)key {
    if ([key isEqualToString:@"isExecuting"] || [key isEqualToString:@"isReady"] || [key isEqualToString:@"isFinished"])
    {
        return NO;
    }
    return [super automaticallyNotifiesObserversForKey:key];
}

- (id)init
{
    self = [super init];
    if (self)
    {
        _internal = [[_NSOperationInternal alloc] initWithOperation:self];

        [self addObserver:_internal
               forKeyPath:@"isExecuting"
                  options:(NSKeyValueObservingOptionOld|NSKeyValueObservingOptionNew)
                  context:NULL];
        [self addObserver:_internal
               forKeyPath:@"isReady"
                  options:(NSKeyValueObservingOptionOld|NSKeyValueObservingOptionNew)
                  context:NULL];
        [self addObserver:_internal
               forKeyPath:@"isFinished"
                  options:(NSKeyValueObservingOptionOld|NSKeyValueObservingOptionNew)
                  context:NULL];

    }
    return self;
}

- (void)dealloc {
    if (_internal->_state == NSOperationStateExecuting)
    {
        DEBUG_BREAK();
    }
    [self removeObserver:_internal forKeyPath:@"isExecuting"];
    [self removeObserver:_internal forKeyPath:@"isReady"];
    [self removeObserver:_internal forKeyPath:@"isFinished"];
    _internal->_operation = nil;
    [_internal release];
    _internal = nil;
    [super dealloc];
}

/** KVO wrapped state properties property */

- (BOOL)isExecuting
{
    return [_internal isExecuting];
}

- (BOOL)isReady
{
    return [_internal isReady];
}

- (BOOL)isFinished
{
    return [_internal isFinished];
}

- (BOOL)isCancelled
{
    return [_internal isCancelled];
}

- (BOOL)isConcurrent
{
    //legacy. left around for 10.5 users.
    return NO;
}

// Documented default: operations run synchronously on the thread that starts them.
- (BOOL)isAsynchronous
{
    return NO;
}

/** depedencies */

- (void)addDependency:(NSOperation *)operation
{
    [_internal addDependency:operation];
}

- (void)removeDependency:(NSOperation *)operation
{
    [_internal removeDependency:operation];
}

- (NSArray *)dependencies
{
    return [_internal dependencies];
}

/** methods */

- (void)start
{
    [_internal start];
}

- (void)main
{
    // no-op base
}

- (void)cancel
{
    [_internal cancel];
}

- (void)waitUntilFinished
{
    [_internal waitUntilFinished];
}


/** completions */

#if __BLOCKS__
- (void(^)(void))completionBlock
{
    return [_internal completionBlock];
}
#endif /* __BLOCKS__ */

#if __BLOCKS__
- (void)setCompletionBlock:(void(^)(void))block
{
    [_internal setCompletionBlock:block];
}
#endif /* __BLOCKS__ */

/** priorities */

- (NSOperationQueuePriority)queuePriority
{
    return [_internal queuePriority];
}

- (void)setQueuePriority:(NSOperationQueuePriority)priority
{
    [_internal setQueuePriority:priority];
}

- (double)threadPriority
{
    return [_internal threadPriority];
}

- (void)setThreadPriority:(double)priority
{
    [_internal setThreadPriority:priority];
}

- (NSQualityOfService)qualityOfService
{
    return _internal.qualityOfService;
}

- (void)setQualityOfService: (NSQualityOfService)qualityOfService
{
    _internal.qualityOfService = qualityOfService;
}

@end


@implementation _NSOperationQueueInternal

- (id)initWithName:(NSString *)name
{
    self = [super init];
    if (self)
    {
        _name = [name retain];
        // GUESS: macOS default and GCD overcommit scheduling effect have not
        // been probed yet; default to YES and store/report the flag.
        _overcommitsOperations = YES;
#if __BLOCKS__
        _schedule_queue = dispatch_queue_create([_name UTF8String], DISPATCH_QUEUE_SERIAL);
#endif /* __BLOCKS__ */
    }
    return self;
}

- (void)dealloc
{
#if __BLOCKS__
    dispatch_release(_schedule_queue);
    _schedule_queue = NULL;
    if (_underlying_queue)
        dispatch_release(_underlying_queue);
#endif /* __BLOCKS__ */
    [_name release];
    _name = nil;
    [super dealloc];
}

@end


static char DarlingBarrierKey, DarlingBarrierOpKey, DarlingProgressKey;

@implementation NSOperationQueue

// The value is stored and reported but not yet applied to scheduling.
NS_EXTRA_SYNTHESIZE_ASSIGN(NSOperationQueue, qualityOfService, _qualityOfService, NSQualityOfService, qualityOfService, setQualityOfService:)

+ (BOOL)automaticallyNotifiesObserversForKey:(NSString *)key
{
    if ([key isEqualToString:@"operations"] ||
        [key isEqualToString:@"operationCount"] ||
        [key isEqualToString:@"maxConcurrentOperationCount"] ||
        [key isEqualToString:@"suspended"] ||
        [key isEqualToString:@"name"])
    {
        return NO;
    }
    return [super automaticallyNotifiesObserversForKey:key];
}


/** specifics */
+ (NSOperationQueue *)currentQueue
{
    NSThread *thread = [NSThread currentThread];
    NSOperationQueue *queue = [[thread threadDictionary] objectForKey:NSOperationQueueKey];
    if (queue != nil)
    {
        return queue;
    }
    if ([thread isMainThread])
    {
        return [self mainQueue];
    }
    return nil;
}

+ (NSOperationQueue *)mainQueue
{
    static __CFOnceToken once = 0L;
    static NSOperationQueue *mainQueue = nil;
    CF_ONCE_BEGIN(once)
        NSOperationQueue *queue = [[NSOperationQueue alloc] init];
        if (queue != nil)
        {
            NS_EXTRA(NSOperationQueue, queue)->_isMainQueue = YES;
            NS_EXTRA(NSOperationQueue, queue)->_qualityOfService = NSQualityOfServiceUserInteractive;
            [queue setMaxConcurrentOperationCount:1];
            [queue setName:@"Main Operation Queue"];
            mainQueue = queue;
        }
    CF_ONCE_END(once);
    return mainQueue;
}

- (id)init
{
    self = [super init];
    if (self)
    {
        NS_EXTRA(NSOperationQueue, self)->_name = [[NSString alloc] initWithFormat:@"NSOperationQueue %d",OSAtomicIncrement32(&_NSOperationQueueID)];
        NS_EXTRA(NSOperationQueue, self)->_internal = [[_NSOperationQueueInternal alloc] initWithName:NS_EXTRA(NSOperationQueue, self)->_name];
        pthread_mutexattr_init(&NS_EXTRA(NSOperationQueue, self)->_mta);
        pthread_mutexattr_settype(&NS_EXTRA(NSOperationQueue, self)->_mta, PTHREAD_MUTEX_RECURSIVE);
        pthread_mutex_init(&NS_EXTRA(NSOperationQueue, self)->_queuelock, &NS_EXTRA(NSOperationQueue, self)->_mta);
        NS_EXTRA(NSOperationQueue, self)->_suspended = NO;
        NS_EXTRA(NSOperationQueue, self)->_pendingOperations = [[NSMutableArray alloc] initWithCapacity:5];
        NS_EXTRA(NSOperationQueue, self)->_operationsToStart = [[NSMutableArray alloc] initWithCapacity:5];
        NS_EXTRA(NSOperationQueue, self)->_operations = [[NSMutableArray alloc] initWithCapacity:5];
        NS_EXTRA(NSOperationQueue, self)->_maxConcurrentOperationCount = NSOperationQueueDefaultMaxConcurrentOperationCount;
        NS_EXTRA(NSOperationQueue, self)->_isMainQueue = NO;
        NS_EXTRA(NSOperationQueue, self)->_qualityOfService = NSQualityOfServiceDefault;
    }
    return self;
}

- (void)dealloc
{
    pthread_mutex_lock(&_NSOperationLock);
    for (NSOperation *op in NS_EXTRA(NSOperationQueue, self)->_pendingOperations)
    {
        op._internal->_queue = nil;
    }
    for (NSOperation *op in NS_EXTRA(NSOperationQueue, self)->_operations)
    {
        op._internal->_queue = nil;
    }
    pthread_mutex_unlock(&_NSOperationLock);
    [NS_EXTRA(NSOperationQueue, self)->_pendingOperations release];
    NS_EXTRA(NSOperationQueue, self)->_pendingOperations = nil;
    [NS_EXTRA(NSOperationQueue, self)->_operationsToStart release];
    NS_EXTRA(NSOperationQueue, self)->_operationsToStart = nil;
    [NS_EXTRA(NSOperationQueue, self)->_operations release];
    NS_EXTRA(NSOperationQueue, self)->_operations = nil;
    [NS_EXTRA(NSOperationQueue, self)->_name release];
    NS_EXTRA(NSOperationQueue, self)->_name = nil;
    [NS_EXTRA(NSOperationQueue, self)->_internal release];
    NS_EXTRA(NSOperationQueue, self)->_internal = nil;
    pthread_mutex_destroy(&NS_EXTRA(NSOperationQueue, self)->_queuelock);
    pthread_mutexattr_destroy(&NS_EXTRA(NSOperationQueue, self)->_mta);
    NS_EXTRA_FREE(NSOperationQueue, self);
    [super dealloc];
}

- (NSString *)description
{
    pthread_mutex_lock(&NS_EXTRA(NSOperationQueue, self)->_queuelock);
    NSString *desc = [NSString stringWithFormat:@"<NSOperationQueue name:\"%@\" executing:%lu pending:%lu >",NS_EXTRA(NSOperationQueue, self)->_name,(unsigned long)[NS_EXTRA(NSOperationQueue, self)->_operations count],(unsigned long)[NS_EXTRA(NSOperationQueue, self)->_pendingOperations count]];
    pthread_mutex_unlock(&NS_EXTRA(NSOperationQueue, self)->_queuelock);
    return desc;
}

/** manage */
- (void)addOperation:(NSOperation *)op
{
    if (op == nil)
    {
        return;
    }

    [op retain];
    pthread_mutex_lock(&NS_EXTRA(NSOperationQueue, self)->_queuelock);
    if ([NS_EXTRA(NSOperationQueue, self)->_pendingOperations indexOfObjectIdenticalTo:op] != NSNotFound)
    {
        pthread_mutex_unlock(&NS_EXTRA(NSOperationQueue, self)->_queuelock);
        [op autorelease]; //Auto releasing so we can put the op in the log message but still raise from here.
        [NSException raise:NSInvalidArgumentException format:@"operation %@ is already in the queue", op];
        return;
    }
    pthread_mutex_unlock(&NS_EXTRA(NSOperationQueue, self)->_queuelock);

    if (op._internal->_state >= NSOperationStateExecuting)
    {
        [op autorelease]; //Auto releasing so we can put the op in the log message but still raise from here.
        [NSException raise:NSInvalidArgumentException format:@"operation %@ has already started running", op];
        return;
    }

    if (op._internal->_queue != nil)
    {
        NSLog(@"operation %@ is already scheduled in another queue", op);
        NSOperationQueue *otherQueue = op._internal->_queue;
        //TODO.. if we can't aquire a lock, defer until later.
        [otherQueue willChangeValueForKey:@"operationCount"];
        [otherQueue willChangeValueForKey:@"operations"];
        pthread_mutex_lock(&(NS_EXTRA(NSOperationQueue, otherQueue)->_queuelock));
        BOOL wasInFlight = ([NS_EXTRA(NSOperationQueue, otherQueue)->_operations indexOfObjectIdenticalTo:op] != NSNotFound);
        [NS_EXTRA(NSOperationQueue, otherQueue)->_operations removeObjectIdenticalTo:op];
        [NS_EXTRA(NSOperationQueue, otherQueue)->_pendingOperations removeObjectIdenticalTo:op];
        pthread_mutex_unlock(&(NS_EXTRA(NSOperationQueue, otherQueue)->_queuelock));
        [otherQueue didChangeValueForKey:@"operations"];
        [otherQueue didChangeValueForKey:@"operationCount"];
        if (wasInFlight)
            [otherQueue release]; // balances the retain taken when the scheduler moved op into _operations
    }

    pthread_mutex_lock(&NS_EXTRA(NSOperationQueue, self)->_queuelock);
    NSOperation *barrier = [objc_getAssociatedObject(self, &DarlingBarrierKey) retain];
    pthread_mutex_unlock(&NS_EXTRA(NSOperationQueue, self)->_queuelock);
    if (barrier != nil && barrier != op && ![barrier isFinished])
    {
        // Operations added after a barrier block wait for it.
        [op addDependency:barrier];
    }
    [barrier release];

    op._internal->_queue = self;
    [self willChangeValueForKey:@"operationCount"];
    [self willChangeValueForKey:@"operations"];
    pthread_mutex_lock(&NS_EXTRA(NSOperationQueue, self)->_queuelock);
    [NS_EXTRA(NSOperationQueue, self)->_pendingOperations addObject:op];
    pthread_mutex_unlock(&NS_EXTRA(NSOperationQueue, self)->_queuelock);
    [self didChangeValueForKey:@"operations"];
    [self didChangeValueForKey:@"operationCount"];
    [op release];

    if ([op isReady] && !NS_EXTRA(NSOperationQueue, self)->_suspended)
    {
        [self _queueSchedulerRun];
    }
}

- (void)addOperations:(NSArray *)ops waitUntilFinished:(BOOL)wait
{
    for (NSOperation *op in ops)
    {
        [self addOperation:op];
    }
    if (wait)
    {
        for (NSOperation *op in ops)
        {
            [op waitUntilFinished];
        }
    }
}

#if __BLOCKS__
- (void)addOperationWithBlock:(void (^)(void))block
{
    if (block == nil)
    {
        [NSException raise:NSInvalidArgumentException format:@"Cannot add nil block to operation queue"];
        return;
    }

    [self addOperation:[NSBlockOperation blockOperationWithBlock:block]];
}
#endif /* __BLOCKS__ */

- (NSArray *)operations
{
    pthread_mutex_lock(&NS_EXTRA(NSOperationQueue, self)->_queuelock);
    NSMutableArray *operations = [NSMutableArray arrayWithArray:NS_EXTRA(NSOperationQueue, self)->_operations];
    [operations addObjectsFromArray:NS_EXTRA(NSOperationQueue, self)->_pendingOperations];
    pthread_mutex_unlock(&NS_EXTRA(NSOperationQueue, self)->_queuelock);
    return operations;
}

- (NSUInteger)operationCount
{
    pthread_mutex_lock(&NS_EXTRA(NSOperationQueue, self)->_queuelock);
    NSUInteger count = [NS_EXTRA(NSOperationQueue, self)->_operations count] + [NS_EXTRA(NSOperationQueue, self)->_pendingOperations count];
    pthread_mutex_unlock(&NS_EXTRA(NSOperationQueue, self)->_queuelock);
    return count;
}

- (void)cancelAllOperations
{
    [self.operations makeObjectsPerformSelector:@selector(cancel) withObject:nil];
}

/*
 From what I can tell from the docs, this waits until the currently queued operations
 have finished at the time it's called. If someone adds from other threads after this call
 you ignore it.
 */
- (void)waitUntilAllOperationsAreFinished
{
    [self retain];
    for (NSOperation *operation in [self operations])
    {
        [operation waitUntilFinished];
        // The queue drops a finished operation a moment later; the waiter must see it gone on return.
        [self _removeFinishedOperation:operation._internal];
    }
    [self release];
}

/** limits */

- (NSInteger)maxConcurrentOperationCount
{
    return NS_EXTRA(NSOperationQueue, self)->_maxConcurrentOperationCount;
}

- (void)setMaxConcurrentOperationCount:(NSInteger)count
{
    [self willChangeValueForKey:@"maxConcurrentOperationCount"];
    pthread_mutex_lock(&NS_EXTRA(NSOperationQueue, self)->_queuelock);
    NSInteger oldCount = NS_EXTRA(NSOperationQueue, self)->_maxConcurrentOperationCount;
    NS_EXTRA(NSOperationQueue, self)->_maxConcurrentOperationCount = count;
    pthread_mutex_unlock(&NS_EXTRA(NSOperationQueue, self)->_queuelock);
    BOOL increased = (count == NSOperationQueueDefaultMaxConcurrentOperationCount &&
                      oldCount != NSOperationQueueDefaultMaxConcurrentOperationCount) ||
                     (oldCount != NSOperationQueueDefaultMaxConcurrentOperationCount &&
                      count > oldCount);
    if (increased)
    {
        [self _queueSchedulerRun];
    }
    [self didChangeValueForKey:@"maxConcurrentOperationCount"];
}

/** suspending */
- (void)setSuspended:(BOOL)suspended
{
    if (NS_EXTRA(NSOperationQueue, self)->_suspended != suspended)
    {
        [self willChangeValueForKey:@"suspended"];
        NS_EXTRA(NSOperationQueue, self)->_suspended = suspended;
        if (!NS_EXTRA(NSOperationQueue, self)->_suspended)
        {
            [self _queueSchedulerRun];
        }
        [self didChangeValueForKey:@"suspended"];
    }
}

- (BOOL)isSuspended
{
    return NS_EXTRA(NSOperationQueue, self)->_suspended;
}

/** naming */
- (void)setName:(NSString *)name
{
    [self willChangeValueForKey:@"name"];
    if (![NS_EXTRA(NSOperationQueue, self)->_name isEqual:name])
    {
        [NS_EXTRA(NSOperationQueue, self)->_name release];
        NS_EXTRA(NSOperationQueue, self)->_name = [name copy];
    }
    [self didChangeValueForKey:@"name"];
}

- (NSString *)name
{
    return [[NS_EXTRA(NSOperationQueue, self)->_name retain] autorelease];
}


/** internal magic */

- (void)_removeFinishedOperation:(_NSOperationInternal *)opi
{
    if (opi->_state != NSOperationStateFinished)
    {
        return;
    }
    //just incase some takes an operation out of being finished after we queue up doing this.

    NSOperation *op = nil;
    pthread_mutex_lock(&NS_EXTRA(NSOperationQueue, self)->_queuelock);
    // Finished operations are reported more than once; retain only while still owned by _operations.
    NSOperation *rawOp = opi->_operation;
    BOOL wasQueued = (rawOp != nil) && ([NS_EXTRA(NSOperationQueue, self)->_operations indexOfObjectIdenticalTo:rawOp] != NSNotFound);
    if (wasQueued)
    {
        op = [rawOp retain];
    }
    pthread_mutex_unlock(&NS_EXTRA(NSOperationQueue, self)->_queuelock);

    if (!wasQueued)
    {
        [self _queueSchedulerRun];
        return;
    }

    [self willChangeValueForKey:@"operationCount"];
    [self willChangeValueForKey:@"operations"];
    pthread_mutex_lock(&NS_EXTRA(NSOperationQueue, self)->_queuelock);
    BOOL removed = ([NS_EXTRA(NSOperationQueue, self)->_operations indexOfObjectIdenticalTo:op] != NSNotFound);
    if (removed)
        [NS_EXTRA(NSOperationQueue, self)->_operations removeObjectIdenticalTo:op];
    pthread_mutex_unlock(&NS_EXTRA(NSOperationQueue, self)->_queuelock);
    [self didChangeValueForKey:@"operations"];
    [self didChangeValueForKey:@"operationCount"];
    [op release];
    [self _queueSchedulerRun];
    if (removed)
        [self release]; // balances the in-flight retain from _schedulerRun; may deallocate the queue
}

//called when things need to happen.

#if !__BLOCKS__
- (void)_schedulerThread
{
    [self _schedulerRun];
    [self release];
}

// What the Block of _schedulerRun does for each operation it starts
- (void)_startOperation:(NSOperation *)op
{
    NSMutableDictionary *threadDictionary = [[NSThread currentThread] threadDictionary];
    NSOperationQueue *previousValue = [threadDictionary objectForKey:NSOperationQueueKey];
    [threadDictionary setObject:self forKey:NSOperationQueueKey];
    [op start];
    if ([op isFinished] && op._internal->_state != NSOperationStateFinished)
    {
        [op._internal observeValueForKeyPath:@"isFinished" ofObject:op change:nil context:nil];
    }
    if (!previousValue)
    {
        [threadDictionary removeObjectForKey:NSOperationQueueKey];
    }
    else
    {
        [threadDictionary setObject:previousValue forKey:NSOperationQueueKey];
    }
    [op release];
}
#endif

- (void)_queueSchedulerRun
{
    [self retain];
    
#if __BLOCKS__
dispatch_async(NS_EXTRA(NSOperationQueue, self)->_internal->_schedule_queue, ^{
        [self _schedulerRun];
        [self release];
    });
#else
[NSThread detachNewThreadSelector:@selector(_schedulerThread) toTarget:self withObject:nil];
#endif /* __BLOCKS__ */

}

static NSInteger operationEffectivePriority(NSOperation *op, NSUInteger weightFactor)
{
    return op._internal->_effectivePriorityValue + op._internal->_queuePriority * (NSInteger)weightFactor;
}

static NSComparisonResult compareOperationEffectivePriorities(id obj1, id obj2, void *context)
{
    NSArray *pendingOperations = (NSArray *)context;
    NSUInteger weightFactor = [pendingOperations count];
    NSInteger weight1 = operationEffectivePriority((NSOperation *)obj1, weightFactor);
    NSInteger weight2 = operationEffectivePriority((NSOperation *)obj2, weightFactor);
    if (weight1 < weight2)
    {
        return NSOrderedDescending;
    }
    else if (weight1 > weight2)
    {
        return NSOrderedAscending;
    }
    else
    {
        return NSOrderedSame;
    }
}

- (void)_sortPendingOperations {
    // _pendingOperations is assumed to be locked already
    NSUInteger count = [NS_EXTRA(NSOperationQueue, self)->_pendingOperations count];
    if (count <= 1) {
        return;
    }
    BOOL sorted = YES;
    NSInteger prevWeight = operationEffectivePriority([NS_EXTRA(NSOperationQueue, self)->_pendingOperations objectAtIndex:0], count);
    for (NSUInteger i = 1; i < count; i++) {
        NSInteger weight = operationEffectivePriority([NS_EXTRA(NSOperationQueue, self)->_pendingOperations objectAtIndex:i], count);
        if (weight > prevWeight) {
            sorted = NO;
            break;
        }
        prevWeight = weight;
    }
    if (sorted) {
        return;
    }
#if !__BLOCKS__
    [NS_EXTRA(NSOperationQueue, self)->_pendingOperations sortUsingFunction:&compareOperationEffectivePriorities context:NS_EXTRA(NSOperationQueue, self)->_pendingOperations];
    return;
#else
    const NSUInteger kMaxCount = 512;
    if (count > kMaxCount) {
        [NS_EXTRA(NSOperationQueue, self)->_pendingOperations sortUsingFunction:&compareOperationEffectivePriorities context:NS_EXTRA(NSOperationQueue, self)->_pendingOperations];
        return;
    }
    [NS_EXTRA(NSOperationQueue, self)->_pendingOperations _mutate];
    NSRange range = NSMakeRange(0, count);
    id objs[kMaxCount];
    CFIndex indexes[kMaxCount];
    [NS_EXTRA(NSOperationQueue, self)->_pendingOperations getObjects:objs range:range];
    id *pobjs = objs;
    CFSortIndexes(indexes, count, 0, ^(CFIndex i1, CFIndex i2) {
        return (CFComparisonResult)compareOperationEffectivePriorities(pobjs[i1], pobjs[i2], NS_EXTRA(NSOperationQueue, self)->_pendingOperations);
    });
    assert(sizeof(id) == sizeof(CFIndex));
    for (NSUInteger i = 0; i < count; i++) {
        indexes[i] = (CFIndex)objs[indexes[i]]; // re-use indexes allocation
    }
    [NS_EXTRA(NSOperationQueue, self)->_pendingOperations replaceObjectsInRange:range withObjects:(id *)indexes count:count];
    return;
#endif /* !__BLOCKS__ */
}

- (void)_schedulerRun {
    pthread_mutex_lock(&NS_EXTRA(NSOperationQueue, self)->_queuelock);
    if (NS_EXTRA(NSOperationQueue, self)->_suspended)
    {
        pthread_mutex_unlock(&NS_EXTRA(NSOperationQueue, self)->_queuelock);
        return;
    }

    NSInteger operationsToAdd = NSIntegerMax;
    if (NS_EXTRA(NSOperationQueue, self)->_maxConcurrentOperationCount != NSOperationQueueDefaultMaxConcurrentOperationCount)
    {
        operationsToAdd = NS_EXTRA(NSOperationQueue, self)->_maxConcurrentOperationCount - [NS_EXTRA(NSOperationQueue, self)->_operations count];
    }

    if (operationsToAdd > 0)
    {
        [self _sortPendingOperations];
        for (NSOperation *op in NS_EXTRA(NSOperationQueue, self)->_pendingOperations)
        {
            if (operationsToAdd > 0 && op._internal->_state == NSOperationStateReady)
            {
                operationsToAdd--;
                [NS_EXTRA(NSOperationQueue, self)->_operationsToStart addObject:op];
            }
            else if (operationsToAdd <= 0)
            {
                if (op._internal->_state == NSOperationStateReady)
                {
                    op._internal->_effectivePriorityValue++;
                }
            }
        }

        for (NSOperation *op in NS_EXTRA(NSOperationQueue, self)->_operationsToStart)
        {
            [NS_EXTRA(NSOperationQueue, self)->_pendingOperations removeObjectIdenticalTo:op];
            [NS_EXTRA(NSOperationQueue, self)->_operations addObject:op];
            // In-flight work keeps the queue (and, through _operations, the operation) alive until
            // _removeFinishedOperation: drops it; op->_queue is unretained.
            [self retain];
            
#if __BLOCKS__
void (^start)(void) = ^{
                NSOperation *o = [op retain];
                NSMutableDictionary *threadDictionary = [[NSThread currentThread] threadDictionary];
                NSOperationQueue *previousValue = [threadDictionary objectForKey:NSOperationQueueKey];
                [threadDictionary setObject:self forKey:NSOperationQueueKey];
                //Lets get to work.
                [o start];
                //if the operation is not finished then they must have subclassed and replaced start. Finish will come later.
                //if the operation is finished, but KVO didn't fire to let the internal know, lets make sure we catch this to remove the operation
                if ([o isFinished] && o._internal->_state != NSOperationStateFinished)
                {
                    [o._internal observeValueForKeyPath:@"isFinished" ofObject:o change:nil context:nil];
                }
                
                if (!previousValue)
                {
                    [threadDictionary removeObjectForKey:NSOperationQueueKey];
                }
                else
                {
                    [threadDictionary setObject:previousValue forKey:NSOperationQueueKey];
                }
                [op release];
            };
#endif /* __BLOCKS__ */


#if __BLOCKS__
            if (NS_EXTRA(NSOperationQueue, self)->_isMainQueue)
            {
                dispatch_async(dispatch_get_main_queue(), start);
            }
            else if (NS_EXTRA(NSOperationQueue, self)->_internal->_underlying_queue)
            {
                dispatch_async(NS_EXTRA(NSOperationQueue, self)->_internal->_underlying_queue, start);
            }
            else
            {
                dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), start);
            }
#else
            [op retain];
            [NSThread detachNewThreadSelector:@selector(_startOperation:) toTarget:self withObject:op];
#endif /* __BLOCKS__ */
        }
        [NS_EXTRA(NSOperationQueue, self)->_operationsToStart removeAllObjects];
    }

    pthread_mutex_unlock(&NS_EXTRA(NSOperationQueue, self)->_queuelock);
}

// The dispatch queue the operations run on: the main queue for the main
// operation queue, and otherwise the one set, if any.
#if __BLOCKS__
- (dispatch_queue_t)underlyingQueue
{
    if (NS_EXTRA(NSOperationQueue, self)->_isMainQueue)
        return dispatch_get_main_queue();
    pthread_mutex_lock(&NS_EXTRA(NSOperationQueue, self)->_queuelock);
    dispatch_queue_t queue = NS_EXTRA(NSOperationQueue, self)->_internal->_underlying_queue;
    pthread_mutex_unlock(&NS_EXTRA(NSOperationQueue, self)->_queuelock);
    return queue;
}
#endif /* __BLOCKS__ */

#if __BLOCKS__
- (void)setUnderlyingQueue: (dispatch_queue_t)underlyingQueue
{
    // QUIRK: setting the main operation queue's underlying queue is ignored
    // rather than refused; it keeps the main dispatch queue. Evidence:
    // black-box observation on macOS 26.7.3 and Mac OS X 10.14.4 (tier 2).
    // Test: "quirk: the main queue keeps the main dispatch queue" in
    // tests/nsoperationqueue-underlying-queue.m.
    if (NS_EXTRA(NSOperationQueue, self)->_isMainQueue)
        return;

    pthread_mutex_lock(&NS_EXTRA(NSOperationQueue, self)->_queuelock);
    if ([NS_EXTRA(NSOperationQueue, self)->_operations count] + [NS_EXTRA(NSOperationQueue, self)->_pendingOperations count] != 0)
    {
        pthread_mutex_unlock(&NS_EXTRA(NSOperationQueue, self)->_queuelock);
        [NSException raise: NSInvalidArgumentException
                    format: @"The underlying queue of an operation queue that has operations cannot change"];
    }
    dispatch_queue_t oldQueue = NS_EXTRA(NSOperationQueue, self)->_internal->_underlying_queue;
    if (underlyingQueue)
        dispatch_retain(underlyingQueue);
    NS_EXTRA(NSOperationQueue, self)->_internal->_underlying_queue = underlyingQueue;
    pthread_mutex_unlock(&NS_EXTRA(NSOperationQueue, self)->_queuelock);
    if (oldQueue)
        dispatch_release(oldQueue);
}
#endif /* __BLOCKS__ */

// GUESS: private Foundation SPI observed in Mail compose; the default and
// scheduling effect have not been probed on macOS yet, so store and report
// the boolean under _queuelock without changing scheduling.
- (BOOL)overcommitsOperations
{
    pthread_mutex_lock(&NS_EXTRA(NSOperationQueue, self)->_queuelock);
    _NSOperationQueueInternal *internal = NS_EXTRA(NSOperationQueue, self)->_internal;
    BOOL value = internal != nil ? internal->_overcommitsOperations : YES;
    pthread_mutex_unlock(&NS_EXTRA(NSOperationQueue, self)->_queuelock);
    return value;
}

- (void)setOvercommitsOperations:(BOOL)overcommits
{
    pthread_mutex_lock(&NS_EXTRA(NSOperationQueue, self)->_queuelock);
    _NSOperationQueueInternal *internal = NS_EXTRA(NSOperationQueue, self)->_internal;
    if (internal != nil)
        internal->_overcommitsOperations = overcommits ? YES : NO;
    pthread_mutex_unlock(&NS_EXTRA(NSOperationQueue, self)->_queuelock);
}

@end

@implementation NSInvocationOperation

- (id)initWithTarget:(id)target selector:(SEL)sel object:(id)arg
{
    NSMethodSignature *sig = [target methodSignatureForSelector:sel];
    if (sig != nil)
    {
        NSInvocation *inv = [NSInvocation invocationWithMethodSignature:sig];
        [inv setTarget:target];
        [inv setSelector:sel];
        if ([sig numberOfArguments] > 2)
        {
            [inv setArgument:&arg atIndex:2];
        }
        return [self initWithInvocation:inv];
    }
    else
    {
        DEBUG_LOG("Invalid method signature for selector %s", sel_getName(sel));
        [self release];
        return nil;
    }
}

- (id)initWithInvocation:(NSInvocation *)inv
{
    self = [super init];
    if (self)
    {
        _inv = [inv retain];
        [inv retainArguments];
    }
    return self;
}

- (void)dealloc
{
    [_inv release];
    _inv = nil;
    [super dealloc];
}

- (NSInvocation *)invocation
{
    return (NSInvocation *)_inv;
}

- (void)main
{
    [(NSInvocation *)_inv invoke];
}

- (id)result
{
    id result = nil;
    [(NSInvocation *)_inv getReturnValue:&result];
    return result;
}

@end

@implementation NSBlockOperation

#if __BLOCKS__
- (id)initWithBlock:(void (^)(void))block
{
    if (block == NULL)
    {
        [self release];
        [NSException raise:NSInvalidArgumentException format:@"block is nil"];
        return nil;
    }

    self = [super init];
    if (self)
    {
        _block = Block_copy(block);
    }
    return self;
}
#endif /* __BLOCKS__ */

- (void)dealloc
{
    [_blocks release];
    _blocks = NULL;

    
#if __BLOCKS__
if (_block != NULL)
    {
        Block_release(_block);
    }
#endif /* __BLOCKS__ */


    [super dealloc];
}

#if __BLOCKS__
+ (id)blockOperationWithBlock:(void (^)(void))block
{
    return [[[self alloc] initWithBlock:block] autorelease];
}
#endif /* __BLOCKS__ */

#if __BLOCKS__
- (void)addExecutionBlock:(void (^)(void))block
{
    if (block == NULL)
    {
        [NSException raise:NSInvalidArgumentException format:@"block is nil"];
        return;
    }

    void (^item)() = Block_copy(block);
    @synchronized(self)
    {
        if (_blocks == nil)
        {
            _blocks = [[NSMutableArray alloc] init];
        }
        [_blocks addObject:item];
    }
    Block_release(item);
}
#endif /* __BLOCKS__ */

- (NSArray *)executionBlocks
{
    NSMutableArray *blocks = [[NSMutableArray alloc] init];
    @synchronized(self)
    {
        
#if __BLOCKS__
if (_block != nil)
        {
            [blocks addObject:_block];
        }
#endif /* __BLOCKS__ */

        if (_blocks != nil)
        {
            [blocks addObjectsFromArray:_blocks];
        }
    }

    return [blocks autorelease];
}

- (void)main
{
#if __BLOCKS__
    dispatch_block_t block = NULL;
    @synchronized(self)
    {
        if (_block != NULL)
        {
            block = Block_copy(_block);
        }
    }

    if (block != NULL)
    {
        @try
        {
            block();
        }
        @finally
        {
            Block_release(block);
        }
    }

    enum { kStackBlocks = 8 };
    dispatch_block_t stackBlocks[kStackBlocks];
    dispatch_block_t *volatile heapBlocks = NULL;
    dispatch_block_t *volatile blocks = NULL;
    volatile NSUInteger copiedCount = 0;
    NSUInteger count = 0;

    @try
    {
        @synchronized(self)
        {
            count = [_blocks count];
            if (count > 0)
            {
                if (count <= kStackBlocks)
                {
                    blocks = stackBlocks;
                }
                else if (count <= SIZE_MAX / sizeof(dispatch_block_t))
                {
                    heapBlocks = malloc(sizeof(dispatch_block_t) * count);
                    blocks = heapBlocks;
                }
                if (blocks != NULL)
                {
                    [_blocks getObjects:(id *)blocks range:NSMakeRange(0, count)];
                    for (NSUInteger i = 0; i < count; i++)
                    {
                        blocks[i] = Block_copy(blocks[i]);
                        copiedCount = i + 1;
                    }
                }
            }
        }

        if (blocks != NULL)
        {
            for (NSUInteger i = 0; i < copiedCount; i++)
            {
                blocks[i]();
            }
        }
    }
    @finally
    {
        for (NSUInteger i = 0; i < copiedCount; i++)
        {
            Block_release(blocks[i]);
        }
        free(heapBlocks);
    }
#endif /* __BLOCKS__ */
}

@end

@implementation NSOperationQueue (NSOperationQueueBarrierAndProgress)

// Documented: the block runs once every operation added before it has finished, and operations added after it wait
// until it has run. Both are dependencies: the barrier operation depends on the operations in the queue (and on the
// previous barrier), and -addOperation: makes later operations depend on the latest unfinished barrier.
#if __BLOCKS__
- (void)addBarrierBlock:(void (^)(void))barrier
{
    if (barrier == nil)
    {
        [NSException raise:NSInvalidArgumentException format:@"Cannot add nil barrier block to operation queue"];
        return;
    }
    NSBlockOperation *op = [NSBlockOperation blockOperationWithBlock:barrier];
    objc_setAssociatedObject(op, &DarlingBarrierOpKey, [NSNumber numberWithBool:YES], OBJC_ASSOCIATION_RETAIN);
    pthread_mutex_lock(&NS_EXTRA(NSOperationQueue, self)->_queuelock);
    NSOperation *previous = [objc_getAssociatedObject(self, &DarlingBarrierKey) retain];
    NSArray *existingOps = [[self operations] retain];
    objc_setAssociatedObject(self, &DarlingBarrierKey, op, OBJC_ASSOCIATION_RETAIN);
    pthread_mutex_unlock(&NS_EXTRA(NSOperationQueue, self)->_queuelock);
    for (NSOperation *existing in existingOps)
    {
        if (![existing isFinished])
            [op addDependency:existing];
    }
    if (previous != nil && ![previous isFinished])
        [op addDependency:previous];
    [existingOps release];
    [previous release];
    [self addOperation:op];
}
#endif /* __BLOCKS__ */

// Documented (NSOperation.h): progress starts at totalUnitCount = 0 and does not report progress until
// totalUnitCount is set; each completed user operation then adds 1 to completedUnitCount. Barrier blocks do not count.
- (NSProgress *)progress
{
    pthread_mutex_lock(&NS_EXTRA(NSOperationQueue, self)->_queuelock);
    NSProgress *progress = objc_getAssociatedObject(self, &DarlingProgressKey);
    if (progress == nil)
    {
        progress = [NSProgress discreteProgressWithTotalUnitCount:0];
        objc_setAssociatedObject(self, &DarlingProgressKey, progress, OBJC_ASSOCIATION_RETAIN);
    }
    [progress retain];
    pthread_mutex_unlock(&NS_EXTRA(NSOperationQueue, self)->_queuelock);
    return [progress autorelease];
}

- (void)_countOperationInProgress:(NSOperation *)operation
{
    NSProgress *progress = objc_getAssociatedObject(self, &DarlingProgressKey);
    if (progress != nil && [progress totalUnitCount] != 0 && objc_getAssociatedObject(operation, &DarlingBarrierOpKey) == nil)
        [progress _addCompletedUnitCount:1];
}

@end
