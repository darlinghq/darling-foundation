/*
 * Copyright (C) 2027 Lubos Dolezel
 *
 * Darling is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 */
// Observers that many objects of a class share (NSKeyValueSharedObservers).
#import <Foundation/Foundation.h>
#include <stdio.h>

#pragma clang diagnostic ignored "-Wunguarded-availability"

static int checks, failures;
#define CHECK(condition, ...) do { \
    checks++; \
    if (!(condition)) { failures++; printf("FAIL line %d: ", __LINE__); printf(__VA_ARGS__); printf("\n"); } \
} while (0)

@interface Item : NSObject {
    int _count;
    int _size;
}
@property int count;
@property int size;
@end
@implementation Item
@synthesize count = _count, size = _size;
@end

@interface SpecialItem : Item
@end
@implementation SpecialItem
@end

@interface Observer : NSObject {
@public
    int _calls;
    id _object, _old, _new;
    NSString *_key;
    void *_context;
}
@end
@implementation Observer
- (void)observeValueForKeyPath:(NSString *)key ofObject:(id)object change:(NSDictionary *)change context:(void *)context
{
    _calls++;
    _object = object;
    _key = [key copy];
    _old = [[change objectForKey:NSKeyValueChangeOldKey] retain];
    _new = [[change objectForKey:NSKeyValueChangeNewKey] retain];
    _context = context;
}
@end

static void run(void)
{
    static char context;
    Observer *first = [[[Observer alloc] init] autorelease];
    Observer *second = [[[Observer alloc] init] autorelease];
    NSKeyValueSharedObservers *shared = [[[NSKeyValueSharedObservers alloc] initWithObservableClass:[Item class]] autorelease];
    [shared addSharedObserver:first forKey:@"count" options:NSKeyValueObservingOptionNew | NSKeyValueObservingOptionOld context:&context];
    NSKeyValueSharedObserversSnapshot *snapshot = [shared snapshot];

    // a snapshot does not change with the set it was made from
    [shared addSharedObserver:second forKey:@"size" options:0 context:NULL];
    Item *item = [[[Item alloc] init] autorelease], *other = [[[Item alloc] init] autorelease];
    [item setSharedObservers:snapshot];
    [other setSharedObservers:snapshot];
    [item setCount:5];
    CHECK(first->_calls == 1 && first->_object == item && first->_context == &context && [first->_key isEqual:@"count"], "one object: %d calls", first->_calls);
    CHECK([first->_old intValue] == 0 && [first->_new intValue] == 5, "old and new value");
    [item setSize:1];
    CHECK(second->_calls == 0, "an observer added after the snapshot was called");
    [other setCount:7];
    CHECK(first->_calls == 2 && first->_object == other, "the second object");

    // another set replaces the first
    [item setSharedObservers:[shared snapshot]];
    [item setSize:2];
    [item setCount:6];
    CHECK(second->_calls == 1 && first->_calls == 3, "replaced: %d and %d calls", second->_calls, first->_calls);

    // next to an ordinary observer
    Observer *plain = [[[Observer alloc] init] autorelease];
    [item addObserver:plain forKeyPath:@"count" options:0 context:NULL];
    [item setCount:8];
    CHECK(plain->_calls == 1 && first->_calls == 4, "with an ordinary observer");
    [item setSharedObservers:nil];
    [item setCount:9];
    CHECK(plain->_calls == 2 && first->_calls == 4, "removed: %d calls", first->_calls);
    [item removeObserver:plain forKeyPath:@"count"];

    // they need not be removed before the object goes away
    Item *brief = [[Item alloc] init];
    [brief setSharedObservers:snapshot];
    [brief release];

    // quirk: an object of a subclass is refused
    NSString *raised = nil;
    @try
    {
        [[[[SpecialItem alloc] init] autorelease] setSharedObservers:snapshot];
    }
    @catch (NSException *exception)
    {
        raised = [exception name];
    }
    CHECK([raised isEqual:NSInternalInconsistencyException], "a subclass: %s", raised != nil ? [raised UTF8String] : "no exception");
}

int main(void)
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    if (NSClassFromString(@"NSKeyValueSharedObservers") != Nil)
        run();
    [pool drain];
    printf("%d checks, %d failures\n", checks, failures);
    return failures != 0;
}
