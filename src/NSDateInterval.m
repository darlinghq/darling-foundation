/*
 This file is part of Darling.

 Copyright (C) 2019 Lubos Dolezel
 Copyright (C) 2026 Darling Team

 Darling is free software: you can redistribute it and/or modify
 it under the terms of the GNU General Public License as published by
 the Free Software Foundation, either version 3 of the License, or
 (at your option) any later version.

 Darling is distributed in the hope that it will be useful,
 but WITHOUT ANY WARRANTY; without even the implied warranty of
 MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 GNU General Public License for more details.

 You should have received a copy of the GNU General Public License
 along with Darling.  If not, see <http://www.gnu.org/licenses/>.
*/

#include <math.h>
#import <Foundation/NSDateInterval.h>
#import <Foundation/NSLegacyIvarAccess.h>
#import <Foundation/NSCoder.h>
#import <Foundation/NSError.h>
#import <Foundation/NSException.h>
#import <Foundation/FoundationErrors.h>
#import <Foundation/NSString.h>

@implementation NSDateInterval

+ (BOOL)supportsSecureCoding
{
    return YES;
}

- (instancetype)init
{
    return [self initWithStartDate:[NSDate date] duration:0];
}

- (instancetype)initWithStartDate:(NSDate *)startDate duration:(NSTimeInterval)duration
{
    if (startDate == nil)
    {
        [self release];
        [NSException raise:NSInvalidArgumentException format:@"-[NSDateInterval initWithStartDate:duration:]: nil start date"];
        return nil;
    }
    if (!(duration >= 0))
    {
        [self release];
        [NSException raise:NSInvalidArgumentException format:@"-[NSDateInterval initWithStartDate:duration:]: negative duration %f", duration];
        return nil;
    }

    self = [super init];
    if (self != nil)
    {
        NS_EXTRA(NSDateInterval, self)->_startDate = [startDate copy];
        // Normalize -0.0 to 0.0 so equal intervals hash equally under all rounding modes.
        NS_EXTRA(NSDateInterval, self)->_duration = (duration == 0.0) ? 0.0 : duration;
    }
    return self;
}

- (instancetype)initWithStartDate:(NSDate *)startDate endDate:(NSDate *)endDate
{
    if (startDate == nil || endDate == nil)
    {
        [self release];
        [NSException raise:NSInvalidArgumentException format:@"-[NSDateInterval initWithStartDate:endDate:]: nil date"];
        return nil;
    }
    NSTimeInterval s = [startDate timeIntervalSinceReferenceDate];
    NSTimeInterval e = [endDate timeIntervalSinceReferenceDate];
    NSTimeInterval duration = (!isnan(s) && s == e) ? 0.0 : (e - s);
    return [self initWithStartDate:startDate duration:duration];
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
    if (![coder allowsKeyedCoding])
    {
        [self release];
        [NSException raise:NSInvalidArgumentException format:@"-[NSDateInterval initWithCoder:]: requires keyed coding"];
        return nil;
    }
    NSDate *startDate = [coder decodeObjectOfClass:[NSDate class] forKey:@"NS.startDate"];
    if (startDate == nil)
    {
        [self release];
        [coder failWithError:[NSError errorWithDomain:NSCocoaErrorDomain code:NSCoderValueNotFoundError userInfo:nil]];
        return nil;
    }
    NSTimeInterval duration = -1.0;
    if ([coder containsValueForKey:@"NS.duration"])
    {
        duration = [coder decodeDoubleForKey:@"NS.duration"];
    }
    else if ([coder containsValueForKey:@"NS.endDate"])
    {
        NSDate *endDate = [coder decodeObjectOfClass:[NSDate class] forKey:@"NS.endDate"];
        if (endDate == nil)
        {
            [self release];
            [coder failWithError:[NSError errorWithDomain:NSCocoaErrorDomain code:NSCoderReadCorruptError userInfo:nil]];
            return nil;
        }
        NSTimeInterval s = [startDate timeIntervalSinceReferenceDate];
        NSTimeInterval e = [endDate timeIntervalSinceReferenceDate];
        if (isnan(s) || isnan(e))
        {
            [self release];
            [coder failWithError:[NSError errorWithDomain:NSCocoaErrorDomain code:NSCoderReadCorruptError userInfo:nil]];
            return nil;
        }
        duration = (s == e) ? 0.0 : (e - s);
    }
    else
    {
        [self release];
        [coder failWithError:[NSError errorWithDomain:NSCocoaErrorDomain code:NSCoderValueNotFoundError userInfo:nil]];
        return nil;
    }
    if (!(duration >= 0.0))
    {
        [self release];
        [coder failWithError:[NSError errorWithDomain:NSCocoaErrorDomain code:NSCoderReadCorruptError userInfo:nil]];
        return nil;
    }
    return [self initWithStartDate:startDate duration:duration];
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    if (![coder allowsKeyedCoding])
    {
        [NSException raise:NSInvalidArgumentException format:@"-[NSDateInterval encodeWithCoder:]: requires keyed coding"];
        return;
    }
    [coder encodeObject:[self startDate] forKey:@"NS.startDate"];
    [coder encodeObject:[self endDate] forKey:@"NS.endDate"];
    [coder encodeDouble:[self duration] forKey:@"NS.duration"];
}

