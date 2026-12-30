/*
 * Copyright (C) 2026 Darling Developers
 *
 * Tests NSNotificationCenter / NSConcreteNotification recycling and lock safety:
 * - postNotificationName:object:userInfo: recycles the temporary notification
 *   in @finally when an observer throws, releasing object and userInfo;
 * - if a throwing observer retained the notification, its fields stay valid
 *   until the observer releases it;
 * - releasing object or userInfo inside -recycle runs outside the pool lock so
 *   a -dealloc that posts another notification does not deadlock;
 * - copying the name in +newTempNotificationWithName: runs outside the pool
 *   lock so a custom -copyWithZone: that posts a notification or throws neither
 *   deadlocks nor leaves the lock stuck.
 *
 * Prints PASS/FAIL lines; exit code is failure count. No ARC, no Blocks.
 */
#import <Foundation/Foundation.h>
#include <stdio.h>

static int failures;
static int gSenderDeallocs;
static int gInfoDeallocs;
static int gDeallocPosts;

static void expect(BOOL ok, const char *what)
{
    printf("%s: %s\n", ok ? "PASS" : "FAIL", what);
    if (!ok)
        failures++;
}

@interface TrackedObj : NSObject { @public int *counter; } @end
@implementation TrackedObj
- (void) dealloc { if (counter != NULL) (*counter)++; [super dealloc]; }
@end

@interface DeallocPostingObj : NSObject {
@public
    NSNotificationCenter *center;
    NSString *postName;
    int *counter;
} @end
@implementation DeallocPostingObj
- (void) dealloc {
    if (counter != NULL) (*counter)++;
    [center postNotificationName: postName object: nil];
    [postName release];
    [super dealloc];
}
@end

@interface ReentrantCopyString : NSString {
    NSString *_inner;
    NSNotificationCenter *_center;
    BOOL _shouldThrow;
}
- (instancetype) initWithString: (NSString *) s center: (NSNotificationCenter *) c shouldThrow: (BOOL) t;
@end
@implementation ReentrantCopyString
- (instancetype) initWithString: (NSString *) s center: (NSNotificationCenter *) c shouldThrow: (BOOL) t {
    if ((self = [super init]) != nil) { _inner = [s copy]; _center = c; _shouldThrow = t; }
    return self;
}
- (void) dealloc { [_inner release]; [super dealloc]; }
- (NSUInteger) length { return [_inner length]; }
- (unichar) characterAtIndex: (NSUInteger) idx { return [_inner characterAtIndex: idx]; }
- (id) copyWithZone: (NSZone *) zone {
    (void) zone;
    if (_shouldThrow) [NSException raise: @"DarlingNotifCopyEx" format: @"copy throw"];
    [_center postNotificationName: @"FromCopy" object: nil];
    return [_inner copy];
}
@end

@interface ThrowingRetainDict : NSDictionary @end
@implementation ThrowingRetainDict
- (NSUInteger) count { return 0; }
- (id) objectForKey: (id) key { (void) key; return nil; }
- (NSEnumerator *) keyEnumerator { return [[NSArray array] objectEnumerator]; }
- (id) retain { [NSException raise: @"DarlingNotifRetainEx" format: @"retain throw"]; return self; }
@end

@interface DeallocPostingString : NSString {
    NSString *_inner;
    NSNotificationCenter *_center;
    NSString *_postName;
    int *_counter;
}
- (instancetype) initWithString: (NSString *) s center: (NSNotificationCenter *) c
                       postName: (NSString *) p counter: (int *) cnt;
@end
@implementation DeallocPostingString
- (instancetype) initWithString: (NSString *) s center: (NSNotificationCenter *) c
                       postName: (NSString *) p counter: (int *) cnt {
    if ((self = [super init]) != nil) {
        _inner = [s copy]; _center = c; _postName = [p copy]; _counter = cnt;
    }
    return self;
}
- (void) dealloc {
    if (_counter != NULL) (*_counter)++;
    [_center postNotificationName: _postName object: nil];
    [_postName release]; [_inner release];
    [super dealloc];
}
- (NSUInteger) length { return [_inner length]; }
- (unichar) characterAtIndex: (NSUInteger) idx { return [_inner characterAtIndex: idx]; }
- (id) copyWithZone: (NSZone *) zone { (void) zone; return [self retain]; }
@end

