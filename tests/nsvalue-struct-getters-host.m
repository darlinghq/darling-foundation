// SPDX-License-Identifier: GPL-3.0-or-later
/* Runs NSValue's struct getters against a mock -objCType and -getValue:. Each case runs in a child, so an
 * AddressSanitizer report fails that case alone. tests/nsvalue-struct-getters-host.sh cuts the getters at build time. */
#include <objc/runtime.h>
#include <objc/encoding.h>
#include <setjmp.h>
#include <stdio.h>
#include <string.h>
#include <sys/wait.h>
#include <unistd.h>

typedef unsigned long NSUInteger;
typedef struct { NSUInteger location, length; } NSRange;
typedef struct { double x, y; } CGPoint;
typedef struct { double width, height; } CGSize;
typedef struct { CGPoint origin; CGSize size; } CGRect;
typedef struct { double a, b, c, d, tx, ty; } CGAffineTransform;
typedef struct { double top, left, bottom, right; } NSEdgeInsets;
typedef struct { double v[8]; } Big;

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

static NSString *NSInvalidArgumentException = @"invalid";
static jmp_buf raised;
@interface NSException : NSObject
+ (void)raise:(NSString *)name format:(NSString *)format, ...;
@end
@implementation NSException
+ (void)raise:(NSString *)name format:(NSString *)format, ... { longjmp(raised, name == NSInvalidArgumentException ? 1 : 2); }
@end

static const char *NSGetSizeAndAlignment(const char *type, NSUInteger *size, NSUInteger *align) {
    *size = objc_sizeof_type(type);
    return type;
}

#define GETTERS(X) \
    X(NSRange, rangeValue) X(CGRect, rectValue) X(CGSize, sizeValue) X(CGPoint, pointValue) \
    X(CGPoint, CGPointValue) X(CGRect, CGRectValue) X(CGSize, CGSizeValue) \
    X(CGAffineTransform, CGAffineTransformValue) X(NSEdgeInsets, edgeInsetsValue) \
    X(void *, pointerValue) X(id, nonretainedObjectValue)

@interface NSValue : NSObject { @public const char *type; unsigned char bytes[sizeof(Big)]; }
- (const char *)objCType;
- (void)getValue:(void *)buffer;
#define DECLARE(TYPE, NAME) - (TYPE)NAME;
GETTERS(DECLARE)
@end

#include HELPER_INC

@implementation NSValue
- (const char *)objCType { return type; }
- (void)getValue:(void *)buffer { memcpy(buffer, bytes, objc_sizeof_type(type)); }
#include GETTERS_INC
@end

enum {EXACT, LONGER, SHORTER, VALUES};
static const char *const value_names[] = {"exact", "longer", "shorter"};
#define NAMED(TYPE, NAME) #NAME,
static const char *const getter_names[] = {GETTERS(NAMED)};
#define ENCODED(TYPE, NAME) @encode(TYPE),
#define SIZED(TYPE, NAME) sizeof(TYPE),
#define GETTER_COUNT ((int)(sizeof(getter_names) / sizeof(getter_names[0])))

static int run(int getter, int what) {
    NSValue *value = class_createInstance([NSValue class], 0);
    const char *types[] = {GETTERS(ENCODED)};
    const size_t sizes[] = {GETTERS(SIZED)};
    size_t size = sizes[getter];
    unsigned char got[sizeof(Big)] = {0}, wanted[sizeof(Big)] = {0};

    value->type = what == EXACT ? types[getter] : what == LONGER ? @encode(Big) : @encode(int);
    for (size_t i = 0; i < sizeof(value->bytes); i++) value->bytes[i] = (unsigned char)(i + 1);
    /* what a shorter value does not cover stays as the getter set it: the identity for a transform, else zero */
    CGAffineTransform identity = {1, 0, 0, 1, 0, 0};
    if (strcmp(getter_names[getter], "CGAffineTransformValue") == 0) memcpy(wanted, &identity, sizeof(identity));
    memcpy(wanted, value->bytes, what == SHORTER ? sizeof(int) : size);

    int exception = setjmp(raised);
    if (!exception) {
        int i = 0;
#define CALL(TYPE, NAME) if (getter == i++) { TYPE v = [value NAME]; memcpy(got, &v, sizeof(v)); }
        GETTERS(CALL)
    }

    int bad = exception != (what == LONGER) || (what != LONGER && memcmp(got, wanted, size) != 0);
    if (bad) printf("FAIL %s, %s value: exception %d\n", getter_names[getter], value_names[what], exception);
    return bad;
}

int main(void) {
    int cases = 0, failures = 0;
    for (int getter = 0; getter < GETTER_COUNT; getter++)
        for (int what = 0; what < VALUES; what++, cases++) {
            fflush(stdout);
            pid_t child = fork();
            if (child == 0) {
                int bad = run(getter, what);
                fflush(stdout);
                _exit(bad);
            }
            int status = 0;
            if (child < 0 || waitpid(child, &status, 0) != child) return 2;
            if (!WIFEXITED(status) || WEXITSTATUS(status) != 0) {
                printf("FAILED CASE %s, %s\n", getter_names[getter], value_names[what]);
                failures++;
            }
        }
    printf("%d cases, %d failures\n", cases, failures);
    return failures != 0 || cases != 33;
}
