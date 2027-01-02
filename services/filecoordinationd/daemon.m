#import <Foundation/NSSet.h>
#import <Foundation/NSDictionary.h>

#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>

#import "daemon.h"
#import "XPCObject.h"
#import "FileAccessRequest.h"
#import "logging.h"

NSMutableSet<XPCObject*>* clients = nil;

static const char* fcdXPCTypeName(xpc_type_t type) {
	if (type == XPC_TYPE_CONNECTION) return "connection";
	if (type == XPC_TYPE_ENDPOINT) return "endpoint";
	if (type == XPC_TYPE_NULL) return "null";
	if (type == XPC_TYPE_BOOL) return "bool";
	if (type == XPC_TYPE_INT64) return "int64";
	if (type == XPC_TYPE_UINT64) return "uint64";
	if (type == XPC_TYPE_DOUBLE) return "double";
	if (type == XPC_TYPE_DATE) return "date";
	if (type == XPC_TYPE_DATA) return "data";
	if (type == XPC_TYPE_STRING) return "string";
	if (type == XPC_TYPE_UUID) return "uuid";
	if (type == XPC_TYPE_FD) return "fd";
	if (type == XPC_TYPE_SHMEM) return "shmem";
	if (type == XPC_TYPE_ARRAY) return "array";
	if (type == XPC_TYPE_DICTIONARY) return "dictionary";
	if (type == XPC_TYPE_ERROR) return "error";
	if (type == XPC_TYPE_POINTER) return "pointer";
	return "unknown";
}

static size_t fcdFormatRejectedXPCMessage(char* buffer, size_t bufferSize, const char* reason, xpc_type_t xpcType, bool hasDaemonMessageType, uint64_t daemonMessageType) {
	if (buffer == NULL || bufferSize == 0) {
		return 0;
	}
	const char* safeReason = (reason != NULL) ? reason : "unknown";
	const char* typeName = fcdXPCTypeName(xpcType);
	int written = 0;
	if (hasDaemonMessageType) {
		written = snprintf(buffer, bufferSize, "%s (xpc_type=%s, message_type=%llu)", safeReason, typeName, (unsigned long long)daemonMessageType);
	} else {
		written = snprintf(buffer, bufferSize, "%s (xpc_type=%s)", safeReason, typeName);
	}
	if (written < 0) {
		buffer[0] = '\0';
		return 0;
	}
	return (size_t)written;
}

static void handleXPCError(xpc_object_t error) {
	char* desc = xpc_copy_description(error);
	FCDLog(@"Unknown XPC error: %s", desc);
	free(desc);
};

static void handleIntent(XPCMessage* reply, NSString* path, NSUInteger options, NSString* purposeIdentifier) {
	FileAccessRequest* request = [FileAccessRequest requestForPath: path withOptions: options reply: reply purposeIdentifier: purposeIdentifier];
	[request start];
};

static void handleWillMoveToURLNotification(NSString* oldPath, NSString* newPath) {
	FCDUnimplementedFunction();
};

static void handleDidMoveToURLNotification(NSString* oldPath, NSString* newPath) {
	FCDUnimplementedFunction();
};

static void handleDidChangeUbiquityAttributes(NSString* path, NSSet<NSURLResourceKey>* attributes) {
	FCDUnimplementedFunction();
};

static void handleNotification(DaemonNotificationType type, NSString* path, xpc_object_t details) {
	switch (type) {
		case DaemonNotificationTypeWillMoveToURL: {
			NSString* newPath = [NSString stringWithUTF8String: xpc_dictionary_get_string(details, DaemonNotificationDetailsNewPathKey)];

			handleWillMoveToURLNotification(path, newPath);
		} break;
		case DaemonNotificationTypeDidMoveToURL: {
			NSString* newPath = [NSString stringWithUTF8String: xpc_dictionary_get_string(details, DaemonNotificationDetailsNewPathKey)];

			handleDidMoveToURLNotification(path, newPath);
		} break;
		case DaemonNotificationTypeDidChangeUbiquityAttributes: {
			NSMutableSet<NSURLResourceKey>* attributes = [NSMutableSet set];

			xpc_array_apply(xpc_dictionary_get_value(details, DaemonNotificationDetailsChangedAttributesKey), ^bool(size_t index, xpc_object_t value) {
				[attributes addObject: [NSString stringWithUTF8String: xpc_string_get_string_ptr(value)]];
				return true;
			});

			handleDidChangeUbiquityAttributes(path, [NSSet setWithSet: attributes]);
		} break;
		default: {
			// invalid message
		} break;
	}
};

