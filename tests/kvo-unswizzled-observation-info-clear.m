// CFLAGS: -fno-objc-arc -framework Foundation
/*
 * Regression test for clearing observationInfo when the last KVO observer is
 * removed from an unswizzled class (e.g. NSMutableDictionary or a class with
 * +automaticallyNotifiesObserversForKey: returning NO), with either default
 * global storage or custom pointer storage. Also checks swizzled classes.
 */
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#include <stdio.h>

@interface TestObserver : NSObject {
@public
    int changes;
    id lastNew;
}
@end

@implementation TestObserver
- (void)dealloc {
    [lastNew release];
    [super dealloc];
}
- (void)observeValueForKeyPath:(NSString *)keyPath
                      ofObject:(id)object
                        change:(NSDictionary *)change
                       context:(void *)context {
    changes++;
    id val = [change objectForKey:NSKeyValueChangeNewKey];
    if (val != lastNew) {
        [lastNew release];
        lastNew = [val retain];
    }
}
@end

@interface ManualKVO : NSObject {
    NSString *_value;
    NSString *_other;
}
- (NSString *)value;
- (void)setValue:(NSString *)value;
- (NSString *)other;
- (void)setOther:(NSString *)other;
@end

@implementation ManualKVO
+ (BOOL)automaticallyNotifiesObserversForKey:(NSString *)key {
    return NO;
}
- (void)dealloc {
    [_value release];
    [_other release];
    [super dealloc];
}
- (NSString *)value { return _value; }
- (void)setValue:(NSString *)value {
    [self willChangeValueForKey:@"value"];
    if (_value != value) {
        [_value release];
        _value = [value copy];
    }
    [self didChangeValueForKey:@"value"];
}
- (NSString *)other { return _other; }
- (void)setOther:(NSString *)other {
    [self willChangeValueForKey:@"other"];
    if (_other != other) {
        [_other release];
        _other = [other copy];
    }
    [self didChangeValueForKey:@"other"];
}
@end

@interface ManualPointerKVO : NSObject {
    void *_observationInfo;
    NSString *_value;
    NSString *_other;
}
- (NSString *)value;
- (void)setValue:(NSString *)value;
- (NSString *)other;
- (void)setOther:(NSString *)other;
@end

@implementation ManualPointerKVO
+ (BOOL)automaticallyNotifiesObserversForKey:(NSString *)key {
    return NO;
}
- (void)dealloc {
    [_value release];
    [_other release];
    [super dealloc];
}
- (void *)observationInfo { return _observationInfo; }
- (void)setObservationInfo:(void *)info { _observationInfo = info; }
- (NSString *)value { return _value; }
- (void)setValue:(NSString *)value {
    [self willChangeValueForKey:@"value"];
    if (_value != value) {
        [_value release];
        _value = [value copy];
    }
    [self didChangeValueForKey:@"value"];
}
- (NSString *)other { return _other; }
- (void)setOther:(NSString *)other {
    [self willChangeValueForKey:@"other"];
    if (_other != other) {
        [_other release];
        _other = [other copy];
    }
    [self didChangeValueForKey:@"other"];
}
@end

@interface AutoKVO : NSObject {
    NSString *_value;
    int _count;
}
@property (nonatomic, copy) NSString *value;
@property (nonatomic, assign) int count;
@end

@implementation AutoKVO
@synthesize value = _value;
@synthesize count = _count;
- (void)dealloc {
    [_value release];
    [super dealloc];
}
@end

static int failures;
#define CHECK(cond) do { \
    if (!(cond)) { \
        printf("FAIL line %d: %s\n", __LINE__, #cond); \
        failures++; \
    } \
} while (0)

static void testMutableDictionary(void) {
    NSMutableDictionary *dict = [[NSMutableDictionary alloc] init];
    TestObserver *o1 = [[TestObserver alloc] init];
    TestObserver *o2 = [[TestObserver alloc] init];
    Class origClass = object_getClass(dict);

    CHECK([dict observationInfo] == NULL);

    [dict addObserver:o1 forKeyPath:@"value" options:NSKeyValueObservingOptionNew context:NULL];
    CHECK(object_getClass(dict) == origClass);
    CHECK([dict observationInfo] != NULL);
    [dict setObject:@"one" forKey:@"value"];
    CHECK(o1->changes == 1 && [o1->lastNew isEqual:@"one"]);

    [dict removeObserver:o1 forKeyPath:@"value"];
    CHECK([dict observationInfo] == NULL);
    [dict setObject:@"two" forKey:@"value"];
    CHECK(o1->changes == 1);

    // Double remove raises NSRangeException cleanly
    BOOL raised = NO;
    @try {
        [dict removeObserver:o1 forKeyPath:@"value"];
    } @catch (NSException *ex) {
        raised = [[ex name] isEqualToString:NSRangeException];
    }
    CHECK(raised);

    // Multiple observers: non-NULL until last is removed
    [dict addObserver:o1 forKeyPath:@"value" options:NSKeyValueObservingOptionNew context:NULL];
    [dict addObserver:o2 forKeyPath:@"other" options:NSKeyValueObservingOptionNew context:NULL];
    CHECK([dict observationInfo] != NULL);
    [dict removeObserver:o1 forKeyPath:@"value"];
    CHECK([dict observationInfo] != NULL);
    [dict setObject:@"three" forKey:@"other"];
    CHECK(o1->changes == 1 && o2->changes == 1 && [o2->lastNew isEqual:@"three"]);
    [dict removeObserver:o2 forKeyPath:@"other"];
    CHECK([dict observationInfo] == NULL);

    for (int i = 0; i < 20; i++) {
        [dict addObserver:o1 forKeyPath:@"value" options:NSKeyValueObservingOptionNew context:NULL];
        CHECK([dict observationInfo] != NULL);
        [dict setObject:[NSString stringWithFormat:@"v%d", i] forKey:@"value"];
        [dict removeObserver:o1 forKeyPath:@"value"];
        CHECK([dict observationInfo] == NULL);
    }
    CHECK(o1->changes == 21);

    [o2 release];
    [o1 release];
    [dict release];
}

