//
//  NSNestedDictionary.m
//  Foundation
//
//  Copyright (c) 2014 Apportable. All rights reserved.
//

#import "NSNestedDictionary.h"
#import <Foundation/NSArray.h>
#import <Foundation/NSSet.h>

@implementation _NSNestedDictionary

- (id)initWithBindings:(id)bindings
{
    self = [super init];
    if (self != nil)
    {
        _bindings = [bindings retain];
    }
    return self;
}

- (void)dealloc
{
    [_locals release];
    [_bindings release];
    [super dealloc];
}

- (void)removeObjectForKey:(id)key
{
    [_locals removeObjectForKey:key];
}

- (void)setObject:(id)object forKey:(id<NSCopying>)key
{
    if (_locals == nil)
    {
        _locals = [[NSMutableDictionary alloc] init];
    }
    [_locals setObject:object forKey:key];
}

- (NSEnumerator *)objectEnumerator
{
    return [[self _recursiveAllValues] objectEnumerator];
}

- (NSEnumerator *)keyEnumerator
{
    return [[self _recursiveAllKeys] objectEnumerator];
}

- (id)objectForKey:(id)key
{
    id object = [_locals objectForKey:key];
    if (object == nil)
    {
        object = [_bindings objectForKey:key];
    }
    return object;
}

- (NSUInteger)count
{
    if (_bindings == nil || _locals == nil)
    {
        return [_locals count] + [_bindings count];
    }
    else
    {
        return [[self _recursiveAllKeys] count];
    }
}

- (id)_recursiveAllValues
{
    NSArray *keys = [self _recursiveAllKeys];
    NSMutableArray *values = [NSMutableArray arrayWithCapacity:[keys count]];
    for (id key in keys)
    {
        id value = [self objectForKey:key];
        if (value != nil)
        {
            [values addObject:value];
        }
    }
    return values;
}

- (id)_recursiveAllKeys
{
    NSArray *boundKeys = nil;
    NSMutableSet *keySet = nil;
    if ([_bindings isKindOfClass:[_NSNestedDictionary class]])
    {
        boundKeys = [_bindings _recursiveAllKeys];
    }
    else
    {
        boundKeys = [_bindings allKeys];
    }
    if (boundKeys == nil)
    {
        keySet = [[NSMutableSet alloc] init];
    }
    else
    {
        keySet = [[NSMutableSet alloc] initWithArray:boundKeys];
    }
    for (id key in _locals)
    {
        [keySet addObject:key];
    }
    NSArray *result = [keySet allObjects];
    [keySet release];
    return result;
}

@end
