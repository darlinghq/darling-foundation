// NSCalendar convenience, comparison, weekend and matching API.
#import <Foundation/Foundation.h>
static int fails, checks;
#define CK(c, ...) do { checks++; if (!(c)) { fails++; printf("FAIL line %d: ", __LINE__); printf(__VA_ARGS__); printf("\n"); } } while (0)
int main(void)
{
    @autoreleasepool {
        NSCalendar *cal = [NSCalendar calendarWithIdentifier:NSCalendarIdentifierGregorian];
        [cal setTimeZone:[NSTimeZone timeZoneWithName:@"UTC"]];
        [cal setLocale:[[[NSLocale alloc] initWithLocaleIdentifier:@"en_US"] autorelease]];
        NSDate *d = [cal dateWithEra:1 year:2024 month:2 day:28 hour:13 minute:45 second:10 nanosecond:0]; // Wednesday
        // The symbol accessors go through CFDateFormatter, which needs ICU tables; skip them where the platform has none.
        CFDateFormatterRef probe = CFDateFormatterCreate(NULL, (CFLocaleRef)[cal locale], kCFDateFormatterMediumStyle, kCFDateFormatterNoStyle);
        if (probe) {
            CFRelease(probe);
            CK([[cal monthSymbols] count] == 12 && [[cal monthSymbols][0] isEqualToString:@"January"], "monthSymbols");
            CK([[cal shortWeekdaySymbols][0] isEqualToString:@"Sun"], "shortWeekdaySymbols");
            CK([[cal quarterSymbols] count] == 4, "quarterSymbols");
            CK([[cal eraSymbols] count] >= 2, "eraSymbols");
        } else printf("SKIP symbol checks: no ICU date formatter\n");
        NSInteger era, y, m, day, h, mi, s, ns, w, woy, wd;
        [cal getEra:&era year:&y month:&m day:&day fromDate:d];
        CK(era == 1 && y == 2024 && m == 2 && day == 28, "getEra:year:month:day: %ld %ld %ld %ld", (long)era, (long)y, (long)m, (long)day);
        [cal getHour:&h minute:&mi second:&s nanosecond:&ns fromDate:d];
        CK(h == 13 && mi == 45 && s == 10 && ns == 0, "getHour");
        [cal getEra:&era yearForWeekOfYear:&y weekOfYear:&woy weekday:&wd fromDate:d];
        CK(y == 2024 && wd == 4 && woy == 9, "getEra:yearForWeekOfYear %ld %ld %ld", (long)y, (long)woy, (long)wd);
        NSDate *w9 = [cal dateWithEra:1 yearForWeekOfYear:2024 weekOfYear:9 weekday:4 hour:13 minute:45 second:10 nanosecond:0];
        CK([w9 isEqualToDate:d], "dateWithEra:yearForWeekOfYear");
        NSDate *start = [cal startOfDayForDate:d];
        CK([start timeIntervalSinceDate:d] == -(13 * 3600 + 45 * 60 + 10), "startOfDay");
        NSDateComponents *z = [cal componentsInTimeZone:[NSTimeZone timeZoneForSecondsFromGMT:9 * 3600] fromDate:d];
        CK([z hour] == 22 && [z day] == 28 && [[z timeZone] secondsFromGMT] == 9 * 3600, "componentsInTimeZone hour=%ld", (long)[z hour]);
        NSDate *d2 = [d dateByAddingTimeInterval:3600];
        CK([cal compareDate:d toDate:d2 toUnitGranularity:NSCalendarUnitDay] == NSOrderedSame, "same day");
        CK([cal compareDate:d toDate:d2 toUnitGranularity:NSCalendarUnitHour] == NSOrderedAscending, "hour ascending");
        CK([cal compareDate:d2 toDate:d toUnitGranularity:NSCalendarUnitMinute] == NSOrderedDescending, "minute descending");
        CK([cal isDate:d equalToDate:d2 toUnitGranularity:NSCalendarUnitMonth], "equal month");
        CK([cal isDate:d equalToDate:[d dateByAddingTimeInterval:86400 * 40] toUnitGranularity:NSCalendarUnitYear] && ![cal isDate:d equalToDate:[d dateByAddingTimeInterval:86400 * 400] toUnitGranularity:NSCalendarUnitYear], "same year 40 days later, different year 400 days later");
        NSDate *friday = [cal dateWithEra:1 year:2024 month:3 day:1 hour:12 minute:0 second:0 nanosecond:0];
        NSCalendar *ar = [NSCalendar calendarWithIdentifier:NSCalendarIdentifierGregorian];
        [ar setTimeZone:[NSTimeZone timeZoneWithName:@"UTC"]];
        [ar setLocale:[[[NSLocale alloc] initWithLocaleIdentifier:@"ar_SA"] autorelease]];
        CK([ar isDateInWeekend:friday], "Friday is weekend in SA");
        CK(![ar isDateInWeekend:[ar dateByAddingUnit:NSCalendarUnitDay value:2 toDate:friday options:0]], "Sunday is not weekend in SA");
        for (NSString *ident in @[@"dv_MV", @"ar_MR", @"ar_PS", @"ar_DZ"])
        {
            [ar setLocale:[[[NSLocale alloc] initWithLocaleIdentifier:ident] autorelease]];
            CK(![ar isDateInWeekend:friday], "Friday is not weekend in %s (default Saturday and Sunday)", [ident UTF8String]);
        }
        [ar setLocale:[[[NSLocale alloc] initWithLocaleIdentifier:@"bn_BD"] autorelease]];
        CK([ar isDateInWeekend:friday], "Friday is weekend in BD");
        [ar setLocale:[[[NSLocale alloc] initWithLocaleIdentifier:@"hi_IN"] autorelease]];
        CK([ar isDateInWeekend:[ar dateByAddingUnit:NSCalendarUnitDay value:2 toDate:friday options:0]] && ![ar isDateInWeekend:[ar dateByAddingUnit:NSCalendarUnitDay value:1 toDate:friday options:0]], "Sunday only in IN");
        [ar setLocale:[[[NSLocale alloc] initWithLocaleIdentifier:@"ar"] autorelease]];
        CK([ar isDateInWeekend:friday], "a locale without region uses the region its likely subtags imply (EG for ar)");
        [ar setLocale:[[[NSLocale alloc] initWithLocaleIdentifier:@"en"] autorelease]];
        CK(![ar isDateInWeekend:friday], "en implies a Saturday and Sunday weekend");
        CK([cal isDate:d inSameDayAsDate:d2], "inSameDay");
        CK([cal isDateInToday:[NSDate date]] && ![cal isDateInToday:[NSDate dateWithTimeIntervalSinceNow:-3 * 86400]] && [cal isDateInTomorrow:[NSDate dateWithTimeIntervalSinceNow:86400]] && [cal isDateInYesterday:[NSDate dateWithTimeIntervalSinceNow:-86400]], "isDateInToday, Tomorrow, Yesterday");
        NSDate *sat = [cal dateWithEra:1 year:2024 month:3 day:2 hour:12 minute:0 second:0 nanosecond:0];
        CK([cal isDateInWeekend:sat] && ![cal isDateInWeekend:d], "isDateInWeekend");
        NSDate *ws = nil; NSTimeInterval wi = 0;
        CK([cal rangeOfWeekendStartDate:&ws interval:&wi containingDate:sat] && wi == 2 * 86400 && [cal component:NSCalendarUnitDay fromDate:ws] == 2, "rangeOfWeekend");
        CK(![cal rangeOfWeekendStartDate:&ws interval:&wi containingDate:d], "weekday has no weekend");
        CK([cal nextWeekendStartDate:&ws interval:&wi options:0 afterDate:d] && [cal component:NSCalendarUnitDay fromDate:ws] == 2 && [cal component:NSCalendarUnitMonth fromDate:ws] == 3, "nextWeekend");
        CK([cal nextWeekendStartDate:&ws interval:&wi options:NSCalendarSearchBackwards afterDate:d] && [cal component:NSCalendarUnitDay fromDate:ws] == 24, "previous weekend day %ld", (long)[cal component:NSCalendarUnitDay fromDate:ws]);
        NSDateComponents *a = [[NSDateComponents alloc] init]; [a setYear:2024]; [a setMonth:1];
        NSDateComponents *b = [[NSDateComponents alloc] init]; [b setYear:2024]; [b setMonth:3]; [b setDay:15];
        NSDateComponents *diff = [cal components:(NSCalendarUnitMonth | NSCalendarUnitDay) fromDateComponents:a toDateComponents:b options:0];
        CK([diff month] == 2 && [diff day] == 14, "components fromDateComponents %ld %ld", (long)[diff month], (long)[diff day]);
        CK([cal compareDate:d toDate:d toUnitGranularity:(NSCalendarUnit)(1 << 27)] == NSOrderedSame, "an unsupported unit compares as equal");
        printf("nscalendar-convenience: %d checks, %d failures\n%s\n", checks, fails, fails ? "FAIL" : "PASS");
    }
    return fails != 0;
}