static void testManualKVO(void) {
    ManualKVO *obj = [[ManualKVO alloc] init];
    TestObserver *o1 = [[TestObserver alloc] init];
    TestObserver *o2 = [[TestObserver alloc] init];

    CHECK([obj observationInfo] == NULL);

    [obj addObserver:o1 forKeyPath:@"value" options:NSKeyValueObservingOptionNew context:NULL];
    CHECK(object_getClass(obj) == [ManualKVO class]);
    CHECK([obj observationInfo] != NULL);
    [obj setValue:@"a"];
    CHECK(o1->changes == 1 && [o1->lastNew isEqual:@"a"]);

    [obj addObserver:o2 forKeyPath:@"other" options:NSKeyValueObservingOptionNew context:NULL];
    CHECK(object_getClass(obj) == [ManualKVO class]);
    [obj removeObserver:o1 forKeyPath:@"value"];
    CHECK([obj observationInfo] != NULL);
    [obj setValue:@"b"];
    [obj setOther:@"x"];
    CHECK(o1->changes == 1 && o2->changes == 1 && [o2->lastNew isEqual:@"x"]);

    [obj removeObserver:o2 forKeyPath:@"other"];
    CHECK([obj observationInfo] == NULL);
    [obj setOther:@"y"];
    CHECK(o2->changes == 1);

    [o2 release];
    [o1 release];
    [obj release];
}

static void testManualPointerKVO(void) {
    ManualPointerKVO *obj = [[ManualPointerKVO alloc] init];
    TestObserver *o1 = [[TestObserver alloc] init];
    TestObserver *o2 = [[TestObserver alloc] init];

    CHECK([obj observationInfo] == NULL);

    [obj addObserver:o1 forKeyPath:@"value" options:NSKeyValueObservingOptionNew context:NULL];
    CHECK(object_getClass(obj) == [ManualPointerKVO class]);
    CHECK([obj observationInfo] != NULL);
    [obj setValue:@"p1"];
    CHECK(o1->changes == 1 && [o1->lastNew isEqual:@"p1"]);

    [obj addObserver:o2 forKeyPath:@"other" options:NSKeyValueObservingOptionNew context:NULL];
    [obj removeObserver:o1 forKeyPath:@"value"];
    CHECK([obj observationInfo] != NULL);
    [obj setOther:@"q1"];
    CHECK(o1->changes == 1 && o2->changes == 1 && [o2->lastNew isEqual:@"q1"]);

    [obj removeObserver:o2 forKeyPath:@"other"];
    CHECK([obj observationInfo] == NULL);
    [obj setOther:@"q2"];
    CHECK(o2->changes == 1);

    for (int i = 0; i < 50; i++) {
        [obj addObserver:o1 forKeyPath:@"value" options:NSKeyValueObservingOptionNew context:NULL];
        CHECK([obj observationInfo] != NULL);
        [obj setValue:[NSString stringWithFormat:@"p%d", i]];
        [obj removeObserver:o1 forKeyPath:@"value"];
        CHECK([obj observationInfo] == NULL);
    }
    CHECK(o1->changes == 51);

    [o2 release];
    [o1 release];
    [obj release];
}

static void testAutoKVO(void) {
    AutoKVO *obj = [[AutoKVO alloc] init];
    TestObserver *o1 = [[TestObserver alloc] init];
    TestObserver *o2 = [[TestObserver alloc] init];

    CHECK([obj observationInfo] == NULL);

    [obj addObserver:o1 forKeyPath:@"value" options:NSKeyValueObservingOptionNew context:NULL];
    CHECK(object_getClass(obj) != [AutoKVO class]);
    CHECK([obj observationInfo] != NULL);
    obj.value = @"s1";
    CHECK(o1->changes == 1 && [o1->lastNew isEqual:@"s1"]);

    [obj addObserver:o2 forKeyPath:@"count" options:NSKeyValueObservingOptionNew context:NULL];
    [obj removeObserver:o1 forKeyPath:@"value"];
    CHECK(object_getClass(obj) != [AutoKVO class]);
    CHECK([obj observationInfo] != NULL);
    obj.count = 7;
    obj.value = @"s2";
    CHECK(o1->changes == 1 && o2->changes == 1 && [o2->lastNew isEqual:@7]);

    [obj removeObserver:o2 forKeyPath:@"count"];
    CHECK(object_getClass(obj) == [AutoKVO class]);
    CHECK([obj observationInfo] == NULL);
    obj.count = 8;
    CHECK(o2->changes == 1);

    [o2 release];
    [o1 release];
    [obj release];
}

int main(void) {
    @autoreleasepool {
        testMutableDictionary();
        testManualKVO();
        testManualPointerKVO();
        testAutoKVO();
    }
    if (failures) {
        return 1;
    }
    puts("PASS kvo-unswizzled-observation-info-clear");
    return 0;
}
