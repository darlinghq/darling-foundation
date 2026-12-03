// NSRelativeDateTimeFormatter.
#import <Foundation/Foundation.h>
static int fails, checks;
#define CK(c, ...) do { checks++; if (!(c)) { fails++; printf("FAIL line %d: ", __LINE__); printf(__VA_ARGS__); printf("\n"); } } while (0)
#define S(x) ([(x) UTF8String])
static void test_units_styles(NSRelativeDateTimeFormatter *f)
{
    f.dateTimeStyle = NSRelativeDateTimeFormatterStyleNumeric;
    f.unitsStyle = NSRelativeDateTimeFormatterUnitsStyleFull;
    NSString *full = [f localizedStringFromTimeInterval:-60 * 86400];
    CK([full isEqual:@"2 months ago"], "full style: %s", S(full));
    f.unitsStyle = NSRelativeDateTimeFormatterUnitsStyleShort;
    NSString *sh = [f localizedStringFromTimeInterval:-60 * 86400];
    CK([sh rangeOfString:@"mo"].location != NSNotFound && [sh hasSuffix:@"ago"], "short style: %s", S(sh));
    f.unitsStyle = NSRelativeDateTimeFormatterUnitsStyleAbbreviated;
    NSString *abbr = [f localizedStringFromTimeInterval:-60 * 86400];
    CK([abbr length] > 0 && [abbr rangeOfString:@"2"].location != NSNotFound, "abbreviated style: %s", S(abbr));
    f.unitsStyle = NSRelativeDateTimeFormatterUnitsStyleSpellOut;
    NSString *sp = [f localizedStringFromTimeInterval:-2 * 30 * 86400];
    CK([sp isEqual:@"two months ago"], "test_spell_out: %s", S(sp));
    f.unitsStyle = NSRelativeDateTimeFormatterUnitsStyleFull;
}

int main(void)
{
    setvbuf(stdout, NULL, _IONBF, 0);
    @autoreleasepool {
        NSRelativeDateTimeFormatter *f = [[NSRelativeDateTimeFormatter alloc] init];
        f.locale = [NSLocale localeWithLocaleIdentifier:@"en_US"];
        NSString *s;
        s = [f localizedStringFromTimeInterval:-2 * 86400];
        CK([s isEqual:@"2 days ago"], "numeric days ago: %s", S(s));
        s = [f localizedStringFromTimeInterval:3600 * 3];
        CK([s isEqual:@"in 3 hours"], "future hours: %s", S(s));
        s = [f localizedStringFromTimeInterval:-14 * 86400];
        CK([s isEqual:@"2 weeks ago"], "weeks: %s", S(s));
        s = [f localizedStringFromTimeInterval:-90];
        CK([s isEqual:@"1 minute ago"], "minutes: %s", S(s));
        s = [f localizedStringFromTimeInterval:-86400];
        CK([s isEqual:@"1 day ago"], "numeric style does not say yesterday: %s", S(s));
        f.dateTimeStyle = NSRelativeDateTimeFormatterStyleNamed;
        s = [f localizedStringFromTimeInterval:-86400];
        CK([s isEqual:@"yesterday"], "named yesterday: %s", S(s));
        s = [f localizedStringFromTimeInterval:7 * 86400];
        CK([s isEqual:@"next week"], "named next week: %s", S(s));
        s = [f localizedStringFromTimeInterval:-5 * 86400];
        CK([s isEqual:@"5 days ago"], "named style falls back to numeric: %s", S(s));
        test_units_styles(f);

        NSDateComponents *c = [[NSDateComponents alloc] init];
        c.day = -3;
        s = [f localizedStringFromDateComponents:c];
        CK([s isEqual:@"3 days ago"], "components: %s", S(s));
        c.month = 2; c.day = 5;
        s = [f localizedStringFromDateComponents:c];
        CK([s isEqual:@"in 2 months"], "test_components_largest_unit: %s", S(s));

        NSCalendar *cal = [NSCalendar calendarWithIdentifier:NSCalendarIdentifierGregorian];
        cal.timeZone = [NSTimeZone timeZoneForSecondsFromGMT:0];
        f.calendar = cal;
        NSDate *ref = [NSDate dateWithTimeIntervalSince1970:1700000000];
        s = [f localizedStringForDate:[ref dateByAddingTimeInterval:-3 * 3600] relativeToDate:ref];
        CK([s isEqual:@"3 hours ago"], "date relative to date: %s", S(s));
        s = [f localizedStringForDate:ref relativeToDate:ref];
        CK([s isEqual:@"in 0 seconds"], "same date: %s", S(s));
        f.dateTimeStyle = NSRelativeDateTimeFormatterStyleNamed;
        s = [f localizedStringForDate:ref relativeToDate:ref];
        CK([s isEqual:@"now"], "named same date: %s", S(s));

        CK([f stringForObjectValue:[NSDate dateWithTimeIntervalSinceNow:-120]] != nil && [f stringForObjectValue:@(-120)] == nil && [f stringForObjectValue:@"x"] == nil, "stringForObjectValue");
        f.locale = [NSLocale localeWithLocaleIdentifier:@"fr_FR"];
        f.dateTimeStyle = NSRelativeDateTimeFormatterStyleNumeric;
        s = [f localizedStringFromTimeInterval:-2 * 86400];
        CK([s isEqual:@"il y a 2 jours"], "french: %s", S(s));

        NSRelativeDateTimeFormatter *cp = [f copy];
        CK(cp.dateTimeStyle == f.dateTimeStyle && [cp.locale isEqual:f.locale], "copy");
        NSData *d = [NSKeyedArchiver archivedDataWithRootObject:f];
        NSRelativeDateTimeFormatter *r = [NSKeyedUnarchiver unarchiveObjectWithData:d];
        CK(r && [[r localizedStringFromTimeInterval:-2 * 86400] isEqual:@"il y a 2 jours"], "archive round trip");
        cal.locale = [NSLocale localeWithLocaleIdentifier:@"de_DE"];
        f.calendar = cal;
        f.locale = nil;
        CK([f.locale isEqual:cal.locale], "null_resettable locale defaults to calendar locale");
    }
    printf("%s: %d checks, %d failures\n", fails ? "FAIL" : "PASS", checks, fails);
    return fails != 0;
}
