#import <Foundation/Foundation.h>
#import <Foundation/NSDeprecatedKeyValueCoding.h>
#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

typedef struct {
    uint8_t a;
    uint8_t b;
} TinyPair;

typedef struct {
    uint64_t a;
    uint64_t b;
    uint64_t c;
} BigTriple;

@interface KvcIvarBox : NSObject {
@public
    BOOL flag;
    uint8_t pad[7];
    BOOL flagNo;
    uint8_t padNo[7];
    char c;
    unsigned char uc;
    short s;
    unsigned short us;
    int i;
    unsigned int ui;
    long l;
    unsigned long ul;
    long long ll;
    unsigned long long ull;
    float f;
    double d;
    NSRange rangeVal;
    CGPoint pointVal;
    CGSize sizeVal;
    CGRect rectVal;
    TinyPair tiny;
    uint8_t tinySentinel[6];
    BigTriple big;
}
@end

@implementation KvcIvarBox
@end

static int failures = 0;

#define CHECK(cond, fmt, ...) do { \
    if (!(cond)) { \
        fprintf(stderr, "FAIL: " fmt "\n", ##__VA_ARGS__); \
        failures++; \
    } \
} while (0)

__attribute__((noinline))
static NSUInteger exerciseCalleeSavedAcrossKvc(KvcIvarBox *box, NSArray *arr, NSString *s1, NSString *s2) {
    NSUInteger total = 0;
    for (int iter = 0; iter < 4; iter++) {
        id v1 = [box valueForKey:@"flag"];
        id v2 = [box storedValueForKey:@"flag"];
        id v3 = [box valueForKey:@"i"];
        id v4 = [box valueForKey:@"f"];
        CHECK([v1 isKindOfClass:[NSNumber class]] && [v1 boolValue] == YES, "flag valueForKey");
        CHECK([v2 isKindOfClass:[NSNumber class]] && [v2 boolValue] == YES, "flag storedValueForKey");
        CHECK([v3 intValue] == -100000, "i valueForKey (%d)", [v3 intValue]);
        CHECK(fabsf([v4 floatValue] - 3.25f) < 1e-6f, "f valueForKey (%f)", [v4 floatValue]);
        total += [arr count] + [s1 length] + [s2 length];
    }
    CHECK([arr count] == 2 && [arr[0] isEqualToString:@"alpha"] && [arr[1] isEqualToString:@"beta"],
          "callee-saved NSArray intact after KVC loop");
    CHECK([s1 isEqualToString:@"sentinel-one"] && [s2 isEqualToString:@"sentinel-two"],
          "callee-saved NSStrings intact after KVC loop");
    return total;
}

#if __LP64__
#define ULONG_TEST_VAL 0x123456789ABCDEF0UL
#else
#define ULONG_TEST_VAL 0x89ABCDEFUL
#endif

static void checkBindingsAndNilReceiver(KvcIvarBox *box) {
    NSArray *keys = @[
        @"flag", @"i", @"rangeVal", @"pointVal", @"sizeVal", @"rectVal", @"tiny", @"big"
    ];
    for (NSString *key in keys) {
        id b = [box keyValueBindingForKey:key typeMask:NSKeyValueBindingForGetter];
        CHECK(b != nil && [b isKindOfClass:[NSKeyBinding class]] &&
              [b respondsToSelector:@selector(getValueFromObject:)],
              "keyValueBindingForKey:%s class", [key UTF8String]);
        id val = [(NSKeyGetBinding *)b getValueFromObject:box];
        CHECK(val != nil, "getValueFromObject(box) for %s", [key UTF8String]);
        id nilVal = [(NSKeyGetBinding *)b getValueFromObject:nil];
        CHECK(nilVal == nil, "getValueFromObject(nil) for %s returned %p", [key UTF8String], nilVal);

        id sb = [box keyValueBindingForKey:key
                                   typeMask:NSKeyValueBindingForGetter | NSKeyValueBindingIsStored];
        CHECK(sb != nil && [sb isKindOfClass:[NSKeyBinding class]] &&
              [sb respondsToSelector:@selector(getValueFromObject:)],
              "stored keyValueBindingForKey:%s class", [key UTF8String]);
        id sNilVal = [(NSKeyGetBinding *)sb getValueFromObject:nil];
        CHECK(sNilVal == nil, "stored getValueFromObject(nil) for %s returned %p", [key UTF8String], sNilVal);
    }
}

