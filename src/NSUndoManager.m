/* Copyright (c) 2006-2007 Christopher J. W. Lloyd

Permission is hereby granted, free of charge, to any person obtaining a copy of
this software and associated documentation files (the "Software"), to deal in
the Software without restriction, including without limitation the rights to
use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of
the Software, and to permit persons to whom the Software is furnished to do so,
subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS
FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR
COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER
IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN
CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */
#import <Foundation/NSArray.h>
#import <Foundation/NSLegacyIvarAccess.h>
#import <Foundation/NSDictionary.h>
#import <Foundation/NSException.h>
#import <Foundation/NSInvocation.h>
#import <Foundation/NSMethodSignature.h>
#import <Foundation/NSNotificationCenter.h>
#import <Foundation/NSRaise.h>
#import <Foundation/NSRunLoop.h>
#import <Foundation/NSString.h>
#import <Foundation/NSUndoGroup.h>
#import <Foundation/NSUndoManager.h>
#import <objc/runtime.h>

// Implemented by CoreFoundation's NSInvocation, which declares it in no header
@interface NSInvocation (NSUndoManagerPrivate)
- (instancetype)initWithMethodSignature:(NSMethodSignature *)signature;
@end

static char UndoObjectKey;

enum _NSUndoManagerState {
    NSUndoManagerNormal,
    NSUndoManagerUndoing,
    NSUndoManagerRedoing
};

NSString *const NSUndoManagerCheckpointNotification =
        @"NSUndoManagerCheckpointNotification";
NSString *const NSUndoManagerDidOpenUndoGroupNotification =
        @"NSUndoManagerDidOpenUndoGroupNotification";
NSString *const NSUndoManagerWillCloseUndoGroupNotification =
        @"NSUndoManagerWillCloseUndoGroupNotification";
NSString *const NSUndoManagerDidCloseUndoGroupNotification =
        @"NSUndoManagerDidCloseUndoGroupNotification";
NSString *const NSUndoManagerWillUndoChangeNotification =
        @"NSUndoManagerWillUndoChangeNotification";
NSString *const NSUndoManagerDidUndoChangeNotification =
        @"NSUndoManagerDidUndoChangeNotification";
NSString *const NSUndoManagerWillRedoChangeNotification =
        @"NSUndoManagerWillRedoChangeNotification";
NSString *const NSUndoManagerDidRedoChangeNotification =
        @"NSUndoManagerDidRedoChangeNotification";
NSString *const NSUndoManagerGroupIsDiscardableKey =
        @"NSUndoManagerGroupIsDiscardableKey";

extern BOOL _NSUndoGroupIsDiscardable(id group) __attribute__((visibility("hidden")));
extern void _NSUndoGroupFoldIntoParent(id child, id parent) __attribute__((visibility("hidden")));

@implementation NSUndoManager
// Declared in the header; the accessors are the methods of this class.
@dynamic runLoopModes, levelsOfUndo, groupsByEvent, undoRegistrationEnabled, groupingLevel, canUndo, undoing, canRedo, redoing, undoActionName, undoMenuItemTitle, redoActionName, redoMenuItemTitle;

- (void) _registerPerform {
    if (!NS_EXTRA(NSUndoManager, self)->_performRegistered) {
        NS_EXTRA(NSUndoManager, self)->_performRegistered = YES;
        [[NSRunLoop currentRunLoop]
                performSelector: @selector(runLoopUndo:)
                         target: self
                       argument: nil
                          order: NSUndoCloseGroupingRunLoopOrdering
                          modes: NS_EXTRA(NSUndoManager, self)->_modes];
    }
}

- (void) _unregisterPerform {
    if (NS_EXTRA(NSUndoManager, self)->_performRegistered) {
        NS_EXTRA(NSUndoManager, self)->_performRegistered = NO;
        [[NSRunLoop currentRunLoop]
                cancelPerformSelector: @selector(runLoopUndo:)
                               target: self
                             argument: nil];
    }
}

- (id) init {
    if ((self = [super init]) == nil)
        return nil;

    _undoStack = [[NSMutableArray alloc] init];
    _redoStack = [[NSMutableArray alloc] init];
    NS_EXTRA(NSUndoManager, self)->_state = NSUndoManagerNormal;
    NS_EXTRA(NSUndoManager, self)->_performRegistered = NO;

    [self setRunLoopModes: [NSArray arrayWithObject: NSDefaultRunLoopMode]];
    [self setGroupsByEvent: YES];

    return self;
}

