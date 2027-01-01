//
//  NSThread.m
//  Foundation
//
//  Copyright (c) 2014 Apportable. All rights reserved.
//

#import <Foundation/NSThread.h>
#import <Foundation/NSLegacyIvarAccess.h>
#include "CFOnce.h"
#import <Foundation/NSArray.h>
#import <Foundation/NSDictionary.h>
#import <Foundation/NSException.h>
#import <Foundation/NSLock.h>
#import <Foundation/NSNotification.h>
#import <Foundation/NSRunLoop.h>
#import <Foundation/NSString.h>
#import <CoreFoundation/CFRunLoop.h>
#import <CoreFoundation/CFNumber.h>
#import <pthread.h>
#import <unistd.h>
#import <objc/message.h>
#import <execinfo.h>
#include <errno.h>
#include <math.h>
#include <time.h>

CFRunLoopRef _CFRunLoopGet0(pthread_t t);
CFTypeRef _CFRunLoopGet2(CFRunLoopRef rl);

NSString *const NSWillBecomeMultiThreadedNotification = @"NSWillBecomeMultiThreadedNotification";
NSString *const NSDidBecomeSingleThreadedNotification = @"NSDidBecomeSingleThreadedNotification";
NSString *const NSThreadWillExitNotification = @"NSThreadWillExitNotification";

static pthread_key_t NSThreadKey;

static NSThread *NSMainThread = nil;
static BOOL _NSIsMultiThreaded = NO;
static pthread_mutex_t _threadNameLock = PTHREAD_MUTEX_INITIALIZER;
_Static_assert(sizeof(NSThreadState) == sizeof(int), "NSThreadState must match int");

static NSArray *_NSCommonRunLoopModes(void)
{
    static NSArray *modes = nil;
    static __CFOnceToken once = 0L;
    CF_ONCE_BEGIN(once)
        id common = (id)kCFRunLoopCommonModes;
        modes = [[NSArray alloc] initWithObjects:&common count:1];
    CF_ONCE_END(once);
    return modes;
}

static void NSThreadEnd(void *context);

static void NSThreadInitialize() __attribute__((constructor));
static void NSThreadInitialize()
{
    pthread_key_create(&NSThreadKey, &NSThreadEnd);
    NSMainThread = [NSThread currentThread];
}

CF_PRIVATE
@interface _NSThreadPerformInfo : NSObject
{
@package
    id target;
    SEL selector;
    id argument;
    NSArray *modes;
    NSCondition *waiter;
    BOOL *signalled;
    CFRunLoopSourceRef source;
    CFIndex order;
}
@end

@implementation _NSThreadPerformInfo

- (void)dealloc
{
    [target release];
    target = nil;
    [argument release];
    argument = nil;
    [modes release];
    modes = nil;
    [waiter release];
    waiter = nil;
    if (source != NULL)
    {
        CFRelease(source);
        source = NULL;
    }
    [super dealloc];
}

@end


@interface NSThread (Internal)
- (BOOL)_setThreadPriority:(double)p;
@end

@implementation NSThread
// Declared in the header; the accessors are the methods of this class.
@dynamic threadPriority, name, stackSize, executing, finished, cancelled;

// The value is stored and reported but not yet applied to scheduling.
NS_EXTRA_SYNTHESIZE_ASSIGN(NSThread, qualityOfService, _qualityOfService, NSQualityOfService, qualityOfService, setQualityOfService:)

static void NSThreadEnd(void *context)
{
    NSThread *thread = (NSThread *)context;
    NS_AUTORELEASEPOOL_BEGIN
       [[NSNotificationCenter defaultCenter] postNotificationName:NSThreadWillExitNotification object:thread userInfo:nil];
    NS_AUTORELEASEPOOL_END
    __atomic_store_n((int *)&NS_EXTRA(NSThread, thread)->_state, NSThreadFinished, __ATOMIC_RELEASE);
    [thread release];
}

