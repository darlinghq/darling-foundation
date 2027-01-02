//
//  NSProgress.m
//  Foundation
//
//  Copyright (c) 2014 Apportable. All rights reserved.
//
//  Progress trees, unit-count fractions and current-progress handling are an Objective-C port of
//  swift-corelibs-foundation's Progress.swift and ProgressFraction.swift:
//  Copyright (c) 2014 - 2016 Apple Inc. and the Swift project authors
//  Licensed under Apache License v2.0 with Runtime Library Exception
//  See http://swift.org/LICENSE.txt for license information
//  See http://swift.org/CONTRIBUTORS.txt for the list of Swift project authors
//

#import <Foundation/NSProgress.h>
#import <Foundation/NSLegacyIvarAccess.h>
#import <Foundation/NSException.h>
#import <Foundation/NSSet.h>
#import <Foundation/NSThread.h>
#import <Foundation/NSValue.h>
#import <Foundation/NSKeyValueObserving.h>
#if !DARLING_NO_LIBDISPATCH
#import <dispatch/dispatch.h>
#endif
#import <objc/runtime.h>
#import <math.h>
#import "NSProgressInternal.h"

NSString * const NSProgressEstimatedTimeRemainingKey = @"NSProgressEstimatedTimeRemainingKey";
NSString * const NSProgressThroughputKey = @"NSProgressThroughputKey";
NSString * const NSProgressKindFile = @"NSProgressKindFile";
NSString * const NSProgressFileOperationKindKey = @"NSProgressFileOperationKindKey";
NSString * const NSProgressFileOperationKindDownloading = @"NSProgressFileOperationKindDownloading";
NSString * const NSProgressFileOperationKindDecompressingAfterDownloading = @"NSProgressFileOperationKindDecompressingAfterDownloading";
NSString * const NSProgressFileOperationKindReceiving = @"NSProgressFileOperationKindReceiving";
NSString * const NSProgressFileOperationKindCopying = @"NSProgressFileOperationKindCopying";
NSString * const NSProgressFileURLKey = @"NSProgressFileURLKey";
NSString * const NSProgressFileTotalCountKey = @"NSProgressFileTotalCountKey";
NSString * const NSProgressFileCompletedCountKey = @"NSProgressFileCompletedCountKey";
NSString * const NSProgressFileAnimationImageKey = @"NSProgressFlyToImageKey";
NSString * const NSProgressFileAnimationImageOriginalRectKey = @"NSProgressFileAnimationImageOriginalRectKey";
NSString * const NSProgressFileIconKey = @"NSProgressFileIconKey";

static NSProgressFraction fraction(int64_t completed, int64_t total)
{
    return (NSProgressFraction){ completed, total, NO };
}

static BOOL fractionIsIndeterminate(NSProgressFraction f)
{
    return f.completed < 0 || f.total < 0 || (f.completed == 0 && f.total == 0);
}

static BOOL fractionIsFinished(NSProgressFraction f)
{
    return (f.completed >= f.total && f.completed > 0 && f.total > 0) || (f.completed > 0 && f.total == 0);
}

static double fractionValue(NSProgressFraction f)
{
    if (fractionIsIndeterminate(f)) {
        return 0.0;
    }
    if (f.total == 0) {
        return 1.0;
    }
    return (double)f.completed / (double)f.total;
}

// Once exact arithmetic overflows, the fraction is approximated in 1/131072ths.
static NSProgressFraction fractionFromDouble(double value)
{
    const int64_t denominator = 131072;
    double scaled = value * (double)denominator;
    int64_t num;
    if (isnan(scaled)) {
        num = 0;
    } else if (scaled >= 9223372036854775808.0) {
        num = INT64_MAX;
    } else if (scaled <= -9223372036854775808.0) {
        num = INT64_MIN;
    } else {
        num = (int64_t)scaled;
    }
    return (NSProgressFraction){ num, denominator, YES };
}

static uint64_t greatestCommonDivisor(int64_t a, int64_t b)
{
    uint64_t ua = (a < 0) ? (0ULL - (uint64_t)a) : (uint64_t)a;
    uint64_t ub = (b < 0) ? (0ULL - (uint64_t)b) : (uint64_t)b;
    while (ub != 0) {
        uint64_t tmp = ub;
        ub = ua % ub;
        ua = tmp;
    }
    return ua ? ua : 1ULL;
}

static NSProgressFraction fractionSimplified(NSProgressFraction f)
{
    if (f.total == 0) {
        return f;
    }
    uint64_t gcd = greatestCommonDivisor(f.completed, f.total);
    if (gcd > (uint64_t)INT64_MAX) {
        return fraction(f.completed == 0 ? 0 : -1, -1);
    }
    return fraction(f.completed / (int64_t)gcd, f.total / (int64_t)gcd);
}

