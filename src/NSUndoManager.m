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
#import <Foundation/NSDictionary.h>
#import <Foundation/NSException.h>
#import <Foundation/NSHashTable.h>
#import <Foundation/NSInvocation.h>
#import <Foundation/NSNotificationCenter.h>
#import <Foundation/NSRaise.h>
#import <Foundation/NSRunLoop.h>
#import <Foundation/NSString.h>
#import <Foundation/NSThread.h>
#import <Foundation/NSUndoGroup.h>
#import <Foundation/NSUndoManager.h>
#import <objc/runtime.h>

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

static NSHashTable *mainThreadPendingUndoManagers;

@implementation NSUndoManager

+ (void) _endTopLevelGroupings {
    if (![NSThread isMainThread]) {
        [NSException raise: NSInternalInconsistencyException
                    format: @"_endTopLevelGroupings must run on the main thread"];
    }

    for (NSUndoManager *manager in [mainThreadPendingUndoManagers allObjects]) {
        if (manager->_performRegistered && manager->_groupsByEvent &&
            manager->_state == NSUndoManagerNormal && [manager groupingLevel] == 1) {
            [manager _unregisterPerform];
            [manager endUndoGrouping];
        }
    }
}

- (void) _registerPerform {
    if (!_performRegistered) {
        _performRegistered = YES;
        [[NSRunLoop currentRunLoop]
                performSelector: @selector(runLoopUndo:)
                         target: self
                       argument: nil
                          order: NSUndoCloseGroupingRunLoopOrdering
                          modes: _modes];

        if ([NSThread isMainThread]) {
            if (mainThreadPendingUndoManagers == nil) {
                mainThreadPendingUndoManagers = [[NSHashTable alloc]
                        initWithOptions: NSPointerFunctionsWeakMemory |
                                         NSPointerFunctionsObjectPointerPersonality
                               capacity: 0];
            }
            [mainThreadPendingUndoManagers addObject: self];
        }
    }
}

- (void) _clearPerformRegistration {
    _performRegistered = NO;
    if ([NSThread isMainThread])
        [mainThreadPendingUndoManagers removeObject: self];
}

- (void) _unregisterPerform {
    if (_performRegistered) {
        [self _clearPerformRegistration];
        [[NSRunLoop currentRunLoop]
                cancelPerformSelector: @selector(runLoopUndo:)
                               target: self
                             argument: nil];
    }
}

- (id) init {
    _undoStack = [[NSMutableArray alloc] init];
    _redoStack = [[NSMutableArray alloc] init];
    _state = NSUndoManagerNormal;

    [self setRunLoopModes: [NSArray arrayWithObject: NSDefaultRunLoopMode]];
    [self setGroupsByEvent: YES];

    return self;
}

- (void) dealloc {
    [self _unregisterPerform];

    [_undoStack release];
    [_redoStack release];
    [_currentGroup release];
    [_modes release];
    [_actionName release];

    [super dealloc];
}

- (NSArray *) runLoopModes {
    return _modes;
}

- (NSUInteger) levelsOfUndo {
    return _levelsOfUndo;
}

- (BOOL) groupsByEvent {
    return _groupsByEvent;
}

- (void) setRunLoopModes: (NSArray *) modes {
    [_modes release];
    _modes = [modes retain];
    [self _unregisterPerform];
    if (_groupsByEvent)
        [self _registerPerform];
}

- (void) setLevelsOfUndo: (NSUInteger) levels {
    _levelsOfUndo = levels;
    while ([_undoStack count] > _levelsOfUndo)
        [_undoStack removeObjectAtIndex: 0];
    while ([_redoStack count] > _levelsOfUndo)
        [_redoStack removeObjectAtIndex: 0];
}

- (void) setGroupsByEvent: (BOOL) flag {
    _groupsByEvent = flag;
    if (_groupsByEvent)
        [self _registerPerform];
    else
        [self _unregisterPerform];
}

- (BOOL) isUndoRegistrationEnabled {
    return (_disableCount == 0);
}

- (void) disableUndoRegistration {
    _disableCount++;
}

- (void) enableUndoRegistration {
    if (_disableCount == 0)
        [NSException raise: NSInternalInconsistencyException
                    format: @"Attempt to enable registration with no disable "
                            @"message in effect"];

    _disableCount--;
}

