/* Implementation of class NSDateIntervalFormatter
   Copyright (C) 2019 Free Software Foundation, Inc.

   By: heron
   Date: Wed Oct  9 16:23:55 EDT 2019

   This file is part of the GNUstep Library.

   This library is free software; you can redistribute it and/or
   modify it under the terms of the GNU Lesser General Public
   License as published by the Free Software Foundation; either
   version 2 of the License, or (at your option) any later version.

   This library is distributed in the hope that it will be useful,
   but WITHOUT ANY WARRANTY; without even the implied warranty of
   MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the GNU
   Lesser General Public License for more details.

   You should have received a copy of the GNU Lesser General Public
   License along with this library; if not, write to the Free
   Software Foundation, Inc., 31 Milk Street #960789 Boston, MA 02196 USA.

   Adapted for Darling: GNUstep's retain/release macros expanded to plain
   Objective-C message sends, which is this project's idiom. Formatting is done
   by ICU's date interval formatter.
*/

#import <Foundation/NSCalendar.h>
#import <Foundation/NSCoder.h>
#import <Foundation/NSDate.h>
#import <Foundation/NSDateFormatter.h>
#import <Foundation/NSDateInterval.h>
#import <Foundation/NSDateIntervalFormatter.h>
#import <Foundation/NSLocale.h>
#import <Foundation/NSString.h>
#import <Foundation/NSTimeZone.h>
#include <unicode/udateintervalformat.h>
#include <unicode/udatpg.h>

// Maps this class's style enum onto NSDateFormatter's. The two share their
// numeric values, but the mapping is written out so a future divergence in
// either enum is a compile error here rather than a silently wrong style.
static NSDateFormatterStyle NSDateFormatterStyleFromIntervalStyle(NSDateIntervalFormatterStyle style)
{
    switch (style)
    {
        case NSDateIntervalFormatterShortStyle:  return NSDateFormatterShortStyle;
        case NSDateIntervalFormatterMediumStyle: return NSDateFormatterMediumStyle;
        case NSDateIntervalFormatterLongStyle:   return NSDateFormatterLongStyle;
        case NSDateIntervalFormatterFullStyle:   return NSDateFormatterFullStyle;
        case NSDateIntervalFormatterNoStyle:     return NSDateFormatterNoStyle;
    }
    return NSDateFormatterNoStyle;
}

@implementation NSDateIntervalFormatter

- (instancetype)init
{
    if ((self = [super init]) != nil)
    {
        _dateStyle = NSDateIntervalFormatterShortStyle;
        _timeStyle = NSDateIntervalFormatterShortStyle;
    }
    return self;
}

- (id)copyWithZone:(NSZone *)zone
{
    NSDateIntervalFormatter *copy = [[[self class] allocWithZone:zone] init];
    copy->_locale = [_locale copy];
    copy->_calendar = [_calendar copy];
    copy->_timeZone = [_timeZone retain];
    copy->_dateTemplate = [_dateTemplate copy];
    copy->_hasTemplate = _hasTemplate;
    copy->_dateStyle = _dateStyle;
    copy->_timeStyle = _timeStyle;
    return copy;
}

- (void)dealloc
{
    [_locale release];
    [_calendar release];
    [_timeZone release];
    [_dateTemplate release];
    [super dealloc];
}

- (NSLocale *)locale
{
    return _locale != nil ? _locale : [NSLocale currentLocale];
}

- (void)setLocale:(NSLocale *)locale
{
    id old = _locale;
    _locale = [locale copy];
    [old release];
}

- (NSCalendar *)calendar
{
    return _calendar != nil ? _calendar : [NSCalendar currentCalendar];
}

- (void)setCalendar:(NSCalendar *)calendar
{
    id old = _calendar;
    _calendar = [calendar copy];
    [old release];
}

- (NSTimeZone *)timeZone
{
    return _timeZone != nil ? _timeZone : [NSTimeZone defaultTimeZone];
}

- (void)setTimeZone:(NSTimeZone *)timeZone
{
    id old = _timeZone;
    // Time zones are immutable.
    _timeZone = [timeZone retain];
    [old release];
}

// The pattern NSDateFormatter uses for the current styles and locale.
- (NSString *)patternForStyles
{
    NSDateFormatter *formatter = [[[NSDateFormatter alloc] init] autorelease];
    [formatter setLocale:[self locale]];
    [formatter setDateStyle:NSDateFormatterStyleFromIntervalStyle(_dateStyle)];
    [formatter setTimeStyle:NSDateFormatterStyleFromIntervalStyle(_timeStyle)];
    return [formatter dateFormat];
}

// A template that was set holds until a style is set again; otherwise the styles give it.
- (NSString *)dateTemplate
{
    return _hasTemplate ? _dateTemplate : [self patternForStyles];
}

- (void)setDateTemplate:(NSString *)dateTemplate
{
    id old = _dateTemplate;
    _dateTemplate = [dateTemplate copy];
    _hasTemplate = YES;
    [old release];
}

- (NSDateIntervalFormatterStyle)dateStyle
{
    return _dateStyle;
}

- (void)setDateStyle:(NSDateIntervalFormatterStyle)dateStyle
{
    _dateStyle = dateStyle;
    [_dateTemplate release];
    _dateTemplate = nil;
    _hasTemplate = NO;
}

- (NSDateIntervalFormatterStyle)timeStyle
{
    return _timeStyle;
}

- (void)setTimeStyle:(NSDateIntervalFormatterStyle)timeStyle
{
    _timeStyle = timeStyle;
    [_dateTemplate release];
    _dateTemplate = nil;
    _hasTemplate = NO;
}

