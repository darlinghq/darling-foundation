#if __BLOCKS__ /* whole file: NSFileCoordinator is Mac OS X 10.7 and later and talks XPC */
//
//  NSFileCoordinator.m
//  Foundation
//
//  Copyright (c) 2014 Apportable. All rights reserved.
//

#import "NSFileCoordinator+Internal.h"
#include "CFOnce.h"
#import <Foundation/NSFilePresenter.h>
#import <Foundation/NSMapTable.h>
#import <Foundation/NSSet.h>
#import <Foundation/NSOperation.h>
#import <Foundation/FoundationErrors.h>
#import <Foundation/NSRaise.h>
#import <Foundation/NSMutableSet.h>
#import <Foundation/NSString.h>
#import <Foundation/NSUUID.h>
#import <Foundation/NSFileManager.h>

#import <objc/runtime.h>

#include <xpc/xpc.h>
#include <stdatomic.h>
#if !DARLING_NO_LIBDISPATCH
#include <dispatch/dispatch.h>
#endif
#include <stdlib.h>

// threading behavior around NSFileCoordinator is a little unclear
// TODO: check if we're doing it correctly

//
// logging and debugging function adapted from the file coordination daemon
//

static void _FCLog(const char* file, size_t line, NSString* format, ...);
static void _FCLogv(const char* file, size_t line, NSString* format, va_list args);
static BOOL _FCDebugLogEnabled(void);

#define FCLog(...) do {\
		_FCLog(__FILE__, __LINE__, ## __VA_ARGS__); \
	} while (0);

#define FCLogv(...) do {\
		_FCLogv(__FILE__, __LINE__, ## __VA_ARGS__); \
	} while (0);

#define FCDebug(...) do { \
		if (_FCDebugLogEnabled()) FCLog(__VA_ARGS__); \
	} while (0);

static void _FCLog(const char* file, size_t line, NSString* format, ...) {
	va_list args;
	va_start(args, format);
	_FCLogv(file, line, format, args);
	va_end(args);
};

static void _FCLogv(const char* file, size_t line, NSString* format, va_list args) {
	// just defer to `NSLogv` for now
	NSLogv([NSString stringWithFormat: @"%s:%zu: %@", file, line, format], args);
};

#if __BLOCKS__
static BOOL _FCDebugLogEnabled(void) {
	static BOOL enabled = NO;
	static __CFOnceToken onceToken;

	CF_ONCE_BEGIN(onceToken)
		const char* envVar = getenv("FC_DEBUG");
		if (envVar != NULL) {
			enabled = [NSString stringWithUTF8String: envVar].boolValue;
		}
	CF_ONCE_END(onceToken);

	return enabled;
};

// returns the description of the object as an autoreleased NSString
#if __BLOCKS__
static NSString* xpc_nsdescription(xpc_object_t object) {
	char* desc = xpc_copy_description(object);
	NSString* nsdesc = [NSString stringWithUTF8String: desc];
	free(desc);
	return nsdesc;
};

//
// end of logging and debugging functions
//

static const char kFilePresenterAssociatedPurposeIdentifierKey = 0;
static const char kFilePresenterAssociatedAccessesKey = 0;
static NSMutableDictionary<NSString*, NSMutableSet<id<NSFilePresenter>>*>* filePresentersByPath = nil;
// presenters whose item URL is nil: they are registered (and listed by +filePresenters) but have no path to be notified on;
// guarded by @synchronized(filePresentersByPath)
static NSMutableSet<id<NSFilePresenter>>* filePresentersWithoutPath = nil;
static xpc_connection_t daemonConnection = NULL;
static dispatch_queue_t notificationQueue = NULL;
static dispatch_queue_t replyQueue = NULL;

static void handle_xpc_error(xpc_object_t error) {
	// do nothing with it for now
};
#endif /* __BLOCKS__ */
#endif /* __BLOCKS__ */

#if __BLOCKS__
static SEL presenterNotificationTypeToSelector(DaemonPresenterNotificationItemType notificationType, BOOL forParent) {
	SEL theSelector = 0;

	switch (notificationType) {
		case DaemonPresenterNotificationItemTypeRelinquishToReader: {
			theSelector = @selector(relinquishPresentedItemToReader:);
		} break;
		case DaemonPresenterNotificationItemTypeRelinquishToWriter: {
			theSelector = @selector(relinquishPresentedItemToWriter:);
		} break;
		/*case DaemonPresenterNotificationItemTypeReacquireAccess:*/ // not missing; doesn't correspond to protocol method
		case DaemonPresenterNotificationItemTypeSave: {
			theSelector = @selector(savePresentedItemChangesWithCompletionHandler:);
		} break;
		case DaemonPresenterNotificationItemTypePrepareForDeletion: {
			theSelector = forParent ? @selector(accommodatePresentedSubitemDeletionAtURL:completionHandler:) : @selector(accommodatePresentedItemDeletionWithCompletionHandler:);
		} break;
		case DaemonPresenterNotificationItemTypeDidMove: {
			theSelector = forParent ? @selector(presentedSubitemAtURL:didMoveToURL:) : @selector(presentedItemDidMoveToURL:);
		} break;
		case DaemonPresenterNotificationItemTypeDidChange: {
			theSelector = forParent ? @selector(presentedSubitemDidChangeAtURL:) : @selector(presentedItemDidChange);
		} break;
		case DaemonPresenterNotificationItemTypeDidGainVersion: {
			theSelector = forParent ? @selector(presentedSubitemAtURL:didGainVersion:) : @selector(presentedItemDidGainVersion:);
		} break;
		case DaemonPresenterNotificationItemTypeDidLoseVersion: {
			theSelector = forParent ? @selector(presentedSubitemAtURL:didLoseVersion:) : @selector(presentedItemDidLoseVersion:);
		} break;
		case DaemonPresenterNotificationItemTypeDidResolveVersionConflict: {
			theSelector = forParent ? @selector(presentedSubitemAtURL:didResolveConflictVersion:) : @selector(presentedItemDidResolveConflictVersion:);
		} break;
		case DaemonPresenterNotificationItemTypeDidChangeUbiquity: {
			theSelector = @selector(presentedItemDidChangeUbiquityAttributes:);
		} break;
		case DaemonPresenterNotificationItemTypeNewChildDidAppear: {
			theSelector = @selector(presentedSubitemDidAppearAtURL:);
		} break;
	}

	return theSelector;
};

