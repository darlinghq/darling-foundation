// Copyright (C) 2026 Darling Team
//
// Guest test: creating NSXPCInterface objects for one protocol from several threads at once. Each protocol is used
// by 8 threads released together; none of them may crash and all of the interfaces must end up with the same proxy
// class (the class is created once). Public contract: +[NSXPCInterface interfaceWithProtocol:]; the proxy class is read
// through the -_distantObjectClass property of the Foundation header, because the public API does not expose it.
#import <Foundation/Foundation.h>
#include <pthread.h>
#include <stdatomic.h>
#include <stdio.h>

#define PROTOCOLS 64
#define THREADS 8

@protocol ConcurrentProtocol0
- (void)echo:(int)value reply:(void (^)(int))reply;
@end
@protocol ConcurrentProtocol1
- (void)echo:(int)value reply:(void (^)(int))reply;
@end
@protocol ConcurrentProtocol2
- (void)echo:(int)value reply:(void (^)(int))reply;
@end
@protocol ConcurrentProtocol3
- (void)echo:(int)value reply:(void (^)(int))reply;
@end
@protocol ConcurrentProtocol4
- (void)echo:(int)value reply:(void (^)(int))reply;
@end
@protocol ConcurrentProtocol5
- (void)echo:(int)value reply:(void (^)(int))reply;
@end
@protocol ConcurrentProtocol6
- (void)echo:(int)value reply:(void (^)(int))reply;
@end
@protocol ConcurrentProtocol7
- (void)echo:(int)value reply:(void (^)(int))reply;
@end
@protocol ConcurrentProtocol8
- (void)echo:(int)value reply:(void (^)(int))reply;
@end
@protocol ConcurrentProtocol9
- (void)echo:(int)value reply:(void (^)(int))reply;
@end
@protocol ConcurrentProtocol10
- (void)echo:(int)value reply:(void (^)(int))reply;
@end
@protocol ConcurrentProtocol11
- (void)echo:(int)value reply:(void (^)(int))reply;
@end
@protocol ConcurrentProtocol12
- (void)echo:(int)value reply:(void (^)(int))reply;
@end
@protocol ConcurrentProtocol13
- (void)echo:(int)value reply:(void (^)(int))reply;
@end
@protocol ConcurrentProtocol14
- (void)echo:(int)value reply:(void (^)(int))reply;
@end
@protocol ConcurrentProtocol15
- (void)echo:(int)value reply:(void (^)(int))reply;
@end
@protocol ConcurrentProtocol16
- (void)echo:(int)value reply:(void (^)(int))reply;
@end
@protocol ConcurrentProtocol17
- (void)echo:(int)value reply:(void (^)(int))reply;
@end
@protocol ConcurrentProtocol18
- (void)echo:(int)value reply:(void (^)(int))reply;
@end
@protocol ConcurrentProtocol19
- (void)echo:(int)value reply:(void (^)(int))reply;
@end
@protocol ConcurrentProtocol20
- (void)echo:(int)value reply:(void (^)(int))reply;
@end
@protocol ConcurrentProtocol21
- (void)echo:(int)value reply:(void (^)(int))reply;
@end
@protocol ConcurrentProtocol22
- (void)echo:(int)value reply:(void (^)(int))reply;
@end
@protocol ConcurrentProtocol23
- (void)echo:(int)value reply:(void (^)(int))reply;
@end
@protocol ConcurrentProtocol24
- (void)echo:(int)value reply:(void (^)(int))reply;
@end
@protocol ConcurrentProtocol25
- (void)echo:(int)value reply:(void (^)(int))reply;
@end
@protocol ConcurrentProtocol26
- (void)echo:(int)value reply:(void (^)(int))reply;
@end
@protocol ConcurrentProtocol27
- (void)echo:(int)value reply:(void (^)(int))reply;
@end
@protocol ConcurrentProtocol28
- (void)echo:(int)value reply:(void (^)(int))reply;
@end
@protocol ConcurrentProtocol29
- (void)echo:(int)value reply:(void (^)(int))reply;
@end
@protocol ConcurrentProtocol30
- (void)echo:(int)value reply:(void (^)(int))reply;
@end
@protocol ConcurrentProtocol31
- (void)echo:(int)value reply:(void (^)(int))reply;
@end
@protocol ConcurrentProtocol32
- (void)echo:(int)value reply:(void (^)(int))reply;
@end
@protocol ConcurrentProtocol33
- (void)echo:(int)value reply:(void (^)(int))reply;
@end
@protocol ConcurrentProtocol34
- (void)echo:(int)value reply:(void (^)(int))reply;
@end
@protocol ConcurrentProtocol35
- (void)echo:(int)value reply:(void (^)(int))reply;
@end
@protocol ConcurrentProtocol36
- (void)echo:(int)value reply:(void (^)(int))reply;
@end
@protocol ConcurrentProtocol37
- (void)echo:(int)value reply:(void (^)(int))reply;
@end
@protocol ConcurrentProtocol38
- (void)echo:(int)value reply:(void (^)(int))reply;
@end
@protocol ConcurrentProtocol39
- (void)echo:(int)value reply:(void (^)(int))reply;
@end
@protocol ConcurrentProtocol40
- (void)echo:(int)value reply:(void (^)(int))reply;
@end
@protocol ConcurrentProtocol41
- (void)echo:(int)value reply:(void (^)(int))reply;
@end
@protocol ConcurrentProtocol42
- (void)echo:(int)value reply:(void (^)(int))reply;
@end
@protocol ConcurrentProtocol43
- (void)echo:(int)value reply:(void (^)(int))reply;
@end
@protocol ConcurrentProtocol44
- (void)echo:(int)value reply:(void (^)(int))reply;
@end
@protocol ConcurrentProtocol45
- (void)echo:(int)value reply:(void (^)(int))reply;
@end
@protocol ConcurrentProtocol46
- (void)echo:(int)value reply:(void (^)(int))reply;
@end
@protocol ConcurrentProtocol47
- (void)echo:(int)value reply:(void (^)(int))reply;
@end
@protocol ConcurrentProtocol48
- (void)echo:(int)value reply:(void (^)(int))reply;
@end
@protocol ConcurrentProtocol49
- (void)echo:(int)value reply:(void (^)(int))reply;
@end
@protocol ConcurrentProtocol50
- (void)echo:(int)value reply:(void (^)(int))reply;
@end
@protocol ConcurrentProtocol51
- (void)echo:(int)value reply:(void (^)(int))reply;
@end
@protocol ConcurrentProtocol52
- (void)echo:(int)value reply:(void (^)(int))reply;
@end
@protocol ConcurrentProtocol53
- (void)echo:(int)value reply:(void (^)(int))reply;
@end
@protocol ConcurrentProtocol54
- (void)echo:(int)value reply:(void (^)(int))reply;
@end
@protocol ConcurrentProtocol55
- (void)echo:(int)value reply:(void (^)(int))reply;
@end
@protocol ConcurrentProtocol56
- (void)echo:(int)value reply:(void (^)(int))reply;
@end
@protocol ConcurrentProtocol57
- (void)echo:(int)value reply:(void (^)(int))reply;
@end
@protocol ConcurrentProtocol58
- (void)echo:(int)value reply:(void (^)(int))reply;
@end
@protocol ConcurrentProtocol59
- (void)echo:(int)value reply:(void (^)(int))reply;
@end
@protocol ConcurrentProtocol60
- (void)echo:(int)value reply:(void (^)(int))reply;
@end
@protocol ConcurrentProtocol61
- (void)echo:(int)value reply:(void (^)(int))reply;
@end
@protocol ConcurrentProtocol62
- (void)echo:(int)value reply:(void (^)(int))reply;
@end
@protocol ConcurrentProtocol63
- (void)echo:(int)value reply:(void (^)(int))reply;
@end

