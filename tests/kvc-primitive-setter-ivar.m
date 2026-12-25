// CFLAGS: -framework Foundation
// Regression test for KVC primitive setter ivar lookup (trailing ':' strip),
// +1 ownership of _createValue{Getter,Setter}WithContainerClassID:key:,
// self-vs-cls dispatch, the NSKeyValue{Method,Ivar,Undefined}{Getter,Setter} classes and the ivar search order.
#import <Foundation/Foundation.h>
#import <objc/message.h>
#import <objc/runtime.h>
#include <stdio.h>
#include <stdlib.h>

@interface NSObject (KVCPrivateTest)
+ (id)_createValueGetterWithContainerClassID:(Class)cls key:(NSString *)key;
+ (id)_createValueSetterWithContainerClassID:(Class)cls key:(NSString *)key;
+ (id)_createValuePrimitiveSetterWithContainerClassID:(Class)cls key:(NSString *)key;
@end

extern void _NSSetUsingKeyValueSetter(id obj, id setter, id value);
extern id _NSGetUsingKeyValueGetter(id obj, id getter);

@interface IvarBox : NSObject {
@public
    short _underShort;
    short plainShort;
    short _isFlag;
    short isOther;
    short a;
    NSString *identifier;
}
- (void)dummy;
@end

@implementation IvarBox
- (void)dummy {}
@end

@interface CustomUndefBox : NSObject {
@public
    NSString *lastGetKey;
    NSString *lastSetKey;
    id lastSetValue;
}
@end

@implementation CustomUndefBox
- (id)valueForUndefinedKey:(NSString *)key {
    [lastGetKey release];
    lastGetKey = [key copy];
    return @"custom-undef";
}
- (void)setValue:(id)value forUndefinedKey:(NSString *)key {
    [lastSetKey release];
    lastSetKey = [key copy];
    [lastSetValue release];
    lastSetValue = [value retain];
}
- (void)dealloc {
    [lastGetKey release];
    [lastSetKey release];
    [lastSetValue release];
    [super dealloc];
}
@end

@interface OrderBox : NSObject {
@public
    short _isB;
    short b;
    short _URL;
    short _low;
}
@end

@implementation OrderBox
@end

static IvarBox *gReentrantHelper = nil;

@interface ReentrantBox : NSObject {
@public
    short outer;
}
@end

@implementation ReentrantBox
+ (id)_createValueGetterWithContainerClassID:(Class)cls key:(NSString *)key {
    if ([key isEqualToString:@"outer"] && gReentrantHelper != nil) {
        (void)[gReentrantHelper valueForKey:@"isOther"];
    }
    return [super _createValueGetterWithContainerClassID:cls key:key];
}
@end

@interface ShortObserver : NSObject {
@public
    int calls;
    short lastNew;
}
@end

@implementation ShortObserver
- (void)observeValueForKeyPath:(NSString *)keyPath
                      ofObject:(id)object
                        change:(NSDictionary *)change
                       context:(void *)context {
    (void)keyPath;
    (void)object;
    (void)context;
    calls++;
    id newVal = [change objectForKey:NSKeyValueChangeNewKey];
    if ([newVal respondsToSelector:@selector(shortValue)]) {
        lastNew = [newVal shortValue];
    }
}
@end

static int failures = 0;

static void expect_true(int cond, const char *msg) {
    if (!cond) {
        fprintf(stderr, "FAIL: %s\n", msg);
        failures++;
    }
}