static void checkBox(KvcIvarBox *box, BOOL useStored) {
    id (^get)(NSString *) = ^id(NSString *k) {
        return useStored ? [box storedValueForKey:k] : [box valueForKey:k];
    };
    const char *mode = useStored ? "storedValueForKey" : "valueForKey";

    CHECK([get(@"flag") boolValue] == YES, "%s flag YES", mode);
    CHECK([get(@"flagNo") boolValue] == NO, "%s flagNo NO", mode);
    CHECK([get(@"c") charValue] == (char)-42, "%s char=%d", mode, (int)[get(@"c") charValue]);
    CHECK([get(@"uc") unsignedCharValue] == (unsigned char)200, "%s uchar=%u", mode, (unsigned)[get(@"uc") unsignedCharValue]);
    CHECK([get(@"s") shortValue] == (short)-1234, "%s short=%d", mode, (int)[get(@"s") shortValue]);
    CHECK([get(@"us") unsignedShortValue] == (unsigned short)54321, "%s ushort=%u", mode, (unsigned)[get(@"us") unsignedShortValue]);
    CHECK([get(@"i") intValue] == -100000, "%s int=%d", mode, [get(@"i") intValue]);
    CHECK([get(@"ui") unsignedIntValue] == 3000000000U, "%s uint=%u", mode, [get(@"ui") unsignedIntValue]);
    CHECK([get(@"l") longValue] == -123456789L, "%s long=%ld", mode, [get(@"l") longValue]);
    CHECK([get(@"ul") unsignedLongValue] == ULONG_TEST_VAL, "%s ulong=0x%lx", mode, [get(@"ul") unsignedLongValue]);
    CHECK([get(@"ll") longLongValue] == -987654321012345LL, "%s longlong=%lld", mode, [get(@"ll") longLongValue]);
    CHECK([get(@"ull") unsignedLongLongValue] == 0xFEDCBA9876543210ULL, "%s ulonglong=0x%llx", mode, [get(@"ull") unsignedLongLongValue]);
    CHECK(fabsf([get(@"f") floatValue] - 3.25f) < 1e-6f, "%s float=%f", mode, [get(@"f") floatValue]);
    CHECK(fabs([get(@"d") doubleValue] - (-123.456)) < 1e-9, "%s double=%f", mode, [get(@"d") doubleValue]);

    NSRange r = [get(@"rangeVal") rangeValue];
    CHECK(r.location == 123 && r.length == 456, "%s range=(%lu,%lu)", mode,
          (unsigned long)r.location, (unsigned long)r.length);

    CGPoint pt = NSPointToCGPoint([get(@"pointVal") pointValue]);
    CHECK(fabs(pt.x - 12.5) < 1e-9 && fabs(pt.y - 34.75) < 1e-9, "%s point=(%g,%g)", mode, pt.x, pt.y);

    CGSize sz = NSSizeToCGSize([get(@"sizeVal") sizeValue]);
    CHECK(fabs(sz.width - 56.25) < 1e-9 && fabs(sz.height - 78.5) < 1e-9, "%s size=(%g,%g)", mode, sz.width, sz.height);

    CGRect rc = NSRectToCGRect([get(@"rectVal") rectValue]);
    CHECK(fabs(rc.origin.x - 1.5) < 1e-9 && fabs(rc.origin.y - 2.5) < 1e-9 &&
          fabs(rc.size.width - 30.25) < 1e-9 && fabs(rc.size.height - 40.75) < 1e-9,
          "%s rect=(%g,%g,%g,%g)", mode, rc.origin.x, rc.origin.y, rc.size.width, rc.size.height);

    TinyPair tinyOut = {0, 0};
    NSValue *tinyVal = get(@"tiny");
    CHECK(tinyVal != nil && [tinyVal isKindOfClass:[NSValue class]], "%s tiny is NSValue", mode);
    if (tinyVal != nil) {
        [tinyVal getValue:&tinyOut];
    }
    CHECK(tinyOut.a == 0x5a && tinyOut.b == 0xa5, "%s tiny=(0x%02x,0x%02x)", mode, tinyOut.a, tinyOut.b);

    BigTriple bigOut = {0, 0, 0};
    NSValue *bigVal = get(@"big");
    CHECK(bigVal != nil && [bigVal isKindOfClass:[NSValue class]], "%s big is NSValue", mode);
    if (bigVal != nil) {
        [bigVal getValue:&bigOut];
    }
    CHECK(bigOut.a == 0x1122334455667788ULL &&
          bigOut.b == 0x99aabbccddeeff00ULL &&
          bigOut.c == 0xdeadbeefcafebabeULL,
          "%s big=(0x%llx,0x%llx,0x%llx)", mode,
          (unsigned long long)bigOut.a,
          (unsigned long long)bigOut.b,
          (unsigned long long)bigOut.c);
}

