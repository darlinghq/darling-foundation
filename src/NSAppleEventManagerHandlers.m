/*
 This file is part of Darling.

 Copyright (C) 2026 Lubos Dolezel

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

// Event handlers of NSAppleEventManager. Each handler is an object and selector registered for an event
// class and ID; they are called from the AE event handler table when an event arrives.

#import <Foundation/NSAppleEventManager.h>
#include "CFOnce.h"
#import <Foundation/NSAppleEventDescriptor.h>
#import <Foundation/NSDictionary.h>
#import <Foundation/NSNotification.h>
#import <Foundation/NSString.h>
#import <Foundation/NSThread.h>
#import <Foundation/NSLock.h>
#include <dlfcn.h>
#if !DARLING_NO_LIBDISPATCH
#include <dispatch/dispatch.h>
#endif

// AE links against Foundation (through CarbonCore), so Foundation looks AE up when it is first needed;
// see NSAppleEventDescriptor.m.
#define AE_PATH "/System/Library/Frameworks/CoreServices.framework/Versions/A/Frameworks/AE.framework/Versions/A/AE"

static struct {
    __typeof__(AEInstallEventHandler) *installHandler;
    __typeof__(AERemoveEventHandler) *removeHandler;
    __typeof__(AEDuplicateDesc) *duplicateDesc;
    __typeof__(AEDisposeDesc) *disposeDesc;
    __typeof__(AEGetAttributePtr) *getAttributePtr;
} ae;

static BOOL loadAE(void)
{
    static __CFOnceToken once;
    static BOOL loaded;
    CF_ONCE_BEGIN(once)
        void *h = dlopen(AE_PATH, RTLD_LAZY | RTLD_GLOBAL);
        if (h != NULL) {
        ae.installHandler = dlsym(h, "AEInstallEventHandler");
        ae.removeHandler = dlsym(h, "AERemoveEventHandler");
        ae.duplicateDesc = dlsym(h, "AEDuplicateDesc");
        ae.disposeDesc = dlsym(h, "AEDisposeDesc");
        ae.getAttributePtr = dlsym(h, "AEGetAttributePtr");
        loaded = ae.installHandler && ae.removeHandler && ae.duplicateDesc && ae.disposeDesc && ae.getAttributePtr;
        }
    CF_ONCE_END(once);
    return loaded;
}

@interface NSAppleEventHandlerRecord : NSObject {
@public
    id target;
    SEL selector;
}
@end

@implementation NSAppleEventHandlerRecord
- (void) dealloc {
    [target release];
    [super dealloc];
}
@end

static NSMutableDictionary *handlerRecords; // "class:id" -> NSAppleEventHandlerRecord
static NSRecursiveLock *handlerLock;

static NSString *handlerKey(AEEventClass eventClass, AEEventID eventID) {
    return [NSString stringWithFormat: @"%08x:%08x", (unsigned) eventClass, (unsigned) eventID];
}

static NSString *const kCurrentEventKey = @"NSAppleEventManager.currentEvent";
static NSString *const kCurrentReplyKey = @"NSAppleEventManager.currentReply";

NSNotificationName const NSAppleEventManagerWillProcessFirstEventNotification = @"NSAppleEventManagerWillProcessFirstEvent";

// Posts the notification ahead of the first event the manager dispatches. A flag, as an observer may dispatch an
// event itself.
static void willProcessEvent(void) {
    static int posted;

    if (__atomic_exchange_n(&posted, 1, __ATOMIC_ACQ_REL) == 0)
        [[NSNotificationCenter defaultCenter]
            postNotificationName: NSAppleEventManagerWillProcessFirstEventNotification
                          object: [NSAppleEventManager sharedAppleEventManager]];
}

// The AE handler for every registered class and ID.
static OSErr handleAppleEvent(const AppleEvent *event, AppleEvent *reply, SRefCon refcon) {
    OSErr err = noErr;
    NS_AUTORELEASEPOOL_BEGIN
        DescType type;
        Size size;
        AEEventClass eventClass = 0;
        AEEventID eventID = 0;
        ae.getAttributePtr(event, keyEventClassAttr, typeType, &type, &eventClass, sizeof(eventClass), &size);
        ae.getAttributePtr(event, keyEventIDAttr, typeType, &type, &eventID, sizeof(eventID), &size);

        // before the handler is looked up, so that an observer can still install one for this event
        willProcessEvent();

        NSAppleEventHandlerRecord *record;
        [handlerLock lock];
        record = [[[handlerRecords objectForKey: handlerKey(eventClass, eventID)] retain] autorelease];
        [handlerLock unlock];
        if (record == nil)
            return errAEEventNotHandled;

        AEDesc eventCopy, replyCopy;
        if (ae.duplicateDesc(event, &eventCopy) != noErr)
            return memFullErr;
        if (reply == NULL || ae.duplicateDesc(reply, &replyCopy) != noErr) {
            replyCopy.descriptorType = typeNull;
            replyCopy.dataHandle = NULL;
        }
        NSAppleEventDescriptor *eventDescriptor = [[[NSAppleEventDescriptor alloc] initWithAEDescNoCopy: &eventCopy] autorelease];
        NSAppleEventDescriptor *replyDescriptor = [[[NSAppleEventDescriptor alloc] initWithAEDescNoCopy: &replyCopy] autorelease];

        NSMutableDictionary *threadInfo = [[NSThread currentThread] threadDictionary];
        id previousEvent = [[[threadInfo objectForKey: kCurrentEventKey] retain] autorelease];
        id previousReply = [[[threadInfo objectForKey: kCurrentReplyKey] retain] autorelease];
        [threadInfo setObject: eventDescriptor forKey: kCurrentEventKey];
        [threadInfo setObject: replyDescriptor forKey: kCurrentReplyKey];
        @try {
            [record->target performSelector: record->selector withObject: eventDescriptor withObject: replyDescriptor];
        } @finally {
            if (previousEvent) [threadInfo setObject: previousEvent forKey: kCurrentEventKey];
            else [threadInfo removeObjectForKey: kCurrentEventKey];
            if (previousReply) [threadInfo setObject: previousReply forKey: kCurrentReplyKey];
            else [threadInfo removeObjectForKey: kCurrentReplyKey];
        }

        // The handler may have filled in the reply.
        if (reply != NULL && replyCopy.dataHandle != NULL && [replyDescriptor aeDesc]->dataHandle != NULL) {
            ae.disposeDesc(reply);
            ae.duplicateDesc([replyDescriptor aeDesc], reply);
        }
    NS_AUTORELEASEPOOL_END
    return err;
}

@implementation NSAppleEventManager (EventHandlers)

- (void) setEventHandler: (id) handler
             andSelector: (SEL) selector
           forEventClass: (AEEventClass) eventClass
              andEventID: (AEEventID) eventID
{
    if (handler == nil || selector == NULL || !loadAE())
        return;

    static __CFOnceToken once;
    CF_ONCE_BEGIN(once)
        handlerRecords = [[NSMutableDictionary alloc] init];
        handlerLock = [[NSRecursiveLock alloc] init];
    CF_ONCE_END(once);

    NSAppleEventHandlerRecord *record = [[[NSAppleEventHandlerRecord alloc] init] autorelease];
    record->target = [handler retain];
    record->selector = selector;
    [handlerLock lock];
    [handlerRecords setObject: record forKey: handlerKey(eventClass, eventID)];
    [handlerLock unlock];
    ae.installHandler(eventClass, eventID, handleAppleEvent, 0, false);
}

- (void) removeEventHandlerForEventClass: (AEEventClass) eventClass andEventID: (AEEventID) eventID {
    if (!loadAE() || handlerRecords == nil)
        return;
    [handlerLock lock];
    [handlerRecords removeObjectForKey: handlerKey(eventClass, eventID)];
    [handlerLock unlock];
    ae.removeHandler(eventClass, eventID, handleAppleEvent, false);
}

// Dispatches an Apple event to the handler registered with this manager for its class and ID, in the calling
// thread, and answers the handler's reply in `reply`. Documented: NSAppleEventManager Class Reference,
// dispatchRawAppleEvent:withRawReply:handlerRefCon:. Only handlers registered with the manager are reached;
// the reference constant is not used, as the manager's handlers take none.
- (OSErr) dispatchRawAppleEvent: (const AppleEvent *) theAppleEvent
                   withRawReply: (AppleEvent *) theReply
                  handlerRefCon: (UInt32) handlerRefcon
{
    if (theAppleEvent == NULL)
        return errAENotAppleEvent;
    if (!loadAE())
        return errAEEventNotHandled;
    return handleAppleEvent(theAppleEvent, theReply, (SRefCon) handlerRefcon);
}

- (NSAppleEventDescriptor *) currentAppleEvent {
    return [[[NSThread currentThread] threadDictionary] objectForKey: kCurrentEventKey];
}

- (NSAppleEventDescriptor *) currentReplyAppleEvent {
    return [[[NSThread currentThread] threadDictionary] objectForKey: kCurrentReplyKey];
}

@end
