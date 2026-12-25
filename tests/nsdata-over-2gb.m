// Copyright (C) 2026 Lubos Dolezel
// Data lengths of 2 GB and more are ordinary on 64-bit macOS (observed on 10.14.4); on i386 and for lengths that
// cannot be allocated, the request fails: an initializer returns nil, a growth raises NSMallocException.
#import <Foundation/Foundation.h>
#include <stdio.h>

static int failures;
#define CHECK(x) do { if (!(x)) { printf("FAIL line %d: %s\n", __LINE__, #x); failures++; } } while (0)

int main(void) {
	@autoreleasepool {
#ifdef __LP64__
		// neither call writes the memory, so this stays small in resident size
		NSMutableData *data = [[NSMutableData alloc] initWithCapacity:0x80000000UL];
		CHECK(data != nil && [data length] == 0);
		[data release];
		data = [[NSMutableData alloc] initWithLength:0x80000001UL];
		CHECK(data != nil && [data length] == 0x80000001UL);
		[data release];
		#else
		CHECK([[[NSMutableData alloc] initWithCapacity:0x80000000UL] autorelease] == nil);
		CHECK([[[NSMutableData alloc] initWithLength:0x80000000UL] autorelease] == nil);
#endif
		CHECK([[[NSMutableData alloc] initWithCapacity:NSUIntegerMax - 16] autorelease] == nil);
		CHECK([[[NSMutableData alloc] initWithLength:NSUIntegerMax - 16] autorelease] == nil);
		BOOL raised = NO;
		NSMutableData *small = [NSMutableData dataWithLength:16];
		@try { [small increaseLengthBy:NSUIntegerMax / 2]; }
		@catch (NSException *e) { raised = [[e name] isEqualToString:NSMallocException]; }
		CHECK(raised && [small length] == 16);
	}
	printf("%d failed\n", failures);
	return failures != 0;
}
