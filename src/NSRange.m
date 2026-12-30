//
//  NSRange.m
//  Foundation
//
//  Copyright (c) 2014 Apportable. All rights reserved.
//

#import <Foundation/NSRange.h>
#import <Foundation/NSString.h>
#import <Foundation/NSScanner.h>
#import <Foundation/NSCharacterSet.h>
#import "NSValueInternal.h"

NSString *NSStringFromRange(NSRange range)
{
    return [NSString stringWithFormat:@"{%lu, %lu}", (unsigned long)range.location, (unsigned long)range.length];
}

NSRange NSUnionRange(NSRange range1, NSRange range2)
{
    NSUInteger loc = MIN(range1.location, range2.location);
    NSUInteger max = MAX(NSMaxRange(range1), NSMaxRange(range2));

    return NSMakeRange(loc, max - loc);
}

NSRange NSRangeFromString(NSString *str)
{
    if (str == nil)
    {
        return NSMakeRange(0, 0);
    }

    NSScanner *scanner = [NSScanner scannerWithString:str];
    [scanner setCharactersToBeSkipped:[[NSCharacterSet decimalDigitCharacterSet] invertedSet]];
    unsigned long long loc = 0;
    unsigned long long len = 0;
    [scanner scanUnsignedLongLong:&loc];
    [scanner scanUnsignedLongLong:&len];
    if (loc > NSUIntegerMax)
    {
        loc = NSUIntegerMax;
    }
    if (len > NSUIntegerMax)
    {
        len = NSUIntegerMax;
    }
    return NSMakeRange((NSUInteger)loc, (NSUInteger)len);
}

NSRange NSIntersectionRange(NSRange range1, NSRange range2)
{
    NSUInteger loc = MAX(range1.location, range2.location);
    NSUInteger max = MIN(NSMaxRange(range1), NSMaxRange(range2));

    if (max <= loc)
    {
        return NSMakeRange(0, 0);
    }

    return NSMakeRange(loc, max - loc);
}

@implementation NSValue (NSValueRangeExtensions)

+ (NSValue *)valueWithRange:(NSRange)range
{
    return [NSValue valueWithBytes:&range objCType:@encode(NSRange)];
}

- (NSRange)rangeValue
{
    NSRange r = {0, 0};
    _NSGetStructValue(self, &r, sizeof(r));
    return r;
}

@end
