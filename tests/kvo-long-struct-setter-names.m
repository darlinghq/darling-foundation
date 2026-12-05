// SPDX-License-Identifier: GPL-3.0-or-later
//
// Key-value observing of a property whose setter takes a structure type that KVO has no typed replacement setter
// for (documented: observing works for properties of any type that -setValue:forKey: and -valueForKey: handle,
// developer.apple.com/documentation/objectivec/nsobject/nskeyvalueobserving; structures travel as NSValue). Setter
// names have no length limit, so registering an observer must work for a long setter name. The old code built an
// internal selector name in a 29 byte stack buffer and overran it from a setter name of 20 characters on (19 still fit).
// Each case runs in a child process: a corrupted stack aborts or crashes, and the parent reports it as FAIL. The
// overrun does not always crash (the bytes can land in padding), so the test also checks the internal selector the
// original setter stays reachable under, "_original_" followed by the whole setter name: the old code cut its last
// character (the colon). That name is an implementation detail of this Foundation, checked here because it is what
// the old buffer arithmetic got wrong. Whether the observer is notified for such a setter is not tested.
// Guest test. Built without ARC.
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/wait.h>
#include <unistd.h>

typedef struct { double x, y, z; } Vec3;

@interface Subject : NSObject {
    Vec3 _a, _b, _c, _d;
}
- (Vec3)shortVec;
- (void)setShortVec:(Vec3)v;
- (Vec3)boundaryVec1234;
- (void)setBoundaryVec1234:(Vec3)v;
- (Vec3)boundaryVec12345;
- (void)setBoundaryVec12345:(Vec3)v;
- (Vec3)aVeryLongNamedStructureValuedPropertyOfTheSubjectUnderTest;
- (void)setAVeryLongNamedStructureValuedPropertyOfTheSubjectUnderTest:(Vec3)v;
@end
@implementation Subject
- (Vec3)shortVec { return _a; }
- (void)setShortVec:(Vec3)v { _a = v; }
- (Vec3)boundaryVec1234 { return _b; }
- (void)setBoundaryVec1234:(Vec3)v { _b = v; }
- (Vec3)boundaryVec12345 { return _d; }
- (void)setBoundaryVec12345:(Vec3)v { _d = v; }
- (Vec3)aVeryLongNamedStructureValuedPropertyOfTheSubjectUnderTest { return _c; }
- (void)setAVeryLongNamedStructureValuedPropertyOfTheSubjectUnderTest:(Vec3)v { _c = v; }
@end

@interface Observer : NSObject
@end
@implementation Observer
- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object change:(NSDictionary *)change context:(void *)context {}
@end

static int observeAndSet(NSString *key)
{
    Subject *subject = [[Subject alloc] init];
    Observer *observer = [[Observer alloc] init];
    [subject addObserver:observer forKeyPath:key options:NSKeyValueObservingOptionNew context:NULL];
    NSString *setter = [NSString stringWithFormat:@"set%@%@:", [[key substringToIndex:1] uppercaseString], [key substringFromIndex:1]];
    SEL original = sel_registerName([[@"_original_" stringByAppendingString:setter] UTF8String]);
    if (!class_respondsToSelector(object_getClass(subject), original)) {
        printf("  no %s%s on the observed class\n", "_original_", [setter UTF8String]);
        return 0;
    }
    Vec3 v = { 1, 2, 3 };
    [subject setValue:[NSValue valueWithBytes:&v objCType:@encode(Vec3)] forKey:key];
    NSValue *got = [subject valueForKey:key];
    Vec3 back = { 0, 0, 0 };
    [got getValue:&back];
    [subject removeObserver:observer forKeyPath:key];
    [observer release];
    [subject release];
    return back.x == 1 && back.y == 2 && back.z == 3;
}

static int caseShort(void) { return observeAndSet(@"shortVec"); }
static int caseLast19(void) { return observeAndSet(@"boundaryVec1234"); }
static int caseFirst20(void) { return observeAndSet(@"boundaryVec12345"); }
static int caseLong(void) { return observeAndSet(@"aVeryLongNamedStructureValuedPropertyOfTheSubjectUnderTest"); }

static int run(const char *name, int (*fn)(void))
{
    fflush(stdout);
    pid_t pid = fork();
    if (pid == 0) {
        NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
        int ok = fn();
        [pool drain];
        _exit(ok ? 0 : 1);
    }
    int status = 0;
    waitpid(pid, &status, 0);
    int ok = WIFEXITED(status) && WEXITSTATUS(status) == 0;
    if (WIFSIGNALED(status))
        printf("%s: %s (killed by signal %d)\n", ok ? "PASS" : "FAIL", name, WTERMSIG(status));
    else
        printf("%s: %s\n", ok ? "PASS" : "FAIL", name);
    return ok;
}

int main(void)
{
    int failures = 0;
    failures += !run("observe a structure setter with a short name", caseShort);
    failures += !run("observe a structure setter with a 19 character setter name (the last that fitted)", caseLast19);
    failures += !run("observe a structure setter with a 20 character setter name (the first that overran)", caseFirst20);
    failures += !run("observe a structure setter with a 62 character setter name", caseLong);
    printf("%s\n", failures ? "FAIL" : "PASS");
    return failures ? 1 : 0;
}