+ (NSThread *)currentThread
{
    NSThread *thread = pthread_getspecific(NSThreadKey);
    if (thread == nil)
    {
        thread = [[NSThread alloc] init];
        NS_EXTRA(NSThread, thread)->_thread = pthread_self();
        pthread_setspecific(NSThreadKey, thread);
    }
    return thread;
}

+ (void)detachNewThreadSelector:(SEL)selector toTarget:(id)target withObject:(id)argument
{
    NSThread *thread = [[NSThread alloc] initWithTarget:target selector:selector object:argument];
    [thread start];
    [thread release];
}

#if __BLOCKS__
+ (void)detachNewThreadWithBlock:(void (^)(void))block
{
    NSThread *thread = [[NSThread alloc] initWithBlock:block];
    [thread start];
    [thread release];
}
#endif /* __BLOCKS__ */

+ (BOOL)isMultiThreaded
{
    return _NSIsMultiThreaded;
}

+ (void)sleepUntilDate:(NSDate *)date
{
    [self sleepForTimeInterval:[date timeIntervalSinceNow]];
}

+ (void)sleepForTimeInterval:(NSTimeInterval)ti
{
    if (ti <= 0.0 || isnan(ti))
    {
        return;
    }
    const double maxSeconds = 2147483647.0;
    if (ti > maxSeconds)
    {
        ti = maxSeconds;
    }
    double whole = floor(ti);
    double frac = ti - whole;
    struct timespec req;
    struct timespec rem;
    req.tv_sec = (time_t)whole;
    req.tv_nsec = (long)(frac * 1000000000.0);
    if (req.tv_nsec >= 1000000000L)
    {
        req.tv_sec += 1;
        req.tv_nsec -= 1000000000L;
    }
    while (nanosleep(&req, &rem) == -1 && errno == EINTR)
    {
        req = rem;
    }
}

+ (void)exit
{
    pthread_exit(NULL);
}

+ (double)threadPriority
{
    return [[NSThread currentThread] threadPriority];
}

+ (BOOL)setThreadPriority:(double)p
{
    return [[NSThread currentThread] _setThreadPriority:p];
}

+ (NSArray *)callStackReturnAddresses
{
    void *stack[128] = { NULL };
    int count = backtrace(stack, (int)(sizeof(stack) / sizeof(stack[0])));
    if (count <= 1)
    {
        return [NSArray array];
    }
    CFNumberRef returnAddresses[128] = { NULL };
    NSUInteger validCount = 0;
    for (int i = 1; i < count; i++)
    {
        CFNumberRef num = CFNumberCreate(kCFAllocatorDefault, kCFNumberLongType, &stack[i]);
        if (num != NULL)
        {
            returnAddresses[validCount++] = num;
        }
    }

    NSArray *callStackReturnAddresses = [[NSArray alloc] initWithObjects:(id *)returnAddresses count:validCount];

    for (NSUInteger i = 0; i < validCount; i++)
    {
        CFRelease(returnAddresses[i]);
    }

    return [callStackReturnAddresses autorelease];
}

+ (NSArray *)callStackSymbols
{
    void *callstack[128];
    int frames = backtrace(callstack, 128);
    if (frames <= 1)
    {
        return [NSArray array];
    }
    char **strs = backtrace_symbols(callstack, frames);
    if (strs == NULL)
    {
        return [NSArray array];
    }

    NSMutableArray *array = [NSMutableArray array];
    for (int i = 1; i < frames; ++i)
    {
        if (strs[i] != NULL)
        {
            NSString *sym = [NSString stringWithFormat:@"%s", strs[i]];
            if (sym != nil)
            {
                [array addObject:sym];
            }
        }
    }

    free(strs);

    return array;
}

+ (BOOL)isMainThread
{
    return [[NSThread currentThread] isMainThread];
}

+ (NSThread *)mainThread
{
    return NSMainThread;
}