// The accesses a presenter has given up its item to. As on macOS it is asked once for readers and once for writers,
// however many there are. It takes the item back from the readers when none is left, and from the writers when no
// access is left. The arrays are for readers (0) and writers (1).
@interface NSFilePresenterAccesses : NSObject {
	NSMutableSet<NSString*>* _identifiers[2];
	BOOL _asked[2];
	NSMutableArray* _waiting[2]; // while the presenter has not answered yet
	void (^_reacquirers[2])(void);
}
@end

@implementation NSFilePresenterAccesses

+ (instancetype)accessesOfPresenter: (id<NSFilePresenter>)presenter
{
	@synchronized(filePresentersByPath) {
		NSFilePresenterAccesses* accesses = objc_getAssociatedObject(presenter, &kFilePresenterAssociatedAccessesKey);
		if (accesses == nil) {
			accesses = [[[self alloc] init] autorelease];
			objc_setAssociatedObject(presenter, &kFilePresenterAssociatedAccessesKey, accesses, OBJC_ASSOCIATION_RETAIN);
		}
		return [[accesses retain] autorelease];
	}
}

- (instancetype)init
{
	if (self = [super init]) {
		_identifiers[0] = [[NSMutableSet alloc] init];
		_identifiers[1] = [[NSMutableSet alloc] init];
	}
	return self;
}

- (void)dealloc
{
	for (int writing = 0; writing < 2; writing++) {
		[_identifiers[writing] release];
		[_waiting[writing] release];
		[_reacquirers[writing] release];
	}
	[super dealloc];
}

// Returns whether the presenter has to be asked. `givenUp` runs once the item is given up.
- (BOOL)addAccess: (NSString*)identifier writing: (BOOL)writing givenUp: (void (^)(void))givenUp
{
	@synchronized(self) {
		[_identifiers[writing] addObject: identifier];
		if (!_asked[writing]) {
			_asked[writing] = YES;
			_waiting[writing] = [[NSMutableArray alloc] initWithObjects: givenUp, nil];
			return YES;
		}
		if (_waiting[writing] != nil) {
			[_waiting[writing] addObject: givenUp];
			return NO;
		}
	}
	givenUp();
	return NO;
}

- (void)didGiveUpForWriting: (BOOL)writing reacquirer: (void (^)(void))reacquirer
{
	NSArray* waiting = nil;
	@synchronized(self) {
		if (_waiting[writing] == nil) {
			return;
		}
		waiting = [_waiting[writing] autorelease];
		_waiting[writing] = nil;
		_reacquirers[writing] = [reacquirer copy];
	}
	for (void (^givenUp)(void) in waiting) {
		givenUp();
	}
}

// Schedules what the presenter has to run now, before it can be asked for the next access.
- (void)removeAccess: (NSString*)identifier queue: (NSOperationQueue*)queue
{
	@synchronized(self) {
		[_identifiers[0] removeObject: identifier];
		[_identifiers[1] removeObject: identifier];
		for (int writing = 0; writing < 2 && [_identifiers[writing] count] == 0; writing++) {
			_asked[writing] = NO;
			if (_reacquirers[writing] != nil) {
				[queue addOperationWithBlock: _reacquirers[writing]];
				[_reacquirers[writing] release];
				_reacquirers[writing] = nil;
			}
		}
	}
}

@end

