/* SPDX-License-Identifier: GPL-3.0-only */
/* Copyright (C) 2026 Darling Developers */

#import <Foundation/Foundation.h>
#include <stdio.h>

@interface NSXPCInterface (PrivateTestSPI)
- (Class)_returnClassForSelector:(SEL)selector;
@end

@protocol XPCBlockReturnSvc
- (void)pingWithReply:(void (^)(NSString *value))reply;
- (void)middle:(NSString *)a reply:(void (^)(NSNumber *n))reply tail:(NSData *)b;
- (NSProgress *)download:(NSURL *)url withReply:(void (^)(NSError *err))reply;
@end

static int failures = 0;
#define CHECK(cond, msg) do { \
	if (!(cond)) { \
		fprintf(stderr, "FAIL line %d: %s\n", __LINE__, msg); \
		failures++; \
	} \
} while (0)

int main(void)
{
	@autoreleasepool {
		NSXPCInterface *iface = [NSXPCInterface interfaceWithProtocol:@protocol(XPCBlockReturnSvc)];
		CHECK(iface != nil, "NSXPCInterface created");

		NSMethodSignature *pingReply = [iface replyBlockSignatureForSelector:@selector(pingWithReply:)];
		CHECK(pingReply != nil, "pingWithReply: has reply block signature");
		CHECK(pingReply.numberOfArguments == 2, "pingWithReply: reply block has 2 args");
		CHECK([iface _returnClassForSelector:@selector(pingWithReply:)] == nil, "void selector has nil return class");

		NSMethodSignature *midReply = [iface replyBlockSignatureForSelector:@selector(middle:reply:tail:)];
		CHECK(midReply != nil, "middle:reply:tail: has reply block signature");
		CHECK(midReply.numberOfArguments == 2, "middle:reply:tail: reply block has 2 args");

		NSMethodSignature *dlReply = [iface replyBlockSignatureForSelector:@selector(download:withReply:)];
		CHECK(dlReply != nil, "download:withReply: has reply block signature");
		CHECK(dlReply.numberOfArguments == 2, "download:withReply: reply block has 2 args");
		CHECK([iface _returnClassForSelector:@selector(download:withReply:)] == [NSProgress class],
			"download:withReply: return class is NSProgress");

		if (failures != 0) {
			fprintf(stderr, "FAIL nsxpcinterface-block-and-return-class: %d\n", failures);
			return 1;
		}
		printf("PASS: nsxpcinterface-block-and-return-class\n");
		return 0;
	}
}