- (void) dealloc {
    [self _unregisterPerform];

    [_undoStack release];
    [_redoStack release];
    [NS_EXTRA(NSUndoManager, self)->_currentGroup release];
    [NS_EXTRA(NSUndoManager, self)->_modes release];
    [NS_EXTRA(NSUndoManager, self)->_actionName release];

    NS_EXTRA_FREE(NSUndoManager, self);
    [super dealloc];
}

- (NSArray *) runLoopModes {
    return NS_EXTRA(NSUndoManager, self)->_modes;
}

- (NSUInteger) levelsOfUndo {
    return NS_EXTRA(NSUndoManager, self)->_levelsOfUndo;
}

- (BOOL) groupsByEvent {
    return NS_EXTRA(NSUndoManager, self)->_groupsByEvent;
}

- (void) setRunLoopModes: (NSArray *) modes {
    NSArray *copy = [modes copy];
    [NS_EXTRA(NSUndoManager, self)->_modes release];
    NS_EXTRA(NSUndoManager, self)->_modes = copy;
    if (NS_EXTRA(NSUndoManager, self)->_performRegistered) {
        [self _unregisterPerform];
        if (NS_EXTRA(NSUndoManager, self)->_groupsByEvent)
            [self _registerPerform];
    }
}

- (void) setLevelsOfUndo: (NSUInteger) levels {
    NS_EXTRA(NSUndoManager, self)->_levelsOfUndo = levels;
    while ([_undoStack count] > NS_EXTRA(NSUndoManager, self)->_levelsOfUndo)
        [_undoStack removeObjectAtIndex: 0];
    while ([_redoStack count] > NS_EXTRA(NSUndoManager, self)->_levelsOfUndo)
        [_redoStack removeObjectAtIndex: 0];
}

- (void) setGroupsByEvent: (BOOL) flag {
    NS_EXTRA(NSUndoManager, self)->_groupsByEvent = flag != NO;
    if (!NS_EXTRA(NSUndoManager, self)->_groupsByEvent)
        [self _unregisterPerform];
}

- (BOOL) isUndoRegistrationEnabled {
    return (NS_EXTRA(NSUndoManager, self)->_disableCount == 0);
}

- (void) disableUndoRegistration {
    NS_EXTRA(NSUndoManager, self)->_disableCount++;
}

- (void) enableUndoRegistration {
    if (NS_EXTRA(NSUndoManager, self)->_disableCount == 0)
        [NSException raise: NSInternalInconsistencyException
                    format: @"Attempt to enable registration with no disable "
                            @"message in effect"];

    NS_EXTRA(NSUndoManager, self)->_disableCount--;
}

- (void) beginUndoGrouping {
    // -removeAllActions from an observer must not take the groups away while one is opened:
    // the caller is about to register in it.
    NS_EXTRA(NSUndoManager, self)->_running++;
    @try {
        [self _openGroup];
    } @finally {
        NS_EXTRA(NSUndoManager, self)->_running--;
    }
}

- (void) _openGroup {
    NSUndoGroup *undoGroup =
            [NSUndoGroup undoGroupWithParentGroup: NS_EXTRA(NSUndoManager, self)->_currentGroup];

    if (!([NS_EXTRA(NSUndoManager, self)->_currentGroup parentGroup] == nil && NS_EXTRA(NSUndoManager, self)->_state == NSUndoManagerUndoing))
        [[NSNotificationCenter defaultCenter]
                postNotificationName: NSUndoManagerCheckpointNotification
                              object: self];

    [NS_EXTRA(NSUndoManager, self)->_currentGroup release];
    NS_EXTRA(NSUndoManager, self)->_currentGroup = [undoGroup retain];

    [[NSNotificationCenter defaultCenter]
            postNotificationName: NSUndoManagerDidOpenUndoGroupNotification
                          object: self];
}

- (void) endUndoGrouping {
    // -removeAllActions from an observer must not take the group away while it is closed.
    NS_EXTRA(NSUndoManager, self)->_running++;
    @try {
        [self _closeCurrentGroup];
    } @finally {
        NS_EXTRA(NSUndoManager, self)->_running--;
    }
}

