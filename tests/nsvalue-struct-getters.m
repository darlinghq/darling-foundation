#import <Foundation/Foundation.h>
#include <string.h>

// The typed getters of NSValue give zeros for a value of another size, and copy nothing in part.
// QUIRK test: black-box results of macOS 10.14.4 and 26.7.3, see _NSGetStructValue in NSValue.m.

typedef struct { double v[8]; } Big;

static int failures = 0;

#define CHECK_ZERO(value, getter) do { __typeof__([value getter]) result = [value getter]; \
    static const char zero[sizeof(result)]; \
    if (memcmp(&result, zero, sizeof(result)) != 0) { NSLog(@"FAIL: -%s of %@", #getter, value); failures++; } } while (0)

int main(void)
{
    @autoreleasepool
    {
        Big big = {{1, 2, 3, 4, 5, 6, 7, 8}};
        int small = 7;
        NSValue *longer = [NSValue valueWithBytes:&big objCType:@encode(Big)];
        NSValue *shorter = [NSValue valueWithBytes:&small objCType:@encode(int)];
        NSValue *rectValue = [NSValue valueWithRect:NSMakeRect(1, 2, 3, 4)];
        NSValue *pointValue = [NSValue valueWithPoint:NSMakePoint(1, 2)];

        for (NSValue *value in @[longer, shorter])
        {
            CHECK_ZERO(value, rangeValue);
            CHECK_ZERO(value, rectValue);
            CHECK_ZERO(value, sizeValue);
            CHECK_ZERO(value, pointValue);
            CHECK_ZERO(value, edgeInsetsValue);
            // in a 32-bit program an int has the size of a pointer
            if (value == longer || sizeof(int) != sizeof(void *))
            {
                CHECK_ZERO(value, pointerValue);
                CHECK_ZERO(value, nonretainedObjectValue);
            }
        }
        CHECK_ZERO(rectValue, pointValue);
        CHECK_ZERO(rectValue, sizeValue);
        CHECK_ZERO(rectValue, rangeValue);
        CHECK_ZERO(pointValue, rectValue);

        NSRange range = [[NSValue valueWithRange:NSMakeRange(8, 9)] rangeValue];
        NSRect rect = [rectValue rectValue];
        NSSize size = [pointValue sizeValue];
        if (range.location != 8 || range.length != 9 || rect.origin.x != 1 || rect.size.height != 4
            || size.width != 1 || size.height != 2
            || [[NSValue valueWithPointer:&small] pointerValue] != &small)
        {
            NSLog(@"FAIL: a value of the right size was not returned");
            failures++;
        }
    }
    NSLog(@"%d failures", failures);
    return failures != 0;
}
