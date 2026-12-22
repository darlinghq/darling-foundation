// Copyright (C) 2026 Darling Team
//
// Guest test (manual; tests/ is not wired into the build) for -[NSXPCInterface classesForSelector:argumentIndex:ofReply:]:
// the public header documents property list types as allowed by default, so the getter returns a non-nil set before
// anything was set, and get / setByAddingObject: / set / get round-trips (this is what PrintKit does).
// A nil set passed to the setter raises NSInvalidArgumentException. The nil-raise is a GUESS pending a Mac probe.
#import <Foundation/Foundation.h>
#include <stdio.h>

@protocol DefClassesSvc
- (void)take:(NSArray *)items reply:(void (^)(NSDictionary *))reply;
@end

static int failures;
#define CHECK(c, msg) do { if (!(c)) { printf("FAIL %s\n", msg); failures++; } } while (0)

int main(void) {
    @autoreleasepool {
        NSXPCInterface *ifc = [NSXPCInterface interfaceWithProtocol:@protocol(DefClassesSvc)];
        SEL sel = @selector(take:reply:);

        NSSet *def = [ifc classesForSelector:sel argumentIndex:0 ofReply:NO];
        CHECK(def != nil, "default set is nil for the argument");
        NSSet *expected = [NSSet setWithObjects:[NSString class], [NSNumber class], [NSData class], [NSDate class],
                           [NSArray class], [NSDictionary class], nil];
        CHECK([def isEqualToSet:expected], "default set is not the property list classes");
        CHECK([ifc classesForSelector:sel argumentIndex:0 ofReply:YES] != nil, "default set is nil for the reply");

        NSSet *added = [def setByAddingObject:[NSURL class]];
        [ifc setClasses:added forSelector:sel argumentIndex:0 ofReply:NO];
        NSSet *again = [ifc classesForSelector:sel argumentIndex:0 ofReply:NO];
        CHECK([again isEqualToSet:added], "set after get+add does not read back");
        CHECK([again containsObject:[NSURL class]] && [again containsObject:[NSString class]], "added set lost classes");
        CHECK([[ifc classesForSelector:sel argumentIndex:0 ofReply:YES] isEqualToSet:expected], "reply set changed by setting the argument");

        BOOL raised = NO;
        @try { [ifc setClasses:nil forSelector:sel argumentIndex:0 ofReply:NO]; }
        @catch (NSException *e) { raised = [e.name isEqualToString:NSInvalidArgumentException]; }
        CHECK(raised, "nil set did not raise NSInvalidArgumentException");
        CHECK([[ifc classesForSelector:sel argumentIndex:0 ofReply:NO] isEqualToSet:added], "nil set changed the stored classes");

        printf("NSXPCINTERFACE-DEFAULT-CLASSES %s\n", failures ? "FAIL" : "PASS");
    }
    return failures ? 1 : 0;
}
