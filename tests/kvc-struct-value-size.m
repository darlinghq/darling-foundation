#import <Foundation/Foundation.h>
#include <string.h>

// -setValue:forKey: unwraps an NSValue into a struct. A value of another size must neither raise nor
// overrun the key.
// QUIRK test: the expected bytes are those of macOS 10.14.4 and 26.7.3 (black-box), see
// _NSGetStructPrefix in NSKeyValueAccessor.m. macOS fails one check, on purpose: a longer value
// runs past an instance variable there.

typedef struct { double a, b; } Pair;
typedef struct { double a, b, c; } Triple;

@interface Box : NSObject {
@public
    Pair pair;
    Pair barePair;
    Triple bareTriple;
    CGPoint point;
    CGPoint barePoint;
    NSRange range;
    unsigned char guard[64];
}
@property (nonatomic) Pair pair;
@property (nonatomic) CGPoint point;
@property (nonatomic) NSRange range;
@end

@implementation Box
@synthesize pair, point, range;
@end

static int failures = 0;

#define CHECK(condition, what) do { if (!(condition)) { NSLog(@"FAIL: %s", what); failures++; } } while (0)

int main(void)
{
    @autoreleasepool
    {
        Box *box = [[[Box alloc] init] autorelease];
        double numbers[8] = {1, 2, 3, 4, 5, 6, 7, 8};
        NSValue *rect = [NSValue valueWithBytes:numbers objCType:@encode(CGRect)];
        NSValue *twoDoubles = [NSValue valueWithBytes:numbers objCType:@encode(CGPoint)];
        NSNumber *number = [NSNumber numberWithInt:7];
        unsigned char untouched[64];
        memset(untouched, 0xaa, sizeof(untouched));
        memset(box->guard, 0xaa, sizeof(box->guard));

        // a longer value is cut off at the key's size
        [box setValue:rect forKey:@"pair"];
        CHECK(box->pair.a == 1 && box->pair.b == 2, "rect into a pair property");
        [box setValue:rect forKey:@"barePair"];
        CHECK(box->barePair.a == 1 && box->barePair.b == 2, "rect into a pair ivar");
        CHECK(box->bareTriple.a == 0, "the next ivar is unchanged");
        [box setValue:rect forKey:@"bareTriple"];
        // in a 32-bit program a CGRect is shorter than the ivar, which then keeps its rest
        CHECK(box->bareTriple.a == 1 && box->bareTriple.b == 2 && box->bareTriple.c == (sizeof(CGRect) < sizeof(Triple) ? 0 : 3),
            "rect into a triple ivar");

        // a shorter one leaves the rest of an ivar as it was
        box->bareTriple.c = 9;
        [box setValue:twoDoubles forKey:@"bareTriple"];
        CHECK(box->bareTriple.a == 1 && box->bareTriple.b == 2 && box->bareTriple.c == 9, "point into a triple ivar");
        memset(&box->barePair, 0xaa, sizeof(Pair));
        [box setValue:number forKey:@"barePair"];
        int low;
        memcpy(&low, &box->barePair, sizeof(low));
        CHECK(low == 7 && memcmp((char *)&box->barePair + 4, untouched, sizeof(Pair) - 4) == 0, "number into a pair ivar");

        // typed keys take what the typed getter returns: zeros for another size
        for (NSString *key in @[@"point", @"barePoint"])
        {
            for (NSValue *value in @[rect, number])
            {
                box->point = box->barePoint = CGPointMake(5, 5);
                [box setValue:value forKey:key];
                CGPoint p = [key isEqualToString:@"point"] ? box->point : box->barePoint;
                CHECK(p.x == 0 && p.y == 0, "another size into a point");
            }
        }
        box->range = NSMakeRange(5, 5);
        [box setValue:rect forKey:@"range"];
        CHECK(box->range.location == 0 && box->range.length == 0, "rect into a range");

        // the right size is stored
        [box setValue:[NSValue valueWithPoint:NSMakePoint(4, 5)] forKey:@"point"];
        [box setValue:[NSValue valueWithPoint:NSMakePoint(6, 7)] forKey:@"barePoint"];
        [box setValue:[NSValue valueWithRange:NSMakeRange(8, 9)] forKey:@"range"];
        CHECK(box->point.x == 4 && box->point.y == 5 && box->barePoint.x == 6 && box->barePoint.y == 7
              && box->range.location == 8 && box->range.length == 9, "a value of the right size");

        for (NSString *key in @[@"pair", @"barePair", @"bareTriple", @"point", @"barePoint", @"range"])
        {
            @try
            {
                [box setValue:nil forKey:key];
                CHECK(NO, "nil did not raise");
            }
            @catch (NSException *e)
            {
                CHECK([[e name] isEqualToString:NSInvalidArgumentException], "nil raised another exception");
            }
        }
        CHECK(memcmp(box->guard, untouched, sizeof(untouched)) == 0, "the guard bytes changed");
    }
    NSLog(@"%d failures", failures);
    return failures != 0;
}
