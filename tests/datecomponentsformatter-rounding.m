// maximumUnitCount rounds: the next allowed unit rounds the last shown one up, zero units take no place, and
// dropped units are not shown as zeros. The expected texts are the results of macOS 26 for these inputs.
#import <Foundation/Foundation.h>
#include <stdio.h>

static int failures;
static NSCalendar *calendar;

enum
{
    HMS = NSCalendarUnitHour | NSCalendarUnitMinute | NSCalendarUnitSecond,
    DHMS = NSCalendarUnitDay | HMS,
    WDH = NSCalendarUnitWeekOfMonth | NSCalendarUnitDay | NSCalendarUnitHour,
    YMD = NSCalendarUnitYear | NSCalendarUnitMonth | NSCalendarUnitDay,
};

static NSDateComponentsFormatter *formatter(NSUInteger units, NSInteger count)
{
    NSDateComponentsFormatter *f = [[[NSDateComponentsFormatter alloc] init] autorelease];
    f.calendar = calendar;
    f.referenceDate = [NSDate dateWithTimeIntervalSinceReferenceDate:0]; // 1 January 2001
    f.unitsStyle = NSDateComponentsFormatterUnitsStyleAbbreviated;
    f.allowedUnits = units;
    f.maximumUnitCount = count;
    return f;
}

static void expectText(const char *what, NSDateComponentsFormatter *f, NSTimeInterval interval, NSString *expected)
{
    NSString *text = [f stringFromTimeInterval:interval];
    if (![text isEqualToString:expected])
    {
        printf("FAIL: %s: expected %s, got a different text of %lu characters\n", what, [expected UTF8String],
               (unsigned long)[text length]);
        failures++;
    }
}

int main(void)
{
    @autoreleasepool
    {
        // The CF identifier, as in datecomponentsformatter.m.
        calendar = [[NSCalendar alloc] initWithCalendarIdentifier:(NSString *)kCFGregorianCalendar];
        [calendar setTimeZone:[NSTimeZone timeZoneForSecondsFromGMT:0]];
        [calendar setLocale:[NSLocale localeWithLocaleIdentifier:@"en_US"]];
        const double minute = 60, hour = 3600, day = 86400;

        expectText("under half", formatter(HMS, 1), 3 * hour + 29 * minute + 59, @"3h");
        expectText("half", formatter(HMS, 1), 2 * hour + 30 * minute, @"3h");
        expectText("half of a minute", formatter(HMS, 2), hour + 10 * minute + 30, @"1h 11m");
        expectText("negative", formatter(HMS, 1), -(3 * hour + 40 * minute), @"-4h");
        expectText("minutes carry", formatter(HMS, 2), hour + 59 * minute + 40, @"2h");
        expectText("minutes carry into a new unit", formatter(HMS, 1), 59 * minute + 40, @"1h");
        expectText("minutes and hours carry", formatter(DHMS, 2), day - 20, @"1d");
        expectText("no unit to carry into", formatter(HMS, 2), day - 20, @"24h");
        expectText("days do not carry", formatter(WDH, 1), 6 * day + 13 * hour, @"7d");
        expectText("a zero unit takes no place", formatter(HMS, 2), hour + 50, @"1h 50s");
        expectText("a zero unit does not round", formatter(HMS, 1), hour + 50, @"1h");
        expectText("30 minutes round a day without hours", formatter(NSCalendarUnitDay | NSCalendarUnitMinute, 1), day + 30 * minute, @"2d");
        expectText("29 minutes do not", formatter(NSCalendarUnitDay | NSCalendarUnitMinute, 1), day + 29 * minute, @"1d");
        expectText("minutes without hours do not carry", formatter(NSCalendarUnitMinute | NSCalendarUnitSecond, 1), 59 * minute + 40, @"60m");
        expectText("182 days of a year", formatter(NSCalendarUnitYear | NSCalendarUnitDay, 1), (365 + 182) * day, @"1y");
        expectText("183 days of a year", formatter(NSCalendarUnitYear | NSCalendarUnitDay, 1), (365 + 183) * day, @"2y");
        expectText("12 hours round", formatter(DHMS, 1), day + 12 * hour, @"2d");
        expectText("weeks do not round a year", formatter(NSCalendarUnitYear | NSCalendarUnitWeekOfMonth, 1), (365 + 21) * day, @"1y");
        expectText("two weeks of a month", formatter(NSCalendarUnitMonth | NSCalendarUnitWeekOfMonth, 1), (31 + 14) * day, @"1mo");
        expectText("three weeks of a month", formatter(NSCalendarUnitMonth | NSCalendarUnitWeekOfMonth, 1), (31 + 21) * day, @"2mo");
        expectText("three days of a week", formatter(WDH, 1), 10 * day + 13 * hour, @"1w");
        expectText("four days of a week", formatter(WDH, 1), 11 * day, @"2w");
        expectText("half of February", formatter(YMD, 1), (31 + 14) * day, @"1mo");
        expectText("more than half of February", formatter(YMD, 1), (31 + 15) * day, @"2mo");
        expectText("half of April", formatter(YMD, 1), (90 + 15) * day, @"3mo");
        expectText("half a year", formatter(YMD, 1), (365 + 181) * day, @"1y");
        expectText("seven months", formatter(YMD, 1), (365 + 212) * day, @"2y");
        expectText("months do not carry", formatter(YMD, 1), 354 * day, @"12mo");
        expectText("smaller units that are not allowed", formatter(NSCalendarUnitMinute, 1), 2 * minute + 40, @"2m");
        expectText("no limit", formatter(HMS, 0), 59.6, @"59s");

        NSDateComponentsFormatter *f = formatter(HMS, 1);
        f.zeroFormattingBehavior = NSDateComponentsFormatterZeroFormattingBehaviorNone;
        expectText("dropped units are no zeros", f, 5 * minute + 40, @"0h 6m");
        expectText("zeros stay if nothing is dropped", f, 2 * hour, @"2h 0m 0s");
        f = formatter(HMS, 2);
        f.zeroFormattingBehavior = NSDateComponentsFormatterZeroFormattingBehaviorNone;
        expectText("a unit that carries is no zero", f, hour + 59 * minute + 40, @"2h");
        f = formatter(HMS, 2);
        f.unitsStyle = NSDateComponentsFormatterUnitsStylePositional;
        expectText("positional", f, hour + 10 * minute + 40, @"1:11");
        expectText("positional, nothing dropped", f, hour + 10 * minute, @"1:10:00");

        expectText("positional, carries", f, hour + 59 * minute + 40, @"2");
        f.maximumUnitCount = 1;
        expectText("positional, one unit", f, 5 * minute + 40, @"6");
        expectText("positional, seconds only", f, 5, @"5");
        f.zeroFormattingBehavior = NSDateComponentsFormatterZeroFormattingBehaviorPad;
        expectText("positional, one padded unit", f, 3 * hour + 40 * minute, @"04");
        f = formatter(NSCalendarUnitHour, 0);
        f.unitsStyle = NSDateComponentsFormatterUnitsStylePositional;
        expectText("positional, only hours allowed", f, 90 * minute, @"1");

        f = formatter(HMS, 1);
        f.collapsesLargestUnit = YES;
        expectText("rounds instead of collapsing", f, hour + 40 * minute, @"2h");
        expectText("collapses", f, hour + 5 * minute + 20, @"65m");
        f = formatter(DHMS, 2);
        f.collapsesLargestUnit = YES;
        expectText("collapses and rounds", f, day + hour + 5 * minute + 40, @"25h 6m");
    }
    printf("%s\n", failures ? "FAILED" : "PASS");
    return failures != 0;
}
