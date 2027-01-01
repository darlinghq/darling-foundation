/*
 * Copyright (C) 2027 Lubos Dolezel
 *
 * Darling is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 */
#import <Foundation/NSObject.h>

@class NSString;

// Removes the observers that -setSharedObservers: registered with the object, if any.
void _NSKeyValueRemoveSharedObservers(NSObject *object) __attribute__((visibility("hidden")));

@interface NSObject (NSKeyValueSharedObserverRemoval)
// Removes this one registration without sending anything to the observer. In NSKeyValueObserving.m.
- (void)_removeSharedObserver:(NSObject *)observer forKey:(NSString *)key context:(void *)context;
@end
