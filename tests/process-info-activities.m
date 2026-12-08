/*
 * Copyright (C) 2026 Lubos Dolezel
 *
 * NSProcessInfo activities: begin returns a token, end and the perform
 * variants run the block exactly once, the option constants have their
 * documented values, and the power-state notification name is exported.
 */
#import <Foundation/Foundation.h>
#include <pthread.h>
#include <stdio.h>

// QUIRK: exercises -[NSProcessInfo _suddenTerminationDisablingCount] implemented in src/NSProcessInfo.m.
@interface NSProcessInfo (NSSuddenTerminationPrivate)
- (NSInteger)_suddenTerminationDisablingCount;
@end

enum {
	SUDDEN_THREADS = 4,
	SUDDEN_ITERS = 1000,
};

struct sudden_barrier {
	pthread_mutex_t lock;
	pthread_cond_t cond;
	int ready;
	int go;
};

struct sudden_worker_ctx {
	NSProcessInfo *info;
	struct sudden_barrier *barrier;
	int enable;
	int iters;
};

static void *sudden_term_worker(void *arg)
{
	struct sudden_worker_ctx *ctx = (struct sudden_worker_ctx *)arg;
	pthread_mutex_lock(&ctx->barrier->lock);
	ctx->barrier->ready++;
	if (ctx->barrier->ready == SUDDEN_THREADS)
		pthread_cond_broadcast(&ctx->barrier->cond);
	while (!ctx->barrier->go)
		pthread_cond_wait(&ctx->barrier->cond, &ctx->barrier->lock);
	pthread_mutex_unlock(&ctx->barrier->lock);

	for (int i = 0; i < ctx->iters; i++) {
		if (ctx->enable)
			[ctx->info enableSuddenTermination];
		else
			[ctx->info disableSuddenTermination];
	}
	return NULL;
}

static int failures;
#define CHECK(cond) do { if (!(cond)) { printf("FAIL line %d: %s\n", __LINE__, #cond); failures++; } } while (0)

int main(void)
{
	@autoreleasepool {
		NSProcessInfo *info = [NSProcessInfo processInfo];

		id token = [info beginActivityWithOptions:NSActivityUserInitiated reason:@"test"];
		CHECK(token != nil);
		[info endActivity:token];

		__block int ran = 0;
		[info performActivityWithOptions:NSActivityBackground reason:@"test" usingBlock:^{ ran++; }];
		CHECK(ran == 1);

		__block BOOL expired = YES;
		[info performExpiringActivityWithReason:@"test" usingBlock:^(BOOL e) { expired = e; }];
		CHECK(!expired);

		CHECK(NSActivityIdleDisplaySleepDisabled == (1ULL << 40));
		CHECK(NSActivityIdleSystemSleepDisabled == (1ULL << 20));
		CHECK(NSActivitySuddenTerminationDisabled == (1ULL << 14));
		CHECK(NSActivityAutomaticTerminationDisabled == (1ULL << 15));
		CHECK(NSActivityUserInitiated == (0x00FFFFFFULL | NSActivityIdleSystemSleepDisabled));
		CHECK(NSActivityBackground == 0xFFULL);
		CHECK(NSActivityLatencyCritical == 0xFF00000000ULL);

		CHECK([NSProcessInfoPowerStateDidChangeNotification length] > 0);

		// The starting state: one disable is outstanding, so the private
		// _suddenTerminationDisablingCount reads 1, and it reads 0 from the moment the count first reaches 0.
		CHECK([info _suddenTerminationDisablingCount] == 1);

		// Concurrent calls: SUDDEN_THREADS * SUDDEN_ITERS disables are all counted, so with one enable fewer from
		// the threads the count is 2, and it takes two more enables to reach 0.
		struct sudden_barrier disable_barrier = { PTHREAD_MUTEX_INITIALIZER, PTHREAD_COND_INITIALIZER, 0, 0 };
		struct sudden_worker_ctx disable_ctx = { info, &disable_barrier, 0, SUDDEN_ITERS };
		pthread_t threads[SUDDEN_THREADS];
		for (int i = 0; i < SUDDEN_THREADS; i++)
			CHECK(pthread_create(&threads[i], NULL, sudden_term_worker, &disable_ctx) == 0);
		pthread_mutex_lock(&disable_barrier.lock);
		while (disable_barrier.ready < SUDDEN_THREADS)
			pthread_cond_wait(&disable_barrier.cond, &disable_barrier.lock);
		disable_barrier.go = 1;
		pthread_cond_broadcast(&disable_barrier.cond);
		pthread_mutex_unlock(&disable_barrier.lock);
		for (int i = 0; i < SUDDEN_THREADS; i++)
			pthread_join(threads[i], NULL);
		CHECK([info _suddenTerminationDisablingCount] == 1);

		struct sudden_barrier enable_barrier = { PTHREAD_MUTEX_INITIALIZER, PTHREAD_COND_INITIALIZER, 0, 0 };
		struct sudden_worker_ctx enable_ctx = { info, &enable_barrier, 1, SUDDEN_ITERS };
		struct sudden_worker_ctx enable_last_ctx = { info, &enable_barrier, 1, SUDDEN_ITERS - 1 };
		for (int i = 0; i < SUDDEN_THREADS; i++)
			CHECK(pthread_create(&threads[i], NULL, sudden_term_worker, i == SUDDEN_THREADS - 1 ? &enable_last_ctx : &enable_ctx) == 0);
		pthread_mutex_lock(&enable_barrier.lock);
		while (enable_barrier.ready < SUDDEN_THREADS)
			pthread_cond_wait(&enable_barrier.cond, &enable_barrier.lock);
		enable_barrier.go = 1;
		pthread_cond_broadcast(&enable_barrier.cond);
		pthread_mutex_unlock(&enable_barrier.lock);
		for (int i = 0; i < SUDDEN_THREADS; i++)
			pthread_join(threads[i], NULL);
		CHECK([info _suddenTerminationDisablingCount] == 1);
		[info enableSuddenTermination];
		CHECK([info _suddenTerminationDisablingCount] == 1);
		[info enableSuddenTermination];
		CHECK([info _suddenTerminationDisablingCount] == 0);

		// Once it has been 0 it stays 0, and an enable without a disable to balance is ignored (and logged).
		[info enableSuddenTermination];
		CHECK([info _suddenTerminationDisablingCount] == 0);
		[info disableSuddenTermination];
		CHECK([info _suddenTerminationDisablingCount] == 0);
		[info enableSuddenTermination];
		CHECK([info _suddenTerminationDisablingCount] == 0);
		[info disableAutomaticTermination:@"test"];
		[info enableAutomaticTermination:@"test"];
		info.automaticTerminationSupportEnabled = YES;
		CHECK(info.automaticTerminationSupportEnabled);
		info.automaticTerminationSupportEnabled = NO;
		CHECK(!info.automaticTerminationSupportEnabled);
	}
	if (failures == 0)
		printf("PASS: NSProcessInfo activities and termination calls\n");
	return failures != 0;
}
