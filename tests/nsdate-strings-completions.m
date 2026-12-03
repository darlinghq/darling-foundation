// Copyright (C) 2026 Darling Team
//
// Guest test: NSDate, NSCalendarDate and NSDateFormatter string methods.
#import <Foundation/Foundation.h>
#import <Foundation/NSCalendarDate.h>
static int fails, checks;
#define CK(c, ...) do { checks++; if (!(c)) { fails++; printf("FAIL line %d: ", __LINE__); printf(__VA_ARGS__); printf("\n"); } } while (0)

int main(void)
{
    setvbuf(stdout, NULL, _IONBF, 0);
    @autoreleasepool {
        NSTimeZone *utc = [NSTimeZone timeZoneWithName:@"UTC"];
        NSTimeZone *ny = [NSTimeZone timeZoneWithName:@"America/New_York"];
        [NSTimeZone setDefaultTimeZone:ny];
        // NSDate and NSCalendarDate with non-UTC default TZ
        NSDate *d = [NSDate dateWithString:@"2024-02-28 13:45:10 +0100"];
        CK([d timeIntervalSince1970] == 1709124310.0, "dateWithString %f", [d timeIntervalSince1970]);
        NSCalendarDate *withOffset = [NSCalendarDate dateWithString:@"2024-02-28 13:45:10 +0100" calendarFormat:@"%Y-%m-%d %H:%M:%S %z"];
        CK([[withOffset timeZone] secondsFromGMTForDate:withOffset] == 3600, "parsed %%z preserved under non-UTC default TZ");
        NSCalendarDate *withZoneName = [NSCalendarDate dateWithString:@"2024-02-28 13:45:10 America/New_York" calendarFormat:@"%Y-%m-%d %H:%M:%S %Z"];
        CK(withZoneName && [[[withZoneName timeZone] name] isEqualToString:@"America/New_York"], "parsed %%Z IANA name");
        CK([[[NSDate alloc] initWithString:@"garbage"] autorelease] == nil, "initWithString rejects garbage");
        CK([NSCalendarDate dateWithString:@"2023-02-31 00:00:00 +0000" calendarFormat:@"%Y-%m-%d %H:%M:%S %z"] == nil, "rejects Feb 31");
        CK([NSCalendarDate dateWithString:@"2024-02-28 25:00:00 +0000" calendarFormat:@"%Y-%m-%d %H:%M:%S %z"] == nil, "rejects hour 25");
        CK([NSCalendarDate dateWithString:@"2024-02-28 12:60:00 +0000" calendarFormat:@"%Y-%m-%d %H:%M:%S %z"] == nil, "rejects minute 60");
        CK([NSCalendarDate dateWithString:@"2024-02-28 12:00:00 +12" calendarFormat:@"%Y-%m-%d %H:%M:%S %z"] == nil, "rejects short %%z");
        CK([NSCalendarDate dateWithString:@"2024-02-28 12:00:00 +2500" calendarFormat:@"%Y-%m-%d %H:%M:%S %z"] == nil, "rejects out-of-range %%z");
        [NSTimeZone setDefaultTimeZone:utc];
        NSCalendarDate *cd = [[NSCalendarDate alloc] initWithString:@"28/02/2024 13:45" calendarFormat:@"%d/%m/%Y %H:%M"];
        CK([cd dayOfMonth] == 28 && [cd monthOfYear] == 2 && [cd yearOfCommonEra] == 2024 && [cd hourOfDay] == 13 && [cd minuteOfHour] == 45, "NSCalendarDate initWithString:calendarFormat:");
        CK([[NSCalendarDate dateWithString:@"Mar 5, 2021 07:08 PM" calendarFormat:@"%b %d, %Y %I:%M %p"] hourOfDay] == 19, "month name and PM");
        NSCalendarDate *later = [NSCalendarDate dateWithString:@"2025-04-30 15:46:12 +0000"];
        NSInteger y, mo, dd, hh, mi, ss;
        [later years:&y months:&mo days:&dd hours:&hh minutes:&mi seconds:&ss sinceDate:cd];
        CK(y == 1 && mo == 2 && dd == 2 && hh == 2 && mi == 1 && ss == 12, "years:months:... %ld %ld %ld %ld %ld %ld", (long)y, (long)mo, (long)dd, (long)hh, (long)mi, (long)ss);
        NSInteger totalMonths = 0;
        [later years:NULL months:&totalMonths days:&dd hours:&hh minutes:&mi seconds:&ss sinceDate:cd];
        CK(totalMonths == 14 && dd == 2, "years:NULL months:&totalMonths = %ld", (long)totalMonths);
        [cd release];
        NSCalendarDate *viaDate = [d dateWithCalendarFormat:@"%Y" timeZone:utc];
        CK([viaDate isKindOfClass:[NSCalendarDate class]] && [viaDate yearOfCommonEra] == 2024 && [[viaDate calendarFormat] isEqualToString:@"%Y"], "dateWithCalendarFormat:timeZone:");
        CK([[d descriptionWithCalendarFormat:nil timeZone:utc locale:nil] isEqualToString:@"2024-02-28 12:45:10 +0000"], "descriptionWithCalendarFormat:nil");
        NSDate *tomorrow = [NSDate dateWithNaturalLanguageString:@"tomorrow"];
        CK(tomorrow && [tomorrow timeIntervalSinceNow] > 0 && [tomorrow timeIntervalSinceNow] <= 86400 + 1, "natural language tomorrow");
        CK([[NSCalendarDate dateWithNaturalLanguageString:@" today "] isKindOfClass:[NSCalendarDate class]], "NSCalendarDate natural language returns NSCalendarDate");
        CK([[NSDate dateWithNaturalLanguageString:@" 2021-03-05 "] timeIntervalSince1970] == 1614902400.0, "natural language trimmed ISO date");
        CK([NSDate dateWithNaturalLanguageString:@"gibberish words"] == nil, "natural language failure");
        NSDateFormatter *df = [[NSDateFormatter alloc] initWithDateFormat:@"%Y-%m-%d" allowNaturalLanguage:YES];
        CK([df formatterBehavior] == NSDateFormatterBehavior10_0 && [df allowsNaturalLanguage], "10_0 behavior and allowsNaturalLanguage");
        CK([[df stringFromDate:[NSDate dateWithTimeIntervalSince1970:1709078400.0]] isEqualToString:@"2024-02-28"], "10_0 stringFromDate");
        CK([[df dateFromString:@"2024-02-28"] timeIntervalSince1970] == 1709078400.0, "10_0 dateFromString");
        [df release];
        printf("%s: %d checks, %d failures\n%s\n", "nsdate-strings-completions", checks, fails, fails ? "FAIL" : "PASS");
    }
    return fails != 0;
}
