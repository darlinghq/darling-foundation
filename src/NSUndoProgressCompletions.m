/*
 This file is part of Darling.

 Copyright (C) 2026 Darling Team

 Darling is free software: you can redistribute it and/or modify
 it under the terms of the GNU General Public License as published by
 the Free Software Foundation, either version 3 of the License, or
 (at your option) any later version.

 Darling is distributed in the hope that it will be useful,
 but WITHOUT ANY WARRANTY; without even the implied warranty of
 MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 GNU General Public License for more details.

 You should have received a copy of the GNU General Public License
 along with Darling.  If not, see <http://www.gnu.org/licenses/>.
*/

// NSUndoManager action state (counts, discardable flag, user info) and NSProgress publishing, from the public headers
// and documentation.

#import <Foundation/Foundation.h>
#import <Foundation/NSLegacyIvarAccess.h>
#import <Foundation/NSUndoGroup.h>
#import <objc/runtime.h>

#pragma mark - NSUndoManager

static char DarlingUndoDiscardableKey, DarlingUndoUserInfoKey;

enum {
    DarlingUndoStateNormal = 0,
    DarlingUndoStateUndoing = 1
};

__attribute__((visibility("hidden")))
BOOL _NSUndoGroupIsDiscardable(id group)
{
    return group ? [objc_getAssociatedObject(group, &DarlingUndoDiscardableKey) boolValue] : NO;
}