int main(void) {
    setvbuf(stdout, NULL, _IONBF, 0);
    @autoreleasepool {
        KvcIvarBox *box = [[KvcIvarBox alloc] init];
        box->flag = YES;
        uint8_t padBytes[7] = { 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0xc0 };
        memcpy(box->pad, padBytes, sizeof(padBytes));
        box->flagNo = NO;
        memcpy(box->padNo, padBytes, sizeof(padBytes));
        box->c = -42;
        box->uc = 200;
        box->s = -1234;
        box->us = 54321;
        box->i = -100000;
        box->ui = 3000000000U;
        box->l = -123456789L;
        box->ul = ULONG_TEST_VAL;
        box->ll = -987654321012345LL;
        box->ull = 0xFEDCBA9876543210ULL;
        box->f = 3.25f;
        box->d = -123.456;
        box->rangeVal = NSMakeRange(123, 456);
        box->pointVal = CGPointMake(12.5, 34.75);
        box->sizeVal = CGSizeMake(56.25, 78.5);
        box->rectVal = CGRectMake(1.5, 2.5, 30.25, 40.75);
        box->tiny = (TinyPair){ 0x5a, 0xa5 };
        memcpy(box->tinySentinel, (uint8_t[6]){ 0xaa, 0xbb, 0xcc, 0xdd, 0xee, 0xff }, 6);
        box->big = (BigTriple){ 0x1122334455667788ULL, 0x99aabbccddeeff00ULL, 0xdeadbeefcafebabeULL };

        NSArray *arr = [NSArray arrayWithObjects:@"alpha", @"beta", nil];
        NSString *s1 = [NSString stringWithFormat:@"%s-%s", "sentinel", "one"];
        NSString *s2 = [NSString stringWithFormat:@"%s-%s", "sentinel", "two"];

        NSUInteger total = exerciseCalleeSavedAcrossKvc(box, arr, s1, s2);
        CHECK(total == 4 * (2 + 12 + 12), "exerciseCalleeSavedAcrossKvc total=%lu", (unsigned long)total);

        checkBox(box, NO);
        checkBox(box, YES);
        checkBindingsAndNilReceiver(box);

        [box release];
    }

    if (failures != 0) {
        fprintf(stderr, "FAILURES=%d\n", failures);
        return 1;
    }
    printf("PASS: kvc-ivar-getter-types\n");
    return 0;
}
