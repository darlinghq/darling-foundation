/*
 * Copyright (C) 2026 Darling Developers
 *
 * Tests NSUndoManager run-loop perform registration lifecycle:
 * - init, setGroupsByEvent:YES, and setRunLoopModes: without an open implicit
 *   group must not schedule a run-loop perform that retains the manager;
 * - closing the top-level implicit group via endUndoGrouping or disabling
 *   groupsByEvent cancels the pending run-loop perform so the manager can
 *   deallocate without spinning NSRunLoop, while closing a nested group keeps
 *   the outer implicit group's perform active;
 * - implicit groups from both registerUndoWithTarget:selector:object: and
 *   prepareWithInvocationTarget: close on the run loop, respect
 *   setRunLoopModes:, allow DidCloseUndoGroup observers to open a new
 *   implicit group, and do not leak if a Checkpoint observer throws.
 *
 * Prints PASS/FAIL lines; exit code is failure count. No ARC, no Blocks.
 */
#import <Foundation/Foundation.h>
#include <stdio.h>

static int failures;
static int gDeallocCount;

static void expect(BOOL ok, const char *what)
{
    printf("%s: %s\n", ok ? "PASS" : "FAIL", what);
    if (!ok)
        failures++;
}

static void spinDefaultMode(void)
{
    [[NSRunLoop currentRunLoop] runMode: NSDefaultRunLoopMode
                             beforeDate: [NSDate dateWithTimeIntervalSinceNow: 0.5]];
}

@interface TrackedUndoManager : NSUndoManager
@end

@implementation TrackedUndoManager
- (void) dealloc {
    gDeallocCount++;
    [super dealloc];
}
@end

@interface DummyTarget : NSObject {
@public
    int calls;
}
- (void) act: (id) arg;
@end

@implementation DummyTarget
- (void) act: (id) arg {
    (void) arg;
    calls++;
}
@end

@interface ReopenObserver : NSObject {
@public
    NSUndoManager *manager;
    DummyTarget *target;
    int closeCount;
    BOOL reopened;
}
- (void) didClose: (NSNotification *) note;
@end

@implementation ReopenObserver
- (void) didClose: (NSNotification *) note {
    (void) note;
    closeCount++;
    if (!reopened) {
        reopened = YES;
        [manager registerUndoWithTarget: target selector: @selector(act:) object: nil];
    }
}
@end

@interface ThrowObserver : NSObject
- (void) onCheckpoint: (NSNotification *) note;
@end

@implementation ThrowObserver
- (void) onCheckpoint: (NSNotification *) note {
    (void) note;
    [NSException raise: @"DarlingUndoTestException" format: @"checkpoint throw"];
}
@end

