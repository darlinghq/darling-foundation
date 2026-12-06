// Copyright (C) 2026 Darling Team
//
// Guest test: an observed object keeps forwarding unknown messages through its class's own -forwardInvocation:.
// Registering an observer for a property whose setter takes a structure type KVO has no typed setter for makes the
// notifying subclass override -forwardInvocation:; for any selector it does not handle it must hand the very same
// NSInvocation to the original class's implementation (public contract: NSObject -forwardInvocation: gets the
// invocation of the message that was sent; KVO is transparent to the observed class). The old code called the
// superclass implementation without the invocation argument. The check runs in a child process because the old code
// reads a stale register as the invocation and may crash; the parent reports that as FAIL. Guest test, no ARC.
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/wait.h>
#include <unistd.h>

typedef struct { int a, b, c; } Triple;

@interface Forwarder : NSObject {
    Triple _triple;
}
- (Triple)triple;
- (void)setTriple:(Triple)t;
- (int)forwardedAnswer;
- (int)forwardedSum:(int)x plus:(int)y;
@end

@implementation Forwarder
- (Triple)triple { return _triple; }
- (void)setTriple:(Triple)t { _triple = t; }
- (NSMethodSignature *)methodSignatureForSelector:(SEL)sel
{
    if (sel == @selector(forwardedAnswer))
        return [NSMethodSignature signatureWithObjCTypes:"i@:"];
    if (sel == @selector(forwardedSum:plus:))
        return [NSMethodSignature signatureWithObjCTypes:"i@:ii"];
    return [super methodSignatureForSelector:sel];
}
- (void)forwardInvocation:(NSInvocation *)inv
{
    if ([inv selector] == @selector(forwardedAnswer)) {
        int r = 42;
        [inv setReturnValue:&r];
    } else if ([inv selector] == @selector(forwardedSum:plus:)) {
        int x, y, r;
        [inv getArgument:&x atIndex:2];
        [inv getArgument:&y atIndex:3];
        r = x + y;
        [inv setReturnValue:&r];
    } else {
        [super forwardInvocation:inv];
    }
}
@end

@interface Watcher : NSObject
@end
@implementation Watcher
- (void)observeValueForKeyPath:(NSString *)k ofObject:(id)o change:(NSDictionary *)c context:(void *)ctx {}
@end

static int failures;

static void report(const char *name, BOOL ok)
{
    printf("%s: %s\n", ok ? "PASS" : "FAIL", name);
    fflush(stdout);
    if (!ok)
        failures++;
}

static int child(void)
{
    @autoreleasepool {
        Forwarder *f = [[[Forwarder alloc] init] autorelease];
        Watcher *w = [[[Watcher alloc] init] autorelease];
        report("an unobserved object forwards", [f forwardedAnswer] == 42 && [f forwardedSum:3 plus:4] == 7);
        [f addObserver:w forKeyPath:@"triple" options:0 context:NULL];
        report("the object is observed (its class is a KVO subclass)", object_getClass(f) != [Forwarder class]);
        report("an observed object forwards a message without arguments", [f forwardedAnswer] == 42);
        report("an observed object forwards a message with arguments", [f forwardedSum:3 plus:4] == 7);
        BOOL raised = NO;
        @try {
            [(id)f performSelector:@selector(noSuchMessageAnywhere)];
        } @catch (NSException *e) {
            raised = [[e name] isEqualToString:NSInvalidArgumentException];
        }
        report("an unhandled message still raises NSInvalidArgumentException", raised);
        [f removeObserver:w forKeyPath:@"triple"];
    }
    return failures ? 1 : 0;
}

int main(void)
{
    setvbuf(stdout, NULL, _IONBF, 0);
    pid_t pid = fork();
    if (pid == 0)
        _exit(child());
    int status = 0;
    waitpid(pid, &status, 0);
    BOOL ok = WIFEXITED(status) && WEXITSTATUS(status) == 0;
    if (!ok)
        printf("child did not finish cleanly (status 0x%x)\n", status);
    printf("%s: kvo_forward_invocation_argument\n", ok ? "PASS" : "FAIL");
    return ok ? 0 : 1;
}
