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

// The deprecated string based NSDate, NSCalendarDate and NSDateFormatter methods (dateWithString:, calendar formats,
// natural language strings), from the public headers and documentation.

#import <Foundation/Foundation.h>
#import <Foundation/NSCalendarDate.h>

#pragma mark - NSDate, NSCalendarDate, NSDateFormatter

static NSString * const DarlingDefaultCalendarFormat = @"%Y-%m-%d %H:%M:%S %z";

static BOOL DarlingIsASCIIWhitespace(unichar c)
{
    return c == ' ' || c == '\t' || c == '\n' || c == '\r' || c == '\f' || c == '\v';
}

static BOOL DarlingIsTimeZoneChar(unichar c)
{
    return (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9')
        || c == '/' || c == '_' || c == '+' || c == '-';
}

static BOOL DarlingScanInt(NSString *s, NSUInteger *pos, NSUInteger maxDigits, NSInteger *out)
{
    NSUInteger i = *pos, digits = 0;
    NSInteger v = 0;
    while (i < [s length] && digits < maxDigits && [s characterAtIndex:i] >= '0' && [s characterAtIndex:i] <= '9')
    {
        v = v * 10 + ([s characterAtIndex:i] - '0');
        i++;
        digits++;
    }
    if (!digits)
        return NO;
    *pos = i;
    *out = v;
    return YES;
}

static BOOL DarlingScanName(NSString *s, NSUInteger *pos, NSArray *names, NSInteger *index)
{
    for (NSUInteger k = 0; k < [names count]; k++)
    {
        NSString *name = names[k];
        if ([s length] - *pos >= [name length] && [[s substringWithRange:NSMakeRange(*pos, [name length])] caseInsensitiveCompare:name] == NSOrderedSame)
        {
            *pos += [name length];
            *index = (NSInteger)k;
            return YES;
        }
    }
    return NO;
}

// Parses a string by an NSCalendarDate calendar format (%Y %y %m %d %e %H %I %M %S %F %p %b %B %a %A %j %z %Z %%).
// Whitespace in the format matches any run of whitespace. Fields the format does not name default to the current
// year, January, the 1st and midnight. The result is nil when the string does not match the whole format.
static NSCalendarDate *DarlingParseCalendarDate(NSString *string, NSString *format)
{
    if (!string || !format)
        return nil;
    NSArray *monthsLong = @[@"January", @"February", @"March", @"April", @"May", @"June", @"July", @"August", @"September", @"October", @"November", @"December"];
    NSArray *monthsShort = @[@"Jan", @"Feb", @"Mar", @"Apr", @"May", @"Jun", @"Jul", @"Aug", @"Sep", @"Oct", @"Nov", @"Dec"];
    NSArray *daysLong = @[@"Sunday", @"Monday", @"Tuesday", @"Wednesday", @"Thursday", @"Friday", @"Saturday"];
    NSArray *daysShort = @[@"Sun", @"Mon", @"Tue", @"Wed", @"Thu", @"Fri", @"Sat"];
    NSInteger year = [[NSCalendarDate calendarDate] yearOfCommonEra];
    NSInteger month = 1, day = 1, hour = 0, minute = 0, second = 0, millis = 0, dayOfYear = 0, pm = -1;
    BOOL used12Hour = NO;
    NSTimeZone *zone = nil;
    NSUInteger pos = 0, len = [string length];
    for (NSUInteger f = 0; f < [format length]; f++)
    {
        unichar fc = [format characterAtIndex:f];
        if (DarlingIsASCIIWhitespace(fc))
        {
            while (pos < len && DarlingIsASCIIWhitespace([string characterAtIndex:pos])) pos++;
            continue;
        }
        if (fc != '%')
        {
            if (pos >= len || [string characterAtIndex:pos] != fc) return nil;
            pos++;
            continue;
        }
        if (++f >= [format length]) return nil;
        unichar spec = [format characterAtIndex:f];
        NSInteger v = 0;
        switch (spec)
        {
            case '%': if (pos >= len || [string characterAtIndex:pos] != '%') return nil; pos++; break;
            case 'Y': if (!DarlingScanInt(string, &pos, 4, &year)) return nil; break;
            case 'y': if (!DarlingScanInt(string, &pos, 2, &v)) return nil; year = v < 70 ? 2000 + v : 1900 + v; break;
            case 'm': if (!DarlingScanInt(string, &pos, 2, &month)) return nil; break;
            case 'd': case 'e': while (pos < len && [string characterAtIndex:pos] == ' ') pos++; if (!DarlingScanInt(string, &pos, 2, &day)) return nil; break;
            case 'H': if (!DarlingScanInt(string, &pos, 2, &hour)) return nil; break;
            case 'I': if (!DarlingScanInt(string, &pos, 2, &hour)) return nil; used12Hour = YES; break;
            case 'M': if (!DarlingScanInt(string, &pos, 2, &minute)) return nil; break;
            case 'S': if (!DarlingScanInt(string, &pos, 2, &second)) return nil; break;
            case 'F': if (!DarlingScanInt(string, &pos, 3, &millis)) return nil; break;
            case 'j': if (!DarlingScanInt(string, &pos, 3, &dayOfYear)) return nil; break;
            case 'p':
                if (!DarlingScanName(string, &pos, @[@"AM", @"PM"], &v)) return nil;
                pm = v;
                break;
            case 'B': if (!DarlingScanName(string, &pos, monthsLong, &v)) return nil; month = v + 1; break;
            case 'b': if (!DarlingScanName(string, &pos, monthsShort, &v)) return nil; month = v + 1; break;
            case 'A': if (!DarlingScanName(string, &pos, daysLong, &v)) return nil; break;
            case 'a': if (!DarlingScanName(string, &pos, daysShort, &v)) return nil; break;
            case 'z':
            {
                if (pos + 5 > len) return nil;
                unichar sign = [string characterAtIndex:pos];
                if (sign != '+' && sign != '-') return nil;
                pos++;
                NSInteger d[4];
                for (int k = 0; k < 4; k++)
                {
                    unichar ch = [string characterAtIndex:pos + (NSUInteger)k];
                    if (ch < '0' || ch > '9') return nil;
                    d[k] = ch - '0';
                }
                NSInteger hh = d[0] * 10 + d[1], mm = d[2] * 10 + d[3];
                if (hh > 23 || mm > 59) return nil;
                pos += 4;
                zone = [NSTimeZone timeZoneForSecondsFromGMT:(sign == '-' ? -1 : 1) * (hh * 3600 + mm * 60)];
                break;
            }
            case 'Z':
            {
                NSUInteger start = pos;
                while (pos < len && DarlingIsTimeZoneChar([string characterAtIndex:pos])) pos++;
                if (pos == start) return nil;
                NSString *tzName = [string substringWithRange:NSMakeRange(start, pos - start)];
                zone = [NSTimeZone timeZoneWithName:tzName] ?: [NSTimeZone timeZoneWithAbbreviation:tzName];
                if (!zone) return nil;
                break;
            }
            default: return nil;
        }
    }
    if (pos != len)
        return nil;
    if (used12Hour && (hour < 1 || hour > 12))
        return nil;
    if (pm == 1 && hour < 12) hour += 12;
    if (pm == 0 && hour == 12) hour = 0;
    BOOL leap = (year % 4 == 0 && year % 100 != 0) || (year % 400 == 0);
    static const NSInteger daysInMonth[12] = {31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31};
    if (month < 1 || month > 12 || hour < 0 || hour > 23 || minute < 0 || minute > 59 || second < 0 || second > 59)
        return nil;
    NSInteger maxDay = (month == 2 && leap) ? 29 : daysInMonth[month - 1];
    if (day < 1 || day > maxDay)
        return nil;
    if (dayOfYear < 0 || dayOfYear > (leap ? 366 : 365))
        return nil;
    if (!zone)
        zone = [NSTimeZone defaultTimeZone];
    NSCalendarDate *date;
    if (dayOfYear > 0)
        date = [[[NSCalendarDate alloc] initWithYear:year month:1 day:1 hour:(NSUInteger)hour minute:(NSUInteger)minute second:(NSUInteger)second timeZone:zone] autorelease];
    else
        date = [[[NSCalendarDate alloc] initWithYear:year month:(NSUInteger)month day:(NSUInteger)day hour:(NSUInteger)hour minute:(NSUInteger)minute second:(NSUInteger)second timeZone:zone] autorelease];
    if (dayOfYear > 0)
        date = [date dateByAddingYears:0 months:0 days:dayOfYear - 1 hours:0 minutes:0 seconds:0];
    if (millis != 0)
    {
        date = [[[NSCalendarDate alloc] initWithTimeIntervalSinceReferenceDate:[date timeIntervalSinceReferenceDate] + millis / 1000.0] autorelease];
        [date setTimeZone:zone];
    }
    return date;
}

@implementation NSDate (DarlingStringCompletions)

+ (instancetype)dateWithString:(NSString *)description
{
    return [[[self alloc] initWithString:description] autorelease];
}

// Documented format: "YYYY-MM-DD HH:MM:SS ±HHMM".
- (instancetype)initWithString:(NSString *)description
{
    NSCalendarDate *parsed = DarlingParseCalendarDate(description, DarlingDefaultCalendarFormat);
    if (!parsed)
    {
        [self release];
        return nil;
    }
    return [self initWithTimeIntervalSinceReferenceDate:[parsed timeIntervalSinceReferenceDate]];
}

- (NSCalendarDate *)dateWithCalendarFormat:(NSString *)format timeZone:(NSTimeZone *)aTimeZone
{
    NSCalendarDate *date = [[[NSCalendarDate alloc] initWithTimeIntervalSinceReferenceDate:[self timeIntervalSinceReferenceDate]] autorelease];
    [date setCalendarFormat:format ?: DarlingDefaultCalendarFormat];
    [date setTimeZone:aTimeZone ?: [NSTimeZone defaultTimeZone]];
    return date;
}

- (NSString *)descriptionWithCalendarFormat:(NSString *)format timeZone:(NSTimeZone *)aTimeZone locale:(id)locale
{
    NSString *effectiveFormat = format ?: DarlingDefaultCalendarFormat;
    return [[self dateWithCalendarFormat:effectiveFormat timeZone:aTimeZone] descriptionWithCalendarFormat:effectiveFormat locale:locale];
}

// QUIRK: natural-language parsing is not implemented in general; only today, tomorrow, yesterday, now, and the ISO,
// US and calendar-format spellings understood by DarlingParseCalendarDate are recognised, and anything else gives nil.
// Evidence tier: inference. Test: tests/nsdate-strings-completions.m
+ (instancetype)dateWithNaturalLanguageString:(NSString *)string locale:(id)locale
{
    (void)locale;
    if (!string)
        return nil;
    NSString *trimmed = [string stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSString *s = [trimmed lowercaseString];
    NSCalendar *cal = [NSCalendar currentCalendar];
    NSDate *rel = nil;
    if ([s isEqualToString:@"now"])
        return [self date];
    if ([s isEqualToString:@"today"])
        rel = [cal startOfDayForDate:[NSDate date]];
    else if ([s isEqualToString:@"tomorrow"])
        rel = [cal dateByAddingUnit:NSCalendarUnitDay value:1 toDate:[cal startOfDayForDate:[NSDate date]] options:0];
    else if ([s isEqualToString:@"yesterday"])
        rel = [cal dateByAddingUnit:NSCalendarUnitDay value:-1 toDate:[cal startOfDayForDate:[NSDate date]] options:0];
    if (rel)
        return [self dateWithTimeIntervalSinceReferenceDate:[rel timeIntervalSinceReferenceDate]];

    for (NSString *format in @[DarlingDefaultCalendarFormat, @"%Y-%m-%d %H:%M:%S", @"%Y-%m-%d %H:%M", @"%Y-%m-%d", @"%m/%d/%Y %H:%M:%S", @"%m/%d/%Y", @"%B %d, %Y", @"%b %d, %Y", @"%d %B %Y", @"%d %b %Y"])
    {
        NSCalendarDate *parsed = DarlingParseCalendarDate(trimmed, format);
        if (parsed)
        {
            id result = [self dateWithTimeIntervalSinceReferenceDate:[parsed timeIntervalSinceReferenceDate]];
            if ([result isKindOfClass:[NSCalendarDate class]])
                [result setTimeZone:[parsed timeZone]];
            return result;
        }
    }
    return nil;
}

+ (instancetype)dateWithNaturalLanguageString:(NSString *)string
{
    return [self dateWithNaturalLanguageString:string locale:nil];
}

@end

@implementation NSCalendarDate (DarlingStringCompletions)

+ (instancetype)dateWithString:(NSString *)description calendarFormat:(NSString *)format
{
    return [[[self alloc] initWithString:description calendarFormat:format] autorelease];
}

+ (instancetype)dateWithString:(NSString *)description calendarFormat:(NSString *)format locale:(id)locale
{
    return [[[self alloc] initWithString:description calendarFormat:format locale:locale] autorelease];
}

- (instancetype)initWithString:(NSString *)description
{
    return [self initWithString:description calendarFormat:DarlingDefaultCalendarFormat locale:nil];
}

- (instancetype)initWithString:(NSString *)description calendarFormat:(NSString *)format
{
    return [self initWithString:description calendarFormat:format locale:nil];
}

- (instancetype)initWithString:(NSString *)description calendarFormat:(NSString *)format locale:(id)locale
{
    (void)locale;
    NSCalendarDate *parsed = DarlingParseCalendarDate(description, format ?: DarlingDefaultCalendarFormat);
    if (!parsed)
    {
        [self release];
        return nil;
    }
    self = [self initWithTimeIntervalSinceReferenceDate:[parsed timeIntervalSinceReferenceDate]];
    if (self)
    {
        [self setTimeZone:[parsed timeZone]];
        [self setCalendarFormat:format ?: DarlingDefaultCalendarFormat];
    }
    return self;
}

// The proleptic Gregorian difference from the argument to the receiver, split across only the requested units.
- (void)years:(NSInteger *)yp months:(NSInteger *)mop days:(NSInteger *)dp hours:(NSInteger *)hp minutes:(NSInteger *)mip seconds:(NSInteger *)sp sinceDate:(NSCalendarDate *)date
{
    if (!date)
    {
        if (yp) *yp = 0;
        if (mop) *mop = 0;
        if (dp) *dp = 0;
        if (hp) *hp = 0;
        if (mip) *mip = 0;
        if (sp) *sp = 0;
        return;
    }
    NSTimeInterval t1 = [date timeIntervalSinceReferenceDate];
    NSTimeInterval t2 = [self timeIntervalSinceReferenceDate];
    NSInteger sign = (t2 < t1) ? -1 : 1;
    NSCalendarDate *cur = [date dateWithCalendarFormat:nil timeZone:[self timeZone]];
    NSComparisonResult overshoot = (sign > 0) ? NSOrderedDescending : NSOrderedAscending;

    if (yp)
    {
        NSInteger y = [self yearOfCommonEra] - [cur yearOfCommonEra];
        while (y != 0 && [[cur dateByAddingYears:y months:0 days:0 hours:0 minutes:0 seconds:0] compare:self] == overshoot)
            y -= sign;
        cur = [cur dateByAddingYears:y months:0 days:0 hours:0 minutes:0 seconds:0];
        *yp = y;
    }
    if (mop)
    {
        NSInteger mo = ([self yearOfCommonEra] - [cur yearOfCommonEra]) * 12 + ([self monthOfYear] - [cur monthOfYear]);
        while (mo != 0 && [[cur dateByAddingYears:0 months:mo days:0 hours:0 minutes:0 seconds:0] compare:self] == overshoot)
            mo -= sign;
        cur = [cur dateByAddingYears:0 months:mo days:0 hours:0 minutes:0 seconds:0];
        *mop = mo;
    }
    if (dp)
    {
        NSInteger d = [self dayOfCommonEra] - [cur dayOfCommonEra];
        while (d != 0 && [[cur dateByAddingYears:0 months:0 days:d hours:0 minutes:0 seconds:0] compare:self] == overshoot)
            d -= sign;
        while ([[cur dateByAddingYears:0 months:0 days:d + sign hours:0 minutes:0 seconds:0] compare:self] != overshoot)
            d += sign;
        cur = [cur dateByAddingYears:0 months:0 days:d hours:0 minutes:0 seconds:0];
        *dp = d;
    }
    NSTimeInterval diff = t2 - [cur timeIntervalSinceReferenceDate];
    NSInteger rem = (sign > 0) ? (NSInteger)(diff + 1e-9) : -(NSInteger)(-diff + 1e-9);
    if (hp) { *hp = rem / 3600; rem %= 3600; }
    if (mip) { *mip = rem / 60; rem %= 60; }
    if (sp) { *sp = rem; }
}

@end

@implementation NSDateFormatter (DarlingPublicCompletions)

- (instancetype)initWithDateFormat:(NSString *)format allowNaturalLanguage:(BOOL)flag
{
    self = [self init];
    if (self)
    {
        [self setFormatterBehavior:NSDateFormatterBehavior10_0];
        [self setDateFormat:format];
        _attributes[@"allowsNaturalLanguage"] = @(flag);
    }
    return self;
}

- (BOOL)allowsNaturalLanguage
{
    return [_attributes[@"allowsNaturalLanguage"] boolValue];
}

@end
