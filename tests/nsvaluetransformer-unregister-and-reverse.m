// Regression tests for NSValueTransformer unregistration (setValueTransformer:nil),
// reentrant dealloc outside the registry spinlock, and reverseTransformedValue:.
// Build: clang -framework Foundation tests/nsvaluetransformer-unregister-and-reverse.m -o test

#import <Foundation/Foundation.h>
#include <signal.h>
#include <stdio.h>
#include <unistd.h>

static int gFailures = 0;

#define EXPECT(cond, fmt, ...)                                                 \
    do {                                                                       \
        if (!(cond)) {                                                         \
            fprintf(stderr, "FAIL line %d: " fmt "\n", __LINE__,               \
                    ##__VA_ARGS__);                                            \
            gFailures++;                                                       \
        }                                                                      \
    } while (0)

static void onAlarm(int sig) {
    (void)sig;
    static const char msg[] = "FAIL: timed out (spinlock deadlock)\n";
    ssize_t unused = write(2, msg, sizeof(msg) - 1);
    (void)unused;
    _exit(2);
}

static int gReentrantDeallocCount = 0;

@interface ReentrantDeallocTransformer : NSValueTransformer
@end

@implementation ReentrantDeallocTransformer
- (void)dealloc {
    gReentrantDeallocCount++;
    // Re-enter the registry during dealloc: must not deadlock on registryLock.
    (void)[NSValueTransformer valueTransformerNames];
    (void)[NSValueTransformer valueTransformerForName:@"NonExistentReentrantProbe"];
    [super dealloc];
}
@end

static int gInitReplacedDeallocCount = 0;

@interface ReentrantInitReplaceTransformer : NSValueTransformer {
    BOOL _isInitSeed;
}
- (instancetype)initAsSeed;
@end

@implementation ReentrantInitReplaceTransformer
+ (void)initialize {
    if (self == [ReentrantInitReplaceTransformer class]) {
        ReentrantInitReplaceTransformer *seed = [[ReentrantInitReplaceTransformer alloc] initAsSeed];
        [NSValueTransformer setValueTransformer:seed forName:@"ReentrantInitReplaceTransformer"];
        [seed release]; // registry holds the only ref to seed
    }
}
- (instancetype)initAsSeed {
    self = [super init];
    if (self) _isInitSeed = YES;
    return self;
}
- (void)dealloc {
    if (_isInitSeed) {
        gInitReplacedDeallocCount++;
        (void)[NSValueTransformer valueTransformerNames];
    }
    [super dealloc];
}
@end

@interface ReentrantKeyString : NSString {
    NSString *_inner;
}
- (instancetype)initWithInner:(NSString *)s;
@end

@implementation ReentrantKeyString
- (instancetype)initWithInner:(NSString *)s {
    self = [super init];
    if (self) _inner = [s copy];
    return self;
}
- (void)dealloc {
    (void)[NSValueTransformer valueTransformerNames];
    [_inner release];
    [super dealloc];
}
- (id)copyWithZone:(NSZone *)zone {
    (void)zone;
    return [self retain];
}
- (NSUInteger)length { return [_inner length]; }
- (unichar)characterAtIndex:(NSUInteger)index { return [_inner characterAtIndex:index]; }
- (void)getCharacters:(unichar *)buffer range:(NSRange)range {
    (void)[NSValueTransformer valueTransformerNames];
    [_inner getCharacters:buffer range:range];
}
- (NSUInteger)hash {
    (void)[NSValueTransformer valueTransformerNames];
    return [_inner hash];
}
@end

@interface ThrowingKeyString : NSString
@end

@implementation ThrowingKeyString
- (NSUInteger)length {
    [NSException raise:@"TestKeyException" format:@"key length boom"];
    return 0;
}
- (unichar)characterAtIndex:(NSUInteger)index {
    (void)index;
    [NSException raise:@"TestKeyException" format:@"key char boom"];
    return 0;
}
@end

@interface NonReversibleTransformer : NSValueTransformer
@end

@implementation NonReversibleTransformer
+ (BOOL)allowsReverseTransformation { return NO; }
- (id)transformedValue:(id)value { return value; }
@end

@interface SelfInverseTransformer : NSValueTransformer
@end

@implementation SelfInverseTransformer
+ (BOOL)allowsReverseTransformation { return YES; }
- (id)transformedValue:(id)value {
    if ([value isKindOfClass:[NSNumber class]]) {
        return [NSNumber numberWithInt:-[value intValue]];
    }
    return value;
}
@end

static BOOL raisesInternalInconsistency(NSValueTransformer *t, id val) {
    volatile BOOL raised = NO;
    @try {
        (void)[t reverseTransformedValue:val];
    } @catch (NSException *e) {
        raised = [[e name] isEqualToString:NSInternalInconsistencyException];
    }
    return raised;
}

int main(void) {
    setvbuf(stdout, NULL, _IONBF, 0);
    signal(SIGALRM, onAlarm);
    alarm(10);

    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];

    // 1. Register and unregister with nil without throwing or deadlocking.
    {
        NSString *name = @"TestUnregisterTransformerName";
        NSValueTransformer *t = [[NSValueTransformer alloc] init];
        [NSValueTransformer setValueTransformer:t forName:name];
        EXPECT([NSValueTransformer valueTransformerForName:name] == t,
               "registered transformer must be returned");
        EXPECT([[NSValueTransformer valueTransformerNames] containsObject:name],
               "registered name must appear in valueTransformerNames");

        volatile BOOL threw = NO;
        @try {
            [NSValueTransformer setValueTransformer:nil forName:name];
        } @catch (NSException *e) {
            (void)e;
            threw = YES;
        }
        EXPECT(!threw, "setValueTransformer:nil forName: must not throw");
        EXPECT([NSValueTransformer valueTransformerForName:name] == nil,
               "unregistered transformer must return nil");
        EXPECT(![[NSValueTransformer valueTransformerNames] containsObject:name],
               "unregistered name must be removed from valueTransformerNames");

        // Unregistering an absent name is also a safe no-op.
        [NSValueTransformer setValueTransformer:nil forName:@"NeverRegisteredName"];
        [t release];
    }

    // 2. Replacing or unregistering a transformer whose -dealloc re-enters the registry.
    {
        NSString *name = @"TestReentrantDeallocName";
        ReentrantDeallocTransformer *t1 = [[ReentrantDeallocTransformer alloc] init];
        ReentrantDeallocTransformer *t2 = [[ReentrantDeallocTransformer alloc] init];
        [NSValueTransformer setValueTransformer:t1 forName:name];
        [t1 release]; // registry holds the only ref

        // Replacing t1 releases t1; its -dealloc calls valueTransformerNames/ForName:.
        [NSValueTransformer setValueTransformer:t2 forName:name];
        EXPECT(gReentrantDeallocCount == 1,
               "replacing transformer must dealloc old outside lock (got %d)", gReentrantDeallocCount);
        [t2 release]; // registry holds the only ref

        // Unregistering t2 releases t2 outside lock.
        [NSValueTransformer setValueTransformer:nil forName:name];
        EXPECT(gReentrantDeallocCount == 2,
               "unregistering transformer must dealloc old outside lock (got %d)", gReentrantDeallocCount);

        // Class-name lookup replacing a +initialize-registered seed whose -dealloc re-enters.
        NSValueTransformer *found = [NSValueTransformer valueTransformerForName:@"ReentrantInitReplaceTransformer"];
        EXPECT([found isKindOfClass:[ReentrantInitReplaceTransformer class]],
               "class-name lookup must instantiate ReentrantInitReplaceTransformer");
        EXPECT(gInitReplacedDeallocCount == 1,
               "replacing +initialize seed must dealloc old outside lock (got %d)", gInitReplacedDeallocCount);
        [NSValueTransformer setValueTransformer:nil forName:@"ReentrantInitReplaceTransformer"];
    }

    // 3. Mutable key, custom reentrant NSString key, and throwing key safety.
    {
        NSMutableString *key = [NSMutableString stringWithString:@"TestMutableKeyName"];
        NSValueTransformer *t = [[NSValueTransformer alloc] init];
        [NSValueTransformer setValueTransformer:t forName:key];
        [key appendString:@"_mutated"];
        EXPECT([NSValueTransformer valueTransformerForName:@"TestMutableKeyName"] == t,
               "original key must still resolve after mutating caller's NSMutableString");
        EXPECT([NSValueTransformer valueTransformerForName:key] == nil,
               "mutated key must not match");
        [NSValueTransformer setValueTransformer:nil forName:@"TestMutableKeyName"];

        ReentrantKeyString *rkey = [[ReentrantKeyString alloc] initWithInner:@"TestReentrantKeyName"];
        [NSValueTransformer setValueTransformer:t forName:rkey];
        EXPECT([NSValueTransformer valueTransformerForName:rkey] == t,
               "custom reentrant NSString key must resolve without deadlock");
        [NSValueTransformer setValueTransformer:nil forName:rkey];
        EXPECT([NSValueTransformer valueTransformerForName:rkey] == nil,
               "custom reentrant NSString key must unregister without deadlock");
        [rkey release];

        ThrowingKeyString *badKey = [[ThrowingKeyString alloc] init];
        volatile BOOL threwSet = NO;
        @try {
            [NSValueTransformer setValueTransformer:t forName:badKey];
        } @catch (NSException *e) {
            threwSet = [[e name] isEqualToString:@"TestKeyException"];
        }
        EXPECT(threwSet, "throwing key on set must propagate exception");

        volatile BOOL threwGet = NO;
        @try {
            (void)[NSValueTransformer valueTransformerForName:badKey];
        } @catch (NSException *e) {
            threwGet = [[e name] isEqualToString:@"TestKeyException"];
        }
        EXPECT(threwGet, "throwing key on lookup must propagate exception");
        // Verify lock is still healthy after exceptions.
        EXPECT([[NSValueTransformer valueTransformerNames] count] >= 6,
               "registry must remain usable after key exceptions");
        [badKey release];
        [t release];
    }

    // 4. nil name raises NSInvalidArgumentException for both non-nil and nil transformer.
    {
        NSString *nilName = nil;
        NSValueTransformer *t = [[NSValueTransformer alloc] init];
        volatile BOOL raised = NO;
        @try {
            [NSValueTransformer setValueTransformer:t forName:nilName];
        } @catch (NSException *e) {
            raised = [[e name] isEqualToString:NSInvalidArgumentException];
        }
        EXPECT(raised, "setValueTransformer:forName:nil must raise NSInvalidArgumentException");

        raised = NO;
        @try {
            [NSValueTransformer setValueTransformer:nil forName:nilName];
        } @catch (NSException *e) {
            raised = [[e name] isEqualToString:NSInvalidArgumentException];
        }
        EXPECT(raised, "setValueTransformer:nil forName:nil must raise NSInvalidArgumentException");

        EXPECT([NSValueTransformer valueTransformerForName:nilName] == nil,
               "valueTransformerForName:nil must return nil");
        [t release];
    }

    // 5. reverseTransformedValue: honors allowsReverseTransformation and delegates to transformedValue:.
    {
        NSValueTransformer *base = [[NSValueTransformer alloc] init];
        NSString *sample = @"identity";
        EXPECT([base reverseTransformedValue:sample] == sample,
               "base NSValueTransformer reverseTransformedValue: must return identity");
        [base release];
        NSValueTransformer *neg = [NSValueTransformer valueTransformerForName:NSNegateBooleanTransformerName];
        EXPECT([[neg transformedValue:[NSNumber numberWithBool:YES]] boolValue] == NO,
               "NSNegateBoolean transformedValue:YES must be NO");
        EXPECT([[neg reverseTransformedValue:[NSNumber numberWithBool:YES]] boolValue] == NO,
               "NSNegateBoolean reverseTransformedValue:YES must be NO");
        EXPECT([[neg reverseTransformedValue:[NSNumber numberWithBool:NO]] boolValue] == YES,
               "NSNegateBoolean reverseTransformedValue:NO must be YES");

        NSValueTransformer *isNil = [NSValueTransformer valueTransformerForName:NSIsNilTransformerName];
        NSValueTransformer *isNotNil = [NSValueTransformer valueTransformerForName:NSIsNotNilTransformerName];
        EXPECT(![[isNil class] allowsReverseTransformation], "NSIsNil must not allow reverse");
        EXPECT(![[isNotNil class] allowsReverseTransformation], "NSIsNotNil must not allow reverse");
        EXPECT(raisesInternalInconsistency(isNil, [NSNumber numberWithBool:YES]),
               "NSIsNil reverseTransformedValue: must raise NSInternalInconsistencyException");
        EXPECT(raisesInternalInconsistency(isNotNil, [NSNumber numberWithBool:YES]),
               "NSIsNotNil reverseTransformedValue: must raise NSInternalInconsistencyException");

        NonReversibleTransformer *nr = [[NonReversibleTransformer alloc] init];
        EXPECT(raisesInternalInconsistency(nr, @"abc"),
               "non-reversible subclass reverseTransformedValue: must raise NSInternalInconsistencyException");
        [nr release];

        SelfInverseTransformer *si = [[SelfInverseTransformer alloc] init];
        EXPECT([[si reverseTransformedValue:[NSNumber numberWithInt:7]] intValue] == -7,
               "default reverseTransformedValue: must call transformedValue:");
        [si release];
    }

    [pool drain];
    alarm(0);

    if (gFailures != 0) {
        fprintf(stderr, "TOTAL FAILURES: %d\n", gFailures);
        return 1;
    }
    printf("ALL PASSED\n");
    return 0;
}