- (void) _closeCurrentGroup {
    NSMutableArray *stack = nil;
    NSUndoGroup *parentGroup = [[NS_EXTRA(NSUndoManager, self)->_currentGroup parentGroup] retain];
    NSDictionary *didCloseInfo = nil;
    BOOL postDidClose = NO;

    if (NS_EXTRA(NSUndoManager, self)->_currentGroup == nil)
        [NSException raise: NSInternalInconsistencyException
                    format: @"endUndoGrouping called without first calling "
                            @"beginUndoGrouping"];

    [[NSNotificationCenter defaultCenter]
            postNotificationName: NSUndoManagerCheckpointNotification
                          object: self];

    if (parentGroup == nil && [[NS_EXTRA(NSUndoManager, self)->_currentGroup invocations] count] > 0) {
        switch (NS_EXTRA(NSUndoManager, self)->_state) {
        case NSUndoManagerNormal:
            [[NSNotificationCenter defaultCenter]
                    postNotificationName:
                            NSUndoManagerWillCloseUndoGroupNotification
                                  object: self];
            // The discardable flag is reported by the notification that follows the closing, not this one.
            postDidClose = YES;
            if (_NSUndoGroupIsDiscardable(NS_EXTRA(NSUndoManager, self)->_currentGroup))
                didCloseInfo = [NSDictionary dictionaryWithObject:[NSNumber numberWithBool:YES] forKey:NSUndoManagerGroupIsDiscardableKey];

        case NSUndoManagerRedoing:
            stack = _undoStack;
            break;

        case NSUndoManagerUndoing:
            stack = _redoStack;
            break;
        }

        [stack addObject: NS_EXTRA(NSUndoManager, self)->_currentGroup];
        if (NS_EXTRA(NSUndoManager, self)->_levelsOfUndo > 0)
            if ([stack count] > NS_EXTRA(NSUndoManager, self)->_levelsOfUndo)
                [stack removeObjectAtIndex: 0];
    } else {
        // a nested group was closed. fold its invocations and action state into its parent,
        // preserving the order for future changes on the parent.
        if (parentGroup != nil)
            _NSUndoGroupFoldIntoParent(NS_EXTRA(NSUndoManager, self)->_currentGroup, parentGroup);
        [parentGroup addInvocationsFromArray: [NS_EXTRA(NSUndoManager, self)->_currentGroup invocations]];
    }

    if (NS_EXTRA(NSUndoManager, self)->_currentGroup == NS_EXTRA(NSUndoManager, self)->_actionGroup)
        NS_EXTRA(NSUndoManager, self)->_actionGroup = nil;
    [NS_EXTRA(NSUndoManager, self)->_currentGroup release];
    NS_EXTRA(NSUndoManager, self)->_currentGroup = parentGroup;
    if (parentGroup == nil)
        [self _unregisterPerform];

    if (postDidClose)
        [[NSNotificationCenter defaultCenter]
                postNotificationName: NSUndoManagerDidCloseUndoGroupNotification
                              object: self
                            userInfo: didCloseInfo];
}

- (NSInteger) groupingLevel {
    NSUndoGroup *temp = NS_EXTRA(NSUndoManager, self)->_currentGroup;
    int level = (NS_EXTRA(NSUndoManager, self)->_currentGroup != nil);

    while ((temp = [temp parentGroup]) != nil)
        level++;

    return level;
}

- (void) runLoopUndo: (id) dummy {
    // The perform has fired, whatever happens to the group: the next one has to be registered anew.
    NS_EXTRA(NSUndoManager, self)->_performRegistered = NO;

    // Not the group of an undo or redo, running or left open by an exception: it is not the
    // event's to close, nor is one that a running action opened in its place. A group opened
    // after an unfinished one was closed is.
    if (NS_EXTRA(NSUndoManager, self)->_groupsByEvent == YES &&
        NS_EXTRA(NSUndoManager, self)->_currentGroup != nil &&
        NS_EXTRA(NSUndoManager, self)->_actionGroup == nil &&
        (NS_EXTRA(NSUndoManager, self)->_state == NSUndoManagerNormal ||
         NS_EXTRA(NSUndoManager, self)->_running == 0))
        [self endUndoGrouping];
}

- (BOOL) canUndo {
    if ([_undoStack count] > 0)
        return YES;

    if ([[NS_EXTRA(NSUndoManager, self)->_currentGroup invocations] count] > 0)
        return YES;

    return NO;
}