- (void) beginUndoGrouping {
    NSUndoGroup *undoGroup =
            [NSUndoGroup undoGroupWithParentGroup: _currentGroup];

    if (!([_currentGroup parentGroup] == nil && _state == NSUndoManagerUndoing))
        [[NSNotificationCenter defaultCenter]
                postNotificationName: NSUndoManagerCheckpointNotification
                              object: self];

    [_currentGroup release];
    _currentGroup = [undoGroup retain];

    [[NSNotificationCenter defaultCenter]
            postNotificationName: NSUndoManagerDidOpenUndoGroupNotification
                          object: self];
}

- (void) endUndoGrouping {
    NSMutableArray *stack = nil;
    NSUndoGroup *parentGroup = [[_currentGroup parentGroup] retain];
    NSDictionary *didCloseInfo = nil;
    BOOL postDidClose = NO;

    if (_currentGroup == nil)
        [NSException raise: NSInternalInconsistencyException
                    format: @"endUndoGrouping called without first calling "
                            @"beginUndoGrouping"];

    [[NSNotificationCenter defaultCenter]
            postNotificationName: NSUndoManagerCheckpointNotification
                          object: self];

    if (parentGroup == nil && [[_currentGroup invocations] count] > 0) {
        switch (_state) {
        case NSUndoManagerNormal:
            [[NSNotificationCenter defaultCenter]
                    postNotificationName:
                            NSUndoManagerWillCloseUndoGroupNotification
                                  object: self];
            // The discardable flag is reported by the notification that follows the closing, not this one.
            postDidClose = YES;
            if (_NSUndoGroupIsDiscardable(_currentGroup))
                didCloseInfo = [NSDictionary dictionaryWithObject:[NSNumber numberWithBool:YES] forKey:NSUndoManagerGroupIsDiscardableKey];

        case NSUndoManagerRedoing:
            stack = _undoStack;
            break;

        case NSUndoManagerUndoing:
            stack = _redoStack;
            break;
        }

        [stack addObject: _currentGroup];
        if (_levelsOfUndo > 0)
            if ([stack count] > _levelsOfUndo)
                [stack removeObjectAtIndex: 0];
    } else {
        // a nested group was closed. fold its invocations and action state into its parent,
        // preserving the order for future changes on the parent.
        if (parentGroup != nil)
            _NSUndoGroupFoldIntoParent(_currentGroup, parentGroup);
        [parentGroup addInvocationsFromArray: [_currentGroup invocations]];
    }

    [_currentGroup release];
    _currentGroup = parentGroup;

    if (postDidClose)
        [[NSNotificationCenter defaultCenter]
                postNotificationName: NSUndoManagerDidCloseUndoGroupNotification
                              object: self
                            userInfo: didCloseInfo];
}

- (NSInteger) groupingLevel {
    NSUndoGroup *temp = _currentGroup;
    int level = (_currentGroup != nil);

    while ((temp = [temp parentGroup]) != nil)
        level++;

    return level;
}

- (void) runLoopUndo: (id) dummy {
    if (!_performRegistered)
        return;

    [self _clearPerformRegistration];
    if (_groupsByEvent && _currentGroup != nil)
        [self endUndoGrouping];
}

- (BOOL) canUndo {
    if ([_undoStack count] > 0)
        return YES;

    if ([[_currentGroup invocations] count] > 0)
        return YES;

    return NO;
}

- (void) undoNestedGroup {
    NSUndoGroup *undoGroup;

    if (_currentGroup != nil)
        [NSException raise: NSInternalInconsistencyException
                    format: @"undo called with open nested group"];

    [[NSNotificationCenter defaultCenter]
            postNotificationName: NSUndoManagerCheckpointNotification
                          object: self];

    [[NSNotificationCenter defaultCenter]
            postNotificationName: NSUndoManagerWillUndoChangeNotification
                          object: self];

    _state = NSUndoManagerUndoing;
    undoGroup = [[_undoStack lastObject] retain];
    [_undoStack removeLastObject];
    [self beginUndoGrouping];
    [undoGroup invokeInvocations];
    [self endUndoGrouping];
    [undoGroup release];
    _state = NSUndoManagerNormal;

    [[NSNotificationCenter defaultCenter]
            postNotificationName: NSUndoManagerDidUndoChangeNotification
                          object: self];
}

