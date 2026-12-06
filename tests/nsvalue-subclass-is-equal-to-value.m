// Copyright (C) 2026 Darling Team
//
// Guest test: an NSValue subclass that only overrides -getValue: and -objCType gets -isEqualToValue: and -isEqual:
// from NSValue, and they must compare the two values' bytes. Public contract: NSValue -isEqualToValue:, -isEqual:.
#import <Foundation/Foundation.h>

static int failures;

static void report(const char *name, BOOL ok)
{
    printf("%s: %s\n", ok ? "PASS" : "FAIL", name);
    if (!ok)
        failures++;
}

@interface IntBox : NSValue {
    int _v;
}
- (instancetype)initWithInt:(int)v;
@end

@implementation IntBox
- (instancetype)initWithInt:(int)v
{
    _v = v;
    return self;
}
- (void)getValue:(void *)buffer { *(int *)buffer = _v; }
- (const char *)objCType { return @encode(int); }
@end

@interface LongBox : NSValue
@end
@implementation LongBox
- (void)getValue:(void *)buffer { *(long long *)buffer = 5; }
- (const char *)objCType { return @encode(long long); }
@end

int main(void)
{
    @autoreleasepool {
        IntBox *a = [[[IntBox alloc] initWithInt:1] autorelease];
        IntBox *b = [[[IntBox alloc] initWithInt:2] autorelease];
        IntBox *a2 = [[[IntBox alloc] initWithInt:1] autorelease];
        report("isEqualToValue: is NO for different contents", ![a isEqualToValue:b]);
        report("isEqualToValue: is YES for equal contents", [a isEqualToValue:a2]);
        report("isEqualToValue: is YES for the same object", [a isEqualToValue:a]);
        report("isEqual: is NO for different contents", ![a isEqual:b]);
        report("isEqual: is YES for equal contents", [a isEqual:a2]);

        LongBox *l = [[[LongBox alloc] init] autorelease];
        report("isEqual: is NO for a different type", ![a isEqual:(NSValue *)l]);
        report("isEqualToValue: is NO for a different type and does not overrun", ![a isEqualToValue:(NSValue *)l]);
        report("isEqualToValue: is NO for nil", ![a isEqualToValue:nil]);

        int one = 1;
        NSValue *plain = [NSValue valueWithBytes:&one objCType:@encode(int)];
        report("a stock NSValue with the same bytes is equal to the subclass value", [plain isEqualToValue:a]);
        report("a stock NSValue with other bytes is not equal to the subclass value", ![plain isEqualToValue:b]);
    }
    printf("%s: nsvalue_subclass_is_equal_to_value\n", failures ? "FAIL" : "PASS");
    return failures ? 1 : 0;
}
