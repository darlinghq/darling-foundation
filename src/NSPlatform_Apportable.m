//
//  NSPlatform.m
//  Foundation
//
//  Copyright (c) 2014 Apportable. All rights reserved.
//

#import <CoreFoundation/CFBundle.h>
#include "CFOnce.h"
#import <Foundation/NSObject.h>
#import <Foundation/NSBundle.h>
#import <Foundation/NSString.h>
#import <Foundation/NSDictionary.h>
#import <Foundation/NSException.h>
#import <objc/runtime.h>
//#import "wrap.h"

extern void __CFInitialize();
extern char ***_NSGetArgv(void);

static void _enumerationMutationHandler(id object)
{
    [NSException raise:NSGenericException format:@"Illegal mutation while fast enumerating %@", object];
}

static void _NSToDoAtProcessStart() {
    // setup bridging
    class_setSuperclass(objc_getClass("__NSCFString"), objc_getClass("NSMutableString"));
    class_setSuperclass(objc_getClass("__NSCFError"), objc_getClass("NSError"));
    class_setSuperclass(objc_getClass("__NSCFCharacterSet"), objc_getClass("NSMutableCharacterSet"));
    class_setSuperclass(objc_getClass("__NSCFAttributedString"), objc_getClass("NSMutableAttributedString"));
    class_setSuperclass(objc_getClass("__NSCFBoolean"), objc_getClass("NSNumber"));
    class_setSuperclass(objc_getClass("__NSCFNumber"), objc_getClass("NSNumber"));
    // A dispatch_data_t object is an NSData on macOS (it can be copied, compared and sliced like one);
    // libdispatch roots its class at NSObject, as NSData is not loaded yet, so the link is made here. (A process
    // without libdispatch, as on ppc, has no such class.)
    Class dispatchData = objc_getClass("OS_dispatch_data");
    if (dispatchData != Nil)
        class_setSuperclass(dispatchData, objc_getClass("NSData"));
};

static void NSPlatformInitialize() __attribute__((constructor));
static void NSPlatformInitialize()
{
    static BOOL inited = NO;

    // not sure why not just use dispatch_once, but this is how Apple does it, so must be okay
    if (inited) {
        return;
    }

    inited = YES;

    __CFInitialize();

    _NSToDoAtProcessStart();

    NS_AUTORELEASEPOOL_BEGIN
#if 0
        NSString* appName = [[[NSBundle mainBundle] infoDictionary] objectForKey:(id)kCFBundleExecutableKey];
        __printf_tag = strdup([appName UTF8String]);
        char ***argv = _NSGetArgv();
        snprintf((*argv)[0], PATH_MAX, "%s/%s", __virtual_prefix(virtual_bundle), __printf_tag);
#endif
        objc_setEnumerationMutationHandler(_enumerationMutationHandler);
    NS_AUTORELEASEPOOL_END

    // TODO: we also need to setup a bridge for NSData to dispatch_data
}
