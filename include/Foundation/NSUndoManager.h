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

#import <Foundation/NSObject.h>
#import <Foundation/NSLegacyIvarLayout.h>

@class NSArray, NSMutableArray, NSInvocation;

enum {
    NSUndoCloseGroupingRunLoopOrdering = 350000,
};

FOUNDATION_EXPORT NSString *const NSUndoManagerCheckpointNotification;

FOUNDATION_EXPORT NSString *const NSUndoManagerDidOpenUndoGroupNotification;
FOUNDATION_EXPORT NSString *const NSUndoManagerWillCloseUndoGroupNotification;
FOUNDATION_EXPORT NSString *const NSUndoManagerDidCloseUndoGroupNotification;

FOUNDATION_EXPORT NSString *const NSUndoManagerWillUndoChangeNotification;
FOUNDATION_EXPORT NSString *const NSUndoManagerDidUndoChangeNotification;

FOUNDATION_EXPORT NSString *const NSUndoManagerWillRedoChangeNotification;
FOUNDATION_EXPORT NSString *const NSUndoManagerDidRedoChangeNotification;

@interface NSUndoManager : NSObject {
    NSMutableArray *_undoStack;
    NSMutableArray *_redoStack;
    NS_EXTRA_SLOT_FOR_SUBCLASS(NSUndoManager)
    NS_LEGACY_IVAR_PAD(_NSUndoManagerReserved1, 24)
    NS_EXTRA_IVARS_BEGIN(NSUndoManager)
    BOOL _groupsByEvent;
    NSArray *_modes;
    int _disableCount;
    NSInteger _levelsOfUndo;
    id _currentGroup;
    int _state;
    NSString *_actionName;
    id _preparedTarget;
    BOOL _performRegistered;
    int _running; // inside an undo, a redo or the opening or closing of a group
    id _actionGroup; // the open group of an undo or redo, not retained
    NS_EXTRA_IVARS_END_IN_SUPER(NSUndoManager)
}

@property (copy) NSArray *runLoopModes;
@property NSUInteger levelsOfUndo;
@property BOOL groupsByEvent;


@property (readonly, getter=isUndoRegistrationEnabled) BOOL undoRegistrationEnabled;
- (void) disableUndoRegistration;
- (void) enableUndoRegistration;

- (void) beginUndoGrouping;
- (void) endUndoGrouping;

@property (readonly) NSInteger groupingLevel;

@property (readonly) BOOL canUndo;
- (void) undo;
- (void) undoNestedGroup;
@property (readonly, getter=isUndoing) BOOL undoing;

@property (readonly) BOOL canRedo;
- (void) redo;
@property (readonly, getter=isRedoing) BOOL redoing;

- (void) registerUndoWithTarget: (id) target
                       selector: (SEL) selector
                         object: (id) object;

- (void) removeAllActions;
- (void) removeAllActionsWithTarget: (id) target;

#if __BLOCKS__
- (void) registerUndoWithTarget: (id) target
                        handler: (void (^)(id target)) undoHandler NS_REFINED_FOR_SWIFT;
#endif /* __BLOCKS__ */

- (id) prepareWithInvocationTarget: (id) target;
- (void) forwardInvocation: (NSInvocation *) invocation;

@property (readonly, copy) NSString *undoActionName;
@property (readonly, copy) NSString *undoMenuItemTitle;
- (NSString *) undoMenuTitleForUndoActionName: (NSString *) name;
- (void) setActionName: (NSString *) name;

@property (readonly, copy) NSString *redoActionName;
@property (readonly, copy) NSString *redoMenuItemTitle;
- (NSString *) redoMenuTitleForUndoActionName: (NSString *) name;

- (void) clearRedoStackIfStateIsNormal;
@end

typedef NSString * NSUndoManagerUserInfoKey NS_TYPED_EXTENSIBLE_ENUM;
FOUNDATION_EXPORT NSString * const NSUndoManagerGroupIsDiscardableKey;

NS_ASSUME_NONNULL_BEGIN
@interface NSUndoManager (NSUndoManagerActionState)
@property (readonly) NSUInteger undoCount;
@property (readonly) NSUInteger redoCount;
- (void)setActionIsDiscardable:(BOOL)discardable;
@property (readonly) BOOL undoActionIsDiscardable;
@property (readonly) BOOL redoActionIsDiscardable;
- (void)setActionUserInfoValue:(nullable id)info forKey:(NSUndoManagerUserInfoKey)key;
- (nullable id)undoActionUserInfoValueForKey:(NSUndoManagerUserInfoKey)key;
- (nullable id)redoActionUserInfoValueForKey:(NSUndoManagerUserInfoKey)key;
@end
NS_ASSUME_NONNULL_END