// TODO: we need to notify parents as well
#if __BLOCKS__
static void handle_xpc_notification(xpc_object_t message) {
	FCDebug(@"Recieved notification: %@", xpc_nsdescription(message));

	xpc_object_t notifications = xpc_dictionary_get_value(message, DaemonPresenterNotificationArrayKey);
	xpc_object_t reply = xpc_dictionary_create_reply(message);
	xpc_object_t responseArray = xpc_array_create(NULL, 0);
	size_t notificationCount = xpc_array_get_count(notifications);
	__block _Atomic size_t completedNotifications = 0;

	void (^singleNotificationDelivered)(void) = [[^{
		FCDebug(@"single notification was delivered");
		if (atomic_fetch_add(&completedNotifications, 1) + 1 >= notificationCount) {
			FCDebug(@"all notifications have been delivered; replying to daemon now with message: %@", xpc_nsdescription(reply));
			xpc_connection_send_message(daemonConnection, reply);
			xpc_release(reply);
		}
	} copy] autorelease];

	xpc_dictionary_set_value(reply, DaemonPresenterReplyArrayKey, responseArray);
	xpc_release(responseArray);

	xpc_dictionary_set_uint64(reply, DaemonMessageTypeKey, DaemonMessageTypePresenterReply);

	if (notificationCount == 0) {
		FCDebug(@"no notifications to deliver");
		singleNotificationDelivered();
	}

	xpc_array_apply(notifications, ^bool (size_t index, xpc_object_t notification) {
		DaemonPresenterNotificationItemType itemType = xpc_dictionary_get_uint64(notification, DaemonPresenterNotificationItemTypeKey);
		NSString* path = [NSString stringWithUTF8String: xpc_dictionary_get_string(notification, DaemonPresenterNotificationItemPathKey)];
		const char* access = xpc_dictionary_get_string(notification, DaemonPresenterNotificationItemAccessIdentifierKey);
		NSString* accessIdentifier = access != NULL ? [NSString stringWithUTF8String: access] : nil;
		xpc_object_t response = xpc_dictionary_create(NULL, NULL, 0);
		NSMutableSet<id<NSFilePresenter>>* mutablePresentersForPath = nil;
		NSSet<id<NSFilePresenter>>* presentersForPath = nil;
		NSUInteger presenterCount = 0;
		__block _Atomic NSUInteger presentersNotified = 0;
		SEL notificationSelector = presenterNotificationTypeToSelector(itemType, NO);

		FCDebug(@"processing notification with type %llu and selector %@", itemType, NSStringFromSelector(notificationSelector));

		@synchronized(filePresentersByPath) {
			mutablePresentersForPath = filePresentersByPath[path];
		}

		if (mutablePresentersForPath != nil) {
			@synchronized(mutablePresentersForPath) {
				presentersForPath = [NSSet setWithSet: mutablePresentersForPath];
			}
			// the presenter a coordinator was made with is not told about that coordinator's own accesses
			const char* purpose = xpc_dictionary_get_string(notification, DaemonPresenterNotificationItemPurposeIdentifierKey);
			if (purpose != NULL) {
				NSString* purposeIdentifier = [NSString stringWithUTF8String: purpose];
				presentersForPath = [presentersForPath objectsPassingTest: ^BOOL (id<NSFilePresenter> presenter, BOOL* stop) {
					NSString* presenterPurpose = objc_getAssociatedObject(presenter, &kFilePresenterAssociatedPurposeIdentifierKey);
					return ![presenterPurpose isEqualToString: purposeIdentifier];
				}];
			}
			presenterCount = [presentersForPath count];
		}

		FCDebug(@"notifying %zu presenters", presenterCount);

		xpc_dictionary_set_uint64(response, DaemonPresenterReplyItemTypeKey, itemType);
		xpc_dictionary_set_uint64(response, DaemonPresenterReplyItemResultKey, DaemonIntentReplyResultOk); // by default, report success
		xpc_array_append_value(responseArray, response);
		xpc_release(response);

		void (^singlePresenterFinished)(void) = [[^{
			FCDebug(@"single presenter finished");
			if (atomic_fetch_add(&presentersNotified, 1) + 1 >= presenterCount) {
				singleNotificationDelivered();
			}
		} copy] autorelease];

		if (presenterCount == 0) {
			singlePresenterFinished();
		}

		for (id<NSFilePresenter> presenter in presentersForPath) {
			NSOperation* operation = nil;

			switch (itemType) {
				case DaemonPresenterNotificationItemTypeRelinquishToReader: /* fallthrough */
				case DaemonPresenterNotificationItemTypeRelinquishToWriter: {
					NSFilePresenterAccesses* accesses = [NSFilePresenterAccesses accessesOfPresenter: presenter];
					BOOL writing = itemType == DaemonPresenterNotificationItemTypeRelinquishToWriter;
					if (![accesses addAccess: accessIdentifier writing: writing givenUp: singlePresenterFinished]) {
						continue;
					}
					// both relinquish methods are optional: a presenter without one has nothing to give up
					if (![presenter respondsToSelector: notificationSelector]) {
						[accesses didGiveUpForWriting: writing reacquirer: nil];
						continue;
					}
					void (^relinquished)(void (^)(void)) = [[^(void (^reacquirer)(void)) {
						[accesses didGiveUpForWriting: writing reacquirer: reacquirer];
					} copy] autorelease];
					operation = [[[NSInvocationOperation alloc] initWithTarget: presenter selector: notificationSelector object: relinquished] autorelease];
				} break;

				case DaemonPresenterNotificationItemTypeReacquireAccess: {
					[[NSFilePresenterAccesses accessesOfPresenter: presenter] removeAccess: accessIdentifier queue: presenter.presentedItemOperationQueue];
				} break;

				case DaemonPresenterNotificationItemTypeSave: /* fallthrough */
				case DaemonPresenterNotificationItemTypePrepareForDeletion: {
					void (^completed)(NSError*) = [[^(NSError* error) {
						if (error != nil) {
							FCDebug(@"presenter returned an error; marking notification failure and continuing");
							xpc_dictionary_set_uint64(response, DaemonPresenterReplyItemResultKey, DaemonIntentReplyResultError);
							// TODO: maybe add some extra information about why we failed
						}
						singlePresenterFinished();
					} copy] autorelease];
					// both are optional: a presenter without one has no unsaved changes and does not object to the deletion
					if ([presenter respondsToSelector: notificationSelector]) {
						operation = [[[NSInvocationOperation alloc] initWithTarget: presenter selector: notificationSelector object: completed] autorelease];
					}
				} break;

				case DaemonPresenterNotificationItemTypeDidMove: /* fallthrough */
				case DaemonPresenterNotificationItemTypeDidChange: /* fallthrough */
				case DaemonPresenterNotificationItemTypeDidGainVersion: /* fallthrough */
				case DaemonPresenterNotificationItemTypeDidLoseVersion: /* fallthrough */
				case DaemonPresenterNotificationItemTypeDidResolveVersionConflict: /* fallthrough */
				case DaemonPresenterNotificationItemTypeDidChangeUbiquity: {
					id arg = nil;
					// TODO: arguments for these notifications
					if ([presenter respondsToSelector: notificationSelector]) {
						operation = [[[NSInvocationOperation alloc] initWithTarget: presenter selector: notificationSelector object: arg] autorelease];
						operation.completionBlock = singlePresenterFinished;
					}
				} break;
			}

			if (operation == nil) {
				FCDebug(@"no operation needs to be scheduled; assuming presenter notification is complete");
				singlePresenterFinished();
			} else {
				[presenter.presentedItemOperationQueue addOperation: operation];
			}
		}

		return true;
	});

	FCDebug(@"notification handler returning (this does NOT mean the notification(s) has/have been fully processed)");
};
#endif /* __BLOCKS__ */
#endif /* __BLOCKS__ */

