//
//  NSException.m
//  Foundation
//
//  Copyright (c) 2014 Apportable. All rights reserved.
//

#import <Foundation/NSException.h>
#include "CFOnce.h"
#import "NSObjectInternal.h"

#import <Foundation/NSString.h>
#import <Foundation/NSSet.h>
#import <Foundation/NSPortCoder.h>

#if !DARLING_NO_LIBDISPATCH
#import <dispatch/dispatch.h>
#endif
#import <objc/runtime.h>
#import <unistd.h>

NSString *const NSObjectInaccessibleException = @"NSObjectInaccessibleException";
NSString *const NSObjectNotAvailableException = @"NSObjectNotAvailableException";
NSString *const NSDestinationInvalidException = @"NSDestinationInvalidException";
NSString *const NSPortTimeoutException = @"NSPortTimeoutException";
NSString *const NSInvalidSendPortException = @"NSInvalidSendPortException";
NSString *const NSInvalidReceivePortException = @"NSInvalidReceivePortException";
NSString *const NSPortSendException = @"NSPortSendException";
NSString *const NSPortReceiveException = @"NSPortReceiveException";
NSString *const NSCharacterConversionException = @"NSCharacterConversionException";
NSString *const NSFileHandleOperationException = @"NSFileHandleOperationException";

#define __is_being_debugged__ 0

#if __OBJC2__
extern void objc_setUncaughtExceptionHandler(void (*handler)(id, void *));
#else
#    import <CoreFoundation/FoundationExceptions.h>
static void objc_setUncaughtExceptionHandler(void (*handler)(id, void *))
{
    _CFDoExceptionOperation(kCFDoExceptionOperationSetUncaughtHandler, handler);
}
#endif

static NSUncaughtExceptionHandler *handler = nil;
BOOL NSHangOnUncaughtException = NO;

static void printExceptionInformation(id exception)
{
    // The stack is the only thing that says where it came from: by the time an
    // uncaught exception is reported the app is gone, and without it a crash
    // in guest code is a bare message.
    NSLog(@"Terminating app due to uncaught exception '%@', reason: '%@', stack: %@", NSStringFromClass([exception class]), [exception reason], [exception callStackSymbols]);
}

__attribute__((constructor))
static void initializeDefaultUncaughtExceptionHandler(void)
{
    NSSetUncaughtExceptionHandler(printExceptionInformation);
}

NSUncaughtExceptionHandler *NSGetUncaughtExceptionHandler(void)
{
    return handler;
}

static void _NSExceptionHandler(id exception, void *context)
{
    if (handler != NULL)
    {
        while (!__is_being_debugged__ && NSHangOnUncaughtException)
        {
            usleep(100);
        }
        handler(exception);
    }
}

void NSSetUncaughtExceptionHandler(NSUncaughtExceptionHandler *h)
{
    handler = h;
    if (handler != NULL)
    {
        objc_setUncaughtExceptionHandler(&_NSExceptionHandler);
    }
    else
    {
        objc_setUncaughtExceptionHandler(NULL);
    }
}

#if !__OBJC2__
// The handler stack is the one the Objective-C exception functions of CoreFoundation keep: @try blocks and the
// handlers of the NS_DURING macros are entries of the same per-thread stack, so they nest in either order.
void _NSAddHandler2(NSHandler2 *handler)
{
    _CFDoExceptionOperation(kCFDoExceptionOperationAddHandler, handler);
}

void _NSRemoveHandler2(NSHandler2 *handler)
{
    _CFDoExceptionOperation(kCFDoExceptionOperationRemoveHandler, handler);
}

NSException *_NSExceptionObjectFromHandler2(NSHandler2 *handler)
{
    return (NSException *)_CFDoExceptionOperation(kCFDoExceptionOperationExtractException, handler);
}
#endif

NSString *_NSFullMethodName(id object, SEL selector)
{
    Class c = NSClassFromObject(object);
    const char *className = c ? class_getName(c) : "nil";

    return [NSString stringWithFormat:@"%c[%s %s]", (c == object ? '+' : '-'), className, sel_getName(selector)];
}