static void handleNewConnection(xpc_connection_t connection) {
	XPCObject* connectionObject = [XPCObject objectWithXPCObject: connection];
	@synchronized(clients) {
		FCDDebug(@"new client: %@", connectionObject);
		[clients addObject: connectionObject];
	}

	xpc_connection_set_event_handler(connection, ^(xpc_object_t object) {
		@autoreleasepool {
			FCDDebug(@"received message from client %@: %@", connectionObject, xpc_nsdescription(object));
			xpc_type_t type = xpc_get_type(object);
			if (type == XPC_TYPE_ERROR) {
				if (object == XPC_ERROR_CONNECTION_INVALID) {
					// drop this client, it's no longer valid
					@synchronized(clients) {
						FCDDebug(@"dropping client %@", connectionObject);
						[clients removeObject: connectionObject];
					}
				} else {
					handleXPCError(object);
				}
			} else if (type == XPC_TYPE_DICTIONARY) {
				xpc_object_t mtVal = xpc_dictionary_get_value(object, DaemonMessageTypeKey);
				bool hasType = (mtVal != NULL && xpc_get_type(mtVal) == XPC_TYPE_UINT64);
				DaemonMessageType messageType = hasType ? (DaemonMessageType)xpc_uint64_get_value(mtVal) : DaemonMessageTypeInvalid;

				switch (messageType) {
					case DaemonMessageTypeIntent: {
						NSString* path = [NSString stringWithUTF8String: xpc_dictionary_get_string(object, DaemonIntentPathKey)];
						NSUInteger options = xpc_dictionary_get_uint64(object, DaemonIntentOptionsKey);
						NSString* purposeIdentifier = [NSString stringWithUTF8String: xpc_dictionary_get_string(object, DaemonIntentPurposeIdentifierKey)];
						XPCMessage* reply = [XPCMessage messageInReplyTo: [XPCMessage messageForConnection: connectionObject withRawMessage: [XPCObject objectWithXPCObject: object]]];

						handleIntent(reply, path, options, purposeIdentifier);
					} break;
					case DaemonMessageTypeNotification: {
						DaemonNotificationType type = xpc_dictionary_get_uint64(object, DaemonNotificationTypeKey);
						NSString* path = [NSString stringWithUTF8String: xpc_dictionary_get_string(object, DaemonNotificationPathKey)];
						xpc_object_t details = xpc_dictionary_get_value(object, DaemonNotificationDetailsKey);

						handleNotification(type, path, details);
					} break;
					default: {
						// invalid message and/or message sequence
						char rejected[256];
						fcdFormatRejectedXPCMessage(rejected, sizeof(rejected), "invalid message or message sequence", type, hasType, (uint64_t)messageType);
						FCDLog(@"rejected XPC message from client %@: %s", connectionObject, rejected);
					} break;
				}
			} else {
				// huh?
				char rejected[256];
				fcdFormatRejectedXPCMessage(rejected, sizeof(rejected), "unexpected non-dictionary/non-error message from libxpc", type, false, 0);
				FCDLog(@"rejected XPC message from client %@: %s", connectionObject, rejected);
			}
		}
	});
	xpc_connection_resume(connection);
};

int main(int argc, char** argv) {
	// our libxpc's `xpc_main` is not working yet
	//xpc_main(handle_new_connection);

	clients = [NSMutableSet new];

	dispatch_queue_t queue = dispatch_queue_create(DAEMON_SERVICE_NAME ".connection-queue", DISPATCH_QUEUE_CONCURRENT);
	xpc_connection_t server = xpc_connection_create_mach_service(DAEMON_SERVICE_NAME, queue, XPC_CONNECTION_MACH_SERVICE_LISTENER);

	xpc_connection_set_event_handler(server, ^(xpc_object_t connection) {
		xpc_type_t type = xpc_get_type(connection);
		if (type == XPC_TYPE_CONNECTION) {
			handleNewConnection(connection);
		} else {
			// huh?
			char rejected[256];
			fcdFormatRejectedXPCMessage(rejected, sizeof(rejected), "unexpected non-connection message in main connection event handler", type, false, 0);
			FCDLog(@"rejected XPC message: %s", rejected);
		}
	});
	xpc_connection_resume(server);

	FCDStartAppleArbiter();

	dispatch_main();
	return 0;
};