- (void) undoNestedGroup {
    NSUndoGroup *undoGroup;

    if (NS_EXTRA(NSUndoManager, self)->_currentGroup != nil)
        [NSException raise: NSInternalInconsistencyException
                    format: @"undo called with open nested group"];

    [[NSNotificationCenter defaultCenter]
            postNotificationName: NSUndoManagerCheckpointNotification
                          object: self];

    [[NSNotificationCenter defaultCenter]
            postNotificationName: NSUndoManagerWillUndoChangeNotification
                          object: self];

    NS_EXTRA(NSUndoManager, self)->_state = NSUndoManagerUndoing;
    undoGroup = [[_undoStack lastObject] retain];
    [_undoStack removeLastObject];
    // An action that raises leaves the manager undoing or redoing with the group open, as on macOS.
    NS_EXTRA(NSUndoManager, self)->_running++;
    @try {
        [self beginUndoGrouping];
        NS_EXTRA(NSUndoManager, self)->_actionGroup = NS_EXTRA(NSUndoManager, self)->_currentGroup;
        [undoGroup invokeInvocations];
        [self endUndoGrouping];
    } @finally {
        NS_EXTRA(NSUndoManager, self)->_running--;
    }
    [undoGroup release];
    NS_EXTRA(NSUndoManager, self)->_state = NSUndoManagerNormal;

    [[NSNotificationCenter defaultCenter]
            postNotificationName: NSUndoManagerDidUndoChangeNotification
                          object: self];
}

// QUIRK: an undo or redo from inside an action raises, and so does the next one after an action
// raised, until -removeAllActions. After a redo that raised, both work again once the group was
// closed by hand. Not documented. Evidence: black-box observation on macOS (hosted runs
// 53106534750 and 53106714007). Test: tests/nsundomanager-raising-action.m.
- (void) _refuseWhileUnfinished {
    int state = NS_EXTRA(NSUndoManager, self)->_state;
    if (state == NSUndoManagerUndoing ||
        (state == NSUndoManagerRedoing && NS_EXTRA(NSUndoManager, self)->_currentGroup != nil))
        [NSException raise: NSInternalInconsistencyException
                    format: @"undo or redo called while undoing or redoing"];
}

- (void) undo {
    [self _refuseWhileUnfinished];

    if ([self groupingLevel] == 1)
        [self endUndoGrouping];

    [self undoNestedGroup];
}

- (BOOL) isUndoing {
    return (NS_EXTRA(NSUndoManager, self)->_state == NSUndoManagerUndoing);
}

- (BOOL) canRedo {
    [[NSNotificationCenter defaultCenter]
            postNotificationName: NSUndoManagerCheckpointNotification
                          object: self];
    return ([_redoStack count] > 0);
}

- (void) redo {
    NSUndoGroup *undoGroup;

    [self _refuseWhileUnfinished];

    [[NSNotificationCenter defaultCenter]
            postNotificationName: NSUndoManagerCheckpointNotification
                          object: self];

    [[NSNotificationCenter defaultCenter]
            postNotificationName: NSUndoManagerWillRedoChangeNotification
                          object: self];

    NS_EXTRA(NSUndoManager, self)->_state = NSUndoManagerRedoing;
    undoGroup = [[_redoStack lastObject] retain];
    [_redoStack removeLastObject];
    // An action that raises leaves the manager undoing or redoing with the group open, as on macOS.
    NS_EXTRA(NSUndoManager, self)->_running++;
    @try {
        [self beginUndoGrouping];
        NS_EXTRA(NSUndoManager, self)->_actionGroup = NS_EXTRA(NSUndoManager, self)->_currentGroup;
        [undoGroup invokeInvocations];
        [self endUndoGrouping];
    } @finally {
        NS_EXTRA(NSUndoManager, self)->_running--;
    }
    [undoGroup release];
    NS_EXTRA(NSUndoManager, self)->_state = NSUndoManagerNormal;

    [[NSNotificationCenter defaultCenter]
            postNotificationName: NSUndoManagerDidRedoChangeNotification
                          object: self];
}

- (BOOL) isRedoing {
    return (NS_EXTRA(NSUndoManager, self)->_state == NSUndoManagerRedoing);
}

- (void) _openImplicitGroupIfNeeded {
    if (NS_EXTRA(NSUndoManager, self)->_groupsByEvent &&
        NS_EXTRA(NSUndoManager, self)->_currentGroup == nil) {
        [self beginUndoGrouping];
        if (NS_EXTRA(NSUndoManager, self)->_groupsByEvent &&
            NS_EXTRA(NSUndoManager, self)->_currentGroup != nil)
            [self _registerPerform];
    }
}