static atomic_int ready;
static atomic_int go;
static Protocol *current;
static Class seen[THREADS];

static void *worker(void *arg)
{
    long t = (long)arg;
    atomic_fetch_add(&ready, 1);
    while (!atomic_load(&go)) {
    }
    @autoreleasepool {
        NSXPCInterface *interface = [NSXPCInterface interfaceWithProtocol:current];
        seen[t] = [interface _distantObjectClass];
    }
    return NULL;
}

int main(void)
{
    @autoreleasepool {
        Protocol *protocols[PROTOCOLS] = { @protocol(ConcurrentProtocol0), @protocol(ConcurrentProtocol1), @protocol(ConcurrentProtocol2), @protocol(ConcurrentProtocol3), @protocol(ConcurrentProtocol4), @protocol(ConcurrentProtocol5), @protocol(ConcurrentProtocol6), @protocol(ConcurrentProtocol7), @protocol(ConcurrentProtocol8), @protocol(ConcurrentProtocol9), @protocol(ConcurrentProtocol10), @protocol(ConcurrentProtocol11), @protocol(ConcurrentProtocol12), @protocol(ConcurrentProtocol13), @protocol(ConcurrentProtocol14), @protocol(ConcurrentProtocol15), @protocol(ConcurrentProtocol16), @protocol(ConcurrentProtocol17), @protocol(ConcurrentProtocol18), @protocol(ConcurrentProtocol19), @protocol(ConcurrentProtocol20), @protocol(ConcurrentProtocol21), @protocol(ConcurrentProtocol22), @protocol(ConcurrentProtocol23), @protocol(ConcurrentProtocol24), @protocol(ConcurrentProtocol25), @protocol(ConcurrentProtocol26), @protocol(ConcurrentProtocol27), @protocol(ConcurrentProtocol28), @protocol(ConcurrentProtocol29), @protocol(ConcurrentProtocol30), @protocol(ConcurrentProtocol31), @protocol(ConcurrentProtocol32), @protocol(ConcurrentProtocol33), @protocol(ConcurrentProtocol34), @protocol(ConcurrentProtocol35), @protocol(ConcurrentProtocol36), @protocol(ConcurrentProtocol37), @protocol(ConcurrentProtocol38), @protocol(ConcurrentProtocol39), @protocol(ConcurrentProtocol40), @protocol(ConcurrentProtocol41), @protocol(ConcurrentProtocol42), @protocol(ConcurrentProtocol43), @protocol(ConcurrentProtocol44), @protocol(ConcurrentProtocol45), @protocol(ConcurrentProtocol46), @protocol(ConcurrentProtocol47), @protocol(ConcurrentProtocol48), @protocol(ConcurrentProtocol49), @protocol(ConcurrentProtocol50), @protocol(ConcurrentProtocol51), @protocol(ConcurrentProtocol52), @protocol(ConcurrentProtocol53), @protocol(ConcurrentProtocol54), @protocol(ConcurrentProtocol55), @protocol(ConcurrentProtocol56), @protocol(ConcurrentProtocol57), @protocol(ConcurrentProtocol58), @protocol(ConcurrentProtocol59), @protocol(ConcurrentProtocol60), @protocol(ConcurrentProtocol61), @protocol(ConcurrentProtocol62), @protocol(ConcurrentProtocol63) };
        for (int i = 0; i < PROTOCOLS; i++) {
            current = protocols[i];
            atomic_store(&ready, 0);
            atomic_store(&go, 0);
            pthread_t threads[THREADS];
            for (long t = 0; t < THREADS; t++) {
                seen[t] = Nil;
                pthread_create(&threads[t], NULL, worker, (void *)t);
            }
            while (atomic_load(&ready) < THREADS) {
            }
            atomic_store(&go, 1);
            for (int t = 0; t < THREADS; t++)
                pthread_join(threads[t], NULL);
            for (int t = 0; t < THREADS; t++) {
                if (seen[t] == Nil || seen[t] != seen[0]) {
                    printf("FAIL: protocol %d: interfaces do not share one proxy class (%p vs %p)\n", i, (__bridge void *)seen[t], (__bridge void *)seen[0]);
                    return 1;
                }
            }
        }
    }
    printf("PASS: %d protocols x %d threads share one proxy class each\n", PROTOCOLS, THREADS);
    return 0;
}
