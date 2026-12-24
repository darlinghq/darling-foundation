// SPDX-License-Identifier: GPL-3.0-or-later
/* Runs the KVC struct setters against mock NSValue, NSException and NSInvocation classes and the runtime's real
 * methods and ivars. Each case runs in a child, so an AddressSanitizer report fails that case alone.
 * tests/kvc-struct-value-size-host.sh cuts the setters from the source at build time. */
#include <objc/runtime.h>
#include <objc/encoding.h>
#include <setjmp.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>
#include <unistd.h>

typedef unsigned long NSUInteger;
typedef struct { NSUInteger location, length; } NSRange;
typedef struct { double x, y; } CGPoint;
typedef struct { double width, height; } CGSize;
typedef struct { CGPoint origin; CGSize size; } CGRect;
typedef struct { double a, b, c; } Triple;
typedef struct { double v[8]; } Big;
#define NSPointToCGPoint(p) (p)
#define NSSizeToCGSize(s) (s)
#define NSRectToCGRect(r) (r)
#define DEBUG_BREAK() abort()
/* the ivar spellings of NSExternals.h, for the unnamed structs here: an ivar's encoding names the fields */
#define IVAR_NSRANGE "{?=\"location\"Q\"length\"Q}"
#define IVAR_CGPOINT "{?=\"x\"d\"y\"d}"
#define IVAR_CGSIZE "{?=\"width\"d\"height\"d}"
#define IVAR_CGRECT "{?=\"origin\"{?=\"x\"d\"y\"d}\"size\"{?=\"width\"d\"height\"d}}"

@class NSString;
__attribute__((objc_root_class))
@interface NSObject { Class isa; }
+ (Class)class;
@end
@implementation NSObject
+ (Class)class { return self; }
@end
@interface NSString : NSObject
@end
@implementation NSString
@end
@interface NSConstantString : NSString { const char *chars; unsigned int length; }
@end
@implementation NSConstantString
@end

static NSString *NSInvalidArgumentException = @"invalid", *NSMallocException = @"malloc";
static jmp_buf raised;
@interface NSException : NSObject
+ (void)raise:(NSString *)name format:(NSString *)format, ...;
@end
@implementation NSException
+ (void)raise:(NSString *)name format:(NSString *)format, ... { longjmp(raised, name == NSInvalidArgumentException ? 1 : 2); }
@end

static const char *NSGetSizeAndAlignment(const char *type, NSUInteger *size, NSUInteger *align) {
    if (!type) return NULL;
    *size = objc_sizeof_type(type);
    return type;
}

@interface NSValue : NSObject { @public const char *type; unsigned char bytes[sizeof(Big)]; }
@end
@implementation NSValue
- (const char *)objCType { return type; }
- (void)getValue:(void *)buffer { memcpy(buffer, bytes, objc_sizeof_type(type)); }
/* as in NSValue.m: zeros for a value of another size */
#define GETTER(TYPE, NAME) - (TYPE)NAME { TYPE v = {0}; if (objc_sizeof_type(type) == sizeof(v)) [self getValue:&v]; return v; }
GETTER(NSRange, rangeValue)
GETTER(CGPoint, pointValue)
GETTER(CGSize, sizeValue)
GETTER(CGRect, rectValue)
@end
@interface NSValue (Scalars)
- (char)charValue; - (unsigned char)unsignedCharValue; - (short)shortValue; - (unsigned short)unsignedShortValue;
- (int)intValue; - (unsigned int)unsignedIntValue; - (long)longValue; - (unsigned long)unsignedLongValue;
- (long long)longLongValue; - (unsigned long long)unsignedLongLongValue; - (float)floatValue; - (double)doubleValue;
- (BOOL)boolValue;
- (id)retain;
- (id)autorelease;
@end

/* what reached the setter method, and whether nil did */
static unsigned char received[sizeof(Big)];
static int calls, nils, wills, dids;
static size_t argument_size;

