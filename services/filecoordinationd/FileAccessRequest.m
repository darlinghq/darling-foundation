#import <Foundation/NSDictionary.h>
#import <Foundation/NSFileManager.h>
#import <Foundation/NSUUID.h>

#include <stdatomic.h>

#import "FileAccessRequest.h"
#import "daemon.h"
#import "logging.h"

// TODO: treat packages as files
// TODO: handle file/directory moving

// The accesses that wait or are under way, in the order they arrived. It is the lock for their `isOngoing` as well.
static NSMutableArray<FileAccessRequest*>* requests = nil;

@interface NSString (PathAdditions)

@property(readonly) NSString* standardizedPath;

- (BOOL)isParentDirectoryOf: (NSString*)path;

@end

@implementation NSString (PathAdditions)

- (NSString*)standardizedPath
{
	NSURL* selfURL = [NSURL fileURLWithPath: self];
	return selfURL.URLByStandardizingPath.URLByResolvingSymlinksInPath.path;
}

- (BOOL)isParentDirectoryOf: (NSString*)path
{
	NSString* withSlash = [self stringByAppendingString: @"/"];
	return [path hasPrefix: withSlash];
}

@end


@implementation FileAccessRequest

@synthesize path = _path;
@synthesize options = _options;
@synthesize reply = _reply;
@synthesize purposeIdentifier = _purposeIdentifier;
@synthesize isOngoing = _isOngoing;

+ (void)initialize
{
	requests = [NSMutableArray new];
}

- (void)dealloc
{
	[_path release];
	[_reply release];
	[_purposeIdentifier release];
	[_accessIdentifier release];
	[super dealloc];
}

- (instancetype)initForPath: (NSString*)path withOptions: (NSUInteger)options reply: (XPCMessage*)reply purposeIdentifier: (NSString*)purposeIdentifier
{
	if (self = [super init]) {
		self.path = path.standardizedPath;
		self.options = options;
		self.reply = reply;
		self.purposeIdentifier = purposeIdentifier;
		_accessIdentifier = [[[NSUUID UUID] UUIDString] copy];
	}
	return self;
}

+ (instancetype)requestForPath: (NSString*)path withOptions: (NSUInteger)options reply: (XPCMessage*)reply purposeIdentifier: (NSString*)purposeIdentifier
{
	return [[[FileAccessRequest alloc] initForPath: path withOptions: options reply: reply purposeIdentifier: purposeIdentifier] autorelease];
}

- (BOOL)isReadOperation
{
	return (self.options & DaemonIntentOperationKindMask) == DaemonIntentOperationKindReading;
}

- (BOOL)isWriteOperation
{
	return (self.options & DaemonIntentOperationKindMask) == DaemonIntentOperationKindWriting;
}

- (NSFileCoordinatorReadingOptions)readingOptions
{
	return _options >> 2;
}

- (NSFileCoordinatorWritingOptions)writingOptions
{
	return _options >> 2;
}

- (BOOL)hasSamePurposeAs: (FileAccessRequest*)request
{
	return [self.purposeIdentifier isEqualToString: request.purposeIdentifier];
}

- (BOOL)affectsChildren
{
	return self.isWriteOperation && (self.writingOptions & (NSFileCoordinatorWritingForDeleting | NSFileCoordinatorWritingForMoving | NSFileCoordinatorWritingForReplacing)) != 0;
}

// Accesses with the same purpose identifier never wait for each other: one can be nested in the other.
// A directory and what is in it only wait for each other when the directory is deleted, moved or replaced.
- (BOOL)conflictsWith: (FileAccessRequest*)request
{
	if ([self hasSamePurposeAs: request]) {
		return NO;
	}
	if ([self.path isEqualToString: request.path]) {
		return self.isWriteOperation || request.isWriteOperation;
	}
	return ([self.path isParentDirectoryOf: request.path] && self.affectsChildren) ||
		([request.path isParentDirectoryOf: self.path] && request.affectsChildren);
}

