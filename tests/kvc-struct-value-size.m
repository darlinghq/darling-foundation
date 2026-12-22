#import <Foundation/Foundation.h>
#include <string.h>

// -setValue:forKey: unwraps an NSValue into a struct. A longer value must not be copied.

typedef struct { double a, b, c; } Triple;
typedef struct { double v[8]; } Big;

@interface Box : NSObject {
@public
    Triple triple;
    Triple bareTriple;
    CGPoint point;
    CGPoint barePoint;
    NSRange range;
    unsigned char guard[64];
}
@property (nonatomic) Triple triple;
@property (nonatomic) CGPoint point;
@property (nonatomic) NSRange range;
@end

@implementation Box
@synthesize triple, point, range;
@end

static int failures = 0;

static void expectRaise(Box *box, id value, NSString *key)
{
    unsigned char before[sizeof(box->guard)];
    memcpy(before, box->guard, sizeof(before));
    NSData *old = [NSData dataWithBytes:&box->triple length:(char *)box->guard - (char *)&box->triple];
    @try
    {
        [box setValue:value forKey:key];
        NSLog(@"FAIL: %@ took %@", key, value);
        failures++;
    }
    @catch (NSException *e)
    {
        if (![[e name] isEqualToString:NSInvalidArgumentException])
        {
            NSLog(@"FAIL: %@ raised %@", key, e);
            failures++;
        }
    }
    if (memcmp(before, box->guard, sizeof(before)) != 0 || memcmp([old bytes], &box->triple, [old length]) != 0)
    {
        NSLog(@"FAIL: %@ changed the object", key);
        failures++;
    }
}

int main(void)
{
    @autoreleasepool
    {
        Box *box = [[[Box alloc] init] autorelease];
        Big big = {{1, 2, 3, 4, 5, 6, 7, 8}};
        Triple triple = {1, 2, 3};
        int small = 7;
        NSValue *longer = [NSValue valueWithBytes:&big objCType:@encode(Big)];
        NSValue *shorter = [NSValue valueWithBytes:&small objCType:@encode(int)];
        NSValue *exact = [NSValue valueWithBytes:&triple objCType:@encode(Triple)];
        memset(box->guard, 0xaa, sizeof(box->guard));

        for (NSString *key in @[@"triple", @"bareTriple", @"point", @"barePoint", @"range"])
        {
            expectRaise(box, longer, key);
            expectRaise(box, nil, key);
        }

        for (NSString *key in @[@"triple", @"bareTriple", @"point", @"barePoint", @"range"])
        {
            memset(&box->triple, 0xaa, (char *)box->guard - (char *)&box->triple);
            [box setValue:shorter forKey:key];
        }
        if (box->range.location != 7 || box->range.length != 0)
        {
            NSLog(@"FAIL: a shorter value was not zero-filled");
            failures++;
        }

        [box setValue:exact forKey:@"triple"];
        [box setValue:exact forKey:@"bareTriple"];
        [box setValue:[NSValue valueWithPoint:NSMakePoint(4, 5)] forKey:@"point"];
        [box setValue:[NSValue valueWithPoint:NSMakePoint(6, 7)] forKey:@"barePoint"];
        [box setValue:[NSValue valueWithRange:NSMakeRange(8, 9)] forKey:@"range"];
        if (memcmp(&box->triple, &triple, sizeof(triple)) != 0 || memcmp(&box->bareTriple, &triple, sizeof(triple)) != 0
            || box->point.x != 4 || box->point.y != 5 || box->barePoint.x != 6 || box->barePoint.y != 7
            || box->range.location != 8 || box->range.length != 9)
        {
            NSLog(@"FAIL: a value of the right size was not stored");
            failures++;
        }
    }
    NSLog(@"%d failures", failures);
    return failures != 0;
}
