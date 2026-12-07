// SPDX-License-Identifier: GPL-3.0-or-later
// NSValue equality and hash ignore the padding of a struct: two values whose members are equal are equal and hash
// alike however the padding bytes of the structs they were made from happened to be set, and a value from a subclass
// that only fills the members equals a stock one. -isEqualToValue: also must not read uninitialised stack bytes when the
// other value does not fill the padding.
#import <Foundation/Foundation.h>
#include <stdio.h>
#include <string.h>

static int failures;

static void expectTrue(BOOL ok, const char *label) {
    printf("%s %s\n", ok ? "PASS" : "FAIL", label);
    fflush(stdout);
    if (!ok)
        failures++;
}

typedef struct {
    char c;      // 7 bytes of padding follow on LP64
    double d;
    short s;     // 6 bytes of tail padding on LP64
} Padded;

typedef struct {
    Padded items[2];
    char tag;
} Outer;

@interface PaddedBox : NSValue {
    Padded _v;
}
- (instancetype)initWithPadded:(Padded)v;
@end

@implementation PaddedBox
- (instancetype)initWithPadded:(Padded)v {
    _v = v;
    return self;
}
// Fills the members only, as a value that does not keep the original bytes would.
- (void)getValue:(void *)buffer {
    Padded *out = buffer;
    out->c = _v.c;
    out->d = _v.d;
    out->s = _v.s;
}
- (const char *)objCType { return @encode(Padded); }
@end

static Padded makePadded(unsigned char fill, char c, double d, short s) {
    Padded p;
    memset(&p, fill, sizeof p);
    p.c = c;
    p.d = d;
    p.s = s;
    return p;
}

static Outer makeOuter(unsigned char fill, short s) {
    Outer o;
    memset(&o, fill, sizeof o);
    o.items[0] = makePadded(fill, 'a', 1.5, s);
    o.items[1] = makePadded(fill, 'b', 2.5, s);
    o.tag = 't';
    return o;
}

int main(void) {
    setvbuf(stdout, NULL, _IONBF, 0);
#if !__LP64__
    // NSGetSizeAndAlignment aligns double and long long to 8 where a 32-bit struct aligns them to 4, so the padded
    // structs below do not have the size that the type encoding gives; values keep their bytes whole there.
    printf("PASSED (skipped on a 32-bit slice)\n");
    return 0;
#endif
    @autoreleasepool {
        Padded clean = makePadded(0x00, 'x', 3.25, 7);
        Padded dirty = makePadded(0xFF, 'x', 3.25, 7);
        Padded other = makePadded(0x00, 'x', 3.25, 8);
        expectTrue(memcmp(&clean, &dirty, sizeof clean) != 0, "precondition: the two structs differ in their padding");
        NSValue *vClean = [NSValue valueWithBytes:&clean objCType:@encode(Padded)];
        NSValue *vDirty = [NSValue valueWithBytes:&dirty objCType:@encode(Padded)];
        NSValue *vOther = [NSValue valueWithBytes:&other objCType:@encode(Padded)];

        expectTrue([vClean isEqualToValue:vDirty] && [vDirty isEqualToValue:vClean],
                   "struct values equal in every member are equal whatever their padding held");
        expectTrue([vClean isEqual:vDirty] && [vDirty isEqual:vClean], "-isEqual: agrees");
        expectTrue([vClean hash] == [vDirty hash], "struct values equal in every member hash alike");
        expectTrue([[NSSet setWithObjects:vClean, vDirty, nil] count] == 1, "a set holds them once");
        expectTrue(![vClean isEqualToValue:vOther] && ![vDirty isEqualToValue:vOther],
                   "a struct value with a different member is not equal");

        Outer oClean = makeOuter(0x00, 5);
        Outer oDirty = makeOuter(0xA5, 5);
        Outer oOther = makeOuter(0x00, 6);
        expectTrue(memcmp(&oClean, &oDirty, sizeof oClean) != 0, "precondition: the nested structs differ in their padding");
        NSValue *wClean = [NSValue valueWithBytes:&oClean objCType:@encode(Outer)];
        NSValue *wDirty = [NSValue valueWithBytes:&oDirty objCType:@encode(Outer)];
        NSValue *wOther = [NSValue valueWithBytes:&oOther objCType:@encode(Outer)];
        expectTrue([wClean isEqualToValue:wDirty] && [wClean hash] == [wDirty hash],
                   "nested structs and arrays: padding is ignored at every level");
        expectTrue(![wClean isEqualToValue:wOther], "nested structs and arrays: a different member is not equal");

        // A stock value built from the dirty struct must still give back its members.
        Padded back;
        [vDirty getValue:&back];
        expectTrue(back.c == 'x' && back.d == 3.25 && back.s == 7, "getValue: returns the members");
        Outer oBack;
        [wDirty getValue:&oBack];
        expectTrue(oBack.items[0].c == 'a' && oBack.items[0].d == 1.5 && oBack.items[1].c == 'b' &&
                   oBack.items[1].d == 2.5 && oBack.items[1].s == 5 && oBack.tag == 't',
                   "getValue: returns the members of nested structs and arrays");

        // A subclass that fills only the members, against stock values made from clean and dirty structs.
        PaddedBox *box = [[[PaddedBox alloc] initWithPadded:clean] autorelease];
        expectTrue([vDirty isEqualToValue:box], "a stock value equals a subclass value that fills only the members");
        expectTrue([box isEqualToValue:vDirty], "a subclass value equals a stock value made from a dirty struct");
        expectTrue([box hash] == [vDirty hash], "they hash alike");

        int one = 1;
        NSValue *plain = [NSValue valueWithBytes:&one objCType:@encode(int)];
        expectTrue([plain isEqualToValue:[NSValue valueWithBytes:&one objCType:@encode(int)]] && ![plain isEqualToValue:vClean],
                   "values without padding and values of another type are unaffected");
    }
    printf(failures ? "FAILED\n" : "PASSED\n");
    return failures != 0;
}
