/*
 * Copyright (C) 2026 Darling Developers
 *
 * Tests that NSUserDefaults ignores nil keys in -setObject:forKey:,
 * -removeObjectForKey:, typed setters, and KVC -setValue:forKey: without
 * crashing, modifying existing keys, or posting KVO/NSUserDefaultsDidChangeNotification.
 *
 * Prints PASS/FAIL lines; exit code is failure count. No ARC, no Blocks.
 */
#import <Foundation/Foundation.h>
#include <stdio.h>
#include <unistd.h>

static int failures;

static void expect(BOOL ok, const char *what)
{
    printf("%s: %s\n", ok ? "PASS" : "FAIL", what);
    if (!ok)
        failures++;
}

@interface ChangeWatcher : NSObject {
    NSCondition *_cond;
    int _notifCount;
}
- (void) onChanged: (NSNotification *) note;
- (BOOL) waitForCountAtLeast: (int) target timeout: (NSTimeInterval) seconds;
- (int) notifCount;
- (void) resetCount;
@end

@implementation ChangeWatcher
- (instancetype) init {
    if ((self = [super init]) != nil)
        _cond = [[NSCondition alloc] init];
    return self;
}
- (void) dealloc {
    [_cond release];
    [super dealloc];
}
- (void) onChanged: (NSNotification *) note {
    (void) note;
    [_cond lock];
    _notifCount++;
    [_cond broadcast];
    [_cond unlock];
}
- (BOOL) waitForCountAtLeast: (int) target timeout: (NSTimeInterval) seconds {
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow: seconds];
    [_cond lock];
    while (_notifCount < target) {
        if (![_cond waitUntilDate: deadline])
            break;
    }
    BOOL met = (_notifCount >= target);
    [_cond unlock];
    return met;
}
- (int) notifCount {
    [_cond lock];
    int c = _notifCount;
    [_cond unlock];
    return c;
}
- (void) resetCount {
    [_cond lock];
    _notifCount = 0;
    [_cond unlock];
}
@end

@interface TrackingDefaults : NSUserDefaults {
@public
    int willCount;
    int didCount;
}
@end

@implementation TrackingDefaults
- (void) willChangeValueForKey: (NSString *) key {
    willCount++;
    [super willChangeValueForKey: key];
}
- (void) didChangeValueForKey: (NSString *) key {
    didCount++;
    [super didChangeValueForKey: key];
}
@end

int main(void)
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    NSString *suite = [NSString stringWithFormat: @"org.darlinghq.test.userdefaults-nil-key-set.%d", (int) getpid()];
    NSString *validKey = @"DarlingNilKeyPreserved";
    NSString *nilKey = nil;

    TrackingDefaults *ud = [[[TrackingDefaults alloc] initWithSuiteName: suite] autorelease];
    ChangeWatcher *watcher = [[[ChangeWatcher alloc] init] autorelease];
    [[NSNotificationCenter defaultCenter] addObserver: watcher
                                             selector: @selector(onChanged:)
                                                 name: NSUserDefaultsDidChangeNotification
                                               object: ud];

    [ud setObject: @"kept" forKey: validKey];
    expect([watcher waitForCountAtLeast: 1 timeout: 2.0],
           "initial valid setObject:forKey: posts NSUserDefaultsDidChangeNotification");

    ud->willCount = 0;
    ud->didCount = 0;
    [watcher resetCount];

    [ud removeObjectForKey: nilKey];
    [ud setObject: nil forKey: nilKey];
    [ud setObject: @"ignored" forKey: nilKey];
    [ud setObject: [[[NSObject alloc] init] autorelease] forKey: nilKey];
    [ud setInteger: 42 forKey: nilKey];
    [ud setFloat: 1.5f forKey: nilKey];
    [ud setDouble: 2.5 forKey: nilKey];
    [ud setBool: YES forKey: nilKey];
    [ud setURL: [NSURL fileURLWithPath: @"/tmp"] forKey: nilKey];
    [ud setURL: [NSURL URLWithString: @"https://example.com"] forKey: nilKey];
    [ud setURL: nil forKey: nilKey];
    [ud setValue: @"kvc" forKey: nilKey];
    [ud setValue: nil forKey: nilKey];

    expect([[ud stringForKey: validKey] isEqualToString: @"kept"],
           "existing valid key preserved after nil-key writes");
    expect(ud->willCount == 0 && ud->didCount == 0,
           "nil-key writes do not fire willChangeValueForKey:/didChangeValueForKey:");

    /* A subsequent valid write acts as a serial-queue barrier on notificationQueue:
     * once its notification arrives, any notifications from the nil-key writes above
     * would already have been delivered, so total count must be exactly 1. */
    [ud setObject: @"updated" forKey: validKey];
    expect([watcher waitForCountAtLeast: 1 timeout: 2.0] && [watcher notifCount] == 1,
           "nil-key writes post zero notifications and subsequent valid write posts one");
    expect([[ud stringForKey: validKey] isEqualToString: @"updated"],
           "valid setObject:forKey: still updates value");
    expect(ud->willCount == 1 && ud->didCount == 1,
           "valid setObject:forKey: fires KVO will/did once");

    [ud removeObjectForKey: validKey];
    expect([ud objectForKey: validKey] == nil,
           "valid removeObjectForKey: still removes value");

    [[NSNotificationCenter defaultCenter] removeObserver: watcher];
    [pool drain];
    printf(failures ? "%d failure(s)\n" : "ALL PASSED\n", failures);
    return failures;
}
