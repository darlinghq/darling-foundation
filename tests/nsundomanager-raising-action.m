// Copyright (C) 2027 Darling Developers
//
// What NSUndoManager does after an undo or redo action raises, and from inside an action, as observed on
// macOS (hosted runs 53106534750 and 53106714007): it stays undoing or redoing with the group open, refuses
// the next undo and redo, and -removeAllActions makes it usable again.
#import <Foundation/Foundation.h>
#include <stdio.h>

static int failures;

static void expect(BOOL condition, const char *what) {
    printf("%s: %s\n", condition ? "PASS" : "FAIL", what);
    if (!condition)
        failures++;
}

@interface Actor : NSObject {
@public
    NSUndoManager *manager;
    int runs;
    BOOL raises;
    BOOL undoesInside;
    BOOL clearsInside;
    BOOL spinsInside;
    BOOL reopensInside;
    NSInteger levelAfterSpin;
    BOOL refused;
}
- (void)run:(id)ignored;
- (void)clear:(NSNotification *)note;
@end

static void turn(void) {
    [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.1]];
}

static NSString *raisedBy(NSUndoManager *manager, BOOL redo) {
    @try {
        if (redo)
            [manager redo];
        else
            [manager undo];
    } @catch (NSException *exception) {
        return [exception name];
    }
    return nil;
}

@implementation Actor
- (void)run:(id)ignored {
    runs++;
    [manager registerUndoWithTarget:self selector:@selector(run:) object:nil];
    if (undoesInside)
        refused = [raisedBy(manager, NO) isEqualToString:NSInternalInconsistencyException];
    if (clearsInside)
        [manager removeAllActions];
    if (reopensInside) {
        [manager endUndoGrouping];
        [manager beginUndoGrouping];
        turn();
    }
    if (spinsInside) {
        turn();
        levelAfterSpin = [manager groupingLevel];
    }
    if (raises)
        [NSException raise:@"ActorException" format:@"the test's action raises"];
}
- (void)clear:(NSNotification *)note {
    [manager removeAllActions];
}
@end

static void group(Actor *actor) {
    [actor->manager beginUndoGrouping];
    [actor->manager registerUndoWithTarget:actor selector:@selector(run:) object:nil];
    [actor->manager endUndoGrouping];
}

// An action registered outside a group, which the run loop turn then has to close.
static BOOL eventGroupCloses(Actor *actor) {
    [actor->manager registerUndoWithTarget:actor selector:@selector(run:) object:nil];
    turn();
    return [actor->manager groupingLevel] == 0;
}

static Actor *actorWithTwoGroups(BOOL groupsByEvent) {
    Actor *actor = [[Actor alloc] init];
    actor->manager = [[NSUndoManager alloc] init];
    [actor->manager setGroupsByEvent:groupsByEvent];
    group(actor);
    group(actor);
    return actor;
}

static void raising(BOOL redo, BOOL groupsByEvent) {
    printf("step: %s, groups by event %d\n", redo ? "redo" : "undo", groupsByEvent);
    Actor *actor = actorWithTwoGroups(groupsByEvent);
    NSUndoManager *manager = actor->manager;
    if (redo)
        [manager undo];
    actor->raises = YES;
    expect([raisedBy(manager, redo) isEqualToString:@"ActorException"], "the action's exception reaches the caller");
    actor->raises = NO;
    turn();
    expect((redo ? [manager isRedoing] : [manager isUndoing]) && [manager groupingLevel] == 1,
        "the state and the group stay");
    actor->runs = 0;
    expect([raisedBy(manager, NO) isEqualToString:NSInternalInconsistencyException], "the next undo raises");
    expect([raisedBy(manager, YES) isEqualToString:NSInternalInconsistencyException], "the next redo raises");
    expect(actor->runs == 0, "and neither runs an action");

    [manager removeAllActions];
    expect(![manager isUndoing] && ![manager isRedoing] && [manager groupingLevel] == 0,
        "removeAllActions ends the unfinished undo");
    expect(![manager canUndo] && ![manager canRedo], "and leaves nothing");
    if (groupsByEvent)
        expect(eventGroupCloses(actor), "a run loop turn closes an event group opened then");
    group(actor);
    expect(raisedBy(manager, NO) == nil && actor->runs == 1, "the manager works again");
    if (groupsByEvent)
        expect(eventGroupCloses(actor), "and a run loop turn closes the next event group");
}

