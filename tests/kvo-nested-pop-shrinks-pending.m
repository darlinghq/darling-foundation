// SPDX-License-Identifier: GPL-3.0-or-later
//
// Key-value observing keeps the notifications of the changes in progress in one per-thread array. While a change is
// delivered, the delivery of one observer may start a change of another object that is finished only later, and an
// observer may be deallocated when its delivery is over; neither is unusual code, and neither may corrupt the
// bookkeeping of the delivery that is running (one willChange/didChange pair gives one notification per registered
// observer: developer.apple.com/documentation/objectivec/nsobject/1414067-addobserver).
//
// The sequence: the only observer of Subject.k is called, begins a change of Other.q (-willChangeValueForKey:, its pending
// entry is now above the entry of the delivery that runs), removes itself and drops its own reference. The pending
// entry of Subject.k is then the last owner of the observer. When the delivery is over, the entry is taken out of the
// array and the observer is deallocated by that very removal; its -dealloc ends the change of Other.q
// (-didChangeValueForKey:), which takes that second entry out of the same array. The removal of the first entry then
// completes on a count it computed before the observer was deallocated, so the array afterwards reports one entry
// more than it holds, and the extra slot is NULL. The next change on the thread reads that NULL entry.
// Expected: every observer gets exactly one notification, and the changes that follow work. The case runs in a
// child process: a crash is reported by the parent as FAIL.
// Guest test. Built without ARC.
#import <Foundation/Foundation.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/wait.h>
#include <unistd.h>

@interface Subject : NSObject { int _k; }
@property int k;
@end
@implementation Subject
@synthesize k = _k;
@end

@interface Other : NSObject { int _q; }
@property int q;
@end
@implementation Other
@synthesize q = _q;
@end

@interface Counter : NSObject {
@public
    int hits;
}
@end
@implementation Counter
- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object change:(NSDictionary *)change context:(void *)context
{
    hits++;
}
@end

static int watcherDeallocated;

// Observes Subject.k. On its notification it starts a change of Other.q, unregisters itself and releases the reference
// the test holds; the change of Other.q is ended in -dealloc, which runs when the pending entry of Subject.k lets go.
@interface Watcher : NSObject {
@public
    Subject *subject;
    Other *other;
    int hits;
}
@end
@implementation Watcher
- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object change:(NSDictionary *)change context:(void *)context
{
    hits++;
    [other willChangeValueForKey:@"q"];
    [subject removeObserver:self forKeyPath:@"k"];
    [self release];
}
- (void)dealloc
{
    watcherDeallocated = 1;
    [other didChangeValueForKey:@"q"];
    [super dealloc];
}
@end

static int caseNestedChange(void)
{
    int ok = 1;
    Subject *subject = [[Subject alloc] init];
    Other *other = [[Other alloc] init];
    Counter *otherObserver = [[Counter alloc] init];
    [other addObserver:otherObserver forKeyPath:@"q" options:0 context:NULL];

    Watcher *watcher = [[Watcher alloc] init];
    watcher->subject = subject;
    watcher->other = other;
    [subject addObserver:watcher forKeyPath:@"k" options:0 context:NULL];

    subject.k = 1; // the test's reference to the watcher is dropped in its notification
    if (watcherDeallocated != 1) {
        printf("  premise: the watcher was not deallocated by the end of the delivery\n");
        ok = 0;
    }
    if (otherObserver->hits != 1) {
        printf("  the change of Other.q reached its observer %d times, want 1\n", otherObserver->hits);
        ok = 0;
    }

    // The next changes on this thread must work and each reach their observer once. With the damaged array the
    // first of them reads a NULL pending entry.
    Subject *next = [[Subject alloc] init];
    Counter *nextObserver = [[Counter alloc] init];
    [next addObserver:nextObserver forKeyPath:@"k" options:0 context:NULL];
    next.k = 1;
    next.k = 2;
    if (nextObserver->hits != 2) {
        printf("  following changes: %d notifications, want 2\n", nextObserver->hits);
        ok = 0;
    }
    [next removeObserver:nextObserver forKeyPath:@"k"];
    [other removeObserver:otherObserver forKeyPath:@"q"];
    return ok;
}

int main(void)
{
    fflush(stdout);
    pid_t pid = fork();
    if (pid == 0) {
        NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
        int ok = caseNestedChange();
        [pool drain];
        _exit(ok ? 0 : 1);
    }
    int status = 0;
    waitpid(pid, &status, 0);
    int ok = WIFEXITED(status) && WEXITSTATUS(status) == 0;
    if (WIFSIGNALED(status))
        printf("%s: a change started in a notification and ended in a dealloc (killed by signal %d)\n", ok ? "PASS" : "FAIL", WTERMSIG(status));
    else
        printf("%s: a change started in a notification and ended in a dealloc\n", ok ? "PASS" : "FAIL");
    printf("%s\n", ok ? "PASS" : "FAIL");
    return ok ? 0 : 1;
}