// A zero-total fraction is weightless: adding or subtracting it leaves the other operand unchanged.
static NSProgressFraction fractionAddOrSubtract(NSProgressFraction lhs, NSProgressFraction rhs, BOOL subtract)
{
    if (lhs.total == 0) {
        return rhs;
    }
    if (rhs.total == 0) {
        return lhs;
    }

    double approximate = subtract ? fractionValue(lhs) - fractionValue(rhs) : fractionValue(lhs) + fractionValue(rhs);
    if (lhs.overflowed || rhs.overflowed) {
        return fractionFromDouble(approximate);
    }

    for (int attempt = 0; attempt < 2; attempt++) {
        NSProgressFraction l = attempt ? fractionSimplified(lhs) : lhs;
        NSProgressFraction r = attempt ? fractionSimplified(rhs) : rhs;
        uint64_t g = greatestCommonDivisor(l.total, r.total);
        if (g > (uint64_t)INT64_MAX) {
            continue;
        }
        int64_t lcm, left, right, result;
        if (__builtin_mul_overflow(l.total / (int64_t)g, r.total, &lcm) ||
            __builtin_mul_overflow(l.completed, lcm / l.total, &left) ||
            __builtin_mul_overflow(r.completed, lcm / r.total, &right)) {
            continue;
        }
        if (subtract ? __builtin_sub_overflow(left, right, &result) : __builtin_add_overflow(left, right, &result)) {
            continue;
        }
        return fraction(result, lcm);
    }
    return fractionFromDouble(approximate);
}

static NSProgressFraction fractionMultiply(NSProgressFraction lhs, NSProgressFraction rhs)
{
    if (!lhs.overflowed && !rhs.overflowed) {
        for (int attempt = 0; attempt < 2; attempt++) {
            NSProgressFraction l = attempt ? fractionSimplified(lhs) : lhs;
            NSProgressFraction r = attempt ? fractionSimplified(rhs) : rhs;
            int64_t completed, total;
            if (!__builtin_mul_overflow(l.completed, r.completed, &completed) &&
                !__builtin_mul_overflow(l.total, r.total, &total)) {
                return fraction(completed, total);
            }
        }
    }
    return fractionFromDouble(fractionValue(lhs) * fractionValue(rhs));
}

// Zero-total fractions are never equal, so a child's first report always reaches its parent.
static BOOL fractionEqual(NSProgressFraction lhs, NSProgressFraction rhs)
{
    if (lhs.total == 0 || rhs.total == 0) {
        return NO;
    }
    if (lhs.total == rhs.total) {
        return lhs.completed == rhs.completed;
    }
    if (lhs.completed == 0 && rhs.completed == 0) {
        return YES;
    }
    if (lhs.completed == lhs.total && rhs.completed == rhs.total) {
        return YES;
    }
    if ((lhs.completed == 0) != (rhs.completed == 0)) {
        return NO;
    }
    for (int attempt = 0; attempt < 2; attempt++) {
        NSProgressFraction l = attempt ? fractionSimplified(lhs) : lhs;
        NSProgressFraction r = attempt ? fractionSimplified(rhs) : rhs;
        int64_t left, right;
        if (!__builtin_mul_overflow(l.completed, r.total, &left) && !__builtin_mul_overflow(l.total, r.completed, &right)) {
            return left == right;
        }
    }
    return fractionValue(lhs) == fractionValue(rhs);
}

static NSString * const NSProgressCurrentKey = @"NSProgressCurrentKey";

// One entry of the per-thread stack that becomeCurrentWithPendingUnitCount: pushes.
@interface _NSProgressCurrentEntry : NSObject {
@public
    NSProgress *_progress;
    _NSProgressCurrentEntry *_next;
    int64_t _pendingUnitCount;
    BOOL _childAttached;
}
@end

@implementation _NSProgressCurrentEntry

- (void)dealloc
{
    [_progress release];
    [_next release];
    [super dealloc];
}

@end

static _NSProgressCurrentEntry *currentEntry(void)
{
    return [[[NSThread currentThread] threadDictionary] objectForKey: NSProgressCurrentKey];
}

// A single recursive lock for every progress object: updates travel up the tree while cancellation
// travels down, so per-object locks would deadlock. It is never held while an observer or a handler
// runs, because that may wait for another thread that uses a progress of the same tree.
static NSObject *progressTreeLock;

// What can happen to the units of a progress
typedef enum {
    NSProgressSetsCompletedUnits,
    NSProgressAddsCompletedUnits,
    NSProgressSetsTotalUnits,
    NSProgressChildChanges
} NSProgressChangeKind;

