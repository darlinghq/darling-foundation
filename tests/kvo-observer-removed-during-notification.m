// SPDX-License-Identifier: GPL-3.0-or-later
//
// An observer that is removed while a change notification is being delivered gets no notification for that change,
// and the observers that stay registered each get exactly one (documented: -removeObserver:forKeyPath: stops the
// receipt of change notifications, developer.apple.com/documentation/objectivec/nsobject/removeobserver(_:forkeypath:);
// one willChange/didChange pair gives one notification per registered observer). The old code freed the pending
// entry of the removed observer and then read it, so the delivery to the observers after it could stop early, and their
// pending entries stayed behind and were delivered with the next change. The test first learns the delivery order
// from a run without removal, then removes the observer that is notified second from the callback of the one that
// is notified first. The case runs in a child process: a crash is reported by the parent as FAIL.
// Run it with MallocScribble=1: whether the old code stopped early depends on what the freed entry holds, and
// scribbling makes that a nonzero value.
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

enum { OBSERVERS = 3, LOG_MAX = 64 };

@interface Watcher : NSObject {
@public
    int index;
    id victim;          // removed from the subject on the first notification, if set
    Subject *subject;
    int hits;
    int lastOld, lastNew;
}
@end

static int deliveries[LOG_MAX];
static int deliveryCount;

@implementation Watcher
- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object change:(NSDictionary *)change context:(void *)context
{
    if (deliveryCount < LOG_MAX) deliveries[deliveryCount++] = index;
    hits++;
    lastOld = [[change objectForKey:NSKeyValueChangeOldKey] intValue];
    lastNew = [[change objectForKey:NSKeyValueChangeNewKey] intValue];
    if (victim != nil) {
        id v = victim;
        victim = nil;
        [subject removeObserver:v forKeyPath:@"k"];
    }
}
@end

static Watcher *watchers[OBSERVERS];
static Subject *makeSubject(void)
{
    Subject *s = [[Subject alloc] init];
    for (int i = 0; i < OBSERVERS; i++) {
        watchers[i] = [[Watcher alloc] init];
        watchers[i]->index = i;
        watchers[i]->subject = s;
        [s addObserver:watchers[i] forKeyPath:@"k" options:NSKeyValueObservingOptionOld | NSKeyValueObservingOptionNew context:NULL];
    }
    return s;
}

static int caseRemovedObserver(void)
{
    // Control: without removal, every observer is notified once; the order of the deliveries is recorded.
    Subject *probe = makeSubject();
    deliveryCount = 0;
    probe.k = 1;
    if (deliveryCount != OBSERVERS) { printf("  control: %d deliveries, want %d\n", deliveryCount, OBSERVERS); return 0; }
    int first = deliveries[0], second = deliveries[1], third = deliveries[2];
    for (int i = 0; i < OBSERVERS; i++) [probe removeObserver:watchers[i] forKeyPath:@"k"];

    // Same registration order again; the first observer to be notified removes the second one.
    Subject *s = makeSubject();
    watchers[first]->victim = watchers[second];
    deliveryCount = 0;
    s.k = 1;
    int ok = 1;
    if (watchers[first]->hits != 1 || watchers[third]->hits != 1 || watchers[second]->hits != 0) {
        printf("  first change: hits first=%d second=%d third=%d, want 1, 0, 1\n",
               watchers[first]->hits, watchers[second]->hits, watchers[third]->hits);
        ok = 0;
    }
    // The next change must reach only the observers that are still registered, with the right old value.
    s.k = 2;
    if (watchers[first]->hits != 2 || watchers[third]->hits != 2 || watchers[second]->hits != 0) {
        printf("  second change: hits first=%d second=%d third=%d, want 2, 0, 2\n",
               watchers[first]->hits, watchers[second]->hits, watchers[third]->hits);
        ok = 0;
    }
    if (watchers[first]->lastOld != 1 || watchers[first]->lastNew != 2 || watchers[third]->lastOld != 1 || watchers[third]->lastNew != 2) {
        printf("  second change: old/new first=%d/%d third=%d/%d, want 1/2 each\n",
               watchers[first]->lastOld, watchers[first]->lastNew, watchers[third]->lastOld, watchers[third]->lastNew);
        ok = 0;
    }
    [s removeObserver:watchers[first] forKeyPath:@"k"];
    [s removeObserver:watchers[third] forKeyPath:@"k"];
    return ok;
}

int main(void)
{
    fflush(stdout);
    pid_t pid = fork();
    if (pid == 0) {
        NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
        int ok = caseRemovedObserver();
        [pool drain];
        _exit(ok ? 0 : 1);
    }
    int status = 0;
    waitpid(pid, &status, 0);
    int ok = WIFEXITED(status) && WEXITSTATUS(status) == 0;
    if (WIFSIGNALED(status))
        printf("%s: an observer removed during delivery (killed by signal %d)\n", ok ? "PASS" : "FAIL", WTERMSIG(status));
    else
        printf("%s: an observer removed during delivery\n", ok ? "PASS" : "FAIL");
    printf("%s\n", ok ? "PASS" : "FAIL");
    return ok ? 0 : 1;
}
