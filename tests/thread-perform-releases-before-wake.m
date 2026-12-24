// Copyright (C) 2026 Lubos Dolezel
// SPDX-License-Identifier: GPL-3.0-or-later
//
// -performSelector:onThread:withObject:waitUntilDone:YES retains the receiver and the argument until the
// selector has been performed. When the call returns, those references must already be given back: a caller
// that waits may pass an object that does not outlive its own stack frame (such as a block that was never
// copied), so the performing thread must not touch it after waking the caller.
// Built with manual reference counting (no -fobjc-arc).
#import <Foundation/Foundation.h>
#include <stdio.h>
#include <unistd.h>

static NSThread *callerThread;
static volatile int releasedOnWorker;

@interface Probe : NSObject
@end
@implementation Probe
- (oneway void)release
{
	// the perform's own release happens on the worker; slow it down so a caller that is woken first
	// would look before it ends
	if ([NSThread currentThread] != callerThread)
	{
		usleep(50000);
		releasedOnWorker++;
	}
	[super release];
}
@end

@interface Worker : NSObject
@end
@implementation Worker
- (void)loop:(id)unused
{
	@autoreleasepool {
		[NSTimer scheduledTimerWithTimeInterval:1000 target:self selector:@selector(loop:) userInfo:nil repeats:YES];
		[[NSRunLoop currentRunLoop] run];
	}
}
- (void)work:(id)arg
{
}
- (void)runBlock:(void (^)(void))block
{
	block();
}
@end

int main(void)
{
	@autoreleasepool {
		callerThread = [NSThread currentThread];
		Worker *w = [[Worker alloc] init];
		NSThread *t = [[NSThread alloc] initWithTarget:w selector:@selector(loop:) object:nil];
		[t start];
		usleep(200000);
		int fail = 0;

		for (int i = 0; i < 5; i++)
		{
			Probe *p = [[Probe alloc] init];
			releasedOnWorker = 0;
			[w performSelector:@selector(work:) onThread:t withObject:p waitUntilDone:YES];
			if (releasedOnWorker != 1)
			{
				printf("FAIL: argument not released by the worker before the call returned (round %d, %d)\n", i, releasedOnWorker);
				fail = 1;
			}
			if ([p retainCount] != 1)
			{
				printf("FAIL: retain count %lu after the call\n", (unsigned long)[p retainCount]);
				fail = 1;
			}
			[p release];
		}

		// a block that was never copied lives in this frame; the worker must be done with it on return
		for (int i = 0; i < 2000; i++)
		{
			__block int ran = 0;
			int base = i;
			[w performSelector:@selector(runBlock:) onThread:t withObject:^{ ran = base + 1; } waitUntilDone:YES];
			if (ran != i + 1)
			{
				printf("FAIL: block did not run (round %d)\n", i);
				fail = 1;
				break;
			}
			// reuse the stack the block occupied
			volatile char scratch[256];
			for (int k = 0; k < 256; k++)
				scratch[k] = (char)(0xA5 ^ k);
			(void)scratch;
		}

		printf(fail ? "FAIL\n" : "PASS: the perform gives back its references before the waiting caller resumes\n");
		return fail;
	}
}