typedef struct {
    NSProgressChangeKind kind;
    int64_t unitCount; // for a child, the units of ours that it stands for
    NSProgress *child;
    NSProgressFraction previous, next; // the overall fraction of the child
} NSProgressChange;

typedef struct {
    NSProgressFraction selfFraction, childFraction;
    BOOL childLeaves;
} NSProgressState;

typedef struct {
    BOOL completedUnitCount, totalUnitCount, finished, indeterminate;
} NSProgressChangedKeys;

static NSProgressFraction overallFraction(NSProgressState state)
{
    return fractionAddOrSubtract(state.selfFraction, state.childFraction, NO);
}

static NSProgressChangedKeys changedKeys(NSProgressState before, NSProgressState after)
{
    return (NSProgressChangedKeys){
        before.selfFraction.completed != after.selfFraction.completed,
        before.selfFraction.total != after.selfFraction.total,
        fractionIsFinished(before.selfFraction) != fractionIsFinished(after.selfFraction),
        fractionIsIndeterminate(before.selfFraction) != fractionIsIndeterminate(after.selfFraction)
    };
}

@interface NSProgress ()
- (NSProgressState)_state;
- (BOOL)_getState: (NSProgressState *)state after: (const NSProgressChange *)change;
- (NSProgress *)_apply: (const NSProgressChange *)change upward: (NSProgressChange *)upward;
- (void)_applyAndTellParents: (NSProgressChange)change;
- (void)_setPaused: (BOOL)paused withParent: (NSProgress *)parent;
@end

@implementation NSProgress

NS_EXTRA_SYNTHESIZE_COPY(NSProgress, kind, _kind, NSProgressKind, kind, setKind:)

+ (void)initialize
{
    if (self == [NSProgress class]) {
        progressTreeLock = [NSObject new];
    }
}

+ (BOOL)automaticallyNotifiesObserversForKey: (NSString *)key
{
    if ([key isEqualToString: @"completedUnitCount"] || [key isEqualToString: @"totalUnitCount"]) {
        return NO;
    }
    return [super automaticallyNotifiesObserversForKey: key];
}

+ (NSSet *)keyPathsForValuesAffectingLocalizedDescription
{
    return [NSSet setWithObject: @"fractionCompleted"];
}

+ (NSSet *)keyPathsForValuesAffectingLocalizedAdditionalDescription
{
    return [NSSet setWithObjects: @"completedUnitCount", @"totalUnitCount", nil];
}

+ (NSProgress *)currentProgress
{
    _NSProgressCurrentEntry *entry = currentEntry();
    return entry ? entry->_progress : nil;
}

+ (NSProgress *)progressWithTotalUnitCount: (int64_t)unitCount
{
    NSProgress *progress = [[[self alloc] initWithParent: [NSProgress currentProgress] userInfo: nil] autorelease];
    progress.totalUnitCount = unitCount;
    return progress;
}

+ (NSProgress *)discreteProgressWithTotalUnitCount: (int64_t)unitCount
{
    NSProgress *progress = [[[self alloc] initWithParent: nil userInfo: nil] autorelease];
    progress.totalUnitCount = unitCount;
    return progress;
}

+ (NSProgress *)progressWithTotalUnitCount: (int64_t)unitCount parent: (NSProgress *)parent pendingUnitCount: (int64_t)portionOfParentTotalUnitCount
{
    NSProgress *progress = [self discreteProgressWithTotalUnitCount: unitCount];
    [parent addChild: progress withPendingUnitCount: portionOfParentTotalUnitCount];
    return progress;
}

- (instancetype)init
{
    return [self initWithParent: nil userInfo: nil];
}

- (instancetype)initWithParent: (NSProgress *)parent userInfo: (NSDictionary *)userInfo
{
    self = [super init];
    if (!self) {
        return nil;
    }

    NS_EXTRA(NSProgress, self)->_children = [NSMutableSet new];
    NS_EXTRA(NSProgress, self)->_selfFraction = fraction(0, 0);
    // The child fraction's units are irrelevant as long as the total is non-zero.
    NS_EXTRA(NSProgress, self)->_childFraction = fraction(0, 1);
    NS_EXTRA(NSProgress, self)->_userInfo = userInfo ? [userInfo mutableCopy] : [NSMutableDictionary new];

    if (parent) {
        _NSProgressCurrentEntry *entry = currentEntry();
        if (!entry || entry->_progress != parent) {
            [self release];
            [NSException raise: NSInvalidArgumentException format: @"The parent of an NSProgress must be the current progress"];
        }
        // Only the first progress created while the parent is current becomes its implicit child.
        if (!entry->_childAttached) {
            entry->_childAttached = YES;
            [parent addChild: self withPendingUnitCount: entry->_pendingUnitCount];
        }
    }
    return self;
}

