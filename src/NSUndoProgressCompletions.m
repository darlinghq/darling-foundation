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
            objc_setAssociatedObject(parent, &DarlingUndoDiscardableKey, @NO, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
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

- (void)setActionIsDiscardable:(BOOL)discardable
{
    id group = _currentGroup ?: (_state == DarlingUndoStateUndoing ? [_redoStack lastObject] : [_undoStack lastObject]);
    if (group)
        objc_setAssociatedObject(group, &DarlingUndoDiscardableKey, @(discardable), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

- (BOOL)undoActionIsDiscardable
{
    id group = (_state == DarlingUndoStateUndoing) ? [_undoStack lastObject] : (_currentGroup ?: [_undoStack lastObject]);
    return [objc_getAssociatedObject(group, &DarlingUndoDiscardableKey) boolValue];
}

- (BOOL)redoActionIsDiscardable
{
    id group = (_state == DarlingUndoStateUndoing) ? (_currentGroup ?: [_redoStack lastObject]) : [_redoStack lastObject];
    return [objc_getAssociatedObject(group, &DarlingUndoDiscardableKey) boolValue];
}

- (void)setActionUserInfoValue:(id)value forKey:(NSUndoManagerUserInfoKey)key
{
    if (!key)
        return;
    id group = _currentGroup ?: (_state == DarlingUndoStateUndoing ? [_redoStack lastObject] : [_undoStack lastObject]);
    if (!group)
        return;
    NSMutableDictionary *info = objc_getAssociatedObject(group, &DarlingUndoUserInfoKey);
    if (!info)
    {
        info = [NSMutableDictionary dictionary];
        objc_setAssociatedObject(group, &DarlingUndoUserInfoKey, info, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (value)
        info[key] = value;
    else
        [info removeObjectForKey:key];
}

- (id)undoActionUserInfoValueForKey:(NSUndoManagerUserInfoKey)key
{
    if (!key)
        return nil;
    id group = (_state == DarlingUndoStateUndoing) ? [_undoStack lastObject] : (_currentGroup ?: [_undoStack lastObject]);
    return [(NSDictionary *)objc_getAssociatedObject(group, &DarlingUndoUserInfoKey) objectForKey:key];
}

- (id)redoActionUserInfoValueForKey:(NSUndoManagerUserInfoKey)key
{
    if (!key)
        return nil;
    id group = (_state == DarlingUndoStateUndoing) ? (_currentGroup ?: [_redoStack lastObject]) : [_redoStack lastObject];
    return [(NSDictionary *)objc_getAssociatedObject(group, &DarlingUndoUserInfoKey) objectForKey:key];
}

@end