- (id)init
{
    self = [super init];
    if (self)
    {
        NS_EXTRA(NSThread, self)->_performers = [[NSMutableArray alloc] init];
        NS_EXTRA(NSThread, self)->_threadDictionary = [[NSMutableDictionary alloc] init];
        NS_EXTRA(NSThread, self)->_state = NSThreadCreated;
        NS_EXTRA(NSThread, self)->_cancelled = 0;
        NS_EXTRA(NSThread, self)->_qualityOfService = NSQualityOfServiceDefault;
        pthread_attr_init(&NS_EXTRA(NSThread, self)->_attr);
        // this is what iOS/Mac OS X seem to do, is this right for other operating systems?
        pthread_attr_setscope(&NS_EXTRA(NSThread, self)->_attr, PTHREAD_SCOPE_SYSTEM);
        // Joinable so callers like tests/thread-callbacks.m can pthread_join; &_attr still applies stackSize.
        pthread_attr_setdetachstate(&NS_EXTRA(NSThread, self)->_attr, PTHREAD_CREATE_JOINABLE);
#ifdef DARLING
        NS_EXTRA(NSThread, self)->_sharedObjects=[NSMutableDictionary new];
        if(_NSIsMultiThreaded)
            NS_EXTRA(NSThread, self)->_sharedObjectLock=[NSLock new];
#endif
    }
    return self;
}

- (id)initWithTarget:(id)target selector:(SEL)selector object:(id)argument
{
    self = [self init];
    if (self)
    {
        NS_EXTRA(NSThread, self)->_target = [target retain];
        NS_EXTRA(NSThread, self)->_selector = selector;
        NS_EXTRA(NSThread, self)->_argument = [argument retain];
    }
    return self;
}

#if __BLOCKS__
- (instancetype)initWithBlock:(void (^)(void))block
{
    self = [self init];
    if (self)
    {
        NS_EXTRA(NSThread, self)->_block = [block copy];
    }
    return self;
}
#endif /* __BLOCKS__ */

- (void)dealloc
{
    
#if __BLOCKS__
[NS_EXTRA(NSThread, self)->_block release];
#endif /* __BLOCKS__ */

    [NS_EXTRA(NSThread, self)->_target release];
    [NS_EXTRA(NSThread, self)->_argument release];
    [NS_EXTRA(NSThread, self)->_performers release];
    [NS_EXTRA(NSThread, self)->_threadDictionary release];
    [NS_EXTRA(NSThread, self)->_name release];
    pthread_attr_destroy(&NS_EXTRA(NSThread, self)->_attr);
#ifdef DARLING
   id oldSharedObjects=NS_EXTRA(NSThread, self)->_sharedObjects;
   NS_EXTRA(NSThread, self)->_sharedObjects=nil;
   [oldSharedObjects release];
   [NS_EXTRA(NSThread, self)->_sharedObjectLock release];
#endif
    NS_EXTRA_FREE(NSThread, self);
    [super dealloc];
}

- (NSMutableDictionary *)threadDictionary
{
    return NS_EXTRA(NSThread, self)->_threadDictionary;
}

- (double)threadPriority
{
    int policy = SCHED_FIFO;
    struct sched_param schedule;
    if (pthread_getschedparam(NS_EXTRA(NSThread, self)->_thread, &policy, &schedule) != 0)
    {
        return 1.0;
    }
    int min_priority = sched_get_priority_min(policy);
    int max_priority = sched_get_priority_max(policy);
    if (max_priority == min_priority)
    {
        return 0.5;
    }
    return (double)(schedule.sched_priority - min_priority) / (double)(max_priority - min_priority);
}

- (BOOL)_setThreadPriority:(double)p
{
    if (isnan(p))
    {
        return NO;
    }
    int policy = SCHED_FIFO;
    struct sched_param schedule;
    if (pthread_getschedparam(NS_EXTRA(NSThread, self)->_thread, &policy, &schedule) != 0)
    {
        return NO;
    }
    if (p > 1.0)
    {
        p = 1.0;
    }
    if (p < 0.0)
    {
        p = 0.0;
    }

    int min_priority = sched_get_priority_min(policy);
    int max_priority = sched_get_priority_max(policy);
    int prio = min_priority + (int)lround(p * (double)(max_priority - min_priority));
    if (prio < min_priority)
    {
        prio = min_priority;
    }
    if (prio > max_priority)
    {
        prio = max_priority;
    }
    schedule.sched_priority = prio;
    return pthread_setschedparam(NS_EXTRA(NSThread, self)->_thread, policy, &schedule) == 0;
}