@interface TestObserver : NSObject {
@public
    NSNotification *retainedNote;
    id *releaseSlot;
    int hits;
    BOOL shouldRetain;
    BOOL shouldThrow;
}
- (void) onNote: (NSNotification *) note;
@end
@implementation TestObserver
- (void) dealloc { [retainedNote release]; [super dealloc]; }
- (void) onNote: (NSNotification *) note {
    hits++;
    if (shouldRetain) { [retainedNote release]; retainedNote = [note retain]; }
    if (releaseSlot != NULL && *releaseSlot != nil) { [*releaseSlot release]; *releaseSlot = nil; }
    if (shouldThrow) [NSException raise: @"DarlingNotifTestEx" format: @"observer throw"];
}
@end

int main(void)
{
    NSAutoreleasePool *outer = [[NSAutoreleasePool alloc] init];
    NSNotificationCenter *nc = [[[NSNotificationCenter alloc] init] autorelease];

    /* 1. Throwing observer still recycles notification and releases object/userInfo. */
    gSenderDeallocs = 0;
    gInfoDeallocs = 0;
    {
        NSAutoreleasePool *p = [[NSAutoreleasePool alloc] init];
        TestObserver *obs = [[[TestObserver alloc] init] autorelease];
        obs->shouldThrow = YES;
        [nc addObserver: obs selector: @selector(onNote:) name: @"Throw1" object: nil];

        TrackedObj *sender = [[TrackedObj alloc] init];
        sender->counter = &gSenderDeallocs;
        TrackedObj *val = [[TrackedObj alloc] init];
        val->counter = &gInfoDeallocs;
        NSDictionary *info = [[NSDictionary alloc] initWithObjectsAndKeys: val, @"k", nil];
        [val release];

        BOOL caught = NO;
        @try {
            [nc postNotificationName: @"Throw1" object: sender userInfo: info];
        } @catch (NSException *ex) {
            caught = [[ex name] isEqualToString: @"DarlingNotifTestEx"];
        }
        [nc removeObserver: obs];
        [info release];
        [sender release];
        [p drain];
        expect(caught, "observer exception propagates from postNotificationName:");
    }
    expect(gSenderDeallocs == 1, "sender released when observer throws");
    expect(gInfoDeallocs == 1, "userInfo released when observer throws");

    /* 2. Throwing observer that retained the notification keeps valid fields until released. */
    gSenderDeallocs = 0;
    gInfoDeallocs = 0;
    {
        NSAutoreleasePool *p = [[NSAutoreleasePool alloc] init];
        TestObserver *obs = [[[TestObserver alloc] init] autorelease];
        obs->shouldRetain = YES;
        obs->shouldThrow = YES;
        [nc addObserver: obs selector: @selector(onNote:) name: @"Throw2" object: nil];

        TrackedObj *sender = [[TrackedObj alloc] init];
        sender->counter = &gSenderDeallocs;
        TrackedObj *val = [[TrackedObj alloc] init];
        val->counter = &gInfoDeallocs;
        NSDictionary *info = [[NSDictionary alloc] initWithObjectsAndKeys: val, @"k", nil];
        [val release];

        BOOL caught = NO;
        @try {
            [nc postNotificationName: @"Throw2" object: sender userInfo: info];
        } @catch (NSException *ex) {
            caught = [[ex name] isEqualToString: @"DarlingNotifTestEx"];
        }
        [nc removeObserver: obs];
        [info release];
        [sender release];

        expect(caught && obs->retainedNote != nil, "retained notification survives throw");
        expect([[obs->retainedNote name] isEqualToString: @"Throw2"]
               && [obs->retainedNote object] != nil
               && [[obs->retainedNote userInfo] objectForKey: @"k"] != nil,
               "retained notification keeps name, object, and userInfo intact");
        expect(gSenderDeallocs == 0 && gInfoDeallocs == 0,
               "retained notification still owns sender and userInfo");

        [obs->retainedNote release];
        obs->retainedNote = nil;
        [p drain];
    }
    expect(gSenderDeallocs == 1 && gInfoDeallocs == 1,
           "releasing retained notification frees sender and userInfo");

    /* 3. Sender -dealloc posting a nested notification during -recycle does not deadlock. */
    gDeallocPosts = 0;
    {
        NSAutoreleasePool *p = [[NSAutoreleasePool alloc] init];
        TestObserver *deallocObs = [[[TestObserver alloc] init] autorelease];
        [nc addObserver: deallocObs selector: @selector(onNote:) name: @"FromSenderDealloc" object: nil];

        DeallocPostingObj *sender = [[DeallocPostingObj alloc] init];
        sender->center = nc;
        sender->postName = [@"FromSenderDealloc" copy];
        sender->counter = &gDeallocPosts;

        id slot = sender;
        TestObserver *outerObs = [[[TestObserver alloc] init] autorelease];
        outerObs->releaseSlot = &slot;
        [nc addObserver: outerObs selector: @selector(onNote:) name: @"OuterSender" object: nil];

        [nc postNotificationName: @"OuterSender" object: sender];
        [nc removeObserver: outerObs];
        [nc removeObserver: deallocObs];
        expect(gDeallocPosts == 1 && deallocObs->hits == 1,
               "sender dealloc posting notification during recycle succeeds without deadlock");
        [p drain];
    }

    /* 4. userInfo value -dealloc posting a nested notification during -recycle does not deadlock. */
    gDeallocPosts = 0;
    {
        NSAutoreleasePool *p = [[NSAutoreleasePool alloc] init];
        TestObserver *deallocObs = [[[TestObserver alloc] init] autorelease];
        [nc addObserver: deallocObs selector: @selector(onNote:) name: @"FromInfoDealloc" object: nil];

        DeallocPostingObj *val = [[DeallocPostingObj alloc] init];
        val->center = nc;
        val->postName = [@"FromInfoDealloc" copy];
        val->counter = &gDeallocPosts;
        NSDictionary *info = [[NSDictionary alloc] initWithObjectsAndKeys: val, @"k", nil];
        [val release];

        id slot = info;
        TestObserver *outerObs = [[[TestObserver alloc] init] autorelease];
        outerObs->releaseSlot = &slot;
        [nc addObserver: outerObs selector: @selector(onNote:) name: @"OuterInfo" object: nil];

        [nc postNotificationName: @"OuterInfo" object: nil userInfo: info];
        [nc removeObserver: outerObs];
        [nc removeObserver: deallocObs];
        expect(gDeallocPosts == 1 && deallocObs->hits == 1,
               "userInfo dealloc posting notification during recycle succeeds without deadlock");
        [p drain];
    }

    /* 5. Re-entrant and throwing name -copyWithZone: on pooled temp notification neither deadlocks nor sticks lock. */
    {
        NSAutoreleasePool *p = [[NSAutoreleasePool alloc] init];
        /* Seed the notification pool so +newTempNotificationWithName: takes the reuse path. */
        [nc postNotificationName: @"SeedPool" object: nil];

        TestObserver *copyObs = [[[TestObserver alloc] init] autorelease];
        [nc addObserver: copyObs selector: @selector(onNote:) name: @"FromCopy" object: nil];
        TestObserver *targetObs = [[[TestObserver alloc] init] autorelease];
        [nc addObserver: targetObs selector: @selector(onNote:) name: @"TargetNote" object: nil];

        ReentrantCopyString *reentrantName = [[[ReentrantCopyString alloc]
                initWithString: @"TargetNote" center: nc shouldThrow: NO] autorelease];
        [nc postNotificationName: reentrantName object: nil];
        expect(copyObs->hits == 1 && targetObs->hits == 1,
               "re-entrant copyWithZone: on pooled notification succeeds without deadlock");

        ReentrantCopyString *throwingName = [[[ReentrantCopyString alloc]
                initWithString: @"TargetNote" center: nc shouldThrow: YES] autorelease];
        BOOL caught = NO;
        @try {
            [nc postNotificationName: throwingName object: nil];
        } @catch (NSException *ex) {
            caught = [[ex name] isEqualToString: @"DarlingNotifCopyEx"];
        }
        expect(caught, "throwing copyWithZone: propagates cleanly");

        [nc postNotificationName: @"TargetNote" object: nil];
        expect(targetObs->hits == 2, "pool remains usable after copyWithZone: throw");

        /* Throwing userInfo -retain on pooled notification must release notif and already-retained sender. */
        gSenderDeallocs = 0;
        TrackedObj *sender = [[TrackedObj alloc] init];
        sender->counter = &gSenderDeallocs;
        ThrowingRetainDict *badInfo = [[ThrowingRetainDict alloc] init];
        BOOL retainCaught = NO;
        @try {
            [nc postNotificationName: @"TargetNote" object: sender userInfo: badInfo];
        } @catch (NSException *ex) {
            retainCaught = [[ex name] isEqualToString: @"DarlingNotifRetainEx"];
        }
        [badInfo release];
        [sender release];
        expect(retainCaught, "throwing userInfo retain propagates cleanly");
        expect(gSenderDeallocs == 1, "pooled notification released when userInfo retain throws");

        [nc removeObserver: copyObs];
        [nc removeObserver: targetObs];
        [p drain];
    }

    /* 6. oldName -dealloc posting during -recycle does not deadlock. */
    gDeallocPosts = 0;
    {
        NSAutoreleasePool *p = [[NSAutoreleasePool alloc] init];
        TestObserver *deallocObs = [[[TestObserver alloc] init] autorelease];
        [nc addObserver: deallocObs selector: @selector(onNote:) name: @"FromNameDealloc" object: nil];

        DeallocPostingString *nameStr = [[DeallocPostingString alloc]
                initWithString: @"OuterName" center: nc postName: @"FromNameDealloc" counter: &gDeallocPosts];
        id slot = nameStr;
        TestObserver *outerObs = [[[TestObserver alloc] init] autorelease];
        outerObs->releaseSlot = &slot;
        [nc addObserver: outerObs selector: @selector(onNote:) name: @"OuterName" object: nil];

        [nc postNotificationName: nameStr object: nil];
        [nc removeObserver: outerObs];
        [nc removeObserver: deallocObs];
        expect(gDeallocPosts == 1 && deallocObs->hits == 1,
               "name dealloc posting notification during recycle succeeds without deadlock");
        [p drain];
    }

    /* 7. If oldObject -dealloc posts a notification whose observer throws, oldUserInfo is still released. */
    gDeallocPosts = 0;
    gInfoDeallocs = 0;
    {
        NSAutoreleasePool *p = [[NSAutoreleasePool alloc] init];
        TestObserver *throwObs = [[[TestObserver alloc] init] autorelease];
        throwObs->shouldThrow = YES;
        [nc addObserver: throwObs selector: @selector(onNote:) name: @"FromThrowingDealloc" object: nil];

        DeallocPostingObj *sender = [[DeallocPostingObj alloc] init];
        sender->center = nc;
        sender->postName = [@"FromThrowingDealloc" copy];
        sender->counter = &gDeallocPosts;

        TrackedObj *val = [[TrackedObj alloc] init];
        val->counter = &gInfoDeallocs;
        NSDictionary *info = [[NSDictionary alloc] initWithObjectsAndKeys: val, @"k", nil];
        [val release];

        id slot = sender;
        TestObserver *outerObs = [[[TestObserver alloc] init] autorelease];
        outerObs->releaseSlot = &slot;
        [nc addObserver: outerObs selector: @selector(onNote:) name: @"OuterThrowDealloc" object: nil];

        BOOL caught = NO;
        @try {
            [nc postNotificationName: @"OuterThrowDealloc" object: sender userInfo: info];
        } @catch (NSException *ex) {
            caught = [[ex name] isEqualToString: @"DarlingNotifTestEx"];
        }
        [info release];
        [nc removeObserver: outerObs];
        [nc removeObserver: throwObs];
        [p drain];
        expect(caught && gDeallocPosts == 1, "exception from nested post during recycle propagates");
    }
    expect(gInfoDeallocs == 1, "oldUserInfo still released when oldObject dealloc throws");

    /* 8. nil-name post behaves consistently with empty and non-empty pool. */
    {
        NSAutoreleasePool *p = [[NSAutoreleasePool alloc] init];
        TestObserver *obs = [[[TestObserver alloc] init] autorelease];
        obs->shouldRetain = YES;
        [nc addObserver: obs selector: @selector(onNote:) name: nil object: nil];
        [nc postNotificationName: @"SeedBeforeNil" object: nil];
        obs->hits = 0;
        NSString *nilName = nil;
        [nc postNotificationName: nilName object: nil];
        expect(obs->hits == 1 && obs->retainedNote == nil,
               "nil-name post delivers nil notification cleanly with populated pool");
        [nc removeObserver: obs];
        [p drain];
    }

    [outer drain];
    printf(failures ? "%d failure(s)\n" : "ALL PASSED\n", failures);
    return failures;
}