- (void)dealloc
{
#if __BLOCKS__
    [self unpublish];
#endif /* __BLOCKS__ */
    if (NS_EXTRA_ALLOCATED(NSProgress, self)) {
        objc_storeWeak((id *)&NS_EXTRA(NSProgress, self)->_parent, nil);
        [NS_EXTRA(NSProgress, self)->_children release];
        [NS_EXTRA(NSProgress, self)->_userInfo release];
        [NS_EXTRA(NSProgress, self)->_kind release];
        [NS_EXTRA(NSProgress, self)->_localizedDescription release];
        [NS_EXTRA(NSProgress, self)->_localizedAdditionalDescription release];
#if __BLOCKS__
        [NS_EXTRA(NSProgress, self)->_cancellationHandler release];
        [NS_EXTRA(NSProgress, self)->_pausingHandler release];
        [NS_EXTRA(NSProgress, self)->_resumingHandler release];
#endif /* __BLOCKS__ */
        NS_EXTRA_FREE(NSProgress, self);
    }
    [super dealloc];
}

- (void)becomeCurrentWithPendingUnitCount: (int64_t)unitCount
{
    NSMutableDictionary *threadDictionary = [[NSThread currentThread] threadDictionary];
    _NSProgressCurrentEntry *previous = [threadDictionary objectForKey: NSProgressCurrentKey];
    if (previous && previous->_progress == self) {
        [NSException raise: NSInternalInconsistencyException format: @"This NSProgress is already current on this thread"];
    }

    _NSProgressCurrentEntry *entry = [_NSProgressCurrentEntry new];
    entry->_progress = [self retain];
    entry->_next = [previous retain];
    entry->_pendingUnitCount = unitCount;
    [threadDictionary setObject: entry forKey: NSProgressCurrentKey];
    [entry release];
}

- (void)resignCurrent
{
    NSMutableDictionary *threadDictionary = [[NSThread currentThread] threadDictionary];
    _NSProgressCurrentEntry *entry = [threadDictionary objectForKey: NSProgressCurrentKey];
    if (!entry || entry->_progress != self) {
        [NSException raise: NSInternalInconsistencyException format: @"This NSProgress is not the current progress on this thread"];
    }

    if (!entry->_childAttached) {
        [self _addCompletedUnitCount: entry->_pendingUnitCount];
    }

    if (entry->_next) {
        [threadDictionary setObject: entry->_next forKey: NSProgressCurrentKey];
    } else {
        [threadDictionary removeObjectForKey: NSProgressCurrentKey];
    }
}

- (void)addChild: (NSProgress *)child withPendingUnitCount: (int64_t)unitCount
{
    if (child == nil) {
        [NSException raise: NSInvalidArgumentException format: @"child NSProgress cannot be nil"];
    }
    BOOL cancelled, paused;
    // The child's previous state is "no contribution" (0/0).
    NSProgressChange change = { NSProgressChildChanges, unitCount, child, fraction(0, 0), fraction(0, 0) };
    @synchronized (progressTreeLock) {
        if (objc_loadWeak((id *)&NS_EXTRA(NSProgress, child)->_parent) != nil) {
            [NSException raise: NSInvalidArgumentException format: @"The NSProgress is already the child of another progress"];
        }
        for (NSProgress *ancestor = self; ancestor != nil; ancestor = objc_loadWeak((id *)&NS_EXTRA(NSProgress, ancestor)->_parent)) {
            if (ancestor == child) {
                return;
            }
        }

        [NS_EXTRA(NSProgress, self)->_children addObject: child];
        objc_storeWeak((id *)&NS_EXTRA(NSProgress, child)->_parent, self);
        NS_EXTRA(NSProgress, child)->_portionOfParent = unitCount;
        change.next = overallFraction([child _state]);
        cancelled = NS_EXTRA(NSProgress, self)->_cancelled;
        paused = NS_EXTRA(NSProgress, self)->_paused;
    }
    [self _applyAndTellParents: change];

    if (cancelled) {
        [child cancel];
    }
    if (paused) {
        [child _setPaused: YES withParent: self];
    }
}

// The methods that read or write a state are called with the lock held.
- (NSProgressState)_state
{
    return (NSProgressState){ NS_EXTRA(NSProgress, self)->_selfFraction, NS_EXTRA(NSProgress, self)->_childFraction, NO };
}

