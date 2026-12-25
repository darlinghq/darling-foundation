/*
 This file is part of Darling.

 Copyright (C) 2019 Lubos Dolezel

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


#import <NSDistributedNotificationCenter.h>
#import <Foundation/NSLegacyIvarAccess.h>
#include "CFOnce.h"
#import <Foundation/NSArray.h>
#import <Foundation/NSDictionary.h>
#import <Foundation/NSException.h>
#import <Foundation/NSIndexSet.h>
#import <Foundation/NSOperation.h>
#import <CoreFoundation/CoreFoundation.h>
#import <CoreFoundation/CFPriv.h>

NSDistributedNotificationCenterType const NSLocalNotificationCenterType = @"_NSLocalNotificationCenter";

// One registration of an observer: the CF center calls back with the registration, which knows the observer and
// the selector. The observer is not retained, as with NSNotificationCenter.
@interface _NSDistributedNotificationRegistration : NSObject {
@public
	id observer;
	SEL selector;
	NSString *name;
	NSString *object;
#if __BLOCKS__
	void (^block)(NSNotification *);
	NSOperationQueue *queue;
#endif
}
@end

@implementation _NSDistributedNotificationRegistration
- (void)dealloc
{
#if __BLOCKS__
	[block release];
	[queue release];
#endif
	[name release];
	[object release];
	[super dealloc];
}
@end

static void deliverToObserver(CFNotificationCenterRef center, void *observer, CFStringRef name, const void *object, CFDictionaryRef userInfo)
{
	_NSDistributedNotificationRegistration *registration = observer;
	NSNotification *notification = [NSNotification notificationWithName:(NSString *) name object:(id) object userInfo:(NSDictionary *) userInfo];
#if __BLOCKS__
	if (registration->block != nil) {
		void (^block)(NSNotification *) = registration->block;
		if (registration->queue != nil)
			[registration->queue addOperationWithBlock:^{ block(notification); }];
		else {
			// The block may remove its own token, which would free the block while it runs.
			[registration retain];
			block(notification);
			[registration release];
		}
		return;
	}
#endif
	[registration->observer performSelector:registration->selector withObject:notification];
}

@implementation NSDistributedNotificationCenter

+ (NSDistributedNotificationCenter *)notificationCenterForType:(NSDistributedNotificationCenterType)notificationCenterType
{
	if (![notificationCenterType isEqual:NSLocalNotificationCenterType])
		return nil;
	return [self defaultCenter];
}

+ (NSDistributedNotificationCenter *)defaultCenter
{
	static NSDistributedNotificationCenter *center;
	static __CFOnceToken once;
	CF_ONCE_BEGIN(once)
		center = [[NSDistributedNotificationCenter alloc] init];
	CF_ONCE_END(once);
	return center;
}

- (instancetype)init
{
	if ((self = [super init]) != nil)
		NS_EXTRA(NSDistributedNotificationCenter, self)->_registrations = [[NSMutableArray alloc] init];
	return self;
}

- (CFNotificationCenterRef)_center
{
	return CFNotificationCenterGetDistributedCenter();
}

- (BOOL)suspended
{
	return CFNotificationCenterIsSuspended([self _center]);
}

- (void)setSuspended:(BOOL)suspended
{
	CFNotificationCenterSetSuspended([self _center], suspended);
}

- (void)_register:(_NSDistributedNotificationRegistration *)registration
	name:(NSNotificationName)name
	object:(NSString *)object
	suspensionBehavior:(NSNotificationSuspensionBehavior)suspensionBehavior
{
	registration->name = [name copy];
	registration->object = [object copy];
	@synchronized (self) {
		[NS_EXTRA(NSDistributedNotificationCenter, self)->_registrations addObject:registration];
	}
	CFNotificationCenterAddObserver([self _center], registration, deliverToObserver, (CFStringRef) name, (const void *) object,
		(CFNotificationSuspensionBehavior) suspensionBehavior);
}

- (void)addObserver:(id)observer
	selector:(SEL)selector
	name:(NSNotificationName)name
	object:(NSString *)object
	suspensionBehavior:(NSNotificationSuspensionBehavior)suspensionBehavior
{
	if (observer == nil || selector == NULL)
		return;
	_NSDistributedNotificationRegistration *registration = [[_NSDistributedNotificationRegistration alloc] init];
	registration->observer = observer;
	registration->selector = selector;
	[self _register:registration name:name object:object suspensionBehavior:suspensionBehavior];
	[registration release];
}

#if __BLOCKS__
- (id <NSObject>)addObserverForName:(NSNotificationName)name
	object:(NSString *)object
	suspensionBehavior:(NSNotificationSuspensionBehavior)suspensionBehavior
	queue:(NSOperationQueue *)queue
	usingBlock:(void (^)(NSNotification *))block
{
	if (block == nil)
		return nil;
	_NSDistributedNotificationRegistration *registration = [[_NSDistributedNotificationRegistration alloc] init];
	// The token is its own observer, so removeObserver: with the token removes exactly this registration.
	registration->observer = registration;
	registration->block = [block copy];
	registration->queue = [queue retain];
	[self _register:registration name:name object:object suspensionBehavior:suspensionBehavior];
	return [registration autorelease];
}
#endif

- (void)addObserver:(id)observer selector:(SEL)aSelector name:(NSNotificationName)aName object:(NSString *)anObject
{
	[self addObserver:observer selector:aSelector name:aName object:anObject suspensionBehavior:NSNotificationSuspensionBehaviorCoalesce];
}

#if __BLOCKS__
- (void)removeObserver:(id)observer name:(NSNotificationName)aName object:(NSString *)anObject
{
	NSArray *matching;
	@synchronized (self) {
		NSIndexSet *indexes = [NS_EXTRA(NSDistributedNotificationCenter, self)->_registrations indexesOfObjectsPassingTest:^BOOL(_NSDistributedNotificationRegistration *r, NSUInteger i, BOOL *stop) {
			return r->observer == observer && (aName == nil || [r->name isEqual:aName]) && (anObject == nil || [r->object isEqual:anObject]);
		}];
		matching = [[NS_EXTRA(NSDistributedNotificationCenter, self)->_registrations objectsAtIndexes:indexes] retain];
		[NS_EXTRA(NSDistributedNotificationCenter, self)->_registrations removeObjectsAtIndexes:indexes];
	}
	for (_NSDistributedNotificationRegistration *r in matching)
		CFNotificationCenterRemoveObserver([self _center], r, NULL, NULL);
	[matching release];
}
#else
- (void)removeObserver:(id)observer name:(NSNotificationName)aName object:(NSString *)anObject
{
	NSMutableArray *matching = [[NSMutableArray alloc] init];
	@synchronized (self) {
		for (NSUInteger i = [NS_EXTRA(NSDistributedNotificationCenter, self)->_registrations count]; i > 0; i--) {
			_NSDistributedNotificationRegistration *r = [NS_EXTRA(NSDistributedNotificationCenter, self)->_registrations objectAtIndex:i - 1];
			if (r->observer == observer && (aName == nil || [r->name isEqual:aName]) && (anObject == nil || [r->object isEqual:anObject])) {
				[matching insertObject:r atIndex:0];
				[NS_EXTRA(NSDistributedNotificationCenter, self)->_registrations removeObjectAtIndex:i - 1];
			}
		}
	}
	for (_NSDistributedNotificationRegistration *r in matching)
		CFNotificationCenterRemoveObserver([self _center], r, NULL, NULL);
	[matching release];
}
#endif /* __BLOCKS__ */

