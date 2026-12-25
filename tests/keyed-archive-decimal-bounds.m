// CFLAGS: -framework Foundation
// Decoding a decimal number from a keyed archive: NS.length beyond the 8 words of a mantissa is refused, and words that
// NS.mantissa does not hold are zero.
#import <Foundation/Foundation.h>
#include <stdlib.h>

static void expect(BOOL condition, NSString *message)
{
    if (!condition)
    {
        NSLog(@"FAIL: %@", message);
        exit(1);
    }
}

// An archive of it holds an object and its class, which the test turns into those of a decimal number.
@interface StandIn : NSObject <NSCoding>
@end

@implementation StandIn
- (id)initWithCoder:(NSCoder *)coder
{
    return [super init];
}

- (void)encodeWithCoder:(NSCoder *)coder
{
}
@end

// The decimal number read from an archive with these fields, or nil when it is refused.
static id decode(NSString *className, int length, NSData *mantissa)
{
    NSData *real = [NSKeyedArchiver archivedDataWithRootObject:[[[StandIn alloc] init] autorelease]];
    NSDictionary *plist = [NSPropertyListSerialization propertyListWithData:real
                                                                    options:NSPropertyListMutableContainers
                                                                     format:NULL
                                                                      error:NULL];
    for (NSMutableDictionary *object in [plist objectForKey:@"$objects"])
    {
        if (![object isKindOfClass:[NSDictionary class]])
            continue;
        if ([object objectForKey:@"$classname"] != nil)
        {
            [object setObject:className forKey:@"$classname"];
            [object setObject:@[className, @"NSObject"] forKey:@"$classes"];
        }
        else
        {
            [object setObject:@-1 forKey:@"NS.exponent"];
            [object setObject:@(length) forKey:@"NS.length"];
            [object setObject:@NO forKey:@"NS.negative"];
            [object setObject:@NO forKey:@"NS.compact"];
            [object setObject:@1 forKey:@"NS.mantissa.bo"];
            if (mantissa != nil)
                [object setObject:mantissa forKey:@"NS.mantissa"];
        }
    }
    NSData *data = [NSPropertyListSerialization dataWithPropertyList:plist
                                                              format:NSPropertyListBinaryFormat_v1_0
                                                             options:0
                                                               error:NULL];
    @try
    {
        return [NSKeyedUnarchiver unarchiveObjectWithData:data];
    }
    @catch (NSException *exception)
    {
        return nil;
    }
}

static BOOL is(id number, NSString *text)
{
    if (![number isKindOfClass:[NSDecimalNumber class]])
        return NO;
    NSDecimal decimal = [number decimalValue];
    return [NSDecimalString(&decimal, nil) isEqual:text];
}

int main(void)
{
    @autoreleasepool
    {
        const unsigned short words[8] = { 25 };
        NSData *full = [NSData dataWithBytes:words length:sizeof(words)];
        NSData *one = [NSData dataWithBytes:words length:sizeof(words[0])];
        for (NSString *name in @[@"NSDecimalNumber", @"NSDecimalNumberPlaceholder"])
        {
            expect(is(decode(name, 1, full), @"2.5"), @"valid");
            expect(is(decode(name, 1, one), @"2.5"), @"mantissa of NS.length words");
            expect(is(decode(name, 8, one), @"2.5"), @"short mantissa");
            expect(is(decode(name, 1, nil), @"0"), @"no mantissa");
            // 16 and 17 would be cut to 0 and 1 by the field that holds the length
            for (NSNumber *length in @[@9, @15, @16, @17, @-1])
                expect(decode(name, [length intValue], full) == nil, [length description]);
        }
        NSLog(@"PASS");
    }
    return 0;
}
