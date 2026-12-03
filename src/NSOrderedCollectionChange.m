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

// NSOrderedCollectionChange, from the public header and documentation.

#import <Foundation/NSOrderedCollectionChange.h>
#import <Foundation/NSException.h>
#import <Foundation/NSString.h>

@implementation NSOrderedCollectionChange

@synthesize object = _object, changeType = _changeType, index = _index, associatedIndex = _associatedIndex;

+ (NSOrderedCollectionChange *)changeWithObject:(id)anObject type:(NSCollectionChangeType)type index:(NSUInteger)index
{
    return [[[self alloc] initWithObject:anObject type:type index:index] autorelease];
}

+ (NSOrderedCollectionChange *)changeWithObject:(id)anObject type:(NSCollectionChangeType)type index:(NSUInteger)index associatedIndex:(NSUInteger)associatedIndex
{
    return [[[self alloc] initWithObject:anObject type:type index:index associatedIndex:associatedIndex] autorelease];
}

- (instancetype)initWithObject:(id)anObject type:(NSCollectionChangeType)type index:(NSUInteger)index
{
    return [self initWithObject:anObject type:type index:index associatedIndex:NSNotFound];
}

- (instancetype)initWithObject:(id)anObject type:(NSCollectionChangeType)type index:(NSUInteger)index associatedIndex:(NSUInteger)associatedIndex
{
    if (type != NSCollectionChangeInsert && type != NSCollectionChangeRemove) {
        [self release];
        [NSException raise:NSInvalidArgumentException format:@"*** -[NSOrderedCollectionChange initWithObject:type:index:associatedIndex:]: invalid change type %ld", (long)type];
    }
    if ((self = [super init])) {
        _object = [anObject retain];
        _changeType = type;
        _index = index;
        _associatedIndex = associatedIndex;
    }
    return self;
}

- (void)dealloc
{
    [_object release];
    [super dealloc];
}

- (BOOL)isEqual:(id)other
{
    if (other == self) return YES;
    if (![other isKindOfClass:[NSOrderedCollectionChange class]]) return NO;
    NSOrderedCollectionChange *o = other;
    return _changeType == o->_changeType && _index == o->_index && _associatedIndex == o->_associatedIndex
        && (_object == o->_object || [_object isEqual:o->_object]);
}

- (NSUInteger)hash
{
    return (_index << 1) ^ (NSUInteger)_changeType ^ [_object hash];
}

- (NSString *)description
{
    return [NSString stringWithFormat:@"<%@: %p> {%@ index %lu, associatedIndex %lu, object %@}", [self class], self,
            _changeType == NSCollectionChangeInsert ? @"insert" : @"remove", (unsigned long)_index,
            (unsigned long)_associatedIndex, _object];
}

@end
