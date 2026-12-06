/*
 * Copyright (C) 2026 Lubos Dolezel
 *
 * -[NSAppleEventManager dispatchRawAppleEvent:withRawReply:handlerRefCon:] dispatches an Apple event to the handler
 * registered with the manager for the event's class and ID (NSAppleEventManager Class Reference). The handler runs in
 * the calling thread and receives the event; an event with no registered handler is errAEEventNotHandled, and so is
 * the same event once its handler is removed. A NULL event is errAENotAppleEvent.
 */
#import <Foundation/Foundation.h>
#include <stdio.h>

static int failures;
#define CHECK(cond) do { if (!(cond)) { printf("FAIL line %d: %s\n", __LINE__, #cond); failures++; } } while (0)

#define kClass 'tstC'
#define kID 'tstI'

@interface Handler : NSObject {
@public
	int calls;
	AEEventClass seenClass;
	AEEventID seenID;
	NSThread *thread;
}
- (void) handle: (NSAppleEventDescriptor *) event reply: (NSAppleEventDescriptor *) reply;
@end

@implementation Handler
- (void) handle: (NSAppleEventDescriptor *) event reply: (NSAppleEventDescriptor *) reply
{
	calls++;
	seenClass = [event eventClass];
	seenID = [event eventID];
	thread = [NSThread currentThread];
}
@end

int main(void)
{
	@autoreleasepool {
		NSAppleEventManager *manager = [NSAppleEventManager sharedAppleEventManager];
		NSAppleEventDescriptor *target = [NSAppleEventDescriptor nullDescriptor];
		NSAppleEventDescriptor *event = [NSAppleEventDescriptor appleEventWithEventClass: kClass
			eventID: kID targetDescriptor: target returnID: kAutoGenerateReturnID transactionID: kAnyTransactionID];
		CHECK(event != nil);

		// Nothing registered yet
		CHECK([manager dispatchRawAppleEvent: [event aeDesc] withRawReply: NULL handlerRefCon: 0] == errAEEventNotHandled);

		Handler *handler = [[Handler alloc] init];
		[manager setEventHandler: handler andSelector: @selector(handle:reply:) forEventClass: kClass andEventID: kID];

		CHECK([manager dispatchRawAppleEvent: [event aeDesc] withRawReply: NULL handlerRefCon: 0] == noErr);
		CHECK(handler->calls == 1);
		CHECK(handler->seenClass == kClass);
		CHECK(handler->seenID == kID);
		CHECK(handler->thread == [NSThread currentThread]);

		// An event of another ID is not for this handler
		NSAppleEventDescriptor *other = [NSAppleEventDescriptor appleEventWithEventClass: kClass
			eventID: 'othr' targetDescriptor: target returnID: kAutoGenerateReturnID transactionID: kAnyTransactionID];
		CHECK([manager dispatchRawAppleEvent: [other aeDesc] withRawReply: NULL handlerRefCon: 0] == errAEEventNotHandled);
		CHECK(handler->calls == 1);

		// A removed handler is not called
		[manager removeEventHandlerForEventClass: kClass andEventID: kID];
		CHECK([manager dispatchRawAppleEvent: [event aeDesc] withRawReply: NULL handlerRefCon: 0] == errAEEventNotHandled);
		CHECK(handler->calls == 1);

		CHECK([manager dispatchRawAppleEvent: NULL withRawReply: NULL handlerRefCon: 0] == errAENotAppleEvent);
		[handler release];
	}
	if (failures == 0)
		printf("PASS\n");
	return failures ? 1 : 0;
}