// Whether this waiting request can go ahead. Requests go in the order they arrived, except that one whose purpose
// already has an access only waits for others that are under way: whoever came first may be waiting for that access.
- (BOOL)canStart
{
	BOOL holdsAccess = NO;
	BOOL isBehind = NO;
	BOOL isEarlier = YES;
	for (FileAccessRequest* request in requests) {
		if (request == self) {
			isEarlier = NO;
		} else if (request.isOngoing) {
			if ([self conflictsWith: request]) {
				return NO;
			}
			holdsAccess = holdsAccess || [self hasSamePurposeAs: request];
		} else if (isEarlier && [self conflictsWith: request]) {
			isBehind = YES;
		}
	}
	return holdsAccess || !isBehind;
}

+ (void)startWaitingRequests
{
	NSMutableArray<FileAccessRequest*>* started = [NSMutableArray array];
	@synchronized(requests) {
		NSUInteger count;
		do {
			// one that starts can let an earlier one of its purpose go ahead
			count = [started count];
			for (FileAccessRequest* request in requests) {
				if (!request.isOngoing && [request canStart]) {
					request.isOngoing = YES;
					[started addObject: request];
				}
			}
		} while ([started count] > count);
	}
	for (FileAccessRequest* request in started) {
		[request askPresenters];
	}
}

- (void)start
{
	@synchronized(requests) {
		[requests addObject: self];
	}
	[FileAccessRequest startWaitingRequests];
}

- (void)askPresenters
{
	NSSet<XPCObject*>* currentClients = nil;
	@synchronized(clients) {
		currentClients = [NSSet setWithSet: clients];
	}
	NSUInteger total = [currentClients count];
	if (total == 0) {
		// the client that made the request is gone too
		[self answer: YES];
		return;
	}

	__block _Atomic NSUInteger responsesReceived = 0;
	__block _Atomic BOOL canProceed = YES;
	for (XPCObject* client in currentClients) {
		[[XPCMessage messageForConnection: client withRawMessage: self.initialPresenterMessageDetails] sendWithReply: ^(NSError* error, XPCMessage* reply) {
			if (error) {
				FCDDebug(@"request %@ received error %@ from a client; continuing...", self, error);
			} else if (![self canProceedWithPresenterResponse: reply]) {
				canProceed = NO;
			}
			if (atomic_fetch_add(&responsesReceived, 1) + 1 == total) {
				[self answer: canProceed];
			}
		}];
	}
}

- (void)answer: (BOOL)canProceed
{
	xpc_dictionary_set_uint64(self.reply.object, DaemonMessageTypeKey, DaemonMessageTypeIntentReply);
	xpc_dictionary_set_uint64(self.reply.object, DaemonIntentReplyResultKey, canProceed ? DaemonIntentReplyResultOk : DaemonIntentReplyResultError);
	if (!canProceed) {
		[self.reply send];
		[self finish];
		return;
	}
	// the client answers when its operation is over; it also is when the client ends
	[self.reply sendWithReply: ^(NSError* error, XPCMessage* completionMessage) {
		FCDDebug(@"request %@ is complete, with error %@ or message %@", self, error, completionMessage);
		[self finish];
	}];
}

- (void)finish
{
	NSSet<XPCObject*>* currentClients = nil;
	@synchronized(clients) {
		currentClients = [NSSet setWithSet: clients];
	}
	for (XPCObject* client in currentClients) {
		// nothing waits for the answer: the presenters' queue can be busy with the next access
		[[XPCMessage messageForConnection: client withRawMessage: self.finalPresenterMessageDetails] sendWithReply: ^(NSError* error, XPCMessage* reply) {}];
	}
	@synchronized(requests) {
		[requests removeObjectIdenticalTo: self];
	}
	[FileAccessRequest startWaitingRequests];
}

- (void)cancel
{
	// TODO
	// cancelling stuff is hard
	FCDUnimplementedMethod();
}

