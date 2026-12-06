// Contract test for -[NSScriptCommand executeCommand], -performDefaultImplementation and +currentCommand (public Apple API):
// the base default implementation returns nil; executeCommand returns what performDefaultImplementation returns; during the
// execution +currentCommand is the executing command (nested commands restore the outer one), and it is nil outside and
// after a raising implementation.
#import <Foundation/Foundation.h>
#include <objc/runtime.h>
#include <stdio.h>

static int fails;
#define CHECK(c, ...) do { if (!(c)) { fails++; printf("FAIL line %d: ", __LINE__); printf(__VA_ARGS__); printf("\n"); } } while (0)

// Explicit instance variables and @synthesize: the 32-bit (fragile) runtime has no default property synthesis.
@interface B13Cmd : NSScriptCommand {
    NSScriptCommand *_seenInside, *_inner, *_seenAfterInner;
    BOOL _raises;
}
@property (assign) NSScriptCommand *seenInside;
@property (assign) NSScriptCommand *inner;
@property (assign) NSScriptCommand *seenAfterInner;
@property (assign) BOOL raises;
@end
@implementation B13Cmd
@synthesize seenInside = _seenInside, inner = _inner, seenAfterInner = _seenAfterInner, raises = _raises;
- (id)performDefaultImplementation {
    self.seenInside = [NSScriptCommand currentCommand];
    if (self.inner) {
        [self.inner executeCommand];
        self.seenAfterInner = [NSScriptCommand currentCommand];
    }
    if (self.raises) [NSException raise:@"B13Raise" format:@"x"];
    return @"result";
}
@end

int main(void) {
    @autoreleasepool {
        CHECK(class_getInstanceMethod([NSScriptCommand class], @selector(executeCommand)) != NULL, "executeCommand missing");
        CHECK(class_getInstanceMethod([NSScriptCommand class], @selector(performDefaultImplementation)) != NULL, "performDefaultImplementation missing");
        CHECK([NSScriptCommand currentCommand] == nil, "current command before any execution");

        NSScriptCommand *plain = [[NSScriptCommand alloc] init];
        CHECK([plain performDefaultImplementation] == nil, "default implementation returns non-nil");
        CHECK([plain executeCommand] == nil, "executeCommand of the base class returns non-nil");

        B13Cmd *c = [[B13Cmd alloc] init];
        id r = [c executeCommand];
        CHECK([r isEqual:@"result"], "executeCommand result %@", r);
        CHECK(c.seenInside == c, "current command inside is %p, not the command", c.seenInside);
        CHECK([NSScriptCommand currentCommand] == nil, "current command after execution");

        B13Cmd *outer = [[B13Cmd alloc] init], *inner = [[B13Cmd alloc] init];
        outer.inner = inner;
        [outer executeCommand];
        CHECK(inner.seenInside == inner, "inner command not current inside itself");
        CHECK(outer.seenAfterInner == outer, "outer command not restored after the inner one");
        CHECK([NSScriptCommand currentCommand] == nil, "current command after nested execution");

        B13Cmd *bad = [[B13Cmd alloc] init];
        bad.raises = YES;
        BOOL caught = NO;
        @try { [bad executeCommand]; } @catch (NSException *e) { caught = [[e name] isEqual:@"B13Raise"]; }
        CHECK(caught, "the raise did not propagate");
        CHECK([NSScriptCommand currentCommand] == nil, "current command after a raising implementation");

        __block NSScriptCommand *onOtherThread = c;   // non-nil first, so a nil result is observed
        dispatch_semaphore_t s = dispatch_semaphore_create(0);
        dispatch_async(dispatch_get_global_queue(0, 0), ^{ onOtherThread = [NSScriptCommand currentCommand]; dispatch_semaphore_signal(s); });
        dispatch_semaphore_wait(s, DISPATCH_TIME_FOREVER);
        CHECK(onOtherThread == nil, "current command on another thread");
    }
    printf("%s fails=%d\n", fails ? "FAILED" : "PASSED", fails);
    return fails != 0;
}