int main(void)
{
    NSAutoreleasePool *outer = [[NSAutoreleasePool alloc] init];
    DummyTarget *target = [[[DummyTarget alloc] init] autorelease];

    /* 1. Fresh NSUndoManager must deallocate immediately without spinning NSRunLoop. */
    gDeallocCount = 0;
    {
        NSAutoreleasePool *p = [[NSAutoreleasePool alloc] init];
        TrackedUndoManager *um = [[TrackedUndoManager alloc] init];
        expect([um groupsByEvent], "groupsByEvent defaults to YES");
        [um release];
        [p drain];
    }
    expect(gDeallocCount == 1, "fresh NSUndoManager deallocates without spinning run loop");

    /* 2. Calling setGroupsByEvent:YES and setRunLoopModes: idle must not leak self into run loop. */
    gDeallocCount = 0;
    {
        NSAutoreleasePool *p = [[NSAutoreleasePool alloc] init];
        TrackedUndoManager *um = [[TrackedUndoManager alloc] init];
        [um setGroupsByEvent: YES];
        [um setRunLoopModes: [NSArray arrayWithObject: NSRunLoopCommonModes]];
        [um release];
        [p drain];
    }
    expect(gDeallocCount == 1, "setGroupsByEvent:YES/setRunLoopModes: idle does not leak into run loop");

    /* 3. Opening an implicit group then calling endUndoGrouping cancels the run-loop perform. */
    gDeallocCount = 0;
    {
        NSAutoreleasePool *p = [[NSAutoreleasePool alloc] init];
        TrackedUndoManager *um = [[TrackedUndoManager alloc] init];
        [um registerUndoWithTarget: target selector: @selector(act:) object: nil];
        expect([um groupingLevel] == 1, "implicit group opened on first registration");
        [um endUndoGrouping];
        expect([um groupingLevel] == 0, "endUndoGrouping closes implicit group");
        [um release];
        [p drain];
    }
    expect(gDeallocCount == 1, "NSUndoManager deallocates immediately after manual endUndoGrouping");

    /* 4. Opening an implicit group then disabling groupsByEvent cancels the perform without spinning run loop. */
    gDeallocCount = 0;
    {
        NSAutoreleasePool *p = [[NSAutoreleasePool alloc] init];
        TrackedUndoManager *um = [[TrackedUndoManager alloc] init];
        [um registerUndoWithTarget: target selector: @selector(act:) object: nil];
        [um setGroupsByEvent: NO];
        expect([um groupingLevel] == 1, "setGroupsByEvent:NO leaves open group intact");
        [um release];
        [p drain];
    }
    expect(gDeallocCount == 1, "NSUndoManager deallocates immediately after setGroupsByEvent:NO");

    /* 5. Implicit group closes automatically on the next run-loop turn and releases manager. */
    gDeallocCount = 0;
    {
        NSAutoreleasePool *p = [[NSAutoreleasePool alloc] init];
        TrackedUndoManager *um = [[TrackedUndoManager alloc] init];
        [um registerUndoWithTarget: target selector: @selector(act:) object: nil];
        expect([um groupingLevel] == 1, "implicit group open before run loop turn");
        spinDefaultMode();
        expect([um groupingLevel] == 0, "implicit group closed by run loop turn");
        expect([um canUndo], "closed implicit group recorded on undo stack");
        [um release];
        [p drain];
    }
    expect(gDeallocCount == 1, "NSUndoManager deallocates after run loop closes implicit group");

    /* 6. prepareWithInvocationTarget: opens an implicit group that closes on the run loop. */
    gDeallocCount = 0;
    {
        NSAutoreleasePool *p = [[NSAutoreleasePool alloc] init];
        TrackedUndoManager *um = [[TrackedUndoManager alloc] init];
        [[um prepareWithInvocationTarget: target] act: @"fwd"];
        expect([um groupingLevel] == 1, "forwardInvocation: opens implicit group");
        spinDefaultMode();
        expect([um groupingLevel] == 0 && [um canUndo],
               "forwardInvocation: implicit group closed by run loop turn");
        [um release];
        [p drain];
    }
    expect(gDeallocCount == 1, "NSUndoManager deallocates after forwardInvocation: implicit group");

    /* 7. Closing a nested group does not cancel the outer implicit group's run-loop perform. */
    gDeallocCount = 0;
    {
        NSAutoreleasePool *p = [[NSAutoreleasePool alloc] init];
        TrackedUndoManager *um = [[TrackedUndoManager alloc] init];
        [um registerUndoWithTarget: target selector: @selector(act:) object: nil];
        [um beginUndoGrouping];
        expect([um groupingLevel] == 2, "nested group opened inside implicit group");
        [um endUndoGrouping];
        expect([um groupingLevel] == 1, "closing nested group leaves outer implicit group open");
        spinDefaultMode();
        expect([um groupingLevel] == 0, "outer implicit group still closes on run loop after nested end");
        [um release];
        [p drain];
    }
    expect(gDeallocCount == 1, "NSUndoManager deallocates after nested group + outer run-loop close");

    /* 8. Firing runLoopUndo: at groupingLevel > 1 clears _performRegistered so setRunLoopModes: does not reschedule. */
    gDeallocCount = 0;
    {
        NSAutoreleasePool *p = [[NSAutoreleasePool alloc] init];
        TrackedUndoManager *um = [[TrackedUndoManager alloc] init];
        [um registerUndoWithTarget: target selector: @selector(act:) object: nil];
        [um beginUndoGrouping];
        spinDefaultMode();
        expect([um groupingLevel] == 1, "runLoopUndo: closes one level when nested group is open");
        [um setRunLoopModes: [NSArray arrayWithObject: NSDefaultRunLoopMode]];
        [um release];
        [p drain];
    }
    expect(gDeallocCount == 1, "runLoopUndo: clears perform flag even when groupingLevel stayed > 0");

    /* 9. Changing runLoopModes while an implicit group is open reschedules into the new mode. */
    gDeallocCount = 0;
    {
        NSAutoreleasePool *p = [[NSAutoreleasePool alloc] init];
        TrackedUndoManager *um = [[TrackedUndoManager alloc] init];
        NSString *customMode = @"DarlingUndoCustomMode";
        [um registerUndoWithTarget: target selector: @selector(act:) object: nil];
        [um setRunLoopModes: [NSArray arrayWithObject: customMode]];
        [[NSRunLoop currentRunLoop] runMode: NSDefaultRunLoopMode
                                 beforeDate: [NSDate dateWithTimeIntervalSinceNow: 0.02]];
        expect([um groupingLevel] == 1, "custom-mode perform does not fire in default mode");
        [[NSRunLoop currentRunLoop] runMode: customMode
                                 beforeDate: [NSDate dateWithTimeIntervalSinceNow: 0.5]];
        expect([um groupingLevel] == 0, "custom-mode perform closes group in custom mode");
        [um release];
        [p drain];
    }
    expect(gDeallocCount == 1, "NSUndoManager deallocates after custom-mode perform");

    /* 10. Re-opening an implicit group inside DidCloseUndoGroupNotification schedules a new perform. */
    gDeallocCount = 0;
    {
        NSAutoreleasePool *p = [[NSAutoreleasePool alloc] init];
        TrackedUndoManager *um = [[TrackedUndoManager alloc] init];
        ReopenObserver *obs = [[[ReopenObserver alloc] init] autorelease];
        obs->manager = um;
        obs->target = target;
        [[NSNotificationCenter defaultCenter]
                addObserver: obs
                   selector: @selector(didClose:)
                       name: NSUndoManagerDidCloseUndoGroupNotification
                     object: um];
        [um registerUndoWithTarget: target selector: @selector(act:) object: nil];
        spinDefaultMode();
        spinDefaultMode();
        [[NSNotificationCenter defaultCenter] removeObserver: obs];
        expect(obs->closeCount == 2 && [um groupingLevel] == 0,
               "implicit group opened during DidCloseUndoGroup also closes on run loop");
        [um release];
        [p drain];
    }
    expect(gDeallocCount == 1, "NSUndoManager deallocates after chained DidCloseUndoGroup");

    /* 11. Exception thrown in Checkpoint notification during implicit group open does not leak perform. */
    gDeallocCount = 0;
    {
        NSAutoreleasePool *p = [[NSAutoreleasePool alloc] init];
        TrackedUndoManager *um = [[TrackedUndoManager alloc] init];
        ThrowObserver *obs = [[[ThrowObserver alloc] init] autorelease];
        [[NSNotificationCenter defaultCenter]
                addObserver: obs
                   selector: @selector(onCheckpoint:)
                       name: NSUndoManagerCheckpointNotification
                     object: um];
        BOOL caught = NO;
        @try {
            [um registerUndoWithTarget: target selector: @selector(act:) object: nil];
        } @catch (NSException *ex) {
            caught = [[ex name] isEqualToString: @"DarlingUndoTestException"];
        }
        [[NSNotificationCenter defaultCenter] removeObserver: obs];
        expect(caught && [um groupingLevel] == 0, "checkpoint exception propagates without opening group");
        [um release];
        [p drain];
    }
    expect(gDeallocCount == 1, "NSUndoManager deallocates immediately after checkpoint exception");

    [outer drain];
    printf(failures ? "%d failure(s)\n" : "ALL PASSED\n", failures);
    return failures;
}
