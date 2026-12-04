/*
 This file is part of Darling.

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

// NSRelativeDateTimeFormatter on top of the ICU relative date-time formatter.
// QUIRK: the spell-out units style replaces the digits ICU produces with the spelled-out number from
// NSNumberFormatter; Apple's own formatter is not observable here. Evidence tier: inference from the
// header ("two months ago"). Test: nsrelativedatetimeformatter.m (test_spell_out).

#import <Foundation/NSRelativeDateTimeFormatter.h>
#import <Foundation/NSString.h>
#import <Foundation/NSCalendar.h>
#if !DARLING_NO_LIBDISPATCH
#import <dispatch/dispatch.h>
#endif
#import <Foundation/NSLocale.h>
#import <Foundation/NSNumberFormatter.h>
#import <Foundation/NSCoder.h>
#include <unicode/ureldatefmt.h>
#include <unicode/uloc.h>

@implementation NSRelativeDateTimeFormatter

@synthesize dateTimeStyle = _dateTimeStyle, unitsStyle = _unitsStyle, formattingContext = _formattingContext;

- (void)dealloc
{
    [_calendar release];
    [_locale release];
    [super dealloc];
}

- (NSCalendar *)calendar { return _calendar ?: [NSCalendar currentCalendar]; }
- (void)setCalendar:(NSCalendar *)calendar { if (calendar != _calendar) { [_calendar release]; _calendar = [calendar copy]; } }
- (NSLocale *)locale { return _locale ?: [[self calendar] locale] ?: [NSLocale currentLocale]; }
- (void)setLocale:(NSLocale *)locale { if (locale != _locale) { [_locale release]; _locale = [locale copy]; } }

- (id)copyWithZone:(NSZone *)zone
{
    NSRelativeDateTimeFormatter *c = [[[self class] allocWithZone:zone] init];
    c->_dateTimeStyle = _dateTimeStyle;
    c->_unitsStyle = _unitsStyle;
    c->_formattingContext = _formattingContext;
    c->_calendar = [_calendar copy];
    c->_locale = [_locale copy];
    return c;
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    [coder encodeInteger:_dateTimeStyle forKey:@"NS.dateTimeStyle"];
    [coder encodeInteger:_unitsStyle forKey:@"NS.unitsStyle"];
    [coder encodeInteger:_formattingContext forKey:@"NS.formattingContext"];
    [coder encodeObject:_calendar forKey:@"NS.calendar"];
    [coder encodeObject:_locale forKey:@"NS.locale"];
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
    if (![coder allowsKeyedCoding]) { [self release]; return nil; }
    if ((self = [super initWithCoder:coder])) {
        _dateTimeStyle = (NSRelativeDateTimeFormatterStyle)[coder decodeIntegerForKey:@"NS.dateTimeStyle"];
        _unitsStyle = (NSRelativeDateTimeFormatterUnitsStyle)[coder decodeIntegerForKey:@"NS.unitsStyle"];
        _formattingContext = (NSFormattingContext)[coder decodeIntegerForKey:@"NS.formattingContext"];
        NSCalendar *cal = [coder decodeObjectOfClass:[NSCalendar class] forKey:@"NS.calendar"];
        NSLocale *loc = [coder decodeObjectOfClass:[NSLocale class] forKey:@"NS.locale"];
        if ((cal && ![cal isKindOfClass:[NSCalendar class]]) || (loc && ![loc isKindOfClass:[NSLocale class]])) {
            [self release];
            return nil;
        }
        _calendar = [cal copy];
        _locale = [loc copy];
    }
    return self;
}

static UDisplayContext capitalizationFor(NSFormattingContext c)
{
    switch (c) {
        case NSFormattingContextBeginningOfSentence: return UDISPCTX_CAPITALIZATION_FOR_BEGINNING_OF_SENTENCE;
        case NSFormattingContextMiddleOfSentence: return UDISPCTX_CAPITALIZATION_FOR_MIDDLE_OF_SENTENCE;
        case NSFormattingContextStandalone: return UDISPCTX_CAPITALIZATION_FOR_STANDALONE;
        case NSFormattingContextListItem: return UDISPCTX_CAPITALIZATION_FOR_UI_LIST_OR_MENU;
        default: return UDISPCTX_CAPITALIZATION_NONE;
    }
}

// Formats `value` of `unit` (negative = past).
- (NSString *)stringForValue:(double)value unit:(URelativeDateTimeUnit)unit
{
    char loc[ULOC_FULLNAME_CAPACITY];
    UErrorCode status = U_ZERO_ERROR;
    uloc_canonicalize([(NSString *)[[self locale] localeIdentifier] UTF8String], loc, sizeof(loc), &status);
    if (U_FAILURE(status)) { status = U_ZERO_ERROR; strlcpy(loc, "en_US", sizeof(loc)); }
    UDateRelativeDateTimeFormatterStyle width = (_unitsStyle == NSRelativeDateTimeFormatterUnitsStyleShort) ? UDAT_STYLE_SHORT
        : (_unitsStyle == NSRelativeDateTimeFormatterUnitsStyleAbbreviated) ? UDAT_STYLE_NARROW : UDAT_STYLE_LONG;
    URelativeDateTimeFormatter *f = ureldatefmt_open(loc, NULL, width, capitalizationFor(_formattingContext), &status);
    if (U_FAILURE(status)) return nil;
    UChar buf[256];
    int32_t len;
    if (_dateTimeStyle == NSRelativeDateTimeFormatterStyleNamed)
        len = ureldatefmt_format(f, value, unit, buf, 256, &status);
    else
        len = ureldatefmt_formatNumeric(f, value, unit, buf, 256, &status);
    ureldatefmt_close(f);
    if (U_FAILURE(status)) return nil;
    NSString *s = [NSString stringWithCharacters:buf length:len];

    if (_unitsStyle == NSRelativeDateTimeFormatterUnitsStyleSpellOut && value != 0) {
        NSNumberFormatter *nf = [[[NSNumberFormatter alloc] init] autorelease];
        [nf setLocale:[self locale]];
        double mag = value < 0 ? -value : value;
        NSString *digits = [NSString stringWithFormat:@"%.0f", mag];
        NSNumberFormatter *dec = [[[NSNumberFormatter alloc] init] autorelease];
        [dec setLocale:[self locale]]; [dec setNumberStyle:NSNumberFormatterDecimalStyle];
        NSString *localDigits = (NSString *)[dec stringFromNumber:[NSNumber numberWithDouble:mag]];
        [nf setNumberStyle:NSNumberFormatterSpellOutStyle];
        NSString *words = (NSString *)[nf stringFromNumber:[NSNumber numberWithDouble:mag]];
        NSRange r = NSMakeRange(NSNotFound, 0);
        if (localDigits) r = [s rangeOfString:localDigits];
        if (r.location == NSNotFound) r = [s rangeOfString:digits];
        if (r.location != NSNotFound && words) s = [s stringByReplacingCharactersInRange:r withString:words];
    }
    return s;
}

static const struct { NSCalendarUnit cal; URelativeDateTimeUnit icu; } units[] = {
    { NSCalendarUnitYear, UDAT_REL_UNIT_YEAR }, { NSCalendarUnitMonth, UDAT_REL_UNIT_MONTH },
    { NSCalendarUnitWeekOfMonth, UDAT_REL_UNIT_WEEK }, { NSCalendarUnitDay, UDAT_REL_UNIT_DAY },
    { NSCalendarUnitHour, UDAT_REL_UNIT_HOUR }, { NSCalendarUnitMinute, UDAT_REL_UNIT_MINUTE },
    { NSCalendarUnitSecond, UDAT_REL_UNIT_SECOND },
};

static NSInteger valueFor(NSDateComponents *c, NSCalendarUnit u)
{
    NSInteger v;
    switch (u) {
        case NSCalendarUnitYear: v = [c year]; break;
        case NSCalendarUnitMonth: v = [c month]; break;
        case NSCalendarUnitWeekOfMonth: v = [c weekOfMonth]; break;
        case NSCalendarUnitDay: v = [c day]; break;
        case NSCalendarUnitHour: v = [c hour]; break;
        case NSCalendarUnitMinute: v = [c minute]; break;
        default: v = [c second]; break;
    }
    return v == NSDateComponentUndefined ? 0 : v;
}

- (NSString *)localizedStringFromDateComponents:(NSDateComponents *)dateComponents
{
    for (size_t i = 0; i < sizeof(units) / sizeof(units[0]); i++) {
        NSInteger v = valueFor(dateComponents, units[i].cal);
        if (v != 0) return [self stringForValue:(double)v unit:units[i].icu];
    }
    return [self stringForValue:0 unit:UDAT_REL_UNIT_SECOND];
}

- (NSString *)localizedStringFromTimeInterval:(NSTimeInterval)timeInterval
{
    double mag = timeInterval < 0 ? -timeInterval : timeInterval;
    double sign = timeInterval < 0 ? -1 : 1;
    // Thresholds: a year is 365 days, a month 30 days.
    static const struct { double seconds; URelativeDateTimeUnit unit; } steps[] = {
        { 365 * 86400.0, UDAT_REL_UNIT_YEAR }, { 30 * 86400.0, UDAT_REL_UNIT_MONTH }, { 7 * 86400.0, UDAT_REL_UNIT_WEEK },
        { 86400.0, UDAT_REL_UNIT_DAY }, { 3600.0, UDAT_REL_UNIT_HOUR }, { 60.0, UDAT_REL_UNIT_MINUTE },
    };
    for (size_t i = 0; i < sizeof(steps) / sizeof(steps[0]); i++)
        if (mag >= steps[i].seconds) return [self stringForValue:sign * (double)(long long)(mag / steps[i].seconds) unit:steps[i].unit];
    return [self stringForValue:sign * (double)(long long)mag unit:UDAT_REL_UNIT_SECOND];
}

- (NSString *)localizedStringForDate:(NSDate *)date relativeToDate:(NSDate *)referenceDate
{
    NSCalendarUnit all = NSCalendarUnitYear | NSCalendarUnitMonth | NSCalendarUnitWeekOfMonth | NSCalendarUnitDay |
        NSCalendarUnitHour | NSCalendarUnitMinute | NSCalendarUnitSecond;
    NSDateComponents *c = [[self calendar] components:all fromDate:referenceDate toDate:date options:0];
    return [self localizedStringFromDateComponents:c];
}

- (NSString *)stringForObjectValue:(id)obj
{
    if ([obj isKindOfClass:[NSDate class]]) return [self localizedStringForDate:obj relativeToDate:[NSDate date]];
    return nil;
}

- (BOOL)getObjectValue:(id *)obj forString:(NSString *)string errorDescription:(NSString **)error
{
    if (error) *error = @"NSRelativeDateTimeFormatter does not convert strings back to values.";
    return NO;
}

@end