@interface NSMethodSignature : NSObject
+ (id)signatureWithObjCTypes:(const char *)types;
@end
@implementation NSMethodSignature
+ (id)signatureWithObjCTypes:(const char *)types { return nil; }
@end
@interface NSInvocation : NSObject
@end
static NSInvocation *invocation;
@implementation NSInvocation
+ (id)invocationWithMethodSignature:(id)signature { return invocation; }
- (void)setTarget:(id)target {}
- (void)setSelector:(SEL)selector {}
- (void)setArgument:(void *)buffer atIndex:(long)index { memcpy(received, buffer, argument_size); }
- (void)invoke { calls++; }
@end

@interface Box : NSObject {
@public
    Triple triple;
    unsigned char guard0[8];
    NSRange range;
    unsigned char guard1[8];
    CGPoint point;
    unsigned char guard2[8];
    CGSize size;
    unsigned char guard3[8];
    CGRect rect; /* last, so that a longer copy leaves the object */
}
- (void)setNilValueForKey:(NSString *)key;
- (void)willChangeValueForKey:(NSString *)key;
- (void)didChangeValueForKey:(NSString *)key;
- (void)setTriple:(Triple)v;
- (void)setRange:(NSRange)v;
- (void)setPoint:(CGPoint)v;
- (void)setSize:(CGSize)v;
- (void)setRect:(CGRect)v;
@end
@implementation Box
- (void)setNilValueForKey:(NSString *)key { nils++; }
- (void)willChangeValueForKey:(NSString *)key { wills++; }
- (void)didChangeValueForKey:(NSString *)key { dids++; }
- (void)setTriple:(Triple)v {}
- (void)setRange:(NSRange)v {}
- (void)setPoint:(CGPoint)v {}
- (void)setSize:(CGSize)v {}
- (void)setRect:(CGRect)v {}
@end

#define SINK(NAME, TYPE) \
    static void sink##NAME(id o, Method m, TYPE v) { memcpy(received, &v, sizeof(v)); calls++; }
SINK(Range, NSRange)
SINK(Point, CGPoint)
SINK(Size, CGSize)
SINK(Rect, CGRect)
static void *sink;
#define method_invoke sink

/* The documented index: 0 is self, 1 is _cmd. The libobjc2 1.7 copy in cctools-port does not skip the return type,
 * so its own function answers ":" for index 2. */
static char *argumentType(Method method, unsigned int index) {
    const char *type = method_getTypeEncoding(method);
    for (unsigned int i = 0; i <= index; i++) type = objc_skip_argspec(type);
    return strndup(type, objc_skip_typespec(type) - type);
}
#define method_copyArgumentType argumentType

#include SETTERS_INC

