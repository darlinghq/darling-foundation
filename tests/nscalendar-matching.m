// Copyright (C) 2026 Darling Team
//
// Guest test: NSCalendar date matching (nextDateAfterDate:..., enumerateDates..., date:matchesComponents:) and
// dateBySetting.... Daylight saving cases need the America/New_York zone; they are skipped when the zone is missing.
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
        NSDateComponents *m27 = [[NSDateComponents alloc] init];
        [m27 setMinute:27];
        report("next minute 27", is(cal, [cal nextDateAfterDate:d matchingComponents:m27 options:NSCalendarMatchStrictly], 2024, 2, 28, 14, 27, 0));
        report("previous minute 27", is(cal, [cal nextDateAfterDate:d matchingComponents:m27 options:(NSCalendarMatchStrictly | NSCalendarSearchBackwards)], 2024, 2, 28, 13, 27, 0));
        report("a date that already matches is not returned again", is(cal, [cal nextDateAfterDate:at(cal, 2024, 2, 28, 13, 27, 30) matchingComponents:m27 options:NSCalendarMatchStrictly], 2024, 2, 28, 14, 27, 0));
        report("matching hour, minute, second", is(cal, [cal nextDateAfterDate:d matchingHour:9 minute:30 second:0 options:NSCalendarMatchStrictly], 2024, 2, 29, 9, 30, 0));
        NSDate *leap = [cal nextDateAfterDate:d matchingUnit:NSCalendarUnitDay value:29 options:NSCalendarMatchStrictly];
        report("next day 29 is the leap day", is(cal, leap, 2024, 2, 29, 0, 0, 0));
        NSDateComponents *feb29 = [[NSDateComponents alloc] init];
        [feb29 setMonth:2];
        [feb29 setDay:29];
        report("the next Feb 29 after a Feb 29 is four years later", is(cal, [cal nextDateAfterDate:at(cal, 2024, 2, 29, 12, 0, 0) matchingComponents:feb29 options:NSCalendarMatchStrictly], 2028, 2, 29, 0, 0, 0));
        NSDateComponents *day31 = [[NSDateComponents alloc] init];
        [day31 setDay:31];
        report("day 31 skips short months", is(cal, [cal nextDateAfterDate:at(cal, 2024, 4, 1, 0, 0, 0) matchingComponents:day31 options:NSCalendarMatchStrictly], 2024, 5, 31, 0, 0, 0));
        NSDateComponents *mon = [[NSDateComponents alloc] init];
        [mon setWeekday:2];
        report("next Monday", is(cal, [cal nextDateAfterDate:d matchingComponents:mon options:NSCalendarMatchStrictly], 2024, 3, 4, 0, 0, 0));
        NSDateComponents *march = [[NSDateComponents alloc] init];
        [march setMonth:3];
        report("next March from February", is(cal, [cal nextDateAfterDate:d matchingComponents:march options:NSCalendarMatchStrictly], 2024, 3, 1, 0, 0, 0));
        report("next March from within March", is(cal, [cal nextDateAfterDate:at(cal, 2024, 3, 9, 0, 0, 0) matchingComponents:march options:NSCalendarMatchStrictly], 2025, 3, 1, 0, 0, 0));
        report("date:matchesComponents:", ![cal date:d matchesComponents:m27] && [cal date:at(cal, 2024, 1, 1, 0, 27, 5) matchesComponents:m27]);
        NSMutableArray *hits = [NSMutableArray array];
        [cal enumerateDatesStartingAfterDate:d matchingComponents:m27 options:NSCalendarMatchStrictly usingBlock:^(NSDate *x, BOOL exact, BOOL *stop) { [hits addObject:x]; if (hits.count == 3) *stop = YES; }];
        report("enumeration", hits.count == 3 && [hits[2] timeIntervalSinceDate:hits[0]] == 7200);
        // Without a match mode macOS 10.14.4 raises and 26.7.3 matches like NextTime; this implementation raises, so
        // that mode-less calls are not silently accepted, and the test does not pin it.
        [cal setLocale:[[[NSLocale alloc] initWithLocaleIdentifier:@"en_US"] autorelease]];
        NSDateComponents *quarter = [[NSDateComponents alloc] init];
        [quarter setQuarter:3];
        report("quarter 3 matches the start of July", is(cal, [cal nextDateAfterDate:d matchingComponents:quarter options:NSCalendarMatchNextTime], 2024, 7, 1, 0, 0, 0));
        NSDateComponents *week = [[NSDateComponents alloc] init];
        [week setWeekOfYear:10];
        report("week of year 10 matches the first instant of that week", is(cal, [cal nextDateAfterDate:d matchingComponents:week options:NSCalendarMatchNextTime], 2024, 3, 3, 0, 0, 0));
        NSDateComponents *feb30 = [[NSDateComponents alloc] init];
        [feb30 setMonth:2];
        [feb30 setDay:30];
        report("February 30 with NextTime is the start of March 1", is(cal, [cal nextDateAfterDate:d matchingComponents:feb30 options:NSCalendarMatchNextTime], 2024, 3, 1, 0, 0, 0));
        report("February 30 with NextTimePreservingSmallerUnits keeps the time on March 1", is(cal, [cal nextDateAfterDate:d matchingComponents:feb30 options:NSCalendarMatchNextTimePreservingSmallerUnits], 2024, 3, 1, 13, 45, 10));
        report("February 30 with PreviousTimePreservingSmallerUnits is February 29", is(cal, [cal nextDateAfterDate:d matchingComponents:feb30 options:NSCalendarMatchPreviousTimePreservingSmallerUnits], 2024, 2, 29, 13, 45, 10));
        report("February 30 strictly has no match in the next year", [cal nextDateAfterDate:d matchingComponents:feb30 options:NSCalendarMatchStrictly] == nil);
        report("an hour of 25 matches nothing", [cal nextDateAfterDate:d matchingHour:25 minute:0 second:0 options:NSCalendarMatchNextTime] == nil);
        // Daylight saving time (United States: 2024-03-10 spring forward, 2024-11-03 fall back).
        NSTimeZone *ny = [NSTimeZone timeZoneWithName:@"America/New_York"];
        NSCalendar *probeCal = [NSCalendar calendarWithIdentifier:NSCalendarIdentifierGregorian];
        [probeCal setTimeZone:ny];
        // 2024-11-03 04:00 UTC is midnight in New York (EDT). A guest without ICU ignores the calendar's time zone.
        BOOL zoneHonoured = ny != nil && [probeCal component:NSCalendarUnitHour fromDate:[NSDate dateWithTimeIntervalSince1970:1730606400]] == 0;
        if (!zoneHonoured)
        {
            printf("SKIP: daylight saving cases (the calendar does not apply the America/New_York zone here)\n");
        }
        else
        {
            NSCalendar *nyc = [NSCalendar calendarWithIdentifier:NSCalendarIdentifierGregorian];
            [nyc setTimeZone:ny];
            NSDateComponents *nine = [[NSDateComponents alloc] init];
            [nine setHour:9];
            report("09:00 after 03-09 09:30 is 03-10 09:00 (the spring forward day has 23 hours)", is(nyc, [nyc nextDateAfterDate:at(nyc, 2024, 3, 9, 9, 30, 0) matchingComponents:nine options:NSCalendarMatchStrictly], 2024, 3, 10, 9, 0, 0));
            report("09:00 after 03-10 09:30 is 03-11 09:00", is(nyc, [nyc nextDateAfterDate:at(nyc, 2024, 3, 10, 9, 30, 0) matchingComponents:nine options:NSCalendarMatchStrictly], 2024, 3, 11, 9, 0, 0));
            report("09:00 after 11-02 09:30 is 11-03 09:00 (the fall back day has 25 hours)", is(nyc, [nyc nextDateAfterDate:at(nyc, 2024, 11, 2, 9, 30, 0) matchingComponents:nine options:NSCalendarMatchStrictly], 2024, 11, 3, 9, 0, 0));
            report("09:00 after 11-03 09:30 is 11-04 09:00", is(nyc, [nyc nextDateAfterDate:at(nyc, 2024, 11, 3, 9, 30, 0) matchingComponents:nine options:NSCalendarMatchStrictly], 2024, 11, 4, 9, 0, 0));
            NSDateComponents *two30 = [[NSDateComponents alloc] init];
            [two30 setHour:2];
            [two30 setMinute:30];
            report("02:30 does not exist on 03-10: the strict match is on 03-11", is(nyc, [nyc nextDateAfterDate:at(nyc, 2024, 3, 9, 12, 0, 0) matchingComponents:two30 options:NSCalendarMatchStrictly], 2024, 3, 11, 2, 30, 0));
            NSDateComponents *eight = [[NSDateComponents alloc] init];
            [eight setHour:8];
            [eight setMinute:0];
            NSMutableArray *days = [NSMutableArray array];
            [nyc enumerateDatesStartingAfterDate:at(nyc, 2024, 3, 8, 12, 0, 0) matchingComponents:eight options:NSCalendarMatchStrictly usingBlock:^(NSDate *x, BOOL exact, BOOL *stop) { [days addObject:@([nyc component:NSCalendarUnitDay fromDate:x])]; if (days.count == 4) *stop = YES; }];
            // Fall back day: the hour from 01:00 to 02:00 happens twice (01:00 EDT, then 01:00 EST). Every minute 0 is a match, in order.
            NSDateComponents *minute0 = [[NSDateComponents alloc] init];
            [minute0 setMinute:0];
            NSMutableArray *stamps = [NSMutableArray array];
            NSDate *midnight = at(nyc, 2024, 11, 3, 0, 0, 0);
            [nyc enumerateDatesStartingAfterDate:midnight matchingComponents:minute0 options:NSCalendarMatchStrictly usingBlock:^(NSDate *x, BOOL exact, BOOL *stop) { [stamps addObject:@((long long)[x timeIntervalSinceDate:midnight])]; if (stamps.count == 4) *stop = YES; }];
            report("hourly enumeration across the repeated hour visits both 01:00s", [stamps isEqual:@[@3600, @7200, @10800, @14400]]);
            report("a daily 08:00 across the spring forward day never skips a day", [days isEqual:@[@9, @10, @11, @12]]);
        }
    }
    printf("%s\n", failures ? "FAIL" : "PASS");
    return failures != 0;
}