- (BOOL)canProceedWithPresenterResponse: (XPCObject*)presenterResponse
{
	FCDAssert(xpc_dictionary_get_uint64(presenterResponse.object, DaemonMessageTypeKey) == DaemonMessageTypePresenterReply);
	xpc_object_t responseArray = xpc_dictionary_get_value(presenterResponse.object, DaemonPresenterReplyArrayKey);
	size_t nextResponseIndex = 0;

	if (self.isReadOperation && (self.readingOptions & NSFileCoordinatorReadingWithoutChanges) == 0) {
		FCDAssert(xpc_array_get_count(responseArray) == 2);
		xpc_object_t saveDict = xpc_array_get_value(responseArray, nextResponseIndex++);
		FCDAssert(xpc_dictionary_get_uint64(saveDict, DaemonPresenterReplyItemTypeKey) == DaemonPresenterNotificationItemTypeSave);
		if (xpc_dictionary_get_uint64(saveDict, DaemonPresenterReplyItemResultKey) != DaemonPresenterReplyItemResultOk) {
			FCDDebug(@"request %@ can NOT proceed with presenter notification response %@", self, xpc_nsdescription(saveDict));
			return NO;
		}
	} else if (self.isWriteOperation && (self.writingOptions & NSFileCoordinatorWritingForDeleting) != 0) {
		FCDAssert(xpc_array_get_count(responseArray) == 2);
		xpc_object_t deleteDict = xpc_array_get_value(responseArray, nextResponseIndex++);
		FCDAssert(xpc_dictionary_get_uint64(deleteDict, DaemonPresenterReplyItemTypeKey) == DaemonPresenterNotificationItemTypePrepareForDeletion);
		if (xpc_dictionary_get_uint64(deleteDict, DaemonPresenterReplyItemResultKey) != DaemonPresenterReplyItemResultOk) {
			FCDDebug(@"request %@ can NOT proceed with presenter notification response %@", self, xpc_nsdescription(deleteDict));
			return NO;
		}
	} else {
		FCDAssert(xpc_array_get_count(responseArray) == 1);
	}

	xpc_object_t relinquishDict = xpc_array_get_value(responseArray, nextResponseIndex++);
	++nextResponseIndex;
	FCDAssert(xpc_dictionary_get_uint64(relinquishDict, DaemonPresenterReplyItemTypeKey) == (self.isReadOperation ? DaemonPresenterNotificationItemTypeRelinquishToReader : DaemonPresenterNotificationItemTypeRelinquishToWriter));
	if (xpc_dictionary_get_uint64(relinquishDict, DaemonPresenterReplyItemResultKey) != DaemonPresenterReplyItemResultOk) {
		FCDDebug(@"request %@ can NOT proceed with presenter notification response %@", self, xpc_nsdescription(relinquishDict));
		return NO;
	}

	FCDDebug(@"request %@ can proceed with presenter response", self);
	return YES;
}

