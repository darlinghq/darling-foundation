// SPDX-License-Identifier: GPL-3.0-or-later
/* Runs the extracted stubs against mock NSObject, NSMethodSignature and NSInvocation classes. The mock NSObject answers
 * methodSignatureForSelector: from the runtime, as Foundation's does, and nil for a selector it cannot find. Each class
 * gets an application subclass that implements two methods and a subclass of that one that inherits them.
 * tests/scripting-stub-signature-host.sh extracts the stubs at build time. */
#include <objc/runtime.h>
#include <stdio.h>
#include <string.h>

/* the header under test imports this; the mock class below stands in for it */
#define _NSMETHODSIGNATURE_H_

id class_createInstance(Class, unsigned long);
@class NSMethodSignature, NSInvocation, NSString;

__attribute__((objc_root_class))
@interface NSObject { Class isa; }
+ (id)alloc;
- (Class)class;
- (NSMethodSignature *)methodSignatureForSelector:(SEL)selector;
@end

@interface NSMethodSignature : NSObject { @public const char *types; }
+ (NSMethodSignature *)signatureWithObjCTypes:(const char *)t;
@end
@implementation NSMethodSignature
+ (NSMethodSignature *)signatureWithObjCTypes:(const char *)t {
    NSMethodSignature *signature = class_createInstance(self, 0);
    signature->types = strdup(t);
    return signature;
}
@end

@implementation NSObject
+ (id)alloc { return class_createInstance(self, 0); }
- (Class)class { return object_getClass(self); }
- (NSMethodSignature *)methodSignatureForSelector:(SEL)selector {
    Method method = class_getInstanceMethod(object_getClass(self), selector);
    return method ? [NSMethodSignature signatureWithObjCTypes:method_getTypeEncoding(method)] : nil;
}
@end

@interface NSString : NSObject
@end
@implementation NSString
@end
@interface NSConstantString : NSString { const char *chars; unsigned int length; }
@end
@implementation NSConstantString
@end

static int logged;
#define NSLog(...) ((void)logged++)
#define NSStringFromSelector(s) nil

@interface NSInvocation : NSObject
- (SEL)selector;
@end
@implementation NSInvocation
- (SEL)selector { return @selector(alloc); }
@end

#if __has_include("NSStubSignature.h")
#include "NSStubSignature.h"
#endif
#include STUBS_INC

#define SUBCLASSES(name) \
    @interface App##name : name \
    - (void)encodeWithCoder:(id)coder; \
    - (double)scale:(int)value by:(float)factor; \
    @end \
    @implementation App##name \
    - (void)encodeWithCoder:(id)coder {} \
    - (double)scale:(int)value by:(float)factor { return value * factor; } \
    @end \
    @interface Sub##name : App##name \
    @end \
    @implementation Sub##name \
    @end
#include NAMES_INC
#undef SUBCLASSES

static int failures, classes;

static void expect(const char *name, id object, SEL selector, const char *types) {
    NSMethodSignature *signature = [object methodSignatureForSelector:selector];
    if (!signature || strcmp(signature->types, types) != 0) {
        printf("FAIL %s %s: \"%s\", expected \"%s\"\n", name, sel_getName(selector),
               signature ? signature->types : "(nil)", types);
        failures++;
    }
}

static void check(const char *name, id object, id app, id sub) {
    const char *own[] = {"encodeWithCoder:", "scale:by:"};
    int before = logged;

    for (int i = 0; i < 2; i++) {
        SEL selector = sel_registerName(own[i]);
        const char *encoding = method_getTypeEncoding(class_getInstanceMethod(object_getClass(app), selector));
        expect(name, app, selector, encoding);
        expect(name, sub, selector, encoding);
    }
    expect(name, object, sel_registerName("darlingUnknown"), "@@:");
    expect(name, object, sel_registerName("darlingUnknown:"), "@@:@");
    expect(name, object, sel_registerName("darlingUnknown:with:"), "@@:@@");
    expect(name, sub, sel_registerName("darlingUnknown:"), "@@:@");
    [object forwardInvocation:[NSInvocation alloc]];
    if (logged != before + 1) {
        printf("FAIL %s: the forwarded call was not logged\n", name);
        failures++;
    }
    classes++;
}

int main(void) {
#define SUBCLASSES(name) check(#name, [name alloc], [App##name alloc], [Sub##name alloc]);
#include NAMES_INC
    printf("%d classes, %d failures\n", classes, failures);
    return failures != 0 || classes < 3;
}
