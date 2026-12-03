// Copyright (C) 2026 Darling Team
//
// Guest test: -[NSCalendar dateBySettingUnit:value:ofDate:options:] and -dateBySettingHour:minute:second:ofDate:options:.
#import <Foundation/Foundation.h>

static int failures;

static void report(const char *name, BOOL ok)
{
    printf("%s: %s\n", ok ? "PASS" : "FAIL", name);
    if (!ok)
        failures++;
}

static NSDate *at(NSCalendar *cal, int y, int mo, int d, int h, int mi, int s)
{
    return [cal dateWithEra:1 year:y month:mo day:d hour:h minute:mi second:s nanosecond:0];
}

static BOOL is(NSCalendar *cal, NSDate *date, int y, int mo, int d, int h, int mi, int s)
{
    if (date == nil)
        return NO;
    NSDateComponents *c = [cal components:(NSCalendarUnitYear | NSCalendarUnitMonth | NSCalendarUnitDay | NSCalendarUnitHour | NSCalendarUnitMinute | NSCalendarUnitSecond) fromDate:date];
    return [c year] == y && [c month] == mo && [c day] == d && [c hour] == h && [c minute] == mi && [c second] == s;
}

int main(void)
{
    @autoreleasepool {
        NSCalendar *cal = [NSCalendar calendarWithIdentifier:NSCalendarIdentifierGregorian];
        [cal setTimeZone:[NSTimeZone timeZoneWithName:@"UTC"]];
        NSDate *d = at(cal, 2024, 2, 28, 13, 45, 10);
        // dateBySettingHour: on the same day, including the exact-match and midnight cases.
        report("dateBySettingHour to midnight stays on the day", is(cal, [cal dateBySettingHour:0 minute:0 second:0 ofDate:d options:0], 2024, 2, 28, 0, 0, 0));
        report("dateBySettingHour when the time already matches", is(cal, [cal dateBySettingHour:13 minute:45 second:10 ofDate:d options:0], 2024, 2, 28, 13, 45, 10));
        report("dateBySettingHour later in the day", is(cal, [cal dateBySettingHour:23 minute:59 second:59 ofDate:d options:0], 2024, 2, 28, 23, 59, 59));
        // dateBySettingUnit: the next date after the argument where the unit has the value, smaller units at their base
        // values; the argument itself when it already has the value; nil when the value is out of range.
        report("setting the day gives the next 15th", is(cal, [cal dateBySettingUnit:NSCalendarUnitDay value:15 ofDate:d options:0], 2024, 3, 15, 0, 0, 0));
        report("setting the hour gives the next 08:00", is(cal, [cal dateBySettingUnit:NSCalendarUnitHour value:8 ofDate:d options:0], 2024, 2, 29, 8, 0, 0));
        report("setting the month gives the next July 1", is(cal, [cal dateBySettingUnit:NSCalendarUnitMonth value:7 ofDate:d options:0], 2024, 7, 1, 0, 0, 0));
        report("setting the weekday gives the next Friday", is(cal, [cal dateBySettingUnit:NSCalendarUnitWeekday value:6 ofDate:d options:0], 2024, 3, 1, 0, 0, 0));
        report("setting the year gives the start of that year", is(cal, [cal dateBySettingUnit:NSCalendarUnitYear value:2030 ofDate:d options:0], 2030, 1, 1, 0, 0, 0));
        report("setting the minute gives the next hh:05:00", is(cal, [cal dateBySettingUnit:NSCalendarUnitMinute value:5 ofDate:d options:0], 2024, 2, 28, 14, 5, 0));
        report("setting a unit to its current value returns the date", [cal dateBySettingUnit:NSCalendarUnitDay value:28 ofDate:d options:0] == d);
        report("an out-of-range hour gives nil", [cal dateBySettingUnit:NSCalendarUnitHour value:25 ofDate:d options:0] == nil);
        NSTimeZone *ny = [NSTimeZone timeZoneWithName:@"America/New_York"];
        NSCalendar *probeCal = [NSCalendar calendarWithIdentifier:NSCalendarIdentifierGregorian];
        [probeCal setTimeZone:ny];
        if (ny != nil && [probeCal component:NSCalendarUnitHour fromDate:[NSDate dateWithTimeIntervalSince1970:1730606400]] == 0)
        {
            NSCalendar *nyc = [NSCalendar calendarWithIdentifier:NSCalendarIdentifierGregorian];
            [nyc setTimeZone:ny];
            report("dateBySettingHour to midnight on the fall back day", is(nyc, [nyc dateBySettingHour:0 minute:0 second:0 ofDate:at(nyc, 2024, 11, 3, 15, 0, 0) options:0], 2024, 11, 3, 0, 0, 0));
        }
        else
        {
            printf("SKIP: daylight saving case (the calendar does not apply the America/New_York zone here)\n");
        }
    }
    printf("%s\n", failures ? "FAIL" : "PASS");
    return failures != 0;
}