// The state that a change leads to. NO means that nothing changes.
//
// Several threads may bring their changes to a parent in another order than they made them. The result is the same:
// every change takes away what the child contributed before it and adds what it contributes after it.
- (BOOL)_getState: (NSProgressState *)state after: (const NSProgressChange *)change
{
    *state = [self _state];
    NSProgressFraction *own = &state->selfFraction;

    if (change->kind == NSProgressSetsTotalUnits) {
        if (own->total == change->unitCount) {
            return NO;
        }
        // Children's shares are measured against our total, so rescale them to the new one.
        if (own->total > 0 && change->unitCount > 0) {
            state->childFraction = fractionMultiply(state->childFraction, fraction(own->total, change->unitCount));
        }
        own->total = change->unitCount;
        return YES;
    }
    if (change->kind != NSProgressChildChanges) {
        int64_t completed = own->completed;
        own->completed = change->unitCount;
        if (change->kind == NSProgressAddsCompletedUnits) {
            own->completed += completed;
        }
        return own->completed != completed;
    }

    NSProgressFraction previous = change->previous, next = change->next;
    BOOL departed = ![NS_EXTRA(NSProgress, self)->_children containsObject: change->child];
    if (departed) {
        // Its full share is in our completed units already, so only a shortfall counts.
        // GUESS: while indeterminate the child counts for nothing.
        previous = fractionIsFinished(previous) ? fraction(1, 1) : previous;
        next = fractionIsFinished(next) ? fraction(1, 1) : next;
        if (fractionEqual(previous, next)) {
            return NO;
        }
    }
    BOOL hadShare = !fractionIsIndeterminate(previous), hasShare = !fractionIsIndeterminate(next);
    if ((!hadShare || previous.completed == 0) && (!hasShare || next.completed == 0)) {
        return NO;
    }

    // Replace the child's previous contribution with its new one; indeterminate states count as zero.
    NSProgressFraction multiple = fraction(change->unitCount, own->total);
    if (hadShare) {
        state->childFraction = fractionAddOrSubtract(state->childFraction, fractionMultiply(previous, multiple), YES);
    }
    if (hasShare) {
        state->childFraction = fractionAddOrSubtract(state->childFraction, fractionMultiply(next, multiple), NO);
    }
    if (!departed && fractionIsFinished(next)) {
        state->childLeaves = YES;
        if (change->unitCount != 0) {
            // A finished child's share moves from the child fraction into our own completed units.
            own->completed += change->unitCount;
            state->childFraction = fractionAddOrSubtract(state->childFraction, fractionMultiply(multiple, next), YES);
        }
    }
    return YES;
}

// Applies the change to this progress alone and notifies its observers. Returns the parent if that has to change as
// well, retained, and fills in the change for it.
- (NSProgress *)_apply: (const NSProgressChange *)change upward: (NSProgressChange *)upward
{
    NSProgressState before, after;
    NSProgressChangedKeys announced, changed = { NO, NO, NO, NO };
    NSProgress *parent = nil;
    BOOL changes;

    @synchronized (progressTreeLock) {
        changes = [self _getState: &after after: change];
        announced = changedKeys([self _state], after);
    }
    if (!changes) {
        return nil;
    }

    if (announced.indeterminate)
        [self willChangeValueForKey: @"indeterminate"];
    [self willChangeValueForKey: @"fractionCompleted"];
    if (announced.totalUnitCount)
        [self willChangeValueForKey: @"totalUnitCount"];
    if (announced.completedUnitCount)
        [self willChangeValueForKey: @"completedUnitCount"];
    if (announced.finished)
        [self willChangeValueForKey: @"finished"];

    @synchronized (progressTreeLock) {
        // Another thread may have changed the state meanwhile.
        before = [self _state];
        if ([self _getState: &after after: change]) {
            changed = changedKeys(before, after);
            NS_EXTRA(NSProgress, self)->_selfFraction = after.selfFraction;
            NS_EXTRA(NSProgress, self)->_childFraction = after.childFraction;
            if (after.childLeaves) {
                [NS_EXTRA(NSProgress, self)->_children removeObject: change->child];
            }
            upward->kind = NSProgressChildChanges;
            upward->unitCount = NS_EXTRA(NSProgress, self)->_portionOfParent;
            upward->child = self;
            upward->previous = overallFraction(before);
            upward->next = overallFraction(after);
            if (!fractionEqual(upward->previous, upward->next)) {
                parent = [objc_loadWeak((id *)&NS_EXTRA(NSProgress, self)->_parent) retain];
            }
        }
    }

    if (announced.finished)
        [self didChangeValueForKey: @"finished"];
    if (announced.completedUnitCount)
        [self didChangeValueForKey: @"completedUnitCount"];
    if (announced.totalUnitCount)
        [self didChangeValueForKey: @"totalUnitCount"];
    [self didChangeValueForKey: @"fractionCompleted"];
    if (announced.indeterminate)
        [self didChangeValueForKey: @"indeterminate"];

    // Together with a change of another thread, a count can finish the progress that would not have done so alone.
    if (changed.finished && !announced.finished) {
        [self willChangeValueForKey: @"finished"];
        [self didChangeValueForKey: @"finished"];
    }
    if (changed.indeterminate && !announced.indeterminate) {
        [self willChangeValueForKey: @"indeterminate"];
        [self didChangeValueForKey: @"indeterminate"];
    }
    return parent;
}

