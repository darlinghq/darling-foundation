/*
 * Copyright (C) 2026 Lubos Dolezel
 *
 * The starting state of NSProcessInfo's sudden-termination counter: a process starts with sudden termination
 * disabled, so the private -_suddenTerminationDisablingCount reads 1; one -enableSuddenTermination balances that and
 * the count reads 0, and it keeps reading 0 afterwards. (An application whose Info.plist sets
 * NSSupportsSuddenTermination to YES is enabled by AppKit at launch, not by Foundation.)
 * Run on macOS 10.14.4 it gives the same results.
 */
#import <Foundation/Foundation.h>
#include <stdio.h>

@interface NSProcessInfo (NSSuddenTerminationPrivate)
- (NSInteger)_suddenTerminationDisablingCount;
@end

static int failures;
#define CHECK(cond) do { if (!(cond)) { printf("FAIL line %d: %s\n", __LINE__, #cond); failures++; } } while (0)

int main(void)
{
	@autoreleasepool {
		NSProcessInfo *info = [NSProcessInfo processInfo];
		CHECK([info _suddenTerminationDisablingCount] == 1);
		[info disableSuddenTermination];
		CHECK([info _suddenTerminationDisablingCount] == 1);
		[info enableSuddenTermination];
		CHECK([info _suddenTerminationDisablingCount] == 1);
		[info enableSuddenTermination];
		CHECK([info _suddenTerminationDisablingCount] == 0);
		[info disableSuddenTermination];
		CHECK([info _suddenTerminationDisablingCount] == 0);
	}
	if (failures == 0)
		printf("PASS: NSProcessInfo sudden termination starting state\n");
	return failures != 0;
}
