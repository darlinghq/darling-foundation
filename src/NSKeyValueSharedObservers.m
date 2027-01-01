/*
 * Copyright (C) 2027 Lubos Dolezel
 *
 * Darling is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 */
#import <Foundation/NSKeyValueSharedObservers.h>
#import <Foundation/NSArray.h>
#import <Foundation/NSException.h>
#import <Foundation/NSString.h>
#import "NSKeyValueSharedObserversInternal.h"
#import <objc/runtime.h>

// The shared observers of an object are ordinary observers of it that this file adds and removes, so their order among the
// others, the change dictionaries and the nesting of notifications are those of every observer.

// One observer with its key, options and context.
@interface _NSKeyValueSharedRegistration : NSObject {
@public
    NSObject *_observer; // not retained, as by -addObserver:forKeyPath:options:context:
    NSString *_key;
    NSKeyValueObservingOptions _options;
    void *_context;
}
@end

@implementation _NSKeyValueSharedRegistration

- (void)dealloc
{
    [_key release];
    [super dealloc];
}

@end

@interface NSKeyValueSharedObserversSnapshot (Registrations)
- (id)_initWithObservableClass:(Class)observableClass registrations:(NSArray *)registrations;
- (Class)_observableClass;
- (NSArray *)_registrations;
@end

@implementation NSKeyValueSharedObservers

- (instancetype)init
{
    return [self initWithObservableClass:(Class _Nonnull)Nil];
}

- (instancetype)initWithObservableClass:(Class)observableClass
{
    self = [super init];
    if (self != nil)
    {
        _observableClass = observableClass;
        _registrations = [[NSMutableArray alloc] init];
    }
    return self;
}

- (void)dealloc
{
    [_registrations release];
    [super dealloc];
}

- (void)addSharedObserver:(NSObject *)observer forKey:(NSString *)key options:(NSKeyValueObservingOptions)options context:(void *)context
{
    // nothing can be sent to nil
    if (observer == nil)
        return;

    _NSKeyValueSharedRegistration *registration = [[_NSKeyValueSharedRegistration alloc] init];
    registration->_observer = observer;
    registration->_key = [key copy];
    registration->_options = options;
    registration->_context = context;
    [_registrations addObject:registration];
    [registration release];
}

- (NSKeyValueSharedObserversSnapshot *)snapshot
{
    return [[[NSKeyValueSharedObserversSnapshot alloc] _initWithObservableClass:_observableClass registrations:_registrations] autorelease];
}

@end

@implementation NSKeyValueSharedObserversSnapshot

- (id)_initWithObservableClass:(Class)observableClass registrations:(NSArray *)registrations
{
    self = [super init];
    if (self != nil)
    {
        _observableClass = observableClass;
        _registrations = [registrations copy];
    }
    return self;
}

- (void)dealloc
{
    [_registrations release];
    [super dealloc];
}

- (Class)_observableClass
{
    return _observableClass;
}

- (NSArray *)_registrations
{
    return _registrations;
}

@end

static const char sharedObserversKey;

void _NSKeyValueRemoveSharedObservers(NSObject *object)
{
    id snapshot = [objc_getAssociatedObject(object, &sharedObserversKey) retain];
    if (snapshot == nil)
        return;
    objc_setAssociatedObject(object, &sharedObserversKey, nil, OBJC_ASSOCIATION_RETAIN);
    for (_NSKeyValueSharedRegistration *registration in [snapshot _registrations])
        [object _removeSharedObserver:registration->_observer forKey:registration->_key context:registration->_context];
    [snapshot release];
}

@implementation NSObject (NSKeyValueSharedObserverRegistration)

- (void)setSharedObservers:(NSKeyValueSharedObserversSnapshot *)sharedObservers
{
    // QUIRK: a subclass of the observed class is another class, too. The header documents the exception for a different class
    // only. Evidence: macOS 26.7.3 and 27.3 (tier 2). Test: kvo-shared-observers.m
    if (sharedObservers != nil && [sharedObservers _observableClass] != [self class])
        [NSException raise:NSInternalInconsistencyException
                    format:@"%@: the shared observers are for instances of %@", self, [sharedObservers _observableClass]];

    _NSKeyValueRemoveSharedObservers(self);
    if (sharedObservers == nil)
        return;
    objc_setAssociatedObject(self, &sharedObserversKey, sharedObservers, OBJC_ASSOCIATION_RETAIN);
    for (_NSKeyValueSharedRegistration *registration in [sharedObservers _registrations])
        [self addObserver:registration->_observer forKeyPath:registration->_key options:registration->_options context:registration->_context];
}

@end