- (void)setThreadPriority:(double)p
{
    [self _setThreadPriority:p];
}

- (void)setName:(NSString *)n
{
    NSString *copied = [n copy];
    if (n != nil && copied == nil)
    {
        return;
    }
    BOOL same = NO;
    NSString *old = nil;
    NSString *snap = nil;
    pthread_mutex_lock(&_threadNameLock);
    @try
    {
        same = (NS_EXTRA(NSThread, self)->_name == copied || (NS_EXTRA(NSThread, self)->_name != nil && copied != nil && [NS_EXTRA(NSThread, self)->_name isEqualToString:copied]));
        if (!same)
        {
            old = NS_EXTRA(NSThread, self)->_name;
            NS_EXTRA(NSThread, self)->_name = copied;
            snap = [NS_EXTRA(NSThread, self)->_name retain];
        }
    }
    @finally
    {
        pthread_mutex_unlock(&_threadNameLock);
    }
    if (same)
    {
        [copied release];
        return;
    }
    [old release];
    if (NS_EXTRA(NSThread, self)->_thread == pthread_self())
    {
        pthread_setname_np(snap != nil ? [snap UTF8String] : "");
    }
    [snap release];
}

- (NSString *)name
{
    pthread_mutex_lock(&_threadNameLock);
    NSString *snap = [NS_EXTRA(NSThread, self)->_name retain];
    pthread_mutex_unlock(&_threadNameLock);
    if (snap != nil)
    {
        return [snap autorelease];
    }
    char name[64] = { '\0' };
    NSString *created = nil;
    if (pthread_getname_np(NS_EXTRA(NSThread, self)->_thread, name, sizeof(name)) == 0)
    {
        name[sizeof(name) - 1] = '\0';
        created = [[NSString alloc] initWithUTF8String:name];
    }
    if (created == nil)
    {
        created = @"";
    }
    pthread_mutex_lock(&_threadNameLock);
    if (NS_EXTRA(NSThread, self)->_name == nil)
    {
        NS_EXTRA(NSThread, self)->_name = created;
        created = nil;
    }
    snap = [NS_EXTRA(NSThread, self)->_name retain];
    pthread_mutex_unlock(&_threadNameLock);
    [created release];
    return [snap autorelease];
}

- (NSUInteger)stackSize
{
    size_t sz = 0;
    pthread_attr_getstacksize(&NS_EXTRA(NSThread, self)->_attr, &sz);
    return sz;
}

- (void)setStackSize:(NSUInteger)s
{
    if (s >= 0x40000000)
    {
        s = 0x40000000;
    }
    pthread_attr_setstacksize(&NS_EXTRA(NSThread, self)->_attr, s);
}

- (BOOL)isMainThread
{
    return self == NSMainThread;
}

- (BOOL)isExecuting
{
    return __atomic_load_n((int *)&NS_EXTRA(NSThread, self)->_state, __ATOMIC_ACQUIRE) == NSThreadRunning;
}

- (BOOL)isFinished
{
    return __atomic_load_n((int *)&NS_EXTRA(NSThread, self)->_state, __ATOMIC_ACQUIRE) == NSThreadFinished;
}

- (BOOL)isCancelled
{
    return __atomic_load_n(&NS_EXTRA(NSThread, self)->_cancelled, __ATOMIC_ACQUIRE) != 0;
}

- (void)cancel
{
    __atomic_store_n(&NS_EXTRA(NSThread, self)->_cancelled, 1, __ATOMIC_RELEASE);
}

