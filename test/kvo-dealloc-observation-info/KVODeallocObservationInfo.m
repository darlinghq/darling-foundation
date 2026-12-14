#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#include <stdio.h>
#include <unistd.h>
#include <string.h>

/* Built without ARC: the checks need exact control over when an object dies.
 *
 * observationInfo is kept in a table keyed by object address. A dead object's entry must not
 * survive, or the next object at that address inherits the dead object's observances.
 *
 * To make "the next object at that address" deterministic, Slot hands out the same static buffer
 * for every instance and never frees it, so no malloc behaviour is involved. */

static char slotStorage[256] __attribute__((aligned(16)));

@interface Slot : NSObject {
    int _value;
    id _watcher;
}
@property (nonatomic) int value;
@property (nonatomic, assign) id watcher;
@end
@implementation Slot
@synthesize value = _value, watcher = _watcher; // the i386 runtime does not synthesize properties by itself
+ (instancetype)allocWithZone:(NSZone *)zone
{
    if (class_getInstanceSize(self) > sizeof slotStorage) abort();
    memset(slotStorage, 0, sizeof slotStorage);
    return objc_constructInstance(self, slotStorage);
}
- (void)dealloc
{
    objc_destructInstance(self); // the storage is static: no [super dealloc]
}
@end

/* Removes its own observer before [super dealloc], as real classes do. */
@interface SelfRemovingSlot : Slot
@end
@implementation SelfRemovingSlot
- (void)dealloc
{
    if (self.watcher) [self removeObserver:self.watcher forKeyPath:@"value"];
    [super dealloc];
}
@end

@interface Watcher : NSObject {
    int _calls;
}
@property (nonatomic) int calls;
@end
@implementation Watcher
@synthesize calls = _calls;
- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object change:(NSDictionary *)change context:(void *)context
{
    self.calls++;
}
@end

static int failures;
static NSMutableArray *keptAlive; // old observers outlive every case, so a stale call is counted, not a crash

static void expect(BOOL ok, const char *label, const char *what)
{
    printf("%s %s: %s\n", ok ? "PASS" : "FAIL", label, what);
    fflush(stdout);
    if (!ok) failures++;
}

/* Runs block with stderr captured; returns whether the dealloc-with-observers warning was logged. */
static BOOL warnedDuring(void (^block)(void))
{
    fflush(stderr);
    char path[] = "/tmp/kvo-dealloc-XXXXXX";
    int fd = mkstemp(path);
    int saved = dup(2);
    dup2(fd, 2);
    block();
    fflush(stderr);
    dup2(saved, 2);
    close(saved);
    NSData *log = [NSData dataWithContentsOfFile:[NSString stringWithUTF8String:path]];
    close(fd);
    unlink(path);
    NSString *text = [[[NSString alloc] initWithData:log encoding:NSUTF8StringEncoding] autorelease];
    return [text containsString:@"deallocated while key value observers were still registered"];
}

/* removeBeforeRelease: remove the observer before the first object is released.
 * Then a second object is built at the same address and must carry no observation state. */
static void runCase(Class cls, const char *label, BOOL removeBeforeRelease, BOOL expectWarning)
{
    @autoreleasepool {
        Watcher *old = [[Watcher alloc] init];
        [keptAlive addObject:old];
        [old release];

        Slot *first = [[cls alloc] init];
        void *addr = first;
        first.watcher = old;
        [first addObserver:old forKeyPath:@"value" options:0 context:NULL];
        if (removeBeforeRelease) {
            [first removeObserver:old forKeyPath:@"value"];
            first.watcher = nil;
        }
        BOOL warned = warnedDuring(^{ [first release]; });
        expect(warned == expectWarning, label, expectWarning ? "leak warning logged" : "no leak warning");

        Slot *second = [[cls alloc] init];
        expect((void *)second == addr, label, "second object reuses the first object's address");
        expect([second observationInfo] == NULL, label, "second object has nil observationInfo");

        Watcher *fresh = [[Watcher alloc] init];
        int before = old.calls;
        [second addObserver:fresh forKeyPath:@"value" options:0 context:NULL];
        second.value = 1;
        expect(old.calls == before, label, "old observer not called for the second object");
        expect(fresh.calls == 1, label, "new observer called exactly once");
        [second removeObserver:fresh forKeyPath:@"value"];
        [fresh release];
        [second release];
    }
}

int main(void)
{
    @autoreleasepool {
        keptAlive = [[NSMutableArray alloc] init];
        runCase([Slot class], "(a) observer never removed", NO, YES);
        runCase([Slot class], "(b) observer removed before release", YES, NO);
        runCase([SelfRemovingSlot class], "(c) observer removed in -dealloc", NO, NO);
        [keptAlive release];
    }
    return failures ? 1 : 0;
}