// QUIRK: each progress has told its observers before the one above it changes, so an observer of a child still sees the
// old state of the parent. Not documented. Evidence: black-box observation on macOS 10.14.4, 26.7.3 and 27.3 (tier 2).
// Test: tests/nsprogress-tree-notifications.m
- (void)_applyAndTellParents: (NSProgressChange)change
{
    NSProgress *progress = [self retain];
    while (progress != nil) {
        NSProgressChange upward;
        NSProgress *parent = [progress _apply: &change upward: &upward];
        // The change for the parent refers to this progress, and the change just made to the one below.
        if (change.child != nil && progress != self) {
            [change.child release];
        }
        if (parent == nil) {
            [progress release];
        }
        change = upward;
        progress = parent;
    }
}

- (void)_addCompletedUnitCount: (int64_t)unitCount
{
    NSProgressChange change = { NSProgressAddsCompletedUnits, unitCount };
    [self _applyAndTellParents: change];
}

- (int64_t)totalUnitCount
{
    @synchronized (progressTreeLock) {
        return NS_EXTRA(NSProgress, self)->_selfFraction.total;
    }
}

- (void)setTotalUnitCount: (int64_t)unitCount
{
    NSProgressChange change = { NSProgressSetsTotalUnits, unitCount };
    [self _applyAndTellParents: change];
}

- (int64_t)completedUnitCount
{
    @synchronized (progressTreeLock) {
        return NS_EXTRA(NSProgress, self)->_selfFraction.completed;
    }
}

- (void)setCompletedUnitCount: (int64_t)unitCount
{
    NSProgressChange change = { NSProgressSetsCompletedUnits, unitCount };
    [self _applyAndTellParents: change];
}

- (double)fractionCompleted
{
    @synchronized (progressTreeLock) {
        // With no total of our own, children do not count.
        if (NS_EXTRA(NSProgress, self)->_selfFraction.total <= 0) {
            return fractionValue(NS_EXTRA(NSProgress, self)->_selfFraction);
        }
        return fractionValue(overallFraction([self _state]));
    }
}

- (BOOL)isIndeterminate
{
    @synchronized (progressTreeLock) {
        return fractionIsIndeterminate(NS_EXTRA(NSProgress, self)->_selfFraction);
    }
}

- (BOOL)isFinished
{
    @synchronized (progressTreeLock) {
        return fractionIsFinished(NS_EXTRA(NSProgress, self)->_selfFraction);
    }
}

- (NSString *)localizedDescription
{
    @synchronized (progressTreeLock) {
        if (NS_EXTRA(NSProgress, self)->_localizedDescription) {
            return [[NS_EXTRA(NSProgress, self)->_localizedDescription retain] autorelease];
        }
        if (fractionIsIndeterminate(NS_EXTRA(NSProgress, self)->_selfFraction)) {
            return @"";
        }
        return [NSString stringWithFormat: @"%ld%% completed", lround(self.fractionCompleted * 100.0)];
    }
}

- (void)setLocalizedDescription: (NSString *)description
{
    @synchronized (progressTreeLock) {
        NSString *old = NS_EXTRA(NSProgress, self)->_localizedDescription;
        NS_EXTRA(NSProgress, self)->_localizedDescription = [description copy];
        [old release];
    }
}

- (NSString *)localizedAdditionalDescription
{
    @synchronized (progressTreeLock) {
        if (NS_EXTRA(NSProgress, self)->_localizedAdditionalDescription) {
            return [[NS_EXTRA(NSProgress, self)->_localizedAdditionalDescription retain] autorelease];
        }
        if (fractionIsIndeterminate(NS_EXTRA(NSProgress, self)->_selfFraction)) {
            return @"";
        }
        return [NSString stringWithFormat: @"%lld of %lld", (long long)NS_EXTRA(NSProgress, self)->_selfFraction.completed, (long long)NS_EXTRA(NSProgress, self)->_selfFraction.total];
    }
}

- (void)setLocalizedAdditionalDescription: (NSString *)description
{
    @synchronized (progressTreeLock) {
        NSString *old = NS_EXTRA(NSProgress, self)->_localizedAdditionalDescription;
        NS_EXTRA(NSProgress, self)->_localizedAdditionalDescription = [description copy];
        [old release];
    }
}

