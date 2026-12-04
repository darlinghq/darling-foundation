//
//  NSTimer.m
//  Foundation
//
//  Copyright (c) 2014 Apportable. All rights reserved.
//

#import <Foundation/NSTimer.h>
#include "CFOnce.h"
#import <Foundation/NSInvocation.h>
#import <Foundation/NSRunLoop.h>
#import "NSObjectInternal.h"
#if !DARLING_NO_LIBDISPATCH
#import <dispatch/dispatch.h>
#endif
#import <objc/runtime.h>

@implementation NSTimer (NSTimer)

+ (id)allocWithZone:(NSZone *)zone
{
    if (self == [NSTimer class])
    {
        static __CFOnceToken once = 0L;
        static NSTimer *placeholder = nil;
        CF_ONCE_BEGIN(once)
            placeholder = [objc_getClass("__NSCFTimer") allocWithZone:zone];
        CF_ONCE_END(once);
        return placeholder;
    }
    else
    {
        return [super allocWithZone:zone];
    }
}

OBJC_PROTOCOL_IMPL_PUSH
+ (NSTimer *)timerWithTimeInterval:(NSTimeInterval)ti invocation:(NSInvocation *)invocation repeats:(BOOL)yesOrNo
{
    [invocation retainArguments];
    return [[[self alloc] initWithFireDate:[NSDate dateWithTimeIntervalSinceNow:ti] interval:ti target:invocation selector:@selector(invoke) userInfo:nil repeats:yesOrNo] autorelease];
}

+ (NSTimer *)scheduledTimerWithTimeInterval:(NSTimeInterval)ti invocation:(NSInvocation *)invocation repeats:(BOOL)yesOrNo
{
    [invocation retainArguments];
    NSTimer *timer = [[self alloc] initWithFireDate:[NSDate dateWithTimeIntervalSinceNow:ti] interval:ti target:invocation selector:@selector(invoke) userInfo:nil repeats:yesOrNo];
    CFRunLoopAddTimer(CFRunLoopGetCurrent(), (CFRunLoopTimerRef)timer, kCFRunLoopDefaultMode);
    return [timer autorelease];
}

+ (NSTimer *)timerWithTimeInterval:(NSTimeInterval)ti target:(id)aTarget selector:(SEL)sel userInfo:(id)userInfo repeats:(BOOL)yesOrNo
{
    return [[[self alloc] initWithFireDate:[NSDate dateWithTimeIntervalSinceNow:ti] interval:ti target:aTarget selector:sel userInfo:userInfo repeats:yesOrNo] autorelease];
}

+ (NSTimer *)scheduledTimerWithTimeInterval:(NSTimeInterval)ti target:(id)aTarget selector:(SEL)sel userInfo:(id)userInfo repeats:(BOOL)yesOrNo
{
    NSTimer *timer = [[self alloc] initWithFireDate:[NSDate dateWithTimeIntervalSinceNow:ti] interval:ti target:aTarget selector:sel userInfo:userInfo repeats:yesOrNo];
    CFRunLoopAddTimer(CFRunLoopGetCurrent(), (CFRunLoopTimerRef)timer, kCFRunLoopDefaultMode);
    return [timer autorelease];
}

#if __BLOCKS__
+ (NSTimer *)scheduledTimerWithTimeInterval:(NSTimeInterval)ti 
                                    repeats:(BOOL)yesOrNo 
                                      block:(void (^)(NSTimer *))block
{
    NSTimer *timer = [[self alloc] initWithFireDate:[NSDate dateWithTimeIntervalSinceNow:ti] interval:ti repeats:yesOrNo block:block];
    CFRunLoopAddTimer(CFRunLoopGetCurrent(), (CFRunLoopTimerRef)timer, kCFRunLoopDefaultMode);
    return [timer autorelease];
}
#endif /* __BLOCKS__ */

#if __BLOCKS__
+ (NSTimer *)timerWithTimeInterval:(NSTimeInterval)ti 
                                    repeats:(BOOL)yesOrNo 
                                      block:(void (^)(NSTimer *))block
{
    NSTimer *timer = [[self alloc] initWithFireDate:[NSDate dateWithTimeIntervalSinceNow:ti] interval:ti repeats:yesOrNo block:block];
    return [timer autorelease];
}
#endif /* __BLOCKS__ */

- (id)initWithFireDate:(NSDate *)date interval:(NSTimeInterval)ti target:(id)t selector:(SEL)s userInfo:(id)ui repeats:(BOOL)rep
{
    NSRequestConcreteImplementation();
    [self release];
    return nil;
}

- (void)fire
{
    NSRequestConcreteImplementation();
}

- (NSDate *)fireDate
{
    NSRequestConcreteImplementation();
    return nil;
}

- (void)setFireDate:(NSDate *)date
{
    NSRequestConcreteImplementation();
}

- (NSTimeInterval)timeInterval
{
    NSRequestConcreteImplementation();
    return 0.0;
}

- (void)invalidate
{
    NSRequestConcreteImplementation();
}

- (BOOL)isValid
{
    NSRequestConcreteImplementation();
    return NO;
}

- (id)userInfo
{
    NSRequestConcreteImplementation();
    return nil;
}
OBJC_PROTOCOL_IMPL_POP

- (CFTypeID)_cfTypeID
{
    return CFRunLoopTimerGetTypeID();
}

@end
