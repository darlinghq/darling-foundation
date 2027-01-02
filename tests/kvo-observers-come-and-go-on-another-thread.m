// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2027 Lubos Dolezel
//
// Observers are added to and removed from an object while another thread changes it. An observer that stays registered
// gets one notification per change (documented: each registered observer is notified of every change of the key), and
// the others, which are never freed here, may get any number. The old code went through the list of observers while the
// other thread changed it, and crashed or raised "Illegal mutation while fast enumerating".
// Guest test. Built without ARC.
#import <Foundation/Foundation.h>
#include <stdio.h>

enum { CHANGES = 20000 };

@interface Subject : NSObject {
    int _value;
}
@property int value;
@end
@implementation Subject
@synthesize value = _value;
@end

@interface Counter : NSObject {
@public
    int count;
}
@end
@implementation Counter
- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object change:(NSDictionary *)change context:(void *)context
{
    count++;
}
@end

@interface Changer : NSObject {
@public
    volatile BOOL finished;
}
@end
@implementation Changer
- (void)change:(Subject *)subject
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    for (int i = 1; i <= CHANGES; i++) {
        [subject setValue:i];
    }
    [pool drain];
    finished = YES;
}
@end

int main(void)
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    Subject *subject = [[Subject alloc] init];
    Counter *stays = [[Counter alloc] init];
    Counter *comes = [[Counter alloc] init];
    Changer *changer = [[Changer alloc] init];
    int rounds = 0;

    [subject addObserver:stays forKeyPath:@"value" options:0 context:NULL];
    [NSThread detachNewThreadSelector:@selector(change:) toTarget:changer withObject:subject];
    while (!changer->finished) {
        NSAutoreleasePool *inner = [[NSAutoreleasePool alloc] init];
        [subject addObserver:comes forKeyPath:@"value" options:0 context:NULL];
        [subject removeObserver:comes forKeyPath:@"value"];
        rounds++;
        [inner drain];
    }
    [subject removeObserver:stays forKeyPath:@"value"];

    if (stays->count != CHANGES || [subject value] != CHANGES) {
        printf("FAIL: %d notifications of %d changes, %d rounds\n", stays->count, CHANGES, rounds);
        return 1;
    }
    printf("PASS: observers come and go while another thread changes the object\n");
    [pool drain];
    return 0;
}
