//
//  NSAutoreleasePool.m
//  Foundation
//
//  Copyright (c) 2014 Apportable. All rights reserved.
//

#import <Foundation/NSAutoreleasePool.h>
#import <objc/objc-internal.h>

@implementation NSAutoreleasePool

// The pool is pushed when it is initialized, not when it is allocated, and releasing a pool that was never
// initialized does nothing.
// QUIRK: -release or -drain of an allocated but not yet initialized pool leaves it usable: a later -init still pushes
// the pool, and objects autoreleased before that belong to the enclosing pool. Not documented. Evidence: black-box
// observation on macOS 26.7.3 (tier 2); the Python/Objective-C bridge relies on it, releasing the result of +alloc
// before it sends -init.
// Test: tests/autorelease-pool-release-before-init.m
- (id)init
{
    self = [super init];
    if (self != nil && context == NULL)
        context = _objc_autoreleasePoolPush();
    return self;
}

+ (void)addObject:(id)anObject
{
    [anObject autorelease];
}

- (void)addObject:(id)anObject
{
    _objc_rootAutorelease(anObject);
}

- (id)retain
{
    return self; // retaining an autoreleasepool makes little sense
}

- (id)autorelease
{
    return self; // makes even less sense than retaining
}

- (void)drain
{
    if (context == NULL)
        return;
    void *token = context;
    context = NULL;
    _objc_autoreleasePoolPop(token);
    [self dealloc];
}

- (oneway void)release
{
    [self drain];
}

- (void)emptyPool
{
    if (context != NULL)
        _objc_autoreleasePoolPop(context);
}

@end

// Private functions imported by system frameworks. The capacity hint is ignored by the runtime pool.
// GUESS: treating NULL as a no-op in NSPopAutoreleasePool is unprobed on macOS (it avoids a crash in
// AutoreleasePoolPage::pop(NULL), matching -[NSAutoreleasePool drain]).
// Test: tests/autorelease-pool-push-pop.m
void *NSPushAutoreleasePool(NSUInteger capacity)
{
    (void)capacity;
    return _objc_autoreleasePoolPush();
}

void NSPopAutoreleasePool(void *token)
{
    if (token != NULL)
        _objc_autoreleasePoolPop(token);
}