@implementation NSFileAccessIntent (Internal)

- (NSUInteger)options
{
	return _options;
}

- (void)setOptions: (NSUInteger)options
{
	_options = options;
}

- (NSString*)identifier
{
	return _id;
}

- (void)setIdentifier: (NSString*)identifier
{
	[_id release];
	_id = [identifier copy];
}

- (instancetype)initWithURL: (NSURL*)url andOptions: (NSUInteger)options
{
	if (self = [super init]) {
		_url = [url copy];
		self.options = options;
	}
	return self;
}

@end

@implementation NSFileAccessIntent

@synthesize URL = _url;

+ (instancetype)readingIntentWithURL: (NSURL*)url options: (NSFileCoordinatorReadingOptions)options
{
	return [[[NSFileAccessIntent alloc] initWithURL: url andOptions: DaemonIntentOperationKindReading | (options << 2)] autorelease];
}

+ (instancetype)writingIntentWithURL: (NSURL*)url options: (NSFileCoordinatorWritingOptions)options
{
	return [[[NSFileAccessIntent alloc] initWithURL: url andOptions: DaemonIntentOperationKindWriting | (options << 2)] autorelease];
}

- (void)dealloc
{
	[_url release];
	[_id release];
	[super dealloc];
}

@end

@implementation NSFileCoordinator (Internal)

#if __BLOCKS__
- (NSFileAccessCancellationToken*)submitIntent: (NSFileAccessIntent*)intent onQueue: (NSOperationQueue*)queue withBlock: (NSFileAccessIntentBlock)block
{
	NSFileAccessCancellationToken* cancellationToken = [[NSUUID UUID] UUIDString];

	// macOS coordinates files only: with a web or mail URL, or none, the accessor just runs, without an error.
	if (![intent.URL isFileURL]) {
		if (queue == nil) {
			block(nil);
		} else {
			[queue addOperationWithBlock: ^{
				block(nil);
			}];
		}
		return cancellationToken;
	}

	xpc_object_t message = xpc_dictionary_create(NULL, NULL, 0);
	dispatch_semaphore_t waiter = NULL;
	BOOL blocking = queue == nil;
	__block NSError* errorPointer = nil;
	__block xpc_object_t replyObject = NULL;
	block = [[block copy] autorelease];

	FCDebug(@"submitting intent for path %@ with options %llu", [intent.URL path], (long long unsigned)intent.options);

	if (blocking) {
		waiter = dispatch_semaphore_create(0);
	}

	void (^completeBlock)() = [[^{
		FCDebug(@"operation completed; notifying daemon...");
		xpc_object_t message2 = xpc_dictionary_create_reply(replyObject);
		xpc_release(replyObject);
		xpc_dictionary_set_uint64(message2, DaemonMessageTypeKey, DaemonMessageTypeIntentCompletion);
		FCDebug(@"sending completion notification message: %@", xpc_nsdescription(message2));
		xpc_connection_send_message_with_reply(daemonConnection, message2, replyQueue, ^(xpc_object_t reply) {
			FCDebug(@"daemon acknowledged completion with message: %@", xpc_nsdescription(reply));
			if (blocking) {
				dispatch_semaphore_signal(waiter);
			}
		});
		xpc_release(message2);
	} copy] autorelease];

	@synchronized(_pendingCancellationTokens) {
		[_pendingCancellationTokens addObject: cancellationToken];
	}

	xpc_dictionary_set_uint64(message, DaemonMessageTypeKey, DaemonMessageTypeIntent);
	xpc_dictionary_set_string(message, DaemonIntentPathKey, [[NSFileManager defaultManager] fileSystemRepresentationWithPath: [intent.URL path]]);
	xpc_dictionary_set_uint64(message, DaemonIntentOptionsKey, intent.options);
	xpc_dictionary_set_string(message, DaemonIntentCancellationTokenKey, [cancellationToken UTF8String]);
	xpc_dictionary_set_string(message, DaemonIntentPurposeIdentifierKey, [_purposeIdentifier UTF8String]);

	FCDebug(@"sending intent message: %@", xpc_nsdescription(message));

	xpc_connection_send_message_with_reply(daemonConnection, message, replyQueue, ^(xpc_object_t reply) {
		// we can no longer be cancelled
		@synchronized(_pendingCancellationTokens) {
			[_pendingCancellationTokens removeObject: cancellationToken];
		}

		FCDebug(@"daemon replied to intent message with message: %@", xpc_nsdescription(reply));

		if (xpc_get_type(reply) == XPC_TYPE_ERROR || xpc_dictionary_get_uint64(reply, DaemonIntentReplyResultKey) != DaemonIntentReplyResultOk) {
			FCDebug(@"daemon indicated failure/denial to perform operation");
			// TODO: more detailed errors
			errorPointer = [[NSError alloc] initWithDomain: @"org.darlinghq.Foundation.FileCoordination" // bogus error domain
			                                          code: 1
			                                      userInfo: nil];
		} else {
			replyObject = xpc_retain(reply);
		}

		if (blocking) {
			dispatch_semaphore_signal(waiter);
		} else {
			[queue addOperationWithBlock: ^{
				FCDebug(@"invoking user block %p on user queue %p with error %p", (void*)block, (void*)queue, (void*)errorPointer);
				block(errorPointer);
				FCDebug(@"user block complete");
				if (errorPointer) {
					[errorPointer release];
				} else {
					completeBlock();
				}
			}];
		}
	});
	xpc_release(message);

	if (blocking) {
		dispatch_semaphore_wait(waiter, DISPATCH_TIME_FOREVER);

		FCDebug(@"invoking user block %p synchronously with error %p", (void*)block, (void*)errorPointer);
		block(errorPointer);
		FCDebug(@"user block complete");
		if (errorPointer) {
			// the block may have handed it to our caller
			[errorPointer autorelease];
		} else {
			completeBlock();

			dispatch_semaphore_wait(waiter, DISPATCH_TIME_FOREVER);
		}
		dispatch_release(waiter);
	}

	return cancellationToken;
}
#endif /* __BLOCKS__ */