// Opens the implicit event group if needed. Returns NO while registration is
// disabled; raises if there's no open group.
- (BOOL) _canRegisterUndoAction {
    if (NS_EXTRA(NSUndoManager, self)->_disableCount > 0)
        return NO;

    [self _openImplicitGroupIfNeeded];

    if (NS_EXTRA(NSUndoManager, self)->_currentGroup == nil)
        [NSException raise: NSInternalInconsistencyException
                    format: @"undo action registered without first opening "
                            @"an undo group"];
    return YES;
}

- (void) registerUndoWithTarget: (id) target
                       selector: (SEL) selector
                         object: (id) object
{
    NSInvocation *invocation;
    NSMethodSignature *signature;

    if (![self _canRegisterUndoAction])
        return;

    signature = [target methodSignatureForSelector: selector];
    // QUIRK: the action is recorded whatever the selector looks like. A selector that takes no
    // argument, an unknown selector and a nil target are all accepted (an unknown selector raises
    // when the action runs, a nil target does nothing, a selector without argument is sent as is).
    // Evidence: black-box observation on macOS 10.14.4 and 26.7.3 (tier 2), probe um1.m of
    // batch11b. Test: tests/nsundomanager-registration.m.
    if (signature == nil || [signature numberOfArguments] < 3)
        signature = [NSMethodSignature signatureWithObjCTypes: "v@:@"];
    // Not autoreleased: the group owns the invocation, and the object it keeps alive has to go
    // with the action, not with the autorelease pool the action was registered in.
    invocation = [[NSInvocation alloc] initWithMethodSignature: signature];