- (BOOL)isCancellable
{
    @synchronized (progressTreeLock) {
        return NS_EXTRA(NSProgress, self)->_cancellable;
    }
}

- (void)setCancellable: (BOOL)cancellable
{
    @synchronized (progressTreeLock) {
        NS_EXTRA(NSProgress, self)->_cancellable = cancellable;
    }
}

- (BOOL)isPausable
{
    @synchronized (progressTreeLock) {
        return NS_EXTRA(NSProgress, self)->_pausable;
    }
}

- (void)setPausable: (BOOL)pausable
{
    @synchronized (progressTreeLock) {
        NS_EXTRA(NSProgress, self)->_pausable = pausable;
    }
}

- (BOOL)isCancelled
{
    @synchronized (progressTreeLock) {
        return NS_EXTRA(NSProgress, self)->_cancelled;
    }
}

- (BOOL)isPaused
{
    @synchronized (progressTreeLock) {
        return NS_EXTRA(NSProgress, self)->_paused;
    }
}

#if __BLOCKS__
static void runHandler(void (^handler)(void))
{
    if (handler) {
        dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), handler);
    }
}
#endif /* __BLOCKS__ */

#if __BLOCKS__
- (void (^)(void))cancellationHandler
{
    @synchronized (progressTreeLock) {
        return [[NS_EXTRA(NSProgress, self)->_cancellationHandler retain] autorelease];
    }
}
#endif /* __BLOCKS__ */

#if __BLOCKS__
- (void)setCancellationHandler: (void (^)(void))handler
{
    void (^old)(void) = nil;
    BOOL late;
    @synchronized (progressTreeLock) {
        void (^copied)(void) = [handler copy];
        old = NS_EXTRA(NSProgress, self)->_cancellationHandler;
        NS_EXTRA(NSProgress, self)->_cancellationHandler = copied;
        // A handler set after cancellation still runs.
        late = NS_EXTRA(NSProgress, self)->_cancelled;
    }
    [old release];
    if (late) {
        runHandler(handler);
    }
}
#endif /* __BLOCKS__ */

#if __BLOCKS__
- (void (^)(void))pausingHandler
{
    @synchronized (progressTreeLock) {
        return [[NS_EXTRA(NSProgress, self)->_pausingHandler retain] autorelease];
    }
}
#endif /* __BLOCKS__ */

#if __BLOCKS__
- (void)setPausingHandler: (void (^)(void))handler
{
    void (^old)(void) = nil;
    BOOL late;
    @synchronized (progressTreeLock) {
        void (^copied)(void) = [handler copy];
        old = NS_EXTRA(NSProgress, self)->_pausingHandler;
        NS_EXTRA(NSProgress, self)->_pausingHandler = copied;
        late = NS_EXTRA(NSProgress, self)->_paused;
    }
    [old release];
    if (late) {
        runHandler(handler);
    }
}
#endif /* __BLOCKS__ */

#if __BLOCKS__
- (void (^)(void))resumingHandler
{
    @synchronized (progressTreeLock) {
        return [[NS_EXTRA(NSProgress, self)->_resumingHandler retain] autorelease];
    }
}
#endif /* __BLOCKS__ */

#if __BLOCKS__
- (void)setResumingHandler: (void (^)(void))handler
{
    void (^old)(void) = nil;
    @synchronized (progressTreeLock) {
        void (^copied)(void) = [handler copy];
        old = NS_EXTRA(NSProgress, self)->_resumingHandler;
        NS_EXTRA(NSProgress, self)->_resumingHandler = copied;
    }
    [old release];
}
#endif /* __BLOCKS__ */

- (void)cancel
{
    NSArray *children = nil;
#if __BLOCKS__
    void (^handler)(void) = nil;
#endif /* __BLOCKS__ */

    if ([self isCancelled]) {
        return;
    }
    [self willChangeValueForKey: @"cancelled"];
    @synchronized (progressTreeLock) {
        // Only the first of several threads goes on to the handler and the children.
        if (!NS_EXTRA(NSProgress, self)->_cancelled) {
            NS_EXTRA(NSProgress, self)->_cancelled = YES;
            children = [[NS_EXTRA(NSProgress, self)->_children allObjects] retain];
#if __BLOCKS__
            handler = [NS_EXTRA(NSProgress, self)->_cancellationHandler retain];
#endif /* __BLOCKS__ */
        }
    }
    [self didChangeValueForKey: @"cancelled"];
#if __BLOCKS__
    runHandler(handler);
    [handler release];
#endif /* __BLOCKS__ */
    for (NSProgress *child in children) {
        [child cancel];
    }
    [children release];
}

- (void)pause
{
    [self _setPaused: YES withParent: nil];
}

- (void)resume
{
    [self _setPaused: NO withParent: nil];
}

