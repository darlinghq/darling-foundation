/*
 * Copyright (C) 2026 Lubos Dolezel
 *
 * NSAppleEventManagerWillProcessFirstEventNotification is posted by NSAppleEventManager before it dispatches its first
 * Apple event, so that a program can install handlers then (NSAppleEventManager Class Reference). Observed on macOS
 * 26.7.3 (x86_64): it is posted once, also when the event has no handler; the object is the shared manager and there
 * is no userInfo; a handler installed by an observer receives that first event.
 */
#import <Foundation/Foundation.h>
#include <stdio.h>

static int failures;
#define CHECK(cond) do { if (!(cond)) { printf("FAIL line %d: %s\n", __LINE__, #cond); failures++; } } while (0)

#define kClass 'tstC'
#define kID 'tstI'

@interface Handler : NSObject {
@public
	int posted;
	int calls;
}
@end

@implementation Handler
- (void) willProcess: (NSNotification *) note
{
	NSAppleEventManager *manager = [NSAppleEventManager sharedAppleEventManager];

	posted++;
	CHECK([note object] == manager);
	CHECK([note userInfo] == nil);
	[manager setEventHandler: self andSelector: @selector(handle:reply:) forEventClass: kClass andEventID: kID];
}

- (void) handle: (NSAppleEventDescriptor *) event reply: (NSAppleEventDescriptor *) reply
{
	calls++;
}
@end

static OSErr dispatch(void)
{
	NSAppleEventDescriptor *event = [NSAppleEventDescriptor appleEventWithEventClass: kClass
	                                                                         eventID: kID
	                                                                targetDescriptor: [NSAppleEventDescriptor nullDescriptor]
	                                                                        returnID: -1
	                                                                   transactionID: 0];
	AppleEvent reply = { typeNull, NULL };
	OSErr err = [[NSAppleEventManager sharedAppleEventManager] dispatchRawAppleEvent: [event aeDesc]
	                                                                   withRawReply: &reply
	                                                                  handlerRefCon: 0];

	AEDisposeDesc(&reply);
	return err;
}

int main(void)
{
	@autoreleasepool {
		Handler *handler = [[Handler alloc] init];

		CHECK([NSAppleEventManagerWillProcessFirstEventNotification
		    isEqualToString: @"NSAppleEventManagerWillProcessFirstEvent"]);
		[[NSNotificationCenter defaultCenter] addObserver: handler
		                                         selector: @selector(willProcess:)
		                                             name: NSAppleEventManagerWillProcessFirstEventNotification
		                                           object: nil];
		[NSAppleEventManager sharedAppleEventManager];
		CHECK(handler->posted == 0);

		CHECK(dispatch() == noErr);
		CHECK(handler->posted == 1);
		CHECK(handler->calls == 1);
		CHECK(dispatch() == noErr);
		CHECK(handler->posted == 1);
		CHECK(handler->calls == 2);

		[[NSNotificationCenter defaultCenter] removeObserver: handler];
		[handler release];
	}
	printf(failures ? "FAIL: %d checks\n" : "PASS\n", failures);
	return failures != 0;
}