- (void)removeObserver:(id)observer
{
	[self removeObserver:observer name:nil object:nil];
}

// The object of a distributed notification is a string; anything else is not accepted.
static NSString *checkedObject(id object)
{
	if (object != nil && ![object isKindOfClass:[NSString class]])
		[NSException raise:NSInvalidArgumentException format:@"The object of a distributed notification must be a string, not %@", [object class]];
	return object;
}

- (void)postNotificationName:(NSNotificationName)name
	object:(NSString *)object
	userInfo:(NSDictionary *)userInfo
	options:(NSDistributedNotificationOptions)options
{
	NSString *string = checkedObject(object);
	CFNotificationCenterPostNotificationWithOptions([self _center], (CFStringRef) name, (const void *) string, (CFDictionaryRef) userInfo, options);
}

- (void)postNotificationName:(NSNotificationName)name
	object:(NSString *)object
	userInfo:(NSDictionary *)userInfo
	deliverImmediately:(BOOL)deliverImmediately
{
	[self postNotificationName:name object:object userInfo:userInfo options:deliverImmediately ? NSDistributedNotificationDeliverImmediately : 0];
}

- (void)postNotificationName:(NSNotificationName)aName object:(NSString *)anObject userInfo:(NSDictionary *)aUserInfo
{
	[self postNotificationName:aName object:anObject userInfo:aUserInfo options:0];
}

- (void)postNotificationName:(NSNotificationName)aName object:(NSString *)anObject
{
	[self postNotificationName:aName object:anObject userInfo:nil options:0];
}

- (void)postNotification:(NSNotification *)notification
{
	[self postNotificationName:[notification name] object:[notification object] userInfo:[notification userInfo] options:0];
}

- (void)dealloc
{
	[NS_EXTRA(NSDistributedNotificationCenter, self)->_registrations release];
	NS_EXTRA_FREE(NSDistributedNotificationCenter, self);
	[super dealloc];
}

@end