NSString *_NSMethodExceptionProem(id object, SEL selector)
{
    Class c = NSClassFromObject(object);
    const char *className = c ? class_getName(c) : "nil";

    return [NSString stringWithFormat:@"*** %c[%s %s]", (c == object ? '+' : '-'), className, sel_getName(selector)];
}

@implementation NSAssertionHandler

+ (NSAssertionHandler *)currentHandler
{
    static NSAssertionHandler *current = nil;
    static __CFOnceToken once = 0L;
    CF_ONCE_BEGIN(once)
        current = [[NSAssertionHandler alloc] init];
    CF_ONCE_END(once);
    return current;
}

- (void)handleFailureInMethod:(SEL)selector object:(id)object file:(NSString *)fileName lineNumber:(NSInteger)line description:(NSString *)format,...
{
    Class cls = [object class];
    const char *className = class_getName(cls);
    BOOL instance = YES;
    if (class_isMetaClass(cls))
    {
        instance = NO;
    }
    RELEASE_LOG("*** Assertion failure in %c[%s %s], %s:%ld", instance ? '-' : '+', className, sel_getName(selector), [fileName UTF8String], (long)line);
    va_list args;
    va_start(args, format);
    [NSException raise:NSInternalInconsistencyException format:format arguments:args];
    va_end(args);
}

- (void)handleFailureInFunction:(NSString *)functionName file:(NSString *)fileName lineNumber:(NSInteger)line description:(NSString *)format,...
{
    RELEASE_LOG("*** Assertion failure in %s, %s:%ld", [functionName UTF8String], [fileName UTF8String], (long)line);
    va_list args;
    va_start(args, format);
    [NSException raise:NSInternalInconsistencyException format:format arguments:args];
    va_end(args);
}

@end

@implementation NSException (NSException)
OBJC_PROTOCOL_IMPL_PUSH

+ (BOOL) supportsSecureCoding {
    return YES;
}

- (instancetype) initWithCoder: (NSCoder *) coder {
    if ([coder allowsKeyedCoding]) {
        // The user info is decoded as a dictionary whose values may only be
        // these property-list style classes (and nested exceptions).
        NSSet *infoClasses = [NSSet setWithObjects:
            [NSDictionary class], [NSArray class], [NSString class], [NSNumber class],
            [NSData class], [NSDate class], [NSURL class], [NSException class], nil];
        _name = [[coder decodeObjectOfClass: [NSString class] forKey: @"NS.name"] retain];
        _reason = [[coder decodeObjectOfClass: [NSString class] forKey: @"NS.reason"] retain];
        _userInfo = [[coder decodeObjectOfClasses: infoClasses forKey: @"NS.userinfo"] retain];
        // Archived property-list values (strings, numbers, data) are not checked against the
        // classes passed to -decodeObjectOfClass:forKey:, so their types are checked here.
        if ((_name != nil && ![_name isKindOfClass: [NSString class]]) ||
            (_reason != nil && ![_reason isKindOfClass: [NSString class]]) ||
            (_userInfo != nil && ![_userInfo isKindOfClass: [NSDictionary class]])) {
            [self release];
            return nil;
        }
    } else {
        _name = [[coder decodeObject] retain];
        _reason = [[coder decodeObject] retain];
        _userInfo = [[coder decodeObject] retain];
    }

    return self;
}

- (void) encodeWithCoder: (NSCoder *) coder {
    if ([coder allowsKeyedCoding]) {
        [coder encodeObject: _name forKey: @"NS.name"];
        [coder encodeObject: _reason forKey: @"NS.reason"];
        [coder encodeObject: _userInfo forKey: @"NS.userinfo"];
    } else {
        [coder encodeObject: _name];
        [coder encodeObject: _reason];
        [coder encodeObject: _userInfo];
    }
}

OBJC_PROTOCOL_IMPL_POP
@end

@implementation NSException (NSExceptionPortCoding)

- (id) replacementObjectForPortCoder: (NSPortCoder *) portCoder {
    return self;
}

@end