static void closedByHand(BOOL groupsByEvent) {
    printf("step: redo that raised, group closed by hand, groups by event %d\n", groupsByEvent);
    Actor *actor = actorWithTwoGroups(groupsByEvent);
    NSUndoManager *manager = actor->manager;
    [manager undo];
    actor->raises = YES;
    expect([raisedBy(manager, YES) isEqualToString:@"ActorException"], "the redo raises");
    actor->raises = NO;
    [manager endUndoGrouping];
    if (groupsByEvent)
        expect(eventGroupCloses(actor), "a run loop turn closes an event group opened afterwards");
    expect(raisedBy(manager, NO) == nil, "undo works");
    expect(raisedBy(manager, YES) == nil, "redo works");
}

int main(void) {
    @autoreleasepool {
        raising(NO, NO);
        raising(YES, NO);
        raising(NO, YES);
        raising(YES, YES);
        closedByHand(NO);
        closedByHand(YES);

        printf("step: undo from inside an action\n");
        Actor *actor = actorWithTwoGroups(NO);
        actor->undoesInside = YES;
        expect(raisedBy(actor->manager, NO) == nil, "the outer undo finishes");
        expect(actor->refused && actor->runs == 1, "the inner one raises and runs nothing");
        expect(![actor->manager isUndoing] && [actor->manager canUndo] && [actor->manager canRedo],
            "the older group stays");

        printf("step: removeAllActions from inside an action\n");
        actor = actorWithTwoGroups(NO);
        actor->clearsInside = YES;
        expect(raisedBy(actor->manager, NO) == nil, "the undo finishes");
        expect(![actor->manager isUndoing] && [actor->manager groupingLevel] == 0, "in the normal state");

        printf("step: a run loop turn inside an action\n");
        actor = actorWithTwoGroups(YES);
        actor->spinsInside = YES;
        expect(raisedBy(actor->manager, NO) == nil && actor->levelAfterSpin == 1, "the turn leaves the undo's group open");
        actor->spinsInside = NO;
        expect(eventGroupCloses(actor), "and a later turn closes the next event group");

        printf("step: a run loop turn after an action replaced the group\n");
        actor = actorWithTwoGroups(YES);
        actor->reopensInside = YES;
        expect(raisedBy(actor->manager, NO) == nil && ![actor->manager isUndoing], "the undo finishes");

        printf("step: removeAllActions while a group closes\n");
        actor = actorWithTwoGroups(NO);
        [actor->manager beginUndoGrouping];
        [actor->manager registerUndoWithTarget:actor selector:@selector(run:) object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:actor selector:@selector(clear:)
            name:NSUndoManagerWillCloseUndoGroupNotification object:actor->manager];
        BOOL closeRaised = NO;
        @try {
            [actor->manager endUndoGrouping];
        } @catch (NSException *exception) {
            closeRaised = YES;
        }
        expect(!closeRaised && [actor->manager groupingLevel] == 0, "the group is closed all the same");
        [[NSNotificationCenter defaultCenter] removeObserver:actor];

        for (int byEvent = 0; byEvent < 2; byEvent++) {
            printf("step: removeAllActions while a group opens, groups by event %d\n", byEvent);
            actor = actorWithTwoGroups(byEvent);
            [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.1]];
            [[NSNotificationCenter defaultCenter] addObserver:actor selector:@selector(clear:)
                name:NSUndoManagerDidOpenUndoGroupNotification object:actor->manager];
            BOOL openRaised = NO;
            @try {
                if (!byEvent)
                    [actor->manager beginUndoGrouping];
                [actor->manager registerUndoWithTarget:actor selector:@selector(run:) object:nil];
                if (!byEvent)
                    [actor->manager endUndoGrouping];
            } @catch (NSException *exception) {
                openRaised = YES;
            }
            turn();
            expect(!openRaised && [actor->manager canUndo], "the action is registered");
            [[NSNotificationCenter defaultCenter] removeObserver:actor];
        }

        printf("step: removeAllActions with a group open\n");
        actor = actorWithTwoGroups(NO);
        [actor->manager beginUndoGrouping];
        [actor->manager registerUndoWithTarget:actor selector:@selector(run:) object:nil];
        [actor->manager removeAllActions];
        expect([actor->manager groupingLevel] == 0 && ![actor->manager canUndo], "the open group goes");
        BOOL raised = NO;
        @try {
            [actor->manager endUndoGrouping];
        } @catch (NSException *exception) {
            raised = YES;
        }
        expect(raised, "ending it raises");
    }
    return failures;
}
