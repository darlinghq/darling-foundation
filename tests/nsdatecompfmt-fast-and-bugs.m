// Copyright (C) 2026 Darling Team
//
// Guest test: NSDateComponentsFormatter nil-components guard, positional clock
// formatting, multi-unit joining, and copyWithZone:.
#import <Foundation/Foundation.h>
#include <stdio.h>

static int failures;

static void report(const char *name, BOOL ok)
{
    printf("%s: %s\n", ok ? "PASS" : "FAIL", name);
    if (!ok)
        failures++;
}

int main(void)
{
    @autoreleasepool {
        NSDateComponentsFormatter *f = [[NSDateComponentsFormatter alloc] init];
        f.calendar = [[[NSCalendar alloc] initWithCalendarIdentifier:(NSString *)kCFGregorianCalendar] autorelease];
        [f.calendar setTimeZone:[NSTimeZone timeZoneForSecondsFromGMT:0]];
        [f.calendar setLocale:[NSLocale localeWithLocaleIdentifier:@"en_US"]];
        f.referenceDate = [NSDate dateWithTimeIntervalSinceReferenceDate:0];

        report("stringFromDateComponents:nil returns nil", [f stringFromDateComponents:nil] == nil);
        report("positional 5s", [[f stringFromTimeInterval:5] isEqualToString:@"0:05"]);
        report("positional 3903s", [[f stringFromTimeInterval:3903] isEqualToString:@"1:05:03"]);
        f.allowedUnits = NSCalendarUnitDay | NSCalendarUnitHour | NSCalendarUnitMinute | NSCalendarUnitSecond;
        report("positional with days", [[f stringFromTimeInterval:90061] isEqualToString:@"1d 1:01:01"]);
        NSDateComponentsFormatter *c = [f copy];
        report("copy formats alike", [[c stringFromTimeInterval:90061] isEqualToString:@"1d 1:01:01"]);
        [c release];
        [f release];
    }
    printf("%s\n", failures ? "FAIL" : "PASS");
    return failures != 0;
}
