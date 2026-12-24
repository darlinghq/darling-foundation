// SPDX-License-Identifier: GPL-3.0-or-later
#ifndef NSOPERATION_HOST_MOCK_H
#define NSOPERATION_HOST_MOCK_H

#define _GNU_SOURCE
#include <assert.h>
#include <limits.h>
#include <pthread.h>
#ifndef PTHREAD_RECURSIVE_MUTEX_INITIALIZER
#define PTHREAD_RECURSIVE_MUTEX_INITIALIZER PTHREAD_RECURSIVE_MUTEX_INITIALIZER_NP
#endif
#include <stdarg.h>
#include <stddef.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

typedef signed char BOOL;
#define YES ((BOOL)1)
#define NO ((BOOL)0)
#define nil ((void *)0)
#define Nil ((Class)0)
extern id class_createInstance(Class cls, size_t extraBytes);
extern id object_dispose(id obj);
extern Class class_getSuperclass(Class cls);
extern void *objc_msg_lookup(id obj, SEL sel);
extern const char *sel_getName(SEL sel);

typedef unsigned long NSUInteger;
typedef long NSInteger;
typedef double NSTimeInterval;
typedef long CFIndex;
typedef long CFComparisonResult;
typedef volatile int32_t __CFOnceToken;
typedef void *NSZone;
typedef struct _NSRange { NSUInteger location; NSUInteger length; } NSRange;
static inline NSRange NSMakeRange(NSUInteger loc, NSUInteger len) {
    NSRange r = { loc, len };
    return r;
}

#define NSNotFound ((NSUInteger)-1)
#define NSIntegerMax LONG_MAX
#define NSLog(...) ((void)0)
#define NS_AUTORELEASEPOOL_BEGIN
#define NS_AUTORELEASEPOOL_END
#define DEBUG_BREAK() abort()
#define DEBUG_LOG(...) ((void)0)
#define OBJC_ASSOCIATION_COPY 3
#define OBJC_ASSOCIATION_RETAIN 1

#define CF_ONCE_BEGIN(tok) if (__atomic_compare_exchange_n(&(tok), &(int32_t){0}, 1, 0, __ATOMIC_ACQ_REL, __ATOMIC_RELAXED)) {
#define CF_ONCE_END(tok) __atomic_store_n(&(tok), 2, __ATOMIC_RELEASE); } else { while (__atomic_load_n(&(tok), __ATOMIC_ACQUIRE) != 2) {} }

#if defined(__BLOCKS__)
typedef void (^dispatch_block_t)(void);
typedef struct MockDispatchQueue *dispatch_queue_t;
typedef uint64_t dispatch_time_t;
#define DISPATCH_TIME_NOW 0ULL
#define NSEC_PER_MSEC 1000000ULL
#define DISPATCH_QUEUE_PRIORITY_LOW (-2)
#define DISPATCH_QUEUE_PRIORITY_DEFAULT 0
#define DISPATCH_QUEUE_SERIAL ((void *)0)
#endif

typedef NSInteger NSComparisonResult;
enum {
    NSOrderedAscending = -1,
    NSOrderedSame = 0,
    NSOrderedDescending = 1
};

typedef NSInteger NSOperationQueuePriority;
enum {
    NSOperationQueuePriorityVeryLow = -8L,
    NSOperationQueuePriorityLow = -4L,
    NSOperationQueuePriorityNormal = 0,
    NSOperationQueuePriorityHigh = 4,
    NSOperationQueuePriorityVeryHigh = 8
};

enum {
    NSOperationQueueDefaultMaxConcurrentOperationCount = -1
};

typedef NSInteger NSQualityOfService;
enum {
    NSQualityOfServiceUserInteractive = 0x21,
    NSQualityOfServiceDefault = -1
};

enum {
    NSKeyValueObservingOptionNew = 1,
    NSKeyValueObservingOptionOld = 2
};