- (void)acquireIntent: (NSFileAccessIntent*)intent completion: (void (^)(NSError* error, NSFileAccessFinisher finisher))completion
{
	NSString* token = [[NSUUID UUID] UUIDString];
	BOOL cancelled = NO;

	completion = [[completion copy] autorelease];
	@synchronized(self) {
		cancelled = (_flags & NSFileCoordinatorCancelled) != 0;
		if (!cancelled) {
			if (_pendingAccesses == nil) {
				_pendingAccesses = [[NSMutableDictionary alloc] init];
			}
			_pendingAccesses[token] = completion;
		}
	}
	if (cancelled) {
		completion([NSError errorWithDomain: NSCocoaErrorDomain code: NSUserCancelledError userInfo: nil], nil);
		return;
	}

	// whoever takes the completion block calls it: this method or -cancel
	void (^complete)(NSError*, NSFileAccessFinisher) = [[^(NSError* error, NSFileAccessFinisher finisher) {
		void (^pending)(NSError*, NSFileAccessFinisher) = nil;
		@synchronized(self) {
			pending = [[_pendingAccesses[token] retain] autorelease];
			[_pendingAccesses removeObjectForKey: token];
		}
		if (pending != nil) {
			pending(error, finisher);
		} else if (finisher != nil) {
			finisher();
		}
	} copy] autorelease];

	// macOS coordinates files only: with a web or mail URL, or none, the accessor just runs, without an error.
	if (![intent.URL isFileURL]) {
		complete(nil, ^{});
		return;
	}

	FCDebug(@"submitting intent for path %@ with options %llu", [intent.URL path], (long long unsigned)intent.options);

	xpc_object_t message = xpc_dictionary_create(NULL, NULL, 0);
	xpc_dictionary_set_uint64(message, DaemonMessageTypeKey, DaemonMessageTypeIntent);
	xpc_dictionary_set_string(message, DaemonIntentPathKey, [[NSFileManager defaultManager] fileSystemRepresentationWithPath: [intent.URL path]]);
	xpc_dictionary_set_uint64(message, DaemonIntentOptionsKey, intent.options);
	xpc_dictionary_set_string(message, DaemonIntentPurposeIdentifierKey, [self.purposeIdentifier UTF8String]);

	FCDebug(@"sending intent message: %@", xpc_nsdescription(message));

	xpc_connection_send_message_with_reply(daemonConnection, message, replyQueue, ^(xpc_object_t reply) {
		FCDebug(@"daemon replied to intent message with message: %@", xpc_nsdescription(reply));

		if (xpc_get_type(reply) == XPC_TYPE_ERROR || xpc_dictionary_get_uint64(reply, DaemonIntentReplyResultKey) != DaemonIntentReplyResultOk) {
			FCDebug(@"daemon indicated failure/denial to perform operation");
			// TODO: more detailed errors
			complete([NSError errorWithDomain: @"org.darlinghq.Foundation.FileCoordination" // bogus error domain
			                             code: 1
			                         userInfo: nil], nil);
			return;
		}

		xpc_retain(reply);
		complete(nil, ^{
			xpc_object_t completionMessage = xpc_dictionary_create_reply(reply);
			xpc_release(reply);
			xpc_dictionary_set_uint64(completionMessage, DaemonMessageTypeKey, DaemonMessageTypeIntentCompletion);
			FCDebug(@"sending completion notification message: %@", xpc_nsdescription(completionMessage));
			xpc_connection_send_message(daemonConnection, completionMessage);
			xpc_release(completionMessage);
		});
	});
	xpc_release(message);
}

- (void)acquireIntents: (NSArray<NSFileAccessIntent*>*)intents after: (NSArray<NSFileAccessFinisher>*)finishers completion: (void (^)(NSError* error, NSArray<NSFileAccessFinisher>* finishers))completion
{
	if ([finishers count] == [intents count]) {
		completion(nil, finishers);
		return;
	}
	[self acquireIntent: intents[[finishers count]] completion: ^(NSError* error, NSFileAccessFinisher finisher) {
		if (error != nil) {
			for (NSFileAccessFinisher held in finishers) {
				held();
			}
			completion(error, nil);
			return;
		}
		[self acquireIntents: intents after: [finishers arrayByAddingObject: [[finisher copy] autorelease]] completion: completion];
	}];
}

