// Copyright (C) 2026 Darling Team
// CFLAGS: -framework Foundation
//
// Guest test (manual; tests/ is not wired into the build) for NSXPCInterface
// walking inherited protocols (excluding NSObject) when populating method info.
// Exercises multi-level inheritance, optional inherited methods, empty child
// protocols, diamond inheritance, child-over-parent override (optional over
// required), and dynamic protocols without extended method type encodings.
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#include <stdio.h>

@protocol XPCGrandParent
- (void)grandMethod:(NSArray *)items reply:(void (^)(NSDictionary *))reply;
@end

@protocol XPCParent <XPCGrandParent, NSObject>
- (void)parentRequired:(NSArray *)items;
@optional
- (void)parentOptional:(NSArray *)items reply:(void (^)(NSArray *))reply;
@end

@protocol XPCChild <XPCParent>
- (void)childDirect:(NSArray *)items;
@end

@protocol XPCEmptyChild <XPCParent>
@end

@protocol XPCDiamondBase
- (void)baseMethod:(NSArray *)items;
@end

@protocol XPCDiamondLeft <XPCDiamondBase>
- (void)leftMethod:(NSArray *)items;
@end

@protocol XPCDiamondRight <XPCDiamondBase>
- (void)rightMethod:(NSArray *)items;
@end

@protocol XPCDiamond <XPCDiamondLeft, XPCDiamondRight>
- (void)diamondMethod:(NSArray *)items;
@end

// Child declares an optional override with a reply block over parent's required
// method without a reply block: macOS keeps the required declaration. Among
// declarations of the same kind the child's wins.
@protocol XPCOverrideParent
- (void)overridden:(NSArray *)items withHandler:(NSString *)notABlock;
@end

@protocol XPCOverrideChild <XPCOverrideParent>
@optional
- (void)overridden:(NSArray *)items withHandler:(void (^)(NSDictionary *))reply;
@end

@protocol XPCRequiredOverrideChild <XPCOverrideParent>
- (void)overridden:(NSArray *)items withHandler:(void (^)(NSDictionary *))reply;
@end

static int failures;
#define CHECK(c, msg) do { if (!(c)) { printf("FAIL %s\n", msg); failures++; } } while (0)

static void checkRoundTrip(NSXPCInterface *ifc, SEL sel, NSUInteger argIdx, BOOL ofReply, const char *label) {
    NSSet *allowed = [NSSet setWithObjects:[NSArray class], [NSURL class], nil];
    @try {
        [ifc setClasses:allowed forSelector:sel argumentIndex:argIdx ofReply:ofReply];
        NSSet *got = [ifc classesForSelector:sel argumentIndex:argIdx ofReply:ofReply];
        CHECK([got isEqualToSet:allowed], label);
    } @catch (NSException *e) {
        printf("FAIL %s raised %s: %s\n", label, [[e name] UTF8String], [[e reason] UTF8String]);
        failures++;
    }
}

static void checkRaisesInvalidArg(NSXPCInterface *ifc, SEL sel, const char *label) {
    BOOL raised = NO;
    @try {
        [ifc classesForSelector:sel argumentIndex:0 ofReply:NO];
    } @catch (NSException *e) {
        raised = [[e name] isEqualToString:NSInvalidArgumentException];
    }
    CHECK(raised, label);
}

int main(void) {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];

    NSXPCInterface *childIfc = [NSXPCInterface interfaceWithProtocol:@protocol(XPCChild)];
    checkRoundTrip(childIfc, @selector(childDirect:), 0, NO, "childDirect: arg 0");
    checkRoundTrip(childIfc, @selector(parentRequired:), 0, NO, "parentRequired: arg 0");
    checkRoundTrip(childIfc, @selector(parentOptional:reply:), 0, NO, "parentOptional:reply: arg 0");
    checkRoundTrip(childIfc, @selector(parentOptional:reply:), 0, YES, "parentOptional:reply: reply 0");
    checkRoundTrip(childIfc, @selector(grandMethod:reply:), 0, NO, "grandMethod:reply: arg 0");
    checkRoundTrip(childIfc, @selector(grandMethod:reply:), 0, YES, "grandMethod:reply: reply 0");
    checkRaisesInvalidArg(childIfc, @selector(description), "NSObject selector description excluded");
    checkRaisesInvalidArg(childIfc, @selector(noSuchSelector:), "unknown selector raises");

    NSXPCInterface *emptyIfc = [NSXPCInterface interfaceWithProtocol:@protocol(XPCEmptyChild)];
    checkRoundTrip(emptyIfc, @selector(parentRequired:), 0, NO, "empty child inherits parentRequired:");
    checkRoundTrip(emptyIfc, @selector(parentOptional:reply:), 0, YES, "empty child inherits parentOptional:reply: reply");
    checkRoundTrip(emptyIfc, @selector(grandMethod:reply:), 0, NO, "empty child inherits grandMethod:reply:");
    checkRaisesInvalidArg(emptyIfc, @selector(description), "empty child excludes NSObject selector");

    NSXPCInterface *diamondIfc = [NSXPCInterface interfaceWithProtocol:@protocol(XPCDiamond)];
    checkRoundTrip(diamondIfc, @selector(baseMethod:), 0, NO, "diamond baseMethod:");
    checkRoundTrip(diamondIfc, @selector(leftMethod:), 0, NO, "diamond leftMethod:");
    checkRoundTrip(diamondIfc, @selector(rightMethod:), 0, NO, "diamond rightMethod:");
    checkRoundTrip(diamondIfc, @selector(diamondMethod:), 0, NO, "diamond diamondMethod:");

    NSXPCInterface *overrideIfc = [NSXPCInterface interfaceWithProtocol:@protocol(XPCOverrideChild)];
    checkRoundTrip(overrideIfc, @selector(overridden:withHandler:), 0, NO, "override child arg 0");
    BOOL noReply = NO;
    @try {
        [overrideIfc classesForSelector:@selector(overridden:withHandler:) argumentIndex:0 ofReply:YES];
    } @catch (NSException *e) {
        noReply = YES;
    }
    CHECK(noReply, "parent required declaration wins over child optional");

    NSXPCInterface *requiredIfc = [NSXPCInterface interfaceWithProtocol:@protocol(XPCRequiredOverrideChild)];
    checkRoundTrip(requiredIfc, @selector(overridden:withHandler:), 0, YES, "child required declaration wins over parent's");

    // Dynamic protocols have no compiler-emitted extendedMethodTypes(), exercising fallbackTypes.
    // (macOS refuses such a protocol; Darling accepts it.)
    SEL dynSel = sel_registerName("dynMethod:");
    Protocol *dynBase = objc_allocateProtocol("XPCDynamicBaseProto");
    Protocol *dynChild = objc_allocateProtocol("XPCDynamicEmptyChildProto");
    CHECK(dynBase != NULL && dynChild != NULL, "allocate dynamic protocols");
    if (dynBase && dynChild) {
        protocol_addMethodDescription(dynBase, dynSel, "v@:@", YES, YES);
        objc_registerProtocol(dynBase);
        protocol_addProtocol(dynChild, dynBase);
        objc_registerProtocol(dynChild);

        NSXPCInterface *dynIfc = [NSXPCInterface interfaceWithProtocol:dynChild];
        checkRoundTrip(dynIfc, dynSel, 0, NO, "dynamic inherited method uses fallbackTypes");
    }

    printf("NSXPCINTERFACE-INHERITED-PROTOCOLS %s\n", failures ? "FAIL" : "PASS");
    [pool drain];
    return failures ? 1 : 0;
}