int main(void) {
    @autoreleasepool {
        const char *clsNames[6] = {
            "NSKeyValueMethodSetter",
            "NSKeyValueIvarSetter",
            "NSKeyValueUndefinedSetter",
            "NSKeyValueMethodGetter",
            "NSKeyValueIvarGetter",
            "NSKeyValueUndefinedGetter"
        };
        for (int i = 0; i < 6; i++) {
            Class c = objc_getClass(clsNames[i]);
            expect_true(c != Nil, clsNames[i]);
        }

        Class ivarSetterCls = objc_getClass("NSKeyValueIvarSetter");
        Class undefSetterCls = objc_getClass("NSKeyValueUndefinedSetter");
        Class undefGetterCls = objc_getClass("NSKeyValueUndefinedGetter");
        Class ivarGetterCls = objc_getClass("NSKeyValueIvarGetter");

        IvarBox *box = [[IvarBox alloc] init];
        Class bcls = [IvarBox class];

        // 1. Primitive setter ivar lookup across all four ivar naming patterns.
        id sUnder = [IvarBox _createValuePrimitiveSetterWithContainerClassID:bcls key:@"underShort"];
        expect_true([sUnder isKindOfClass:ivarSetterCls], "primitive setter finds _underShort");
        _NSSetUsingKeyValueSetter(box, sUnder, [NSNumber numberWithShort:7]);
        expect_true(box->_underShort == 7, "primitive setter writes _underShort");
        [sUnder release];

        id sPlain = [IvarBox _createValuePrimitiveSetterWithContainerClassID:bcls key:@"plainShort"];
        expect_true([sPlain isKindOfClass:ivarSetterCls], "primitive setter finds plainShort");
        _NSSetUsingKeyValueSetter(box, sPlain, [NSNumber numberWithShort:9]);
        expect_true(box->plainShort == 9, "primitive setter writes plainShort");
        [sPlain release];

        id sIsUnder = [IvarBox _createValuePrimitiveSetterWithContainerClassID:bcls key:@"flag"];
        expect_true([sIsUnder isKindOfClass:ivarSetterCls], "primitive setter finds _isFlag");
        _NSSetUsingKeyValueSetter(box, sIsUnder, [NSNumber numberWithShort:11]);
        expect_true(box->_isFlag == 11, "primitive setter writes _isFlag");
        [sIsUnder release];

        id sIsPlain = [IvarBox _createValuePrimitiveSetterWithContainerClassID:bcls key:@"other"];
        expect_true([sIsPlain isKindOfClass:ivarSetterCls], "primitive setter finds isOther");
        _NSSetUsingKeyValueSetter(box, sIsPlain, [NSNumber numberWithShort:13]);
        expect_true(box->isOther == 13, "primitive setter writes isOther");
        [sIsPlain release];

        id sObj = [IvarBox _createValuePrimitiveSetterWithContainerClassID:bcls key:@"identifier"];
        expect_true([sObj isKindOfClass:ivarSetterCls], "primitive setter finds identifier");
        _NSSetUsingKeyValueSetter(box, sObj, @"abc");
        expect_true([box->identifier isEqualToString:@"abc"], "primitive setter writes identifier");
        [sObj release];

        id sSingle = [IvarBox _createValuePrimitiveSetterWithContainerClassID:bcls key:@"a"];
        expect_true([sSingle isKindOfClass:ivarSetterCls], "primitive setter finds single-char ivar a");
        _NSSetUsingKeyValueSetter(box, sSingle, [NSNumber numberWithShort:5]);
        expect_true(box->a == 5, "primitive setter writes a");
        [sSingle release];

        id sEmpty = [IvarBox _createValuePrimitiveSetterWithContainerClassID:bcls key:@""];
        expect_true([sEmpty isKindOfClass:undefSetterCls], "empty key returns NSKeyValueUndefinedSetter");
        [sEmpty release];

        id sColon = [IvarBox _createValuePrimitiveSetterWithContainerClassID:bcls key:@"plainShort:"];
        expect_true([sColon isKindOfClass:undefSetterCls], "key ending with colon returns NSKeyValueUndefinedSetter");
        [sColon release];

        // 2. +1 ownership: repeated create + release must not corrupt cached KVC accessors.
        for (int i = 0; i < 16; i++) {
            id g = [IvarBox _createValueGetterWithContainerClassID:bcls key:@"plainShort"];
            id s = [IvarBox _createValueSetterWithContainerClassID:bcls key:@"plainShort"];
            expect_true([g isKindOfClass:ivarGetterCls], "createValueGetter returns NSKeyValueIvarGetter");
            expect_true([s isKindOfClass:ivarSetterCls], "createValueSetter returns NSKeyValueIvarSetter");
            [g release];
            [s release];
        }
        [box setValue:[NSNumber numberWithShort:42] forKey:@"plainShort"];
        expect_true([[box valueForKey:@"plainShort"] shortValue] == 42, "KVC still works after create+release");

        // 3. self vs cls dispatch: calling on NSObject searches NSObject, not containerClassID.
        id nsObjGetter = [NSObject _createValueGetterWithContainerClassID:bcls key:@"plainShort"];
        expect_true([nsObjGetter isKindOfClass:undefGetterCls], "NSObject createValueGetter searches self, not cls");
        [nsObjGetter release];

        id subGetter = [IvarBox _createValueGetterWithContainerClassID:bcls key:@"plainShort"];
        expect_true([subGetter isKindOfClass:ivarGetterCls], "SubCls createValueGetter searches self");
        expect_true([_NSGetUsingKeyValueGetter(box, subGetter) shortValue] == 42, "SubCls getter reads 42");
        [subGetter release];

        // 4. Undefined accessor resolves container (self) overrides when container != cls.
        CustomUndefBox *undefBox = [[CustomUndefBox alloc] init];
        id uGet = [CustomUndefBox _createValueGetterWithContainerClassID:[NSObject class] key:@"missing"];
        expect_true([uGet isKindOfClass:undefGetterCls], "CustomUndefBox getter is NSKeyValueUndefinedGetter");
        id uVal = _NSGetUsingKeyValueGetter(undefBox, uGet);
        expect_true([uVal isEqualToString:@"custom-undef"] && [undefBox->lastGetKey isEqualToString:@"missing"],
                    "CustomUndefBox getter resolves self override");
        [uGet release];

        id uSet = [CustomUndefBox _createValueSetterWithContainerClassID:[NSObject class] key:@"missing"];
        expect_true([uSet isKindOfClass:undefSetterCls], "CustomUndefBox setter is NSKeyValueUndefinedSetter");
        _NSSetUsingKeyValueSetter(undefBox, uSet, @"hello");
        expect_true([undefBox->lastSetKey isEqualToString:@"missing"] && [undefBox->lastSetValue isEqualToString:@"hello"],
                    "CustomUndefBox setter resolves self override");
        [uSet release];
        [undefBox release];

        // 5. Re-entrant KVC inside subclass _createValueGetter must not deadlock NSKVOLock.
        ReentrantBox *rbox = [[ReentrantBox alloc] init];
        rbox->outer = 23;
        gReentrantHelper = box;
        expect_true([[rbox valueForKey:@"outer"] shortValue] == 23, "re-entrant KVC inside subclass override succeeds");
        gReentrantHelper = nil;
        [rbox release];

        // 6. KVO observing path with ivar setter.
        ShortObserver *obs = [[ShortObserver alloc] init];
        [box addObserver:obs forKeyPath:@"plainShort" options:NSKeyValueObservingOptionNew context:NULL];
        [box setValue:[NSNumber numberWithShort:77] forKey:@"plainShort"];
        expect_true(obs->calls == 1 && obs->lastNew == 77, "KVO fires with new value 77");
        [box removeObserver:obs forKeyPath:@"plainShort"];
        [obs release];

        [box release];

        // 7. Ivar search order _<key>, _is<Key>, <key>, is<Key>, with the key's own case for _<key> and <key>.
        OrderBox *order = [[OrderBox alloc] init];
        [order setValue:[NSNumber numberWithShort:2] forKey:@"b"];
        expect_true(order->_isB == 2 && order->b == 0, "_isB is set before b");
        [order setValue:[NSNumber numberWithShort:3] forKey:@"URL"];
        expect_true(order->_URL == 3, "key URL sets _URL");
        expect_true([[order valueForKey:@"URL"] shortValue] == 3, "key URL reads _URL");
        BOOL raised = NO;
        @try {
            [order setValue:[NSNumber numberWithShort:4] forKey:@"Low"];
        } @catch (NSException *e) {
            raised = [[e name] isEqualToString:NSUndefinedKeyException];
        }
        expect_true(raised && order->_low == 0, "key Low does not find _low");
        [order release];
    }

    if (failures == 0) {
        printf("PASS_KVC_PRIMITIVE_SETTER\n");
        return 0;
    }
    fprintf(stderr, "FAIL_COUNT=%d\n", failures);
    return 1;
}
