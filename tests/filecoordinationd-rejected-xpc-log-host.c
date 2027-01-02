// SPDX-License-Identifier: GPL-3.0-or-later
// Host test for filecoordinationd rejected-XPC-message formatting in services/filecoordinationd/daemon.m.
#include <assert.h>
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

struct _xpc_type_s { int tag; };
typedef const struct _xpc_type_s* xpc_type_t;

static const struct _xpc_type_s _xpc_type_connection = { 1 };
static const struct _xpc_type_s _xpc_type_endpoint = { 2 };
static const struct _xpc_type_s _xpc_type_null = { 3 };
static const struct _xpc_type_s _xpc_type_bool = { 4 };
static const struct _xpc_type_s _xpc_type_int64 = { 5 };
static const struct _xpc_type_s _xpc_type_uint64 = { 6 };
static const struct _xpc_type_s _xpc_type_double = { 7 };
static const struct _xpc_type_s _xpc_type_date = { 8 };
static const struct _xpc_type_s _xpc_type_data = { 9 };
static const struct _xpc_type_s _xpc_type_string = { 10 };
static const struct _xpc_type_s _xpc_type_uuid = { 11 };
static const struct _xpc_type_s _xpc_type_fd = { 12 };
static const struct _xpc_type_s _xpc_type_shmem = { 13 };
static const struct _xpc_type_s _xpc_type_array = { 14 };
static const struct _xpc_type_s _xpc_type_dictionary = { 15 };
static const struct _xpc_type_s _xpc_type_error = { 16 };
static const struct _xpc_type_s _xpc_type_pointer = { 17 };
static const struct _xpc_type_s _xpc_type_custom_unknown = { 99 };

#define XPC_TYPE_CONNECTION (&_xpc_type_connection)
#define XPC_TYPE_ENDPOINT (&_xpc_type_endpoint)
#define XPC_TYPE_NULL (&_xpc_type_null)
#define XPC_TYPE_BOOL (&_xpc_type_bool)
#define XPC_TYPE_INT64 (&_xpc_type_int64)
#define XPC_TYPE_UINT64 (&_xpc_type_uint64)
#define XPC_TYPE_DOUBLE (&_xpc_type_double)
#define XPC_TYPE_DATE (&_xpc_type_date)
#define XPC_TYPE_DATA (&_xpc_type_data)
#define XPC_TYPE_STRING (&_xpc_type_string)
#define XPC_TYPE_UUID (&_xpc_type_uuid)
#define XPC_TYPE_FD (&_xpc_type_fd)
#define XPC_TYPE_SHMEM (&_xpc_type_shmem)
#define XPC_TYPE_ARRAY (&_xpc_type_array)
#define XPC_TYPE_DICTIONARY (&_xpc_type_dictionary)
#define XPC_TYPE_ERROR (&_xpc_type_error)
#define XPC_TYPE_POINTER (&_xpc_type_pointer)

#include HELPERS_INC