static void *__NSThread__main__(void *context)
{
    NSThread *thread = (NSThread *)context;
    NS_AUTORELEASEPOOL_BEGIN
        // Read before Running is visible: -start returns then, and a later -cancel must not skip -main.
        BOOL cancelled = [thread isCancelled];
        __atomic_store_n((int *)&NS_EXTRA(NSThread, thread)->_state, NSThreadRunning, __ATOMIC_RELEASE);
        pthread_setspecific(NSThreadKey, thread);
        if (!cancelled)
        {
            [thread main];
        }
        __atomic_store_n((int *)&NS_EXTRA(NSThread, thread)->_state, NSThreadFinished, __ATOMIC_RELEASE);
    NS_AUTORELEASEPOOL_END
    return NULL;
}

- (void)start
{
    int expected = NSThreadCreated;
    if (!__atomic_compare_exchange_n((int *)&NS_EXTRA(NSThread, self)->_state, &expected, NSThreadStarted, 0, __ATOMIC_ACQ_REL, __ATOMIC_ACQUIRE))
    {
        [NSException raise:NSInvalidArgumentException format:@"Attempting to start a thread more than once"];
        return;
    }
    [self retain];
    if (!__atomic_exchange_n(&_NSIsMultiThreaded, YES, __ATOMIC_ACQ_REL))
    {
        @try
        {
            [[NSNotificationCenter defaultCenter] postNotificationName:NSWillBecomeMultiThreadedNotification object:nil userInfo:nil];
        }
        @catch (id exception)
        {
            __atomic_store_n((int *)&NS_EXTRA(NSThread, self)->_state, NSThreadCreated, __ATOMIC_RELEASE);
            [self release];
            @throw exception;
        }
    }
    if (pthread_create(&NS_EXTRA(NSThread, self)->_thread, &NS_EXTRA(NSThread, self)->_attr, &__NSThread__main__, self) != 0)
    {
        __atomic_store_n((int *)&NS_EXTRA(NSThread, self)->_state, NSThreadCreated, __ATOMIC_RELEASE);
        [self release];
        [NSException raise:NSInternalInconsistencyException format:@"Failed to create thread"];
        return;
    }
    while (__atomic_load_n((int *)&NS_EXTRA(NSThread, self)->_state, __ATOMIC_ACQUIRE) <= NSThreadStarted)
    {
        sched_yield();
    }
}

- (void)main
{
#if __BLOCKS__
    if (NS_EXTRA(NSThread, self)->_block)
    {
        NS_EXTRA(NSThread, self)->_block();
    }
    else
#endif /* __BLOCKS__ */
    if (NS_EXTRA(NSThread, self)->_target && NS_EXTRA(NSThread, self)->_selector)
    {
        ((void (*)(id, SEL, id))objc_msgSend)(NS_EXTRA(NSThread, self)->_target, NS_EXTRA(NSThread, self)->_selector, NS_EXTRA(NSThread, self)->_argument);
    }
}

static void __NSThreadInfoPerformer(void *info)
{
    _NSThreadPerformInfo *performInfo = (_NSThreadPerformInfo *)info;
    NS_AUTORELEASEPOOL_BEGIN
        NSThread *t = [NSThread currentThread];
        // the bookkeeping below must also happen when the selector raises: a caller waiting for it
        // would otherwise never be woken, and the source would stay in the run loop's modes
        @try
        {
            [performInfo->target performSelector:performInfo->selector withObject:performInfo->argument];
        }
        @finally
        {
            // The receiver and the argument are kept only until the selector has been performed. Give
            // them back before waking a waiting caller: the caller may have passed an object that lives
            // in its own stack frame (a block that was never copied), which is gone once it resumes.
            [performInfo->target release];
            performInfo->target = nil;
            [performInfo->argument release];
            performInfo->argument = nil;
            if (performInfo->waiter) // this check is to ensure that the signaled variable will not be stale (without interfering with a potentially dead object for the waiter)
            {
                [performInfo->waiter lock];
                *performInfo->signalled = YES;
                [performInfo->waiter signal];
                [performInfo->waiter unlock];
            }
            // One source serves all the modes: it is removed from each of them once it has fired
            for (NSString *mode in performInfo->modes)
            {
                CFRunLoopRemoveSource(CFRunLoopGetCurrent(), performInfo->source, (CFStringRef)mode);
            }
            CFRelease(performInfo->source);
            performInfo->source = NULL;
            @synchronized(t) {
                [NS_EXTRA(NSThread, t)->_performers removeObject:performInfo];
            }
        }
    NS_AUTORELEASEPOOL_END
}