@interface NSObject {
@public
    Class isa;
    int _rc;
}
+ (id)alloc;
+ (id)allocWithZone:(NSZone *)zone;
+ (id)new;
+ (Class)class;
+ (BOOL)automaticallyNotifiesObserversForKey:(id)key;
- (id)init;
- (id)retain;
- (oneway void)release;
- (id)autorelease;
- (void)dealloc;
- (Class)class;
- (BOOL)isKindOfClass:(Class)cls;
- (BOOL)isEqual:(id)other;
- (id)copy;
- (void)addObserver:(id)obs forKeyPath:(id)kp options:(NSUInteger)opts context:(void *)ctx;
- (void)removeObserver:(id)obs forKeyPath:(id)kp;
- (void)willChangeValueForKey:(id)key;
- (void)didChangeValueForKey:(id)key;
- (void)observeValueForKeyPath:(id)kp ofObject:(id)obj change:(id)ch context:(void *)ctx;
- (id)methodSignatureForSelector:(SEL)sel;
@end

@interface NSString : NSObject {
@public
    char *_utf8;
}
+ (id)stringWithUTF8String:(const char *)c;
+ (id)stringWithFormat:(NSString *)fmt, ...;
- (id)initWithFormat:(NSString *)fmt, ...;
- (const char *)UTF8String;
- (BOOL)isEqualToString:(NSString *)other;
- (id)copy;
@end

@interface MockConstString {
@public
    Class isa;
    const char *_bytes;
    unsigned int _len;
}
- (id)retain;
- (oneway void)release;
- (id)autorelease;
- (id)copy;
- (const char *)UTF8String;
- (BOOL)isEqualToString:(NSString *)other;
- (BOOL)isEqual:(id)other;
@end

@interface NSArray : NSObject {
@public
    id *_items;
    NSUInteger _count;
    NSUInteger _cap;
}
+ (id)array;
+ (id)arrayWithArray:(NSArray *)arr;
- (NSUInteger)count;
- (id)objectAtIndex:(NSUInteger)idx;
- (NSUInteger)indexOfObjectIdenticalTo:(id)obj;
- (void)getObjects:(id *)buf range:(NSRange)r;
- (NSArray *)allObjects;
- (id)copy;
- (NSUInteger)countByEnumeratingWithState:(void *)state objects:(id *)buf count:(NSUInteger)len;
- (void)makeObjectsPerformSelector:(SEL)sel withObject:(id)obj;
@end

@interface NSMutableArray : NSArray
+ (id)arrayWithArray:(NSArray *)arr;
- (id)initWithCapacity:(NSUInteger)cap;
- (void)addObject:(id)obj;
- (void)addObjectsFromArray:(NSArray *)arr;
- (void)removeObjectIdenticalTo:(id)obj;
- (void)removeAllObjects;
- (void)replaceObjectsInRange:(NSRange)r withObjects:(id *)objs count:(NSUInteger)cnt;
- (void)sortUsingFunction:(NSComparisonResult (*)(id, id, void *))cmp context:(void *)ctx;
- (void)_mutate;
@end

@interface NSMutableSet : NSObject {
@public
    id *_items;
    NSUInteger _count;
    NSUInteger _cap;
}
- (id)initWithCapacity:(NSUInteger)cap;
- (NSUInteger)count;
- (id)member:(id)obj;
- (void)addObject:(id)obj;
- (void)removeObject:(id)obj;
- (void)removeAllObjects;
- (NSArray *)allObjects;
- (NSUInteger)countByEnumeratingWithState:(void *)state objects:(id *)buf count:(NSUInteger)len;
@end

@interface NSMutableDictionary : NSObject {
@public
    id _keys[16];
    id _vals[16];
    NSUInteger _count;
}
+ (id)dictionary;
- (id)objectForKey:(id)key;
- (void)setObject:(id)obj forKey:(id)key;
- (void)removeObjectForKey:(id)key;
@end

@interface NSDictionary : NSMutableDictionary
@end

@interface NSRecursiveLock : NSObject {
@public
    int _dummy;
}
- (void)lock;
- (void)unlock;
@end

@interface NSNumber : NSObject {
@public
    BOOL _b;
}
+ (id)numberWithBool:(BOOL)b;
@end

@interface NSProgress : NSObject {
@public
    NSInteger _total;
    NSInteger _completed;
}
+ (id)discreteProgressWithTotalUnitCount:(NSInteger)total;
- (NSInteger)totalUnitCount;
- (NSInteger)completedUnitCount;
- (void)setCompletedUnitCount:(NSInteger)c;
@end

