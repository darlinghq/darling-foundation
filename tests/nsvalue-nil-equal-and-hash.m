// SPDX-License-Identifier: GPL-3.0-or-later
// NSValue equality contract through the public API: -isEqualToValue: answers NO for nil (on a stock value), and
// -hash is consistent with -isEqual: (values that are equal have the same hash) for every NSValue, including a
// subclass that only overrides -getValue: and -objCType and a stock value holding the same bytes. The nil case runs
// last because an implementation that dereferences nil ends the process.
#import <Foundation/Foundation.h>
#include <stdio.h>

static int failures;

static void expectTrue(BOOL ok, const char *label) {
    printf("%s %s\n", ok ? "PASS" : "FAIL", label);
    fflush(stdout);
    if (!ok)
        failures++;
}

@interface IntBox : NSValue {
    int _v;
}
- (instancetype)initWithInt:(int)v;
@end

@implementation IntBox
- (instancetype)initWithInt:(int)v {
    _v = v;
    return self;
}
- (void)getValue:(void *)buffer { *(int *)buffer = _v; }
- (const char *)objCType { return @encode(int); }
@end

int main(void) {
    setvbuf(stdout, NULL, _IONBF, 0);
    @autoreleasepool {
        IntBox *a = [[[IntBox alloc] initWithInt:1] autorelease];
        IntBox *a2 = [[[IntBox alloc] initWithInt:1] autorelease];
        int one = 1;
        NSValue *plain = [NSValue valueWithBytes:&one objCType:@encode(int)];
        NSValue *plain2 = [NSValue valueWithBytes:&one objCType:@encode(int)];

        expectTrue([a isEqual:a2], "two subclass values with the same content are equal");
        expectTrue([a hash] == [a2 hash], "two subclass values with the same content have the same hash");
        expectTrue([plain isEqual:a] && [a isEqual:plain], "a subclass value equals a stock value with the same bytes");
        expectTrue([a hash] == [plain hash], "a subclass value and an equal stock value have the same hash");
        expectTrue([plain hash] == [plain2 hash], "two equal stock values have the same hash");
        expectTrue([[NSSet setWithObjects:a, a2, plain, nil] count] == 1, "a set holds equal values once, whatever their class");

        NSRect r = NSMakeRect(1, 2, 3, 4);
        expectTrue([[NSValue valueWithRect:r] hash] == [[NSValue valueWithRect:r] hash], "equal rectangle values have the same hash");

        expectTrue(![plain isEqual:nil], "-isEqual: nil is NO");
        expectTrue(![plain isEqualToValue:nil], "a stock value -isEqualToValue: nil is NO");
    }
    printf(failures ? "FAILED\n" : "PASSED\n");
    return failures != 0;
}
