/*
 This file is part of Darling.

 Copyright (C) 2025 Darling Developers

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

#import <Foundation/NSScriptExecutionContext.h>

static void setObject(id *slot, id object)
{
    [object retain];
    [*slot release];
    *slot = object;
}

@implementation NSScriptExecutionContext

+ (NSScriptExecutionContext *)sharedScriptExecutionContext
{
    static NSScriptExecutionContext *shared;
    @synchronized (self) {
        if (shared == nil)
            shared = [[self alloc] init];
    }
    return shared;
}

- (void)dealloc
{
    [_topLevelObject release];
    [_objectBeingTested release];
    [_rangeContainerObject release];
    [super dealloc];
}

// Apple documents NSApp as the usual top-level container. Darling's AppKit does not set it yet, so until it
// does this is nil, and top-level specifiers find nothing, unless the application sets it.
- (id)topLevelObject
{
    return _topLevelObject;
}

- (void)setTopLevelObject:(id)object
{
    setObject(&_topLevelObject, object);
}

- (id)objectBeingTested
{
    return _objectBeingTested;
}

- (void)setObjectBeingTested:(id)object
{
    setObject(&_objectBeingTested, object);
}

- (id)rangeContainerObject
{
    return _rangeContainerObject;
}

- (void)setRangeContainerObject:(id)object
{
    setObject(&_rangeContainerObject, object);
}

@end
