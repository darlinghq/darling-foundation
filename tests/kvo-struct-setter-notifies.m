// SPDX-License-Identifier: GPL-3.0-or-later
// Key-value observing notifies the observers of a property whose setter takes a structure that observing has
// no dedicated support for (neither NSPoint, NSSize, NSRect nor NSRange): each call of the setter, and each
// -setValue:forKey: with a boxed structure, sends one change notification whose old and new values are the
// property's values (the new value is read after the setter ran). Public contract: Key-Value Observing Programming
// Guide, "Automatic Change Notification" (setters of structures are observable), -[NSObject observeValueForKeyPath:...].
#import <Foundation/Foundation.h>
#include <stdio.h>
#include <string.h>

typedef struct { long a, b, c; } Triple;     // larger than 16 bytes and not a floating-point aggregate: passed by reference on 64-bit ARM
typedef struct { int x, y; } Pair;           // fits one register

@interface Subject : NSObject {
    Triple _triple;
    Pair _pair;
    int _count;
}
@property Triple triple;
@property Pair pair;
@property int count;
@end

@implementation Subject
@synthesize triple = _triple, pair = _pair, count = _count;
@end

@interface Recorder : NSObject {
@public
    NSMutableArray *events;
}
@end

@implementation Recorder
- (id)init {
    if ((self = [super init]))
        events = [NSMutableArray new];
    return self;
}
- (void)dealloc {
    [events release];
    [super dealloc];
}
- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object change:(NSDictionary *)change context:(void *)context {
    [events addObject:@{ @"key": keyPath, @"change": change }];
}
@end

static int failures;

static void expectTrue(BOOL ok, const char *label) {
    printf("%s %s\n", ok ? "PASS" : "FAIL", label);
    fflush(stdout);
    if (!ok)
        failures++;
}

static BOOL tripleEquals(NSValue *v, Triple t) {
    Triple got = {0};
    if (![v isKindOfClass:[NSValue class]] || strcmp([v objCType], @encode(Triple)) != 0)
        return NO;
    [v getValue:&got];
    return memcmp(&got, &t, sizeof t) == 0;
}

int main(void) {
    setvbuf(stdout, NULL, _IONBF, 0);
    @autoreleasepool {
        Subject *s = [[[Subject alloc] init] autorelease];
        Recorder *r = [[[Recorder alloc] init] autorelease];
        Triple zero = {0, 0, 0}, t1 = {15, 25, 35}, t2 = {-4, 50000000000L, 6};
        Pair p1 = {7, -8};

        [s addObserver:r forKeyPath:@"triple" options:NSKeyValueObservingOptionOld | NSKeyValueObservingOptionNew context:NULL];
        [s addObserver:r forKeyPath:@"pair" options:NSKeyValueObservingOptionNew context:NULL];
        [s addObserver:r forKeyPath:@"count" options:NSKeyValueObservingOptionNew context:NULL];

        [s setTriple:t1];
        expectTrue([r->events count] == 1 && [r->events[0][@"key"] isEqualToString:@"triple"], "setting a 24-byte structure sends one notification for its key");
        expectTrue(memcmp(&(Triple){[s triple].a, [s triple].b, [s triple].c}, &t1, sizeof t1) == 0, "the setter still stores the structure it was given");
        if ([r->events count] == 1) {
            NSDictionary *c = r->events[0][@"change"];
            expectTrue(tripleEquals(c[NSKeyValueChangeOldKey], zero), "the notification carries the old structure");
            expectTrue(tripleEquals(c[NSKeyValueChangeNewKey], t1), "the notification carries the new structure");
        }

        [r->events removeAllObjects];
        [s setTriple:t2];
        expectTrue([r->events count] == 1 && tripleEquals(r->events[0][@"change"][NSKeyValueChangeOldKey], t1), "a second set notifies once with the previous value as old value");

        [r->events removeAllObjects];
        [s setValue:[NSValue valueWithBytes:&t1 objCType:@encode(Triple)] forKey:@"triple"];
        expectTrue([r->events count] == 1, "-setValue:forKey: with a boxed structure notifies once");
        expectTrue([s triple].c == t1.c && [s triple].a == t1.a, "-setValue:forKey: still stores the structure");

        [r->events removeAllObjects];
        [s setPair:p1];
        expectTrue([r->events count] == 1 && [r->events[0][@"key"] isEqualToString:@"pair"], "setting an 8-byte structure sends one notification for its key");
        expectTrue([s pair].x == 7 && [s pair].y == -8, "the setter still stores the small structure");

        [r->events removeAllObjects];
        [s setCount:3];
        expectTrue([r->events count] == 1 && [r->events[0][@"key"] isEqualToString:@"count"], "a scalar property still notifies once");

        [s removeObserver:r forKeyPath:@"triple"];
        [r->events removeAllObjects];
        [s setTriple:t2];
        expectTrue([r->events count] == 0, "after removing the observer the structure setter does not notify");
        expectTrue([s triple].b == t2.b, "the setter still stores the structure after the observer is gone");

        [s removeObserver:r forKeyPath:@"pair"];
        [s removeObserver:r forKeyPath:@"count"];
    }
    printf(failures ? "FAILED\n" : "PASSED\n");
    return failures != 0;
}