int main(void) {
	char buf[256];
	const char* secretPath = "/example/Documents/PrivateFile.pdf";

	// 1. Rejected dictionary message with uint64 message_type: includes reason, xpc_type, message_type, never payload/path.
	size_t n = fcdFormatRejectedXPCMessage(buf, sizeof(buf), "invalid message or message sequence", XPC_TYPE_DICTIONARY, true, 99);
	assert(n == strlen("invalid message or message sequence (xpc_type=dictionary, message_type=99)"));
	assert(strcmp(buf, "invalid message or message sequence (xpc_type=dictionary, message_type=99)") == 0);
	assert(strstr(buf, secretPath) == NULL);
	assert(strstr(buf, "PrivateFile") == NULL);

	// 1b. Rejected dictionary message with missing/wrong-type message_type: omits message_type rather than logging 0.
	n = fcdFormatRejectedXPCMessage(buf, sizeof(buf), "invalid message or message sequence", XPC_TYPE_DICTIONARY, false, 0);
	assert(strcmp(buf, "invalid message or message sequence (xpc_type=dictionary)") == 0);
	assert(strstr(buf, "message_type=") == NULL);
	assert(strstr(buf, secretPath) == NULL);

	// 2. Unexpected non-dictionary/non-error message: includes reason and xpc_type only.
	n = fcdFormatRejectedXPCMessage(buf, sizeof(buf), "unexpected non-dictionary/non-error message from libxpc", XPC_TYPE_STRING, false, 0);
	assert(strcmp(buf, "unexpected non-dictionary/non-error message from libxpc (xpc_type=string)") == 0);
	assert(strstr(buf, "message_type=") == NULL);
	assert(strstr(buf, secretPath) == NULL);

	// 3. Unexpected non-connection message in main handler.
	n = fcdFormatRejectedXPCMessage(buf, sizeof(buf), "unexpected non-connection message in main connection event handler", XPC_TYPE_ERROR, false, 0);
	assert(strcmp(buf, "unexpected non-connection message in main connection event handler (xpc_type=error)") == 0);

	// 4. All XPC_TYPE_* mappings and unknown/NULL fallback.
	assert(strcmp(fcdXPCTypeName(XPC_TYPE_CONNECTION), "connection") == 0);
	assert(strcmp(fcdXPCTypeName(XPC_TYPE_ENDPOINT), "endpoint") == 0);
	assert(strcmp(fcdXPCTypeName(XPC_TYPE_NULL), "null") == 0);
	assert(strcmp(fcdXPCTypeName(XPC_TYPE_BOOL), "bool") == 0);
	assert(strcmp(fcdXPCTypeName(XPC_TYPE_INT64), "int64") == 0);
	assert(strcmp(fcdXPCTypeName(XPC_TYPE_UINT64), "uint64") == 0);
	assert(strcmp(fcdXPCTypeName(XPC_TYPE_DOUBLE), "double") == 0);
	assert(strcmp(fcdXPCTypeName(XPC_TYPE_DATE), "date") == 0);
	assert(strcmp(fcdXPCTypeName(XPC_TYPE_DATA), "data") == 0);
	assert(strcmp(fcdXPCTypeName(XPC_TYPE_STRING), "string") == 0);
	assert(strcmp(fcdXPCTypeName(XPC_TYPE_UUID), "uuid") == 0);
	assert(strcmp(fcdXPCTypeName(XPC_TYPE_FD), "fd") == 0);
	assert(strcmp(fcdXPCTypeName(XPC_TYPE_SHMEM), "shmem") == 0);
	assert(strcmp(fcdXPCTypeName(XPC_TYPE_ARRAY), "array") == 0);
	assert(strcmp(fcdXPCTypeName(XPC_TYPE_DICTIONARY), "dictionary") == 0);
	assert(strcmp(fcdXPCTypeName(XPC_TYPE_ERROR), "error") == 0);
	assert(strcmp(fcdXPCTypeName(XPC_TYPE_POINTER), "pointer") == 0);
	assert(strcmp(fcdXPCTypeName(&_xpc_type_custom_unknown), "unknown") == 0);
	assert(strcmp(fcdXPCTypeName(NULL), "unknown") == 0);

	// 5. Defensive edge cases: NULL reason, NULL/zero buffer, truncation.
	n = fcdFormatRejectedXPCMessage(buf, sizeof(buf), NULL, NULL, false, 0);
	assert(strcmp(buf, "unknown (xpc_type=unknown)") == 0);
	assert(n == strlen(buf));

	assert(fcdFormatRejectedXPCMessage(NULL, sizeof(buf), "r", XPC_TYPE_DATA, false, 0) == 0);
	assert(fcdFormatRejectedXPCMessage(buf, 0, "r", XPC_TYPE_DATA, false, 0) == 0);

	char tiny[12];
	n = fcdFormatRejectedXPCMessage(tiny, sizeof(tiny), "invalid", XPC_TYPE_DATA, false, 0);
	assert(tiny[sizeof(tiny) - 1] == '\0');
	assert(n > sizeof(tiny) - 1);

	printf("PASS: filecoordinationd-rejected-xpc-log-host\n");
	return 0;
}
