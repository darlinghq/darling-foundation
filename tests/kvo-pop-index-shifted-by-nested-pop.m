// SPDX-License-Identifier: GPL-3.0-or-later
//
// Key-value observing keeps the changes in progress in one per-thread array, and a change finished while another
// change is being delivered must leave the delivery that runs undisturbed (one willChange/didChange pair gives one
// notification per registered observer: developer.apple.com/documentation/objectivec/nsobject/1414067-addobserver).
//
// The sequence: [A willChangeValueForKey:@"p"] delivers a prior notification to P, which starts a change of C.y (a
// nested change, so its entry is pushed at depth 2 and sits above the entry of A.p). Then [B willChangeValueForKey:@"q"]
// pushes the entries of its two observers above that. [B didChangeValueForKey:@"q"] takes them out one at a time; the
// first observer called finishes the change of C.y, which takes the depth 2 entry of C.y out of the array, below the
// entries of B.q. The entries of B.q move down by one, and the delivery of B.q continues with the array index it
// remembered before, which is now one past the end.
// Expected: every observer gets exactly one notification per change (P a prior and a posterior one), and nothing
// crashes. The case runs in a child process: a crash is reported by the parent as FAIL.
// Guest test. Built without ARC.
#import <Foundation/Foundation.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/wait.h>
#include <unistd.h>

@interface Obj : NSObject { int _v; }
@property int p;
@property int q;
@property int y;
@end
@implementation Obj
@synthesize p = _v;
- (int)q { return _v; }
- (void)setQ:(int)q { _v = q; }
- (int)y { return _v; }
- (void)setY:(int)y { _v = y; }
@end

@interface Watcher : NSObject {
@public
    int prior;
    int post;
    Obj *startOn;   // P: started on its prior notification
    Obj *finishOn;  // Q: finished on its first notification
}
@end

static int finished;

@implementation Watcher
- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object change:(NSDictionary *)change context:(void *)context
{
    if ([[change objectForKey:NSKeyValueChangeNotificationIsPriorKey] boolValue]) {
        prior++;
        [startOn willChangeValueForKey:@"y"];
        return;
    }
    post++;
    if (finishOn != nil && !finished) {
        finished = 1;
        [finishOn didChangeValueForKey:@"y"];
    }
}
@end

static int expect(const char *what, int got, int want)
{
    if (got == want)
        return 1;
    printf("  %s: %d notifications, want %d\n", what, got, want);
    return 0;
}

static int caseShiftedIndex(void)
{
    int ok = 1;
    Obj *a = [[Obj alloc] init], *b = [[Obj alloc] init], *c = [[Obj alloc] init];
    Watcher *p = [[Watcher alloc] init], *r = [[Watcher alloc] init], *q1 = [[Watcher alloc] init], *q2 = [[Watcher alloc] init];
    p->startOn = c;
    q1->finishOn = c;
    q2->finishOn = c;
    [a addObserver:p forKeyPath:@"p" options:NSKeyValueObservingOptionPrior context:NULL];
    [c addObserver:r forKeyPath:@"y" options:0 context:NULL];
    [b addObserver:q1 forKeyPath:@"q" options:0 context:NULL];
    [b addObserver:q2 forKeyPath:@"q" options:0 context:NULL];

    [a willChangeValueForKey:@"p"];
    [b willChangeValueForKey:@"q"];
    [b didChangeValueForKey:@"q"];
    [a didChangeValueForKey:@"p"];

    ok &= expect("P prior", p->prior, 1);
    ok &= expect("P posterior", p->post, 1);
    ok &= expect("C.y observer", r->post, 1);
    ok &= expect("B.q first observer", q1->post, 1);
    ok &= expect("B.q second observer", q2->post, 1);

    // The array must still be usable.
    Obj *next = [[Obj alloc] init];
    Watcher *n = [[Watcher alloc] init];
    [next addObserver:n forKeyPath:@"p" options:0 context:NULL];
    next.p = 1;
    next.p = 2;
    ok &= expect("following changes", n->post, 2);
    [next removeObserver:n forKeyPath:@"p"];
    [a removeObserver:p forKeyPath:@"p"];
    [c removeObserver:r forKeyPath:@"y"];
    [b removeObserver:q1 forKeyPath:@"q"];
    [b removeObserver:q2 forKeyPath:@"q"];
    return ok;
}

int main(void)
{
    fflush(stdout);
    pid_t pid = fork();
    if (pid == 0) {
        NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
        int ok = caseShiftedIndex();
        [pool drain];
        _exit(ok ? 0 : 1);
    }
    int status = 0;
    waitpid(pid, &status, 0);
    int ok = WIFEXITED(status) && WEXITSTATUS(status) == 0;
    if (WIFSIGNALED(status))
        printf("%s: a change finished below the running delivery (killed by signal %d)\n", ok ? "PASS" : "FAIL", WTERMSIG(status));
    else
        printf("%s: a change finished below the running delivery\n", ok ? "PASS" : "FAIL");
    return ok ? 0 : 1;
}