- (void)acquireIntents: (NSArray<NSFileAccessIntent*>*)intents completion: (void (^)(NSError* error, NSArray<NSFileAccessFinisher>* finishers))completion
{
	// in the order of the paths, whatever the caller's order: two coordinators that want the same files must not each
	// hold one and wait for the other. What is in a directory comes directly after it, before "directory-2".
	NSArray<NSFileAccessIntent*>* sorted = [intents sortedArrayUsingComparator: ^NSComparisonResult (NSFileAccessIntent* first, NSFileAccessIntent* second) {
		NSString* firstPath = first.URL.URLByStandardizingPath.URLByResolvingSymlinksInPath.path ?: @"";
		NSString* secondPath = second.URL.URLByStandardizingPath.URLByResolvingSymlinksInPath.path ?: @"";
		firstPath = [firstPath stringByReplacingOccurrencesOfString: @"/" withString: @"\1"];
		secondPath = [secondPath stringByReplacingOccurrencesOfString: @"/" withString: @"\1"];
		NSComparisonResult order = [firstPath compare: secondPath options: NSLiteralSearch];
		if (order == NSOrderedSame) {
			// writing first: two calls that read and write one file must not both get to read it
			NSUInteger firstWrites = first.options & DaemonIntentOperationKindWriting;
			NSUInteger secondWrites = second.options & DaemonIntentOperationKindWriting;
			return firstWrites > secondWrites ? NSOrderedAscending : firstWrites < secondWrites ? NSOrderedDescending : NSOrderedSame;
		}
		return order;
	}];
	[self acquireIntents: sorted after: @[] completion: [[completion copy] autorelease]];
}

- (BOOL)accessIntents: (NSArray<NSFileAccessIntent*>*)intents error: (NSError**)outError byAccessor: (void (^)(void))accessor
{
	__block NSError* accessError = nil;
	__block NSArray<NSFileAccessFinisher>* heldFinishers = nil;
	dispatch_semaphore_t waiter = dispatch_semaphore_create(0);

	[self acquireIntents: intents completion: ^(NSError* error, NSArray<NSFileAccessFinisher>* finishers) {
		accessError = [error retain];
		heldFinishers = [finishers retain];
		dispatch_semaphore_signal(waiter);
	}];
	dispatch_semaphore_wait(waiter, DISPATCH_TIME_FOREVER);
	dispatch_release(waiter);

	if (accessError != nil) {
		[accessError autorelease];
		if (outError != NULL) {
			*outError = accessError;
		}
		return NO;
	}

	@try {
		accessor();
	} @finally {
		for (NSFileAccessFinisher finisher in heldFinishers) {
			finisher();
		}
		[heldFinishers release];
	}
	return YES;
}

- (void)submitNotificationForURL: (NSURL*)url ofType: (DaemonNotificationType)type withDetails: (xpc_object_t)notificationDetails
{
	xpc_object_t message = xpc_dictionary_create(NULL, NULL, 0);

	xpc_dictionary_set_uint64(message, DaemonMessageTypeKey, DaemonMessageTypeNotification);
	xpc_dictionary_set_uint64(message, DaemonNotificationTypeKey, type);
	xpc_dictionary_set_string(message, DaemonNotificationPathKey, [[NSFileManager defaultManager] fileSystemRepresentationWithPath: [url path]]);
	xpc_dictionary_set_value(message, DaemonNotificationDetailsKey, notificationDetails);

	FCDebug(@"submitting notification with message: %@", xpc_nsdescription(message));

	
#if __BLOCKS__
xpc_object_t reply = xpc_connection_send_message_with_reply_sync(daemonConnection, message);
#endif /* __BLOCKS__ */

	xpc_release(message);
	// TODO: error handling
	FCDebug(@"daemon replied with notification acknowledgement message: %@", xpc_nsdescription(message));
	
#if __BLOCKS__
xpc_release(reply);
#endif /* __BLOCKS__ */

}

- (void)submitCancellationWithToken: (NSFileAccessCancellationToken*)cancellationToken
{
	FCDebug(@"received request to cancel operation with cancellation token %@", cancellationToken);

	BOOL wasPresent = NO;
	@synchronized(_pendingCancellationTokens) {
		wasPresent = [_pendingCancellationTokens containsObject: cancellationToken];
		if (wasPresent) {
			[_pendingCancellationTokens removeObject: cancellationToken];
		}
	}

	if (!wasPresent) {
		FCDebug(@"no pending operation was found for cancellation token %@", cancellationToken);
		return;
	}

	xpc_object_t message = xpc_dictionary_create(NULL, NULL, 0);

	xpc_dictionary_set_uint64(message, DaemonMessageTypeKey, DaemonMessageTypeCancellation);
	xpc_dictionary_set_string(message, DaemonCancellationCancellationTokenKey, [cancellationToken UTF8String]);

	FCDebug(@"submitting cancellation message: %@", xpc_nsdescription(message));

	
#if __BLOCKS__
xpc_connection_send_message(daemonConnection, message);
#endif /* __BLOCKS__ */

	xpc_release(message);
}

@end

@implementation NSFileCoordinator

#if __BLOCKS__
+ (void)initialize
{
	filePresentersByPath = [[NSMutableDictionary alloc] init];
	filePresentersWithoutPath = [[NSMutableSet alloc] init];
	daemonConnection = xpc_connection_create_mach_service(DAEMON_SERVICE_NAME, NULL, 0);
	notificationQueue = dispatch_queue_create("org.darlinghq.Foundation.NSFileCoordinator.notification-queue", DISPATCH_QUEUE_CONCURRENT);
	replyQueue = dispatch_queue_create("org.darlinghq.Foundation.NSFileCoordinator.reply-queue", DISPATCH_QUEUE_CONCURRENT);

	xpc_connection_set_event_handler(daemonConnection, ^(xpc_object_t object) {
		xpc_type_t type = xpc_get_type(object);
		if (type == XPC_TYPE_ERROR) {
			handle_xpc_error(object);
		} else {
			// all other messages are not replies, so they should be about notifying presenters
			dispatch_async(notificationQueue, ^{
				handle_xpc_notification(object);
			});
		}
	});
	xpc_connection_resume(daemonConnection);
}
#endif /* __BLOCKS__ */

