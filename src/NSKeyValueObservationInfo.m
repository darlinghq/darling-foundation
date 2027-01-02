//
//  NSKeyValueObservationInfo.m
//  Foundation
//
//  Copyright (c) 2014 Apportable. All rights reserved.
//

#import "NSKeyValueObservationInfo.h"
#import <Foundation/NSArray.h>
#import <Foundation/NSString.h>
#import "NSKeyValueObservance.h"

@implementation NSKeyValueObservationInfo
- (instancetype)init
{
    self = [super init];
    if (self)
    {
        _observances = [[NSMutableArray alloc] init];
        _lock = OS_UNFAIR_LOCK_INIT;
    }
    return self;
}
- (void)dealloc
{
    [_snapshot release];
    [_observances release];
    [super dealloc];
}

- (void)addObservance:(NSKeyValueObservance *)observance
{
    os_unfair_lock_lock(&_lock);
    NSArray *outdated = _snapshot;
    _snapshot = nil;
    [_observances addObject:observance];
    os_unfair_lock_unlock(&_lock);
    [outdated release];
}
- (void)removeObservance:(NSKeyValueObservance *)observance
{
    [observance retain]; // it goes away without the lock
    os_unfair_lock_lock(&_lock);
    NSArray *outdated = _snapshot;
    _snapshot = nil;
    [_observances removeObjectIdenticalTo:observance];
    os_unfair_lock_unlock(&_lock);
    [outdated release];
    [observance release];
}
- (NSArray *)observances
{
    os_unfair_lock_lock(&_lock);
    if (_snapshot == nil)
    {
        _snapshot = [_observances copy];
    }
    NSArray *observances = [_snapshot retain];
    os_unfair_lock_unlock(&_lock);
    return [observances autorelease];
}
- (NSString *)description
{
    NSMutableString *desc = [[super description] mutableCopy];
    [desc appendString:@" (\n"];
    for (NSKeyValueObservance *observance in [self observances])
    {
        [desc appendString:[observance description]];
    }
    [desc appendString:@")"];
    return [desc autorelease];
}
@end
