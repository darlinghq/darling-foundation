// SPDX-License-Identifier: GPL-3.0-or-later
// Guest test of the stubbed scripting classes: a method that a class or an application subclass implements has the
// signature of its encoding, and a method that nothing implements is logged and returns nil.
// Build: clang -fno-objc-arc -framework Foundation scripting-stub-returns.m -o scripting-stub-returns
#import <Foundation/Foundation.h>
#import <objc/message.h>
#import <objc/runtime.h>
#include <stdio.h>

static int failures;

static void expect(BOOL condition, const char *name, const char *what) {
    if (!condition) {
        printf("FAIL %s: %s\n", name, what);
        failures++;
    }
}

static void expectOwnSignature(id object, const char *name, SEL selector) {
    Method method = class_getInstanceMethod(object_getClass(object), selector);
    NSMethodSignature *expected = [NSMethodSignature signatureWithObjCTypes:method_getTypeEncoding(method)];
    NSMethodSignature *actual = [object methodSignatureForSelector:selector];
    BOOL same = actual.numberOfArguments == expected.numberOfArguments &&
        strcmp(actual.methodReturnType, expected.methodReturnType) == 0;
    for (NSUInteger i = 0; same && i < expected.numberOfArguments; i++) {
        same = strcmp([actual getArgumentTypeAtIndex:i], [expected getArgumentTypeAtIndex:i]) == 0;
    }
    expect(same, name, sel_getName(selector));
}

static double scale(id self, SEL _cmd, int value) { return value * 0.5; }

int main(void) {
    const char *names[] = {
        "NSScriptObjectSpecifier", "NSIndexSpecifier", "NSMiddleSpecifier", "NSNameSpecifier",
        "NSPositionalSpecifier", "NSPropertySpecifier", "NSRandomSpecifier", "NSRangeSpecifier",
        "NSRelativeSpecifier", "NSUniqueIDSpecifier", "NSWhoseSpecifier", "NSExtensionContext", "NSExtension",
        "NSScriptCommand", "NSScriptCommandDescription", "NSScriptExecutionContext", "NSCloneCommand",
        "NSCreateCommand", "NSDeleteCommand", "NSMoveCommand", "NSSocketPortNameServer",
    };

    for (size_t i = 0; i < sizeof(names) / sizeof(names[0]); i++) {
        @autoreleasepool {
            // an application subclass with a method of its own, and a subclass of that one which inherits it
            Class app = objc_allocateClassPair(objc_getClass(names[i]),
                [[NSString stringWithFormat:@"App%s", names[i]] UTF8String], 0);
            class_addMethod(app, @selector(darlingScale:), (IMP)scale, "d@:i");
            objc_registerClassPair(app);
            Class sub = objc_allocateClassPair(app, [[NSString stringWithFormat:@"Sub%s", names[i]] UTF8String], 0);
            objc_registerClassPair(sub);

            // alloc only: the stubs do not depend on any state, and some initializers need arguments
            id object = [sub alloc];
            expectOwnSignature(object, names[i], @selector(darlingScale:));
            expectOwnSignature(object, names[i], @selector(isEqual:));
            expect(((id (*)(id, SEL))objc_msgSend)(object, sel_registerName("darlingUnknown")) == nil,
                  names[i], "no argument");
            expect(((id (*)(id, SEL, id))objc_msgSend)(object, sel_registerName("darlingUnknown:"), @"a") == nil,
                  names[i], "one argument");
            expect(((id (*)(id, SEL, id, id))objc_msgSend)(object, sel_registerName("darlingUnknown:with:"),
                  @"a", @"b") == nil, names[i], "two arguments");
        }
    }
    printf("%s\n", failures ? "FAIL" : "PASS");
    return failures != 0;
}