// With a parent this does nothing unless the parent is in the same state. So when one thread pauses a tree while another
// one resumes it, the children end like the parent.
- (void)_setPaused: (BOOL)paused withParent: (NSProgress *)parent
{
    NSArray *children = nil;
#if __BLOCKS__
    void (^handler)(void) = nil;
#endif /* __BLOCKS__ */

    if ([self isPaused] == paused) {
        return;
    }
    [self willChangeValueForKey: @"paused"];
    @synchronized (progressTreeLock) {
        if (NS_EXTRA(NSProgress, self)->_paused != paused &&
            (parent == nil || NS_EXTRA(NSProgress, parent)->_paused == paused)) {
            NS_EXTRA(NSProgress, self)->_paused = paused;
            children = [[NS_EXTRA(NSProgress, self)->_children allObjects] retain];
#if __BLOCKS__
            handler = [(paused ? NS_EXTRA(NSProgress, self)->_pausingHandler : NS_EXTRA(NSProgress, self)->_resumingHandler) retain];
#endif /* __BLOCKS__ */
        }
    }
    [self didChangeValueForKey: @"paused"];
#if __BLOCKS__
    runHandler(handler);
    [handler release];
#endif /* __BLOCKS__ */
    for (NSProgress *child in children) {
        [child _setPaused: paused withParent: self];
    }
    [children release];
}

- (NSDictionary *)userInfo
{
    @synchronized (progressTreeLock) {
        return [[NS_EXTRA(NSProgress, self)->_userInfo copy] autorelease];
    }
}

- (void)setUserInfoObject: (id)object forKey: (NSProgressUserInfoKey)key
{
    [self willChangeValueForKey: @"userInfo"];
    @synchronized (progressTreeLock) {
        if (object) {
            [NS_EXTRA(NSProgress, self)->_userInfo setObject: object forKey: key];
        } else {
            [NS_EXTRA(NSProgress, self)->_userInfo removeObjectForKey: key];
        }
    }
    [self didChangeValueForKey: @"userInfo"];
}

- (NSNumber *)estimatedTimeRemaining
{
    return [[self userInfo] objectForKey: NSProgressEstimatedTimeRemainingKey];
}

- (void)setEstimatedTimeRemaining: (NSNumber *)value
{
    [self setUserInfoObject: value forKey: NSProgressEstimatedTimeRemainingKey];
}

- (NSNumber *)fileTotalCount
{
    return [[self userInfo] objectForKey: NSProgressFileTotalCountKey];
}

- (void)setFileTotalCount: (NSNumber *)value
{
    [self setUserInfoObject: value forKey: NSProgressFileTotalCountKey];
}

- (NSNumber *)fileCompletedCount
{
    return [[self userInfo] objectForKey: NSProgressFileCompletedCountKey];
}

- (void)setFileCompletedCount: (NSNumber *)value
{
    [self setUserInfoObject: value forKey: NSProgressFileCompletedCountKey];
}

- (NSProgressFileOperationKind)fileOperationKind
{
    return [[self userInfo] objectForKey: NSProgressFileOperationKindKey];
}

- (void)setFileOperationKind: (NSProgressFileOperationKind)value
{
    [self setUserInfoObject: value forKey: NSProgressFileOperationKindKey];
}

- (NSURL *)fileURL
{
    return [[self userInfo] objectForKey: NSProgressFileURLKey];
}

- (void)setFileURL: (NSURL *)value
{
    [self setUserInfoObject: value forKey: NSProgressFileURLKey];
}

#if __BLOCKS__
- (void)performAsCurrentWithPendingUnitCount: (int64_t)unitCount usingBlock: (void (^)(void))work
{
    [self becomeCurrentWithPendingUnitCount: unitCount];
    // QUIRK: if the block raises, the progress is not resigned; it stays current.
    // Evidence: black-box observation on macOS 26.7.3 (tier 2).
    // Test: tests/nsprogress-file-counts.m (raising block leaves progress current)
    work();
    [self resignCurrent];
}
#endif /* __BLOCKS__ */

- (NSNumber *)throughput
{
    return [[self userInfo] objectForKey: NSProgressThroughputKey];
}

- (void)setThroughput: (NSNumber *)value
{
    [self setUserInfoObject: value forKey: NSProgressThroughputKey];
}

@end

@implementation _NSProgressWithRemoteParent

@synthesize sequence = _sequence;
@synthesize parentConnection = _parentConnection;

- (void)dealloc
{
    [_parentConnection release];
    [super dealloc];
}

@end

@implementation NSProgress (NSProgressUpdateOverXPC)

- (void)_receiveProgressMessage: (xpc_object_t)message forSequence: (NSUInteger)sequence
{

}

@end