@interface NSThread : NSObject {
@public
    NSMutableDictionary *_dict;
    BOOL _isMain;
}
+ (NSThread *)currentThread;
+ (NSThread *)mainThread;
+ (BOOL)detachNewThreadSelector:(SEL)sel toTarget:(id)target withObject:(id)arg;
- (NSMutableDictionary *)threadDictionary;
- (BOOL)isMainThread;
@end

@interface NSMethodSignature : NSObject
- (NSUInteger)numberOfArguments;
@end

@interface NSInvocation : NSObject
+ (id)invocationWithMethodSignature:(NSMethodSignature *)sig;
- (void)setTarget:(id)t;
- (void)setSelector:(SEL)s;
- (void)setArgument:(void *)arg atIndex:(NSInteger)idx;
- (void)retainArguments;
- (void)invoke;
- (void)getReturnValue:(void *)ret;
@end

@interface NSException : NSObject {
@public
    NSString *_name;
}
+ (void)raise:(NSString *)name format:(NSString *)fmt, ...;
- (NSString *)name;
@end

@class _NSOperationInternal;
@interface NSOperation : NSObject {
@public
    _NSOperationInternal *_internal;
}
@property NSQualityOfService qualityOfService;
@property (copy) NSString *name;
- (id)init;
- (void)start;
- (void)main;
- (BOOL)isCancelled;
- (void)cancel;
- (BOOL)isExecuting;
- (BOOL)isFinished;
- (BOOL)isConcurrent;
- (BOOL)isAsynchronous;
- (BOOL)isReady;
- (void)addDependency:(NSOperation *)op;
- (void)removeDependency:(NSOperation *)op;
- (NSArray *)dependencies;
- (NSOperationQueuePriority)queuePriority;
- (void)setQueuePriority:(NSOperationQueuePriority)p;
#if defined(__BLOCKS__)
- (void (^)(void))completionBlock;
- (void)setCompletionBlock:(void (^)(void))block;
#endif
- (void)waitUntilFinished;
- (double)threadPriority;
- (void)setThreadPriority:(double)p;
@end

@interface NSBlockOperation : NSOperation {
@public
#if !DARLING_NO_LIBDISPATCH
    dispatch_block_t _block;
#endif
    NSMutableArray *_blocks;
}
#if defined(__BLOCKS__)
- (instancetype)initWithBlock:(void (^)(void))block;
+ (id)blockOperationWithBlock:(void (^)(void))block;
- (void)addExecutionBlock:(void (^)(void))block;
#endif
- (NSArray *)executionBlocks;
@end

@interface NSInvocationOperation : NSOperation {
@public
    NSInvocation *_inv;
}
- (id)initWithTarget:(id)target selector:(SEL)sel object:(id)arg;
- (id)initWithInvocation:(NSInvocation *)inv;
- (NSInvocation *)invocation;
- (id)result;
@end

@class _NSOperationQueueInternal;
@interface NSOperationQueue : NSObject {
@public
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
}
@property NSQualityOfService qualityOfService;
+ (NSOperationQueue *)currentQueue;
+ (NSOperationQueue *)mainQueue;
- (void)addOperation:(NSOperation *)op;
- (void)addOperations:(NSArray *)ops waitUntilFinished:(BOOL)wait;
#if defined(__BLOCKS__)
- (void)addOperationWithBlock:(void (^)(void))block;
#endif
- (NSArray *)operations;
- (NSUInteger)operationCount;
- (NSInteger)maxConcurrentOperationCount;
- (void)setMaxConcurrentOperationCount:(NSInteger)count;
- (BOOL)isSuspended;
- (void)setSuspended:(BOOL)suspended;
- (NSString *)name;
- (void)setName:(NSString *)name;
- (void)cancelAllOperations;
- (void)waitUntilAllOperationsAreFinished;
- (void)_sortPendingOperations;
@end

extern NSString * const NSInvalidArgumentException;

struct NSFastEnumerationState {
    unsigned long state;
    id *itemsPtr;
    unsigned long *mutationsPtr;
    unsigned long extra[5];
};

#endif
