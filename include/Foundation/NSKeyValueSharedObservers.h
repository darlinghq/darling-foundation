/*
 * Copyright (C) 2027 Lubos Dolezel
 *
 * Darling is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 */
#import <Foundation/NSKeyValueObserving.h>

@class NSKeyValueSharedObserversSnapshot, NSMutableArray, NSArray;

NS_ASSUME_NONNULL_BEGIN

// A set of observers that many instances of one class can share, registered with an object in one step.
API_AVAILABLE(macos(15.0), ios(18.0))
@interface NSKeyValueSharedObservers : NSObject {
@private
    Class _observableClass;
    NSMutableArray *_registrations;
}

- (instancetype)initWithObservableClass:(Class)observableClass;

// The key must not be a path, and the observer is not retained.
- (void)addSharedObserver:(NSObject *)observer
                   forKey:(NSString *)key
                  options:(NSKeyValueObservingOptions)options
                  context:(nullable void *)context;

// The observers added so far, in a form that objects can be given.
- (NSKeyValueSharedObserversSnapshot *)snapshot;

@end

API_AVAILABLE(macos(15.0), ios(18.0))
@interface NSKeyValueSharedObserversSnapshot : NSObject {
@private
    Class _observableClass;
    NSArray *_registrations;
}
@end

@interface NSObject (NSKeyValueSharedObserverRegistration)

// Replaces the shared observers of the receiver; nil removes them. They need not be removed before the receiver goes away.
// Raises an exception when the snapshot was made for another class.
- (void)setSharedObservers:(nullable NSKeyValueSharedObserversSnapshot *)sharedObservers API_AVAILABLE(macos(15.0), ios(18.0));

@end

NS_ASSUME_NONNULL_END