- (void) undo {
    if ([self groupingLevel] == 1)
        [self endUndoGrouping];

    [self undoNestedGroup];
}

- (BOOL) isUndoing {
    return (_state == NSUndoManagerUndoing);
}

- (BOOL) canRedo {
    [[NSNotificationCenter defaultCenter]
            postNotificationName: NSUndoManagerCheckpointNotification
                          object: self];
    return ([_redoStack count] > 0);
}

- (void) redo {
    NSUndoGroup *undoGroup;

    if (_state == NSUndoManagerUndoing)
        [NSException raise: NSInternalInconsistencyException
                    format: @"redo called while undoing"];

    [[NSNotificationCenter defaultCenter]
            postNotificationName: NSUndoManagerCheckpointNotification
                          object: self];

    [[NSNotificationCenter defaultCenter]
            postNotificationName: NSUndoManagerWillRedoChangeNotification
                          object: self];

    _state = NSUndoManagerRedoing;
    undoGroup = [[_redoStack lastObject] retain];
    [_redoStack removeLastObject];
    [self beginUndoGrouping];
    [undoGroup invokeInvocations];
    [self endUndoGrouping];
    [undoGroup release];
    _state = NSUndoManagerNormal;

    [[NSNotificationCenter defaultCenter]
            postNotificationName: NSUndoManagerDidRedoChangeNotification
                          object: self];
}

- (BOOL) isRedoing {
    return (_state == NSUndoManagerRedoing);
}

// Opens the implicit event group if needed. Returns NO while registration is
// disabled; raises if there's no open group.
- (BOOL) _canRegisterUndoAction {
    if (_disableCount > 0)
        return NO;

    if (_groupsByEvent && _currentGroup == nil) {
        [self _registerPerform];
        [self beginUndoGrouping];
    }

    if (_currentGroup == nil)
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

    [_currentGroup addInvocation: invocation];
    [invocation release];

    if (_state == NSUndoManagerNormal)
        [_redoStack removeAllObjects];
}

- (void) removeAllActions {
    [_undoStack removeAllObjects];
    [_redoStack removeAllObjects];
    _disableCount = 0;
}

- (void) removeAllActionsWithTarget: (id) target {
    NSUndoGroup *undoGroup;
    NSInteger i;

    // Open groups nest: the actions registered before an inner group began stay in its parents.
    for (undoGroup = _currentGroup; undoGroup != nil; undoGroup = [undoGroup parentGroup])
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
    _preparedTarget = [target retain];

    return self;
}

// The manager's own methods have signatures as for any object; the methods of the prepared target
// (the recipient of an invocation recorded by prepareWithInvocationTarget:) are answered for the
// forwarding of the recorded call.
- (NSMethodSignature *) methodSignatureForSelector: (SEL) selector {
    NSMethodSignature *own = [super methodSignatureForSelector: selector];

    return own != nil ? own : [_preparedTarget methodSignatureForSelector: selector];
}

- (void) forwardInvocation: (NSInvocation *) invocation {
    if (_disableCount > 0)
        return;

    if (_preparedTarget == nil)
        [NSException raise: NSInternalInconsistencyException
                    format: @"forwardInvocation called without first preparing "
                            @"a target"];

    if (_groupsByEvent && _currentGroup == nil) {
        [self _registerPerform];
        [self beginUndoGrouping];
    }

    if (_currentGroup == nil)
        [NSException raise: NSInternalInconsistencyException
                    format: @"forwardInvocation called without first opening "
                            @"an undo group"];

    [invocation setTarget: _preparedTarget];
    [_currentGroup addInvocation: invocation];
    [invocation retainArguments];

    if (_state == NSUndoManagerNormal)
        [_redoStack removeAllObjects];

    [_preparedTarget release];
    _preparedTarget = nil;
}

- (void) setActionName: (NSString *) name {
    [_actionName release];
    _actionName = [name retain];
}

- (NSString *) undoActionName {
    if ([self canUndo])
        return _actionName;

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
        return _actionName;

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
    if (_state == NSUndoManagerNormal)
        [_redoStack removeAllObjects];
}

@end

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
    [_currentGroup addInvocation: (NSInvocation *) action];
    [action release];

    if (_state == NSUndoManagerNormal)
        [_redoStack removeAllObjects];
}

@end
