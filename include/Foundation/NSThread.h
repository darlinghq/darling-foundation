#import <Foundation/NSObject.h>
#import <Foundation/NSDate.h>
#import <Foundation/NSLegacyIvarLayout.h>
#import <pthread.h>

@class NSArray, NSMutableDictionary, NSDate, NSMutableArray;

#ifdef DARLING
@class NSLock;
#endif

FOUNDATION_EXPORT NSString * const NSWillBecomeMultiThreadedNotification;
FOUNDATION_EXPORT NSString * const NSDidBecomeSingleThreadedNotification;
FOUNDATION_EXPORT NSString * const NSThreadWillExitNotification;

typedef enum {
    NSThreadCreated,
    NSThreadStarted,
    NSThreadRunning,
    NSThreadCancelling,
    NSThreadEnding,
    NSThreadFinished
} NSThreadState;

@interface NSThread : NSObject
{
@package
    NS_EXTRA_IVARS_BEGIN(NSThread)
    pthread_t _thread;
    pthread_attr_t _attr;
    NSString *_name;
    NSMutableDictionary *_threadDictionary;
    NSThreadState _state;
    NSMutableArray *_performers;
    id _target;
    SEL _selector;
    id _argument;
#if __BLOCKS__
    void (^_block)(void);
#endif /* __BLOCKS__ */
#ifdef DARLING
    // for Cocotron additions (see below)
    NSMutableDictionary *_sharedObjects;
    NSLock *_sharedObjectLock;
#endif
    NSQualityOfService _qualityOfService;
    int _cancelled;
    NS_EXTRA_IVARS_END(NSThread)
    NS_LEGACY_IVAR_PAD(_NSThreadReserved, 44)
}

@property NSQualityOfService qualityOfService;

@property (class, readonly, retain) NSThread *currentThread;
+ (void)detachNewThreadSelector:(SEL)selector toTarget:(id)target withObject:(id)argument;
#if __BLOCKS__
+ (void)detachNewThreadWithBlock:(void (^)(void))block API_AVAILABLE(macos(10.12), ios(10.0));
#endif /* __BLOCKS__ */
+ (BOOL)isMultiThreaded;
+ (void)sleepUntilDate:(NSDate *)date;
+ (void)sleepForTimeInterval:(NSTimeInterval)ti;
+ (void)exit;
+ (double)threadPriority;
+ (BOOL)setThreadPriority:(double)p;
+ (NSArray *)callStackReturnAddresses;
+ (NSArray *)callStackSymbols;
@property (class, readonly) BOOL isMainThread;
@property (class, readonly, retain) NSThread *mainThread;
- (id)init;
- (id)initWithTarget:(id)target selector:(SEL)selector object:(id)argument;
#if __BLOCKS__
- (instancetype)initWithBlock:(void (^)(void))block API_AVAILABLE(macos(10.12), ios(10.0));
#endif /* __BLOCKS__ */
@property (readonly, retain) NSMutableDictionary *threadDictionary;
@property double threadPriority;
@property (copy) NSString *name;
@property NSUInteger stackSize;
@property (readonly) BOOL isMainThread;
@property (readonly, getter=isExecuting) BOOL executing;
@property (readonly, getter=isFinished) BOOL finished;
@property (readonly, getter=isCancelled) BOOL cancelled;
- (void)cancel;
- (void)start;
- (void)main;

@end

@interface NSObject (NSThreadPerformAdditions)

- (void)performSelectorOnMainThread:(SEL)aSelector withObject:(id)arg waitUntilDone:(BOOL)wait modes:(NSArray *)array;
- (void)performSelectorOnMainThread:(SEL)aSelector withObject:(id)arg waitUntilDone:(BOOL)wait;
- (void)performSelector:(SEL)aSelector onThread:(NSThread *)thr withObject:(id)arg waitUntilDone:(BOOL)wait modes:(NSArray *)array;
- (void)performSelector:(SEL)aSelector onThread:(NSThread *)thr withObject:(id)arg waitUntilDone:(BOOL)wait;
- (void)performSelectorInBackground:(SEL)aSelector withObject:(id)arg;

@end

#ifdef DARLING

@interface NSThread (CocotronAdditions)
- (NSMutableDictionary *)sharedDictionary;
- (id) sharedObjectForClassName:(NSString *)className;
- (void)setSharedObject:object forClassName:(NSString *)className;
@end

FOUNDATION_EXPORT NSThread *NSCurrentThread(void);
FOUNDATION_EXPORT id NSThreadSharedInstance(NSString *className);
FOUNDATION_EXPORT id NSThreadSharedInstanceDoNotCreate(NSString *className);

#endif