typedef void (*WithMethod)(id, SEL, id, NSString *, Method);
typedef void (*InIvar)(id, SEL, id, NSString *, Ivar);
static const struct kind {
    const char *name, *setter, *ivar, *encoding;
    WithMethod method;
    InIvar direct;
    void *sink;
} kinds[] = {
#define KIND(INFIX, NAME, IVAR, TYPE, SINK) \
    {NAME, "set" NAME ":", IVAR, @encode(TYPE), _NSSet##INFIX##ValueForKeyWithMethod, \
     _NSSet##INFIX##ValueForKeyInIvar, SINK}
    KIND(Struct, "Triple", "triple", Triple, NULL),
    KIND(Range, "Range", "range", NSRange, (void *)sinkRange),
    KIND(Point, "Point", "point", CGPoint, (void *)sinkPoint),
    KIND(Size, "Size", "size", CGSize, (void *)sinkSize),
    KIND(Rect, "Rect", "rect", CGRect, (void *)sinkRect),
};

enum {METHOD, IVAR, OBSERVED, PATHS};
static const char *const path_names[] = {"method", "ivar", "observed ivar"};

/* a value of the key's own type, of another type of the same size, a longer one, a shorter one, and nil */
enum {EXACT, SAME_SIZE, LONGER, SHORTER, NIL, VALUES};
static const char *const value_names[] = {"exact", "same size", "longer", "shorter", "nil"};

static int run(const struct kind *kind, int path, int what) {
    Box *box = class_createInstance([Box class], 0);
    unsigned char *start = (unsigned char *)box + ivar_getOffset(class_getInstanceVariable([Box class], "triple"));
    size_t all = class_getInstanceSize([Box class]) - (start - (unsigned char *)box);
    Ivar ivar = class_getInstanceVariable([Box class], kind->ivar);
    Method method = class_getInstanceMethod([Box class], sel_registerName(kind->setter));
    size_t size = objc_sizeof_type(kind->encoding);
    NSValue *value = nil;

    memset(start, 0xaa, all);
    memset(received, 0xaa, sizeof(received));
    invocation = class_createInstance([NSInvocation class], 0);
    argument_size = size;
    sink = kind->sink;
    if (what != NIL) {
        value = class_createInstance([NSValue class], 0);
        /* {?=dddd} is as long as CGRect, {?=ddd} as Triple, {?=dd} as the rest */
        const char *same = size == 32 ? "{?=dddd}" : size == 24 ? "{?=ddd}" : "{?=dd}";
        value->type = what == EXACT ? kind->encoding : what == SAME_SIZE ? same
                      : what == LONGER ? @encode(Big) : @encode(int);
        for (size_t i = 0; i < sizeof(value->bytes); i++) value->bytes[i] = (unsigned char)(i + 1);
    }

    int exception = setjmp(raised);
    if (!exception) {
        if (path == METHOD) kind->method(box, sel_registerName(kind->setter), value, nil, method);
        else if (path == IVAR) kind->direct(box, NULL, value, nil, ivar);
        else _NSSetValueAndNotifyForKeyInIvar(box, NULL, value, nil, ivar);
    }

    unsigned char expected[sizeof(Box *) + 256];
    memset(expected, 0xaa, all);
    int stored = what != NIL;
    int generic = kind->sink == NULL;
    /* what reaches the key: the value's prefix; a typed key gets zeros for another size */
    unsigned char wanted[sizeof(Big)] = {0};
    size_t copied = size;
    if (stored) {
        if (what == EXACT || what == SAME_SIZE || (generic && what == LONGER)) memcpy(wanted, value->bytes, size);
        else if (generic) memcpy(wanted, value->bytes, copied = sizeof(int));
    }
    if (stored && path != METHOD)
        /* a shorter value leaves the rest of a generic ivar as it was */
        memcpy(expected + ivar_getOffset(ivar) - (start - (unsigned char *)box), wanted, copied);
    int notified = path == OBSERVED;

    int bad = exception != 0 || nils != (what == NIL) || wills != notified || dids != notified
              || memcmp(start, expected, all) != 0 || calls != (stored && path == METHOD)
              || (stored && path == METHOD && memcmp(received, wanted, size) != 0);
    if (bad)
        printf("FAIL %s %s, %s value: exception %d, nil %d, calls %d, will %d, did %d\n", kind->name, path_names[path],
               value_names[what], exception, nils, calls, wills, dids);
    return bad;
}

int main(void) {
    int cases = 0, failures = 0;
    for (size_t k = 0; k < sizeof(kinds) / sizeof(kinds[0]); k++)
        for (int path = 0; path < PATHS; path++)
            for (int what = 0; what < VALUES; what++, cases++) {
                fflush(stdout);
                pid_t child = fork();
                if (child == 0) {
                    int bad = run(&kinds[k], path, what);
                    fflush(stdout);
                    _exit(bad);
                }
                int status = 0;
                if (child < 0 || waitpid(child, &status, 0) != child) return 2;
                if (!WIFEXITED(status) || WEXITSTATUS(status) != 0) {
                    printf("FAILED CASE %s, %s, %s\n", kinds[k].name, path_names[path], value_names[what]);
                    failures++;
                }
            }
    printf("%d cases, %d failures\n", cases, failures);
    return failures != 0 || cases != 75;
}
