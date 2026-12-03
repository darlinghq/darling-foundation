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
        // Out-of-range values roll over, as on macOS; text after the format is ignored.
        NSString *std = @"%Y-%m-%d %H:%M:%S %z";
        CK([[NSCalendarDate dateWithString:@"2023-02-31 00:00:00 +0000" calendarFormat:std] timeIntervalSince1970] == 1677801600.0, "Feb 31 rolls to Mar 3");
        CK([[NSCalendarDate dateWithString:@"2024-02-28 25:00:00 +0000" calendarFormat:std] timeIntervalSince1970] == 1709168400.0, "hour 25 rolls into the next day");
        CK([[NSCalendarDate dateWithString:@"2024-02-28 12:60:00 +0000" calendarFormat:std] timeIntervalSince1970] == 1709125200.0, "minute 60 rolls into the hour");
        CK([[NSCalendarDate dateWithString:@"2024-13-01 00:00:00 +0000" calendarFormat:std] timeIntervalSince1970] == 1735689600.0, "month 13 rolls into the next year");
        CK([[NSCalendarDate dateWithString:@"2024-02-00 00:00:00 +0000" calendarFormat:std] timeIntervalSince1970] == 1706745600.0, "day 0 reads as day 1");
        CK([NSCalendarDate dateWithString:@"2024-02-28 12:00:00 +0000 trailing" calendarFormat:std] != nil, "trailing text is ignored");
        CK([NSCalendarDate dateWithString:@"2024-02-28" calendarFormat:std] == nil, "a string shorter than the format fails");
        NSCalendarDate *shortZone = [NSCalendarDate dateWithString:@"2024-02-28 12:00:00 +12" calendarFormat:std];
        CK([[shortZone timeZone] secondsFromGMTForDate:shortZone] == 12 * 60, "%%z +12 reads as HHMM = 0012");
        NSCalendarDate *badZone = [NSCalendarDate dateWithString:@"2024-02-28 12:00:00 +2500" calendarFormat:std];
        CK(badZone != nil && [[badZone timeZone] secondsFromGMTForDate:badZone] == [ny secondsFromGMTForDate:badZone], "an unrepresentable %%z keeps the default zone");
        NSCalendarDate *pmDate = [NSCalendarDate dateWithString:@"2024-02-28 12:10:00 AM" calendarFormat:@"%Y-%m-%d %I:%M:%S %p"];
        CK([pmDate hourOfDay] == 0 && [pmDate minuteOfHour] == 10, "12 AM is midnight");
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
        CK([NSDate dateWithNaturalLanguageString:@" 2021-03-05 "] != nil, "natural language trimmed ISO date");
        CK([NSDate dateWithNaturalLanguageString:@"gibberish words"] == nil, "natural language failure");
        NSDateFormatter *df = [[NSDateFormatter alloc] initWithDateFormat:@"%Y-%m-%d" allowNaturalLanguage:YES];
        CK([df formatterBehavior] == NSDateFormatterBehavior10_0 && [df allowsNaturalLanguage], "10_0 behavior and allowsNaturalLanguage");
        CK([[df stringFromDate:[NSDate dateWithTimeIntervalSince1970:1709078400.0]] length] == 10, "10_0 stringFromDate formats with the calendar format");
        CK([df generatesCalendarDates] && [[df dateFromString:@"2024-02-28"] isKindOfClass:[NSCalendarDate class]], "10_0 dateFromString generates an NSCalendarDate");
        CK([[df dateFromString:@"2024-02-28"] timeIntervalSince1970] == 1709078400.0, "10_0 dateFromString");
        [df release];
        printf("%s: %d checks, %d failures\n%s\n", "nsdate-strings-completions", checks, fails, fails ? "FAIL" : "PASS");
    }
    return fails != 0;
}