__attribute__((visibility("hidden")))
void _NSUndoGroupFoldIntoParent(id child, id parent)
{
    if (!child || !parent)
        return;

    NSNumber *childDisc = objc_getAssociatedObject(child, &DarlingUndoDiscardableKey);
    NSNumber *parentDisc = objc_getAssociatedObject(parent, &DarlingUndoDiscardableKey);
    if ([[(NSUndoGroup *)child invocations] count] > 0)
    {
        if ([[(NSUndoGroup *)parent invocations] count] == 0 && parentDisc == nil)
        {
            if (childDisc != nil)
                objc_setAssociatedObject(parent, &DarlingUndoDiscardableKey, childDisc, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        else if ([parentDisc boolValue] && ![childDisc boolValue])
        {
            objc_setAssociatedObject(parent, &DarlingUndoDiscardableKey, [NSNumber numberWithBool:NO], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
    }

    NSDictionary *childInfo = objc_getAssociatedObject(child, &DarlingUndoUserInfoKey);
    if ([childInfo count] > 0)
    {
        NSMutableDictionary *parentInfo = objc_getAssociatedObject(parent, &DarlingUndoUserInfoKey);
        if (!parentInfo)
        {
            parentInfo = [NSMutableDictionary dictionary];
            objc_setAssociatedObject(parent, &DarlingUndoUserInfoKey, parentInfo, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        [parentInfo addEntriesFromDictionary:childInfo];
    }
}

@implementation NSUndoManager (DarlingPublicCompletions)

- (NSUInteger)undoCount { return [_undoStack count]; }
- (NSUInteger)redoCount { return [_redoStack count]; }

// QUIRK: both setters need an open undo group; macOS 26.7.3 raises NSInternalInconsistencyException without one (black-box
// probe, evidence tier 2; the methods are absent from Mac OS X 10.14.4). Test: tests/nsundo-progress-completions.m
- (void)setActionIsDiscardable:(BOOL)discardable
{
    if (NS_EXTRA(NSUndoManager, self)->_currentGroup == nil)
        [NSException raise:NSInternalInconsistencyException format:@"setActionIsDiscardable:: NSUndoManager %p is in invalid state, must begin a group before setting undo action discardability", self];
    objc_setAssociatedObject(NS_EXTRA(NSUndoManager, self)->_currentGroup, &DarlingUndoDiscardableKey, [NSNumber numberWithBool:discardable], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

- (BOOL)undoActionIsDiscardable
{
    id group = (NS_EXTRA(NSUndoManager, self)->_state == DarlingUndoStateUndoing) ? [_undoStack lastObject] : (NS_EXTRA(NSUndoManager, self)->_currentGroup ?: [_undoStack lastObject]);
    return [objc_getAssociatedObject(group, &DarlingUndoDiscardableKey) boolValue];
}

- (BOOL)redoActionIsDiscardable
{
    id group = (NS_EXTRA(NSUndoManager, self)->_state == DarlingUndoStateUndoing) ? (NS_EXTRA(NSUndoManager, self)->_currentGroup ?: [_redoStack lastObject]) : [_redoStack lastObject];
    return [objc_getAssociatedObject(group, &DarlingUndoDiscardableKey) boolValue];
}

- (void)setActionUserInfoValue:(id)value forKey:(NSUndoManagerUserInfoKey)key
{
    if (NS_EXTRA(NSUndoManager, self)->_currentGroup == nil)
        [NSException raise:NSInternalInconsistencyException format:@"setActionUserInfoValue:forKey:: NSUndoManager %p is in invalid state, must begin a group before setting undo action user info", self];
    if (!key)
        return;
    id group = NS_EXTRA(NSUndoManager, self)->_currentGroup;
    NSMutableDictionary *info = objc_getAssociatedObject(group, &DarlingUndoUserInfoKey);
    if (!info)
    {
        info = [NSMutableDictionary dictionary];
        objc_setAssociatedObject(group, &DarlingUndoUserInfoKey, info, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (value)
        [info setObject:value forKeyedSubscript:key];
    else
        [info removeObjectForKey:key];
}

- (id)undoActionUserInfoValueForKey:(NSUndoManagerUserInfoKey)key
{
    if (!key)
        return nil;
    id group = (NS_EXTRA(NSUndoManager, self)->_state == DarlingUndoStateUndoing) ? [_undoStack lastObject] : (NS_EXTRA(NSUndoManager, self)->_currentGroup ?: [_undoStack lastObject]);
    return [(NSDictionary *)objc_getAssociatedObject(group, &DarlingUndoUserInfoKey) objectForKey:key];
}

- (id)redoActionUserInfoValueForKey:(NSUndoManagerUserInfoKey)key
{
    if (!key)
        return nil;
    id group = (NS_EXTRA(NSUndoManager, self)->_state == DarlingUndoStateUndoing) ? (NS_EXTRA(NSUndoManager, self)->_currentGroup ?: [_redoStack lastObject]) : [_redoStack lastObject];
    return [(NSDictionary *)objc_getAssociatedObject(group, &DarlingUndoUserInfoKey) objectForKey:key];
}

@end

#pragma mark - NSProgress

static NSMutableArray *DarlingPublishedProgress;
static NSMutableArray *DarlingProgressSubscribers;
static NSString * const DarlingDeliveryStackKey = @"DarlingProgressDeliveryStack";

#if __BLOCKS__ /* publishing and subscribing NSProgress are Mac OS X 10.9 */
@interface DarlingWeakPublished : NSObject
{
@public
    id _progress;
    NSValue *_key;
}
@end

@implementation DarlingWeakPublished
- (void)dealloc
{
    objc_storeWeak(&_progress, nil);
    [_key release];
    [super dealloc];
}
@end

@interface DarlingProgressSubscriber : NSObject
{
@public
    NSString *path;
    NSProgressUnpublishingHandler (^handler)(NSProgress *);
    NSMutableDictionary *unpublishHandlers;
}
@end

@implementation DarlingProgressSubscriber
- (void)dealloc
{
    [path release];
    [handler release];
    [unpublishHandlers release];
    [super dealloc];
}
@end

static BOOL DarlingSubscriberMatches(DarlingProgressSubscriber *sub, NSProgress *progress)
{
    NSURL *fileURL = [progress fileURL];
    if (!sub->path || ![fileURL isFileURL])
        return NO;
    NSString *p = [[fileURL URLByStandardizingPath] path];
    if (!p)
        return NO;
    if ([sub->path isEqualToString:@"/"])
        return [p hasPrefix:@"/"];
    return [p isEqualToString:sub->path] || ([p hasPrefix:sub->path] && [p length] > [sub->path length] && [p characterAtIndex:[sub->path length]] == '/');
}

static void DarlingDeliver(DarlingProgressSubscriber *sub, NSProgress *progress, BOOL old)
{
    NSMutableDictionary *tls = [[NSThread currentThread] threadDictionary];
    NSMutableArray *stack = tls[DarlingDeliveryStackKey];
    if (!stack)
    {
        stack = [NSMutableArray array];
        tls[DarlingDeliveryStackKey] = stack;
    }
    NSValue *progressKey = [NSValue valueWithNonretainedObject:progress];
    [stack addObject:[NSArray arrayWithObjects:(id[]){ progressKey, [NSNumber numberWithBool:old] } count:2]];
    NSProgressUnpublishingHandler unpublish = nil;
    @try
    {
        unpublish = sub->handler(progress);
    }
    @finally
    {
        [stack removeLastObject];
    }

    if (unpublish)
    {
        BOOL keep = NO;
        @synchronized([NSProgress class])
        {
            BOOL subLive = [DarlingProgressSubscribers indexOfObjectIdenticalTo:sub] != NSNotFound;
            BOOL pubLive = NO;
            for (DarlingWeakPublished *entry in DarlingPublishedProgress)
            {
                if ([entry->_key isEqual:progressKey])
                {
                    pubLive = YES;
                    break;
                }
            }
            if (subLive && pubLive)
            {
                NSProgressUnpublishingHandler copied = [unpublish copy];
                sub->unpublishHandlers[progressKey] = copied;
                [copied release];
                keep = YES;
            }
        }
        if (!keep)
            unpublish();
    }
}

// QUIRK: publishing is delivered only to subscribers in this process (there is no inter-process progress daemon),
// handlers are invoked synchronously on the calling thread rather than dispatched asynchronously to the main thread so
// callers without a run loop observe them immediately, and the published NSProgress instance itself is delivered with
// isOld scoped to the publishing handler invocation rather than an IPC proxy. Evidence tier: inference.
// Test: tests/nsundo-progress-completions.m
@implementation NSProgress (DarlingPublicCompletions)

- (BOOL)isOld
{
    NSArray *stack = [[NSThread currentThread] threadDictionary][DarlingDeliveryStackKey];
    NSValue *selfKey = [NSValue valueWithNonretainedObject:self];
    for (NSInteger i = (NSInteger)[stack count] - 1; i >= 0; i--)
    {
        NSArray *frame = stack[(NSUInteger)i];
        if ([frame[0] isEqual:selfKey])
            return [frame[1] boolValue];
    }
    return NO;
}

- (void)publish
{
    NSArray *matchingSubs = nil;
    @synchronized([NSProgress class])
    {
        if (!DarlingPublishedProgress)
            DarlingPublishedProgress = [[NSMutableArray alloc] init];
        NSValue *selfKey = [NSValue valueWithNonretainedObject:self];
        for (DarlingWeakPublished *entry in DarlingPublishedProgress)
        {
            if ([entry->_key isEqual:selfKey])
                return;
        }
        DarlingWeakPublished *entry = [[DarlingWeakPublished alloc] init];
        entry->_key = [selfKey retain];
        objc_storeWeak(&entry->_progress, self);
        [DarlingPublishedProgress addObject:entry];
        [entry release];

        NSMutableArray *matches = [NSMutableArray array];
        for (DarlingProgressSubscriber *sub in DarlingProgressSubscribers)
        {
            if (DarlingSubscriberMatches(sub, self))
                [matches addObject:sub];
        }
        matchingSubs = matches;
    }
    for (DarlingProgressSubscriber *sub in matchingSubs)
        DarlingDeliver(sub, self, NO);
}

- (void)unpublish
{
    NSMutableArray *handlers = nil;
    @synchronized([NSProgress class])
    {
        if (!DarlingPublishedProgress)
            return;
        NSValue *selfKey = [NSValue valueWithNonretainedObject:self];
        NSUInteger idx = NSNotFound;
        for (NSUInteger i = 0; i < [DarlingPublishedProgress count]; i++)
        {
            DarlingWeakPublished *entry = DarlingPublishedProgress[i];
            if ([entry->_key isEqual:selfKey])
            {
                idx = i;
                break;
            }
        }
        if (idx == NSNotFound)
            return;
        [DarlingPublishedProgress removeObjectAtIndex:idx];

        handlers = [[NSMutableArray alloc] init];
        for (DarlingProgressSubscriber *sub in DarlingProgressSubscribers)
        {
            NSProgressUnpublishingHandler h = sub->unpublishHandlers[selfKey];
            if (h)
            {
                [handlers addObject:h];
                [sub->unpublishHandlers removeObjectForKey:selfKey];
            }
        }
    }
    for (NSProgressUnpublishingHandler h in handlers)
        h();
    [handlers release];
}

+ (id)addSubscriberForFileURL:(NSURL *)url withPublishingHandler:(NSProgressPublishingHandler)handler
{
    if (!handler)
        return nil;
    DarlingProgressSubscriber *sub = [[[DarlingProgressSubscriber alloc] init] autorelease];
    sub->path = [url isFileURL] ? [[[url URLByStandardizingPath] path] copy] : nil;
    sub->handler = [handler copy];
    sub->unpublishHandlers = [[NSMutableDictionary alloc] init];

    NSMutableArray *matching = [NSMutableArray array];
    @synchronized([NSProgress class])
    {
        if (!DarlingProgressSubscribers)
            DarlingProgressSubscribers = [[NSMutableArray alloc] init];
        [DarlingProgressSubscribers addObject:sub];
        for (DarlingWeakPublished *entry in DarlingPublishedProgress)
        {
            NSProgress *progress = objc_loadWeak(&entry->_progress);
            if (progress && DarlingSubscriberMatches(sub, progress))
                [matching addObject:progress];
        }
    }
    for (NSProgress *progress in matching)
        DarlingDeliver(sub, progress, YES);
    return sub;
}

+ (void)removeSubscriber:(id)subscriber
{
    if (![subscriber isKindOfClass:[DarlingProgressSubscriber class]])
        return;
    NSArray *handlers = nil;
    @synchronized([NSProgress class])
    {
        if ([DarlingProgressSubscribers indexOfObjectIdenticalTo:subscriber] == NSNotFound)
            return;
        DarlingProgressSubscriber *sub = (DarlingProgressSubscriber *)subscriber;
        handlers = [[sub->unpublishHandlers allValues] copy];
        [sub->unpublishHandlers removeAllObjects];
        [DarlingProgressSubscribers removeObjectIdenticalTo:sub];
    }
    for (NSProgressUnpublishingHandler h in handlers)
        h();
    [handlers release];
}

@end
#endif /* __BLOCKS__ */