- (void)_nq:(_NSThreadPerformInfo *)info
{
    // CoreFoundation fires the pending sources sorted by order alone, so it must rise with each perform
    @synchronized(self) {
        _NSThreadPerformInfo *last = [NS_EXTRA(NSThread, self)->_performers lastObject];
        info->order = last != nil ? last->order + 1 : 0;
        [NS_EXTRA(NSThread, self)->_performers addObject:info];
    }
    CFRunLoopRef rl = _CFRunLoopGet0(NS_EXTRA(NSThread, self)->_thread);
    CFRunLoopSourceContext ctx = {
        .version = 0,
        .info = info,
        .perform = &__NSThreadInfoPerformer,
    };
    // A single source, added to every mode: the selector is performed once, and the source the
    // performer removes is the one that was added
    info->source = rl != NULL ? CFRunLoopSourceCreate(kCFAllocatorDefault, info->order, &ctx) : NULL;
    if (rl == NULL || info->source == NULL)
    {
        if (info->waiter != nil)
        {
            [info->waiter lock];
            *info->signalled = YES;
            [info->waiter signal];
            [info->waiter unlock];
        }
        @synchronized(self) {
            [NS_EXTRA(NSThread, self)->_performers removeObject:info];
        }
        return;
    }
    for (NSString *mode in info->modes)
    {
        CFRunLoopAddSource(rl, info->source, (CFStringRef)mode);
    }
    CFRunLoopSourceSignal(info->source);
    CFRunLoopWakeUp(rl);
}

@end

@implementation NSObject (NSThreadPerformAdditions)

- (void)performSelectorOnMainThread:(SEL)aSelector withObject:(id)arg waitUntilDone:(BOOL)waitUntilDone modes:(NSArray *)modes
{
    [self performSelector:aSelector onThread:[NSThread mainThread] withObject:arg waitUntilDone:waitUntilDone modes:modes];
}

+ (void)performSelectorOnMainThread:(SEL)aSelector withObject:(id)arg waitUntilDone:(BOOL)waitUntilDone modes:(NSArray *)modes
{
    [self performSelector:aSelector onThread:[NSThread mainThread] withObject:arg waitUntilDone:waitUntilDone modes:modes];   
}

- (void)performSelectorOnMainThread:(SEL)aSelector withObject:(id)arg waitUntilDone:(BOOL)waitUntilDone
{
    [self performSelector:aSelector onThread:[NSThread mainThread] withObject:arg waitUntilDone:waitUntilDone modes:_NSCommonRunLoopModes()];
}

+ (void)performSelectorOnMainThread:(SEL)aSelector withObject:(id)arg waitUntilDone:(BOOL)waitUntilDone
{
    [self performSelector:aSelector onThread:[NSThread mainThread] withObject:arg waitUntilDone:waitUntilDone modes:_NSCommonRunLoopModes()];   
}

static void NSThreadPerform(id self, SEL aSelector, NSThread *thr, id arg, BOOL waitUntilDone, NSArray *modes)
{
    if (thr == nil || [modes count] == 0)
    {
        return;
    }
    if ([NSThread currentThread] == thr && waitUntilDone)
    {
        ((void (*)(id, SEL, id))objc_msgSend)(self, aSelector, arg);
        return;
    }
    BOOL signalled = NO;
    _NSThreadPerformInfo *info = [[_NSThreadPerformInfo alloc] init];
    info->target = [self retain];
    info->selector = aSelector;
    info->argument = [arg retain];
    info->modes = [modes copy];
    info->signalled = &signalled;
    if (waitUntilDone)
    {
        info->waiter = [[NSCondition alloc] init];
    }
    else
    {
        info->waiter = NULL;
    }
    [thr _nq:info];
    if (waitUntilDone)
    {
        [info->waiter lock];
        // -wait may return without a signal, and signalled lives in this frame: leaving before
        // the performer sets it would let the performer write into a dead stack slot
        while (!signalled)
        {
            [info->waiter wait];
        }
        [info->waiter unlock];
    }
    [info release];
}

