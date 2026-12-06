/* NSData: an atomic write with NSDataWritingWithoutOverwriting never replaces a file that appears while it
   is writing. Two threads write the same destination at once; exactly one of them may succeed, the other
   must fail with NSFileWriteFileExistsError, and the file holds the winner's bytes. */
#import <Foundation/Foundation.h>
#include <pthread.h>
#include <sched.h>
#include <unistd.h>

static int failures;
#define CHECK(c, ...) do { if (!(c)) { printf("FAIL: line %d: ", __LINE__); printf(__VA_ARGS__); printf("\n"); failures++; } } while (0)

enum { kRounds = 300, kSize = 1 << 20 };

static NSString *gPath;
static NSData *gData[2];
static volatile int gReady;  /* Darwin has no pthread_barrier_t */
static BOOL gOK[2];
static NSInteger gCode[2];

static void *writer(void *arg)
{
    long i = (long)arg;
    @autoreleasepool {
        __sync_fetch_and_add(&gReady, 1);
        while (gReady < 2) sched_yield();
        NSError *err = nil;
        gOK[i] = [gData[i] writeToFile:gPath options:NSDataWritingAtomic | NSDataWritingWithoutOverwriting error:&err];
        gCode[i] = gOK[i] ? 0 : [err code];
    }
    return NULL;
}

int main(void) {
    @autoreleasepool {
        NSString *dir = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"nswo-%d", getpid()]];
        [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:NULL];
        gPath = [dir stringByAppendingPathComponent:@"target"];
        for (int i = 0; i < 2; i++) {
            NSMutableData *d = [NSMutableData dataWithLength:kSize];
            memset([d mutableBytes], 'a' + i, kSize);
            gData[i] = d;
        }
        int bothWon = 0, noWinner = 0, badCode = 0, badContent = 0, stray = 0;
        for (int round = 0; round < kRounds; round++) {
            [[NSFileManager defaultManager] removeItemAtPath:gPath error:NULL];
            pthread_t t[2];
            gReady = 0;
            for (long i = 0; i < 2; i++) pthread_create(&t[i], NULL, writer, (void *)i);
            for (int i = 0; i < 2; i++) pthread_join(t[i], NULL);
            if (gOK[0] && gOK[1]) bothWon++;
            else if (!gOK[0] && !gOK[1]) noWinner++;
            else {
                int loser = gOK[0] ? 1 : 0;
                if (gCode[loser] != NSFileWriteFileExistsError) badCode++;
                if (![[NSData dataWithContentsOfFile:gPath] isEqualToData:gData[1 - loser]]) badContent++;
            }
            if ([[[NSFileManager defaultManager] contentsOfDirectoryAtPath:dir error:NULL] count] != 1) stray++;
        }
        CHECK(bothWon == 0, "both writers reported success in %d of %d rounds (the second replaced the first)", bothWon, kRounds);
        CHECK(noWinner == 0, "neither writer succeeded in %d rounds", noWinner);
        CHECK(badCode == 0, "the losing writer's error was not NSFileWriteFileExistsError in %d rounds", badCode);
        CHECK(badContent == 0, "the file did not hold the winner's bytes in %d rounds", badContent);
        CHECK(stray == 0, "an auxiliary file was left behind in %d rounds", stray);

        /* a destination that exists before the write is refused without touching it */
        [@"old" writeToFile:gPath atomically:NO encoding:NSUTF8StringEncoding error:NULL];
        NSError *err = nil;
        BOOL ok = [gData[0] writeToFile:gPath options:NSDataWritingAtomic | NSDataWritingWithoutOverwriting error:&err];
        CHECK(!ok && [err code] == NSFileWriteFileExistsError, "existing destination: ok=%d code=%ld", ok, (long)[err code]);
        CHECK([[NSString stringWithContentsOfFile:gPath encoding:NSUTF8StringEncoding error:NULL] isEqualToString:@"old"], "existing destination was modified");
        [[NSFileManager defaultManager] removeItemAtPath:dir error:NULL];
    }
    if (failures) return 1;
    printf("PASS: nsdata_without_overwriting_atomic\n");
    return 0;
}