+ (void)addFilePresenter: (id<NSFilePresenter>)filePresenter
{
	NSString* path = filePresenter.presentedItemURL.URLByStandardizingPath.URLByResolvingSymlinksInPath.path;
	if (path == nil) {
		// no path to notify it on, but it is still a registered presenter
		@synchronized(filePresentersByPath) {
			[filePresentersWithoutPath addObject: filePresenter];
		}
		return;
	}
	NSMutableSet<id<NSFilePresenter>>* presentersForPath = nil;
	@synchronized(filePresentersByPath) {
		presentersForPath = [filePresentersByPath objectForKey: path];
		if (presentersForPath == nil) {
			FCDebug(@"no existing set for path %@; creating...", path);
			presentersForPath = [NSMutableSet set];
			[filePresentersByPath setObject: presentersForPath forKey: path];
		}
	}
	@synchronized(presentersForPath) {
		FCDebug(@"adding presenter %@ for path %@", filePresenter, path);
		if (![presentersForPath containsObject: filePresenter]) {
			// it was removed during an access, perhaps
			objc_setAssociatedObject(filePresenter, &kFilePresenterAssociatedAccessesKey, nil, OBJC_ASSOCIATION_RETAIN);
		}
		[presentersForPath addObject: filePresenter];
	}
}

+ (void)removeFilePresenter: (id<NSFilePresenter>)filePresenter
{
	NSString* path = filePresenter.presentedItemURL.URLByStandardizingPath.URLByResolvingSymlinksInPath.path;
	NSMutableSet<id<NSFilePresenter>>* presentersForPath = nil;
	@synchronized(filePresentersByPath) {
		[filePresentersWithoutPath removeObject: filePresenter];
		if (path != nil) {
			presentersForPath = [filePresentersByPath objectForKey: path];
		}
	}
	if (presentersForPath != nil) {
		@synchronized(presentersForPath) {
			FCDebug(@"removing presenter %@ for path %@", filePresenter, path);
			[presentersForPath removeObject: filePresenter];
		}
	}
}

+ (NSArray<id<NSFilePresenter>>*)filePresenters
{
	NSMutableArray<id<NSFilePresenter>>* presenters = [NSMutableArray array];
	@synchronized(filePresentersByPath) {
		for (NSMutableSet<id<NSFilePresenter>>* presentersForPath in [filePresentersByPath allValues]) {
			@synchronized(presentersForPath) {
				[presenters addObjectsFromArray: presentersForPath.allObjects];
			}
		}
		[presenters addObjectsFromArray: filePresentersWithoutPath.allObjects];
	}
	return [NSArray arrayWithArray: presenters];
}

- (instancetype)init
{
	if (self = [super init]) {
		_purposeIdentifier = [[[NSUUID UUID] UUIDString] copy];
	}
	return self;
}

- (void)dealloc
{
	[_purposeIdentifier release];
	[_pendingAccesses release];
	[super dealloc];
}

- (instancetype)initWithFilePresenter: (id<NSFilePresenter>)filePresenterOrNil
{
	if ((self = [self init]) && filePresenterOrNil != nil) {
		NSString* existingIdentifier = objc_getAssociatedObject(filePresenterOrNil, &kFilePresenterAssociatedPurposeIdentifierKey);
		if (existingIdentifier == nil) {
			objc_setAssociatedObject(filePresenterOrNil, &kFilePresenterAssociatedPurposeIdentifierKey, _purposeIdentifier, OBJC_ASSOCIATION_COPY);
		} else {
			[_purposeIdentifier release];
			_purposeIdentifier = [existingIdentifier copy];
		}
		_flags |= NSFileCoordinatorPurposeIdentifierAlreadyAssigned;
	}
	return self;
}

- (NSString*)purposeIdentifier
{
	return [[_purposeIdentifier copy] autorelease];
}

- (void)setPurposeIdentifier: (NSString*)newIdentifier
{
	if ([newIdentifier length] == 0) {
		[NSException raise: NSInvalidArgumentException format: @"A purpose identifier has to contain at least one character"];
	}
	@synchronized(self) {
		if (_flags & NSFileCoordinatorPurposeIdentifierAlreadyAssigned) {
			[NSException raise: NSGenericException format: @"This file coordinator already has its purpose identifier"];
		}
		[_purposeIdentifier release];
		_purposeIdentifier = [newIdentifier copy];
		_flags |= NSFileCoordinatorPurposeIdentifierAlreadyAssigned;
	}
}

#if __BLOCKS__
- (void)coordinateAccessWithIntents: (NSArray<NSFileAccessIntent*>*)intents queue: (NSOperationQueue*)queue byAccessor: (void (^)(NSError* error))accessor
{
	if (queue == nil) {
		// macOS never runs the accessor then
		return;
	}
	accessor = [[accessor copy] autorelease];
	[self acquireIntents: intents completion: ^(NSError* error, NSArray<NSFileAccessFinisher>* finishers) {
		[queue addOperationWithBlock: ^{
			accessor(error);
			for (NSFileAccessFinisher finisher in finishers) {
				finisher();
			}
		}];
	}];
}

- (void)coordinateReadingItemAtURL: (NSURL*)url options:(NSFileCoordinatorReadingOptions)options error: (NSError**)outError byAccessor: (void (^)(NSURL* newURL))reader
{
	[self accessIntents: @[[NSFileAccessIntent readingIntentWithURL: url options: options]] error: outError byAccessor: ^{
		reader(url);
	}];
}