- (void)dealloc
{
    if (NS_EXTRA_ALLOCATED(NSDateInterval, self))
    {
        [NS_EXTRA(NSDateInterval, self)->_startDate release];
    }
    NS_EXTRA_FREE(NSDateInterval, self);
    [super dealloc];
}

- (id)copyWithZone:(NSZone *)zone
{
    return [self retain];
}

- (NSDate *)startDate
{
    return NS_EXTRA(NSDateInterval, self)->_startDate;
}

- (NSDate *)endDate
{
    return [[self startDate] dateByAddingTimeInterval:[self duration]];
}

- (NSTimeInterval)duration
{
    return NS_EXTRA(NSDateInterval, self)->_duration;
}

- (NSComparisonResult)compare:(NSDateInterval *)dateInterval
{
    if (dateInterval == nil)
    {
        return NSOrderedDescending;
    }
    NSComparisonResult result = [[self startDate] compare:[dateInterval startDate]];
    if (result != NSOrderedSame)
    {
        return result;
    }
    NSTimeInterval selfDuration = [self duration];
    NSTimeInterval otherDuration = [dateInterval duration];
    if (selfDuration < otherDuration)
    {
        return NSOrderedAscending;
    }
    if (selfDuration > otherDuration)
    {
        return NSOrderedDescending;
    }
    return NSOrderedSame;
}

- (BOOL)isEqualToDateInterval:(NSDateInterval *)dateInterval
{
    if (dateInterval == nil)
    {
        return NO;
    }
    NSDate *selfStart = [self startDate];
    NSDate *otherStart = [dateInterval startDate];
    return (selfStart == otherStart || [selfStart isEqualToDate:otherStart]) && [self duration] == [dateInterval duration];
}

- (BOOL)isEqual:(id)object
{
    if (object == self)
    {
        return YES;
    }
    return [object isKindOfClass:[NSDateInterval class]] && [self isEqualToDateInterval:object];
}

- (NSUInteger)hash
{
    // Hash the bits: casting an infinite duration to an integer is undefined.
    double d = [self duration];
    union { double d; uint64_t u; } bits = { (d == 0.0) ? 0.0 : d };
    return [[self startDate] hash] ^ (NSUInteger)(bits.u ^ (bits.u >> 32));
}

- (BOOL)intersectsDateInterval:(NSDateInterval *)dateInterval
{
    return [self intersectionWithDateInterval:dateInterval] != nil;
}

- (NSDateInterval *)intersectionWithDateInterval:(NSDateInterval *)dateInterval
{
    if (dateInterval == nil)
    {
        return nil;
    }
    NSDate *selfStart = [self startDate];
    NSDate *selfEnd = [self endDate];
    NSDate *otherStart = [dateInterval startDate];
    NSDate *otherEnd = [dateInterval endDate];
    if (selfStart == nil || selfEnd == nil || otherStart == nil || otherEnd == nil)
    {
        return nil;
    }
    NSTimeInterval s1 = [selfStart timeIntervalSinceReferenceDate];
    NSTimeInterval e1 = [selfEnd timeIntervalSinceReferenceDate];
    NSTimeInterval s2 = [otherStart timeIntervalSinceReferenceDate];
    NSTimeInterval e2 = [otherEnd timeIntervalSinceReferenceDate];
    if (isnan(s1) || isnan(e1) || isnan(s2) || isnan(e2))
    {
        return nil;
    }
    if (e1 < s1 || e2 < s2)
    {
        return nil;
    }
    NSTimeInterval startT = (s1 >= s2) ? s1 : s2;
    NSTimeInterval endT = (e1 <= e2) ? e1 : e2;
    if (startT > endT)
    {
        return nil;
    }
    NSDate *start = (s1 >= s2) ? selfStart : otherStart;
    NSTimeInterval duration = (startT == endT) ? 0.0 : (endT - startT);
    if (!(duration >= 0.0))
    {
        return nil;
    }
    return [[[NSDateInterval alloc] initWithStartDate:start duration:duration] autorelease];
}

- (BOOL)containsDate:(NSDate *)date
{
    if (date == nil)
    {
        return NO;
    }
    NSDate *startDate = [self startDate];
    NSDate *endDate = [self endDate];
    if (startDate == nil || endDate == nil)
    {
        return NO;
    }
    NSTimeInterval t = [date timeIntervalSinceReferenceDate];
    NSTimeInterval start = [startDate timeIntervalSinceReferenceDate];
    NSTimeInterval end = [endDate timeIntervalSinceReferenceDate];
    return t >= start && t <= end;
}

- (NSString *)description
{
    return [NSString stringWithFormat:@"%@ to %@", [self startDate], [self endDate]];
}

@end