- (XPCObject*)initialPresenterMessageDetails
{
	xpc_object_t message = xpc_dictionary_create(NULL, NULL, 0);
	xpc_dictionary_set_uint64(message, DaemonMessageTypeKey, DaemonMessageTypePresenterNotification);

	xpc_object_t notificationArray = xpc_array_create(NULL, 0);

	if (self.isReadOperation && (self.readingOptions & NSFileCoordinatorReadingWithoutChanges) == 0) {
		xpc_object_t saveDict = xpc_dictionary_create(NULL, NULL, 0);
		xpc_dictionary_set_uint64(saveDict, DaemonPresenterNotificationItemTypeKey, DaemonPresenterNotificationItemTypeSave);
		xpc_dictionary_set_string(saveDict, DaemonPresenterNotificationItemPathKey, self.path.UTF8String);
		if (self.purposeIdentifier != nil)
			xpc_dictionary_set_string(saveDict, DaemonPresenterNotificationItemPurposeIdentifierKey, self.purposeIdentifier.UTF8String);
		xpc_array_append_value(notificationArray, saveDict);
		xpc_release(saveDict);
	} else if (self.isWriteOperation && (self.writingOptions & NSFileCoordinatorWritingForDeleting) != 0) {
		xpc_object_t deleteDict = xpc_dictionary_create(NULL, NULL, 0);
		xpc_dictionary_set_uint64(deleteDict, DaemonPresenterNotificationItemTypeKey, DaemonPresenterNotificationItemTypePrepareForDeletion);
		xpc_dictionary_set_string(deleteDict, DaemonPresenterNotificationItemPathKey, self.path.UTF8String);
		if (self.purposeIdentifier != nil)
			xpc_dictionary_set_string(deleteDict, DaemonPresenterNotificationItemPurposeIdentifierKey, self.purposeIdentifier.UTF8String);
		xpc_array_append_value(notificationArray, deleteDict);
		xpc_release(deleteDict);
	}

	xpc_object_t relinquishDict = xpc_dictionary_create(NULL, NULL, 0);
	xpc_dictionary_set_uint64(relinquishDict, DaemonPresenterNotificationItemTypeKey, self.isReadOperation ? DaemonPresenterNotificationItemTypeRelinquishToReader : DaemonPresenterNotificationItemTypeRelinquishToWriter);
	xpc_dictionary_set_string(relinquishDict, DaemonPresenterNotificationItemPathKey, self.path.UTF8String);
	xpc_dictionary_set_string(relinquishDict, DaemonPresenterNotificationItemAccessIdentifierKey, _accessIdentifier.UTF8String);
	if (self.purposeIdentifier != nil)
		xpc_dictionary_set_string(relinquishDict, DaemonPresenterNotificationItemPurposeIdentifierKey, self.purposeIdentifier.UTF8String);
	xpc_array_append_value(notificationArray, relinquishDict);
	xpc_release(relinquishDict);

	xpc_dictionary_set_value(message, DaemonPresenterNotificationArrayKey, notificationArray);
	xpc_release(notificationArray);

	XPCObject* messageObject = [XPCObject objectWithXPCObject: message];
	xpc_release(message);
	return messageObject;
}

- (XPCObject*)finalPresenterMessageDetails
{
	xpc_object_t message = xpc_dictionary_create(NULL, NULL, 0);
	xpc_dictionary_set_uint64(message, DaemonMessageTypeKey, DaemonMessageTypePresenterNotification);

	xpc_object_t notificationArray = xpc_array_create(NULL, 0);

	xpc_dictionary_set_value(message, DaemonPresenterNotificationArrayKey, notificationArray);
	xpc_release(notificationArray);

	xpc_object_t regainDict = xpc_dictionary_create(NULL, NULL, 0);
	xpc_dictionary_set_uint64(regainDict, DaemonPresenterNotificationItemTypeKey, DaemonPresenterNotificationItemTypeReacquireAccess);
	xpc_dictionary_set_string(regainDict, DaemonPresenterNotificationItemPathKey, self.path.UTF8String);
	xpc_dictionary_set_string(regainDict, DaemonPresenterNotificationItemAccessIdentifierKey, _accessIdentifier.UTF8String);
	if (self.purposeIdentifier != nil)
		xpc_dictionary_set_string(regainDict, DaemonPresenterNotificationItemPurposeIdentifierKey, self.purposeIdentifier.UTF8String);
	xpc_array_append_value(notificationArray, regainDict);
	xpc_release(regainDict);

	if (self.isWriteOperation && (self.writingOptions & (NSFileCoordinatorWritingForMoving | NSFileCoordinatorWritingForDeleting)) == 0) {
		xpc_object_t modDict = xpc_dictionary_create(NULL, NULL, 0);
		xpc_dictionary_set_uint64(modDict, DaemonPresenterNotificationItemTypeKey, DaemonPresenterNotificationItemTypeDidChange);
		xpc_dictionary_set_string(modDict, DaemonPresenterNotificationItemPathKey, self.path.UTF8String);
		if (self.purposeIdentifier != nil)
			xpc_dictionary_set_string(modDict, DaemonPresenterNotificationItemPurposeIdentifierKey, self.purposeIdentifier.UTF8String);
		xpc_array_append_value(notificationArray, modDict);
		xpc_release(modDict);
	}

	XPCObject* messageObject = [XPCObject objectWithXPCObject: message];
	xpc_release(message);
	return messageObject;
}

@end