    // The target is an unowned reference, the object a strong one (the documented contract), so
    // the invocation is not told to retain its arguments: the object is kept alive by the
    // invocation through an association instead.
    [invocation setTarget: target];
    [invocation setSelector: selector];
    [invocation setArgument: &object atIndex: 2];
    objc_setAssociatedObject(invocation, &UndoObjectKey, object, OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    [NS_EXTRA(NSUndoManager, self)->_currentGroup addInvocation: invocation];
    [invocation release];

    if (NS_EXTRA(NSUndoManager, self)->_state == NSUndoManagerNormal)
        [_redoStack removeAllObjects];
}

- (void) removeAllActions {
    [_undoStack removeAllObjects];
    [_redoStack removeAllObjects];
    NS_EXTRA(NSUndoManager, self)->_disableCount = 0;

    // Groups still open are dropped too, and an undo or redo that an exception left unfinished is
    // over, as on macOS (the same runs and 53104916576). Not while the manager is at work.
    if (NS_EXTRA(NSUndoManager, self)->_running == 0) {
        [NS_EXTRA(NSUndoManager, self)->_currentGroup release];
        NS_EXTRA(NSUndoManager, self)->_currentGroup = nil;
        NS_EXTRA(NSUndoManager, self)->_actionGroup = nil;
        NS_EXTRA(NSUndoManager, self)->_state = NSUndoManagerNormal;
    }
}

- (void) removeAllActionsWithTarget: (id) target {
    NSUndoGroup *undoGroup;
    NSInteger i;

    // Open groups nest: the actions registered before an inner group began stay in its parents.
    for (undoGroup = NS_EXTRA(NSUndoManager, self)->_currentGroup; undoGroup != nil; undoGroup = [undoGroup parentGroup])
        [undoGroup removeInvocationsWithTarget: target];

    // From the end: removing a group must not skip the one that moves into its place.
    for (i = [_undoStack count] - 1; i >= 0; --i) {
        undoGroup = [_undoStack objectAtIndex: i];

        [undoGroup removeInvocationsWithTarget: target];
        if ([[undoGroup invocations] count] == 0)
            [_undoStack removeObjectAtIndex: i];
    }
    for (i = [_redoStack count] - 1; i >= 0; --i) {
        undoGroup = [_redoStack objectAtIndex: i];

        [undoGroup removeInvocationsWithTarget: target];
        if ([[undoGroup invocations] count] == 0)
            [_redoStack removeObjectAtIndex: i];
    }
}

- (id) prepareWithInvocationTarget: (id) target {
    NS_EXTRA(NSUndoManager, self)->_preparedTarget = [target retain];

    return self;
}

// The manager's own methods have signatures as for any object; the methods of the prepared target
// (the recipient of an invocation recorded by prepareWithInvocationTarget:) are answered for the
// forwarding of the recorded call.
- (NSMethodSignature *) methodSignatureForSelector: (SEL) selector {
    NSMethodSignature *own = [super methodSignatureForSelector: selector];

    return own != nil ? own : [NS_EXTRA(NSUndoManager, self)->_preparedTarget methodSignatureForSelector: selector];
}

- (void) forwardInvocation: (NSInvocation *) invocation {
    if (NS_EXTRA(NSUndoManager, self)->_disableCount > 0)
        return;

    if (NS_EXTRA(NSUndoManager, self)->_preparedTarget == nil)
        [NSException raise: NSInternalInconsistencyException
                    format: @"forwardInvocation called without first preparing "
                            @"a target"];

    [self _openImplicitGroupIfNeeded];

    if (NS_EXTRA(NSUndoManager, self)->_currentGroup == nil)
        [NSException raise: NSInternalInconsistencyException
                    format: @"forwardInvocation called without first opening "
                            @"an undo group"];

    [invocation setTarget: NS_EXTRA(NSUndoManager, self)->_preparedTarget];
    [NS_EXTRA(NSUndoManager, self)->_currentGroup addInvocation: invocation];
    [invocation retainArguments];

    if (NS_EXTRA(NSUndoManager, self)->_state == NSUndoManagerNormal)
        [_redoStack removeAllObjects];

    [NS_EXTRA(NSUndoManager, self)->_preparedTarget release];
    NS_EXTRA(NSUndoManager, self)->_preparedTarget = nil;
}

- (void) setActionName: (NSString *) name {
    [NS_EXTRA(NSUndoManager, self)->_actionName release];
    NS_EXTRA(NSUndoManager, self)->_actionName = [name retain];
}

- (NSString *) undoActionName {
    if ([self canUndo])
        return NS_EXTRA(NSUndoManager, self)->_actionName;

    return nil;
}

- (NSString *) undoMenuItemTitle {
    return [self undoMenuTitleForUndoActionName: [self undoActionName]];
}

// needs localization
- (NSString *) undoMenuTitleForUndoActionName: (NSString *) name {
    if (name != nil) {
        if ([name length] > 0)
            return [NSString stringWithFormat: @"Undo %@", name];

        return @"Undo";
    }

    return name;
}

- (NSString *) redoActionName {
    if ([self canRedo])
        return NS_EXTRA(NSUndoManager, self)->_actionName;

    return nil;
}

- (NSString *) redoMenuItemTitle {
    return [self redoMenuTitleForUndoActionName: [self redoActionName]];
}

- (NSString *) redoMenuTitleForUndoActionName: (NSString *) name {
    if (name != nil) {
        if ([name length] > 0)
            return [NSString stringWithFormat: @"Redo %@", name];

        return @"Redo";
    }

    return name;
}

- (void) clearRedoStackIfStateIsNormal {
    if (NS_EXTRA(NSUndoManager, self)->_state == NSUndoManagerNormal)
        [_redoStack removeAllObjects];
}

@end

#if __BLOCKS__ /* registerUndoWithTarget:handler: is Mac OS X 10.11 */
// A block-based undo action. Undo groups only send -invoke and -target to what
// they hold, so the handler is called directly instead of through an
// NSInvocation, and -removeAllActionsWithTarget: still matches the target.
@interface _NSUndoHandlerAction : NSObject {
    id _target;
    
void (^_handler)(id target);

}
- (instancetype) initWithTarget: (id) target handler: (void (^)(id target)) handler;
- (id) target;
- (void) invoke;
@end

@implementation _NSUndoHandlerAction

- (instancetype) initWithTarget: (id) target handler: (void (^)(id target)) handler {
    self = [super init];
    if (self != nil) {
        // Unowned, like the target of registerUndoWithTarget:selector:object: (the documented
        // contract of the handler variant is the same).
        _target = target;
        _handler = [handler copy];
    }
    return self;
}

- (void) dealloc {
    [_handler release];
    [super dealloc];
}

- (id) target {
    return _target;
}

- (void) invoke {
    _handler(_target);
}

@end

@implementation NSUndoManager (NSUndoManagerHandler)

- (void) registerUndoWithTarget: (id) target
                        handler: (void (^)(id target)) undoHandler
{
    if (target == nil || undoHandler == nil)
        return;
    if (![self _canRegisterUndoAction])
        return;

    _NSUndoHandlerAction *action =
            [[_NSUndoHandlerAction alloc] initWithTarget: target handler: undoHandler];
    [NS_EXTRA(NSUndoManager, self)->_currentGroup addInvocation: (NSInvocation *) action];
    [action release];

    if (NS_EXTRA(NSUndoManager, self)->_state == NSUndoManagerNormal)
        [_redoStack removeAllObjects];
}

@end
#endif /* __BLOCKS__ */