- (void)performSelector:(SEL)aSelector onThread:(NSThread *)thr withObject:(id)arg waitUntilDone:(BOOL)waitUntilDone modes:(NSArray *)modes
{
    NSThreadPerform(self, aSelector, thr, arg, waitUntilDone, modes);
}

+ (void)performSelector:(SEL)aSelector onThread:(NSThread *)thr withObject:(id)arg waitUntilDone:(BOOL)waitUntilDone modes:(NSArray *)modes
{
    NSThreadPerform(self, aSelector, thr, arg, waitUntilDone, modes);
}

- (void)performSelector:(SEL)aSelector onThread:(NSThread *)thr withObject:(id)arg waitUntilDone:(BOOL)waitUntilDone
{
    [self performSelector:aSelector onThread:thr withObject:arg waitUntilDone:waitUntilDone modes:_NSCommonRunLoopModes()];
}

- (void)performSelectorInBackground:(SEL)aSelector withObject:(id)arg
{
    NSThread *thread = [[NSThread alloc] initWithTarget:self selector:aSelector object:arg];
    [thread start];
    [thread autorelease];
}

@end

#ifdef DARLING

static inline id _NSThreadSharedInstance(NSThread *thread,NSString *className,BOOL create) {
   if (className == nil)
      return nil;
   NSMutableDictionary *shared=NS_EXTRA(NSThread, thread)->_sharedObjects;
   if(!shared)
      return nil;
   id result=nil;
   [NS_EXTRA(NSThread, thread)->_sharedObjectLock lock];
   result=[[shared objectForKey:className] retain];
   [NS_EXTRA(NSThread, thread)->_sharedObjectLock unlock];

   if(result==nil && create){
      // do not hold lock during object allocation
      id created=[NSClassFromString(className) new];
      if(created==nil)
         return nil;
      [NS_EXTRA(NSThread, thread)->_sharedObjectLock lock];
      id existing=[shared objectForKey:className];
      if(existing!=nil){
         result=[existing retain];
      }else{
         [shared setObject:created forKey:className];
         result=[created retain];
      }
      [NS_EXTRA(NSThread, thread)->_sharedObjectLock unlock];
      [created release];
   }

   return [result autorelease];
}


FOUNDATION_EXPORT NSThread *NSCurrentThread(void) {
   return [NSThread currentThread];
}


FOUNDATION_EXPORT id NSThreadSharedInstance(NSString *className) {
   return _NSThreadSharedInstance(NSCurrentThread(),className,YES);
}

FOUNDATION_EXPORT id NSThreadSharedInstanceDoNotCreate(NSString *className) {
   return _NSThreadSharedInstance(NSCurrentThread(),className,NO);
}


@implementation NSThread (CocotronAdditions)

-(NSMutableDictionary *)sharedDictionary {
   return NS_EXTRA(NSThread, self)->_sharedObjects;
}

- (id) sharedObjectForClassName:(NSString *)className {
   return _NSThreadSharedInstance(self,className,YES);
}

-(void)setSharedObject:object forClassName:(NSString *)className {
   [NS_EXTRA(NSThread, self)->_sharedObjectLock lock];
   if(object==nil)
    [NS_EXTRA(NSThread, self)->_sharedObjects removeObjectForKey:className];
   else
    [NS_EXTRA(NSThread, self)->_sharedObjects setObject:object forKey:className];
   [NS_EXTRA(NSThread, self)->_sharedObjectLock unlock];
}
@end

#endif