- (void)coordinateWritingItemAtURL: (NSURL*)url options:(NSFileCoordinatorWritingOptions)options error: (NSError**)outError byAccessor: (void (^)(NSURL* newURL))writer
{
	[self accessIntents: @[[NSFileAccessIntent writingIntentWithURL: url options: options]] error: outError byAccessor: ^{
		writer(url);
	}];
}

- (void)coordinateReadingItemAtURL: (NSURL*)readingURL options:(NSFileCoordinatorReadingOptions)readingOptions writingItemAtURL: (NSURL*)writingURL options: (NSFileCoordinatorWritingOptions)writingOptions error: (NSError**)outError byAccessor: (void (^)(NSURL* newReadingURL, NSURL* newWritingURL))readerWriter
{
	NSArray<NSFileAccessIntent*>* intents = @[
		[NSFileAccessIntent readingIntentWithURL: readingURL options: readingOptions],
		[NSFileAccessIntent writingIntentWithURL: writingURL options: writingOptions],
	];
	[self accessIntents: intents error: outError byAccessor: ^{
		readerWriter(readingURL, writingURL);
	}];
}

- (void)coordinateWritingItemAtURL: (NSURL*)url1 options:(NSFileCoordinatorWritingOptions)options1 writingItemAtURL: (NSURL*)url2 options: (NSFileCoordinatorWritingOptions)options2 error: (NSError**)outError byAccessor: (void (^)(NSURL* newURL1, NSURL* newURL2))writer
{
	NSArray<NSFileAccessIntent*>* intents = @[
		[NSFileAccessIntent writingIntentWithURL: url1 options: options1],
		[NSFileAccessIntent writingIntentWithURL: url2 options: options2],
	];
	[self accessIntents: intents error: outError byAccessor: ^{
		writer(url1, url2);
	}];
}

- (void)prepareForReadingItemsAtURLs: (NSArray*)readingURLs options:(NSFileCoordinatorReadingOptions)readingOptions writingItemsAtURLs: (NSArray*)writingURLs options:(NSFileCoordinatorWritingOptions)writingOptions error: (NSError**)outError byAccessor: (void (^)(void (^completionHandler)(void)))batchAccessor
{
	NSMutableArray<NSFileAccessIntent*>* intents = [NSMutableArray array];
	for (NSURL* url in readingURLs) {
		[intents addObject: [NSFileAccessIntent readingIntentWithURL: url options: readingOptions]];
	}
	for (NSURL* url in writingURLs) {
		[intents addObject: [NSFileAccessIntent writingIntentWithURL: url options: writingOptions]];
	}

	// This only prepares the presenters. The items are not held during the batch, on macOS neither: the accessor
	// coordinates its access to each of them.
	if (![self accessIntents: intents error: outError byAccessor: ^{}]) {
		return;
	}

	dispatch_semaphore_t waiter = dispatch_semaphore_create(0);
	batchAccessor(^{
		dispatch_semaphore_signal(waiter);
	});
	dispatch_semaphore_wait(waiter, DISPATCH_TIME_FOREVER);
	dispatch_release(waiter);
}
#endif /* __BLOCKS__ */

- (void)itemAtURL: (NSURL*)oldURL willMoveToURL: (NSURL*)newURL
{
	xpc_object_t details = xpc_dictionary_create(NULL, NULL, 0);

	xpc_dictionary_set_string(details, DaemonNotificationDetailsNewPathKey, [[NSFileManager defaultManager] fileSystemRepresentationWithPath: [newURL path]]);

	[self submitNotificationForURL: oldURL ofType: DaemonNotificationTypeWillMoveToURL withDetails: details];
	xpc_release(details);
}

- (void)itemAtURL: (NSURL*)oldURL didMoveToURL: (NSURL*)newURL
{
	xpc_object_t details = xpc_dictionary_create(NULL, NULL, 0);

	xpc_dictionary_set_string(details, DaemonNotificationDetailsNewPathKey, [[NSFileManager defaultManager] fileSystemRepresentationWithPath: [newURL path]]);

	[self submitNotificationForURL: oldURL ofType: DaemonNotificationTypeDidMoveToURL withDetails: details];
	xpc_release(details);
}

- (void)itemAtURL: (NSURL*)url didChangeUbiquityAttributes: (NSSet<NSURLResourceKey>*)attributes
{
	xpc_object_t details = xpc_dictionary_create(NULL, NULL, 0);
	xpc_object_t attrs = xpc_array_create(NULL, 0);

	for (NSURLResourceKey key in attributes) {
		xpc_object_t value = xpc_string_create([key UTF8String]);
		xpc_array_append_value(attrs, value);
		xpc_release(value);
	}

	xpc_dictionary_set_value(details, DaemonNotificationDetailsChangedAttributesKey, attrs);
	xpc_release(attrs);

	[self submitNotificationForURL: url ofType: DaemonNotificationTypeDidChangeUbiquityAttributes withDetails: details];
	xpc_release(details);
}

// All waiting and all later accesses of this coordinator fail; one whose accessor runs is not affected.
- (void)cancel
{
	NSArray* completions = nil;
	@synchronized(self) {
		_flags |= NSFileCoordinatorCancelled;
		completions = [_pendingAccesses allValues];
		[_pendingAccesses removeAllObjects];
	}

	NSError* error = [NSError errorWithDomain: NSCocoaErrorDomain code: NSUserCancelledError userInfo: nil];
	for (void (^completion)(NSError*, NSFileAccessFinisher) in completions) {
		completion(error, nil);
	}
}

@end
#endif /* __BLOCKS__ */