- (NSString *)stringFromDate:(NSDate *)fromDate toDate:(NSDate *)toDate
{
    NSString *skeleton = _dateTemplate;
    if (!_hasTemplate)
    {
        // ICU takes a skeleton: the fields of the pattern without its punctuation.
        NSString *pattern = [self patternForStyles];
        NSUInteger length = [pattern length];
        unichar characters[length + 1], fields[128];
        [pattern getCharacters:characters range:NSMakeRange(0, length)];
        UErrorCode status = U_ZERO_ERROR;
        int32_t count = udatpg_getSkeleton(NULL, characters, (int32_t)length, fields, 128, &status);
        skeleton = U_SUCCESS(status) ? [NSString stringWithCharacters:fields length:count] : nil;
    }
    if ([skeleton length] == 0 || fromDate == nil || toDate == nil)
    {
        return @"";
    }

    NSString *identifier = [[self locale] localeIdentifier];
    if (_calendar != nil)
    {
        NSMutableDictionary *components = [NSMutableDictionary dictionaryWithDictionary:
                                              [NSLocale componentsFromLocaleIdentifier:identifier]];
        [components setObject:[_calendar calendarIdentifier] forKey:(NSString *)kCFLocaleCalendarIdentifier];
        identifier = [NSLocale localeIdentifierFromComponents:components];
    }

    NSString *zone = [[self timeZone] name];
    NSUInteger zoneLength = [zone length], skeletonLength = [skeleton length];
    unichar zoneCharacters[zoneLength + 1], skeletonCharacters[skeletonLength];
    [zone getCharacters:zoneCharacters range:NSMakeRange(0, zoneLength)];
    [skeleton getCharacters:skeletonCharacters range:NSMakeRange(0, skeletonLength)];

    UErrorCode status = U_ZERO_ERROR;
    UDateIntervalFormat *format = udtitvfmt_open([identifier UTF8String], skeletonCharacters, (int32_t)skeletonLength,
                                                 zoneCharacters, (int32_t)zoneLength, &status);
    if (U_FAILURE(status))
    {
        return @"";
    }

    UDate from = [fromDate timeIntervalSince1970] * 1000.0, to = [toDate timeIntervalSince1970] * 1000.0;
    int32_t count = udtitvfmt_format(format, from, to, NULL, 0, NULL, &status);
    NSString *result = @"";
    if (status == U_BUFFER_OVERFLOW_ERROR && count > 0)
    {
        unichar characters[count];
        status = U_ZERO_ERROR;
        udtitvfmt_format(format, from, to, characters, count, NULL, &status);
        if (U_SUCCESS(status))
        {
            result = [NSString stringWithCharacters:characters length:count];
        }
    }
    udtitvfmt_close(format);
    return result;
}

- (NSString *)stringFromDateInterval:(NSDateInterval *)dateInterval
{
    if (dateInterval == nil)
    {
        return nil;
    }
    return [self stringFromDate:[dateInterval startDate] toDate:[dateInterval endDate]];
}

- (NSString *)stringForObjectValue:(id)obj
{
    if ([obj isKindOfClass:[NSDateInterval class]])
    {
        return [self stringFromDateInterval:obj];
    }
    return nil;
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
    self = [super initWithCoder:coder];
    if (self != nil)
    {
        if ([coder allowsKeyedCoding])
        {
            _locale = [[coder decodeObjectForKey:@"NS.locale"] retain];
            _calendar = [[coder decodeObjectForKey:@"NS.calendar"] retain];
            _timeZone = [[coder decodeObjectForKey:@"NS.timeZone"] retain];
            _dateTemplate = [[coder decodeObjectForKey:@"NS.dateTemplate"] retain];
            _hasTemplate = _dateTemplate != nil;
            _dateStyle = [coder decodeIntegerForKey:@"NS.dateStyle"];
            _timeStyle = [coder decodeIntegerForKey:@"NS.timeStyle"];
        }
        else
        {
            [coder decodeValueOfObjCType:@encode(id) at:&_locale];
            [coder decodeValueOfObjCType:@encode(id) at:&_calendar];
            [coder decodeValueOfObjCType:@encode(id) at:&_timeZone];
            [coder decodeValueOfObjCType:@encode(id) at:&_dateTemplate];
            [coder decodeValueOfObjCType:@encode(NSUInteger) at:&_dateStyle];
            [coder decodeValueOfObjCType:@encode(NSUInteger) at:&_timeStyle];
            _hasTemplate = _dateTemplate != nil;
        }
    }
    return self;
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    [super encodeWithCoder:coder];
    if ([coder allowsKeyedCoding])
    {
        [coder encodeObject:_locale forKey:@"NS.locale"];
        [coder encodeObject:_calendar forKey:@"NS.calendar"];
        [coder encodeObject:_timeZone forKey:@"NS.timeZone"];
        [coder encodeObject:_dateTemplate forKey:@"NS.dateTemplate"];
        [coder encodeInteger:_dateStyle forKey:@"NS.dateStyle"];
        [coder encodeInteger:_timeStyle forKey:@"NS.timeStyle"];
    }
    else
    {
        [coder encodeValueOfObjCType:@encode(id) at:&_locale];
        [coder encodeValueOfObjCType:@encode(id) at:&_calendar];
        [coder encodeValueOfObjCType:@encode(id) at:&_timeZone];
        [coder encodeValueOfObjCType:@encode(id) at:&_dateTemplate];
        [coder encodeValueOfObjCType:@encode(NSUInteger) at:&_dateStyle];
        [coder encodeValueOfObjCType:@encode(NSUInteger) at:&_timeStyle];
    }
}

@end
