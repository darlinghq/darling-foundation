// Copyright (C) 2026 Darling Team
//
// Guest test: NSDateFormatter lazy regeneration, copy mutability,
// veryShortWeekdaySymbols, nil/NULL guards, behavior and mutable input isolation.
#import <Foundation/Foundation.h>
#include <stdio.h>

static int checks, fails;
#define CK(cond, ...) do { \
    checks++; \
    if (!(cond)) { \
        fails++; \
        printf("FAIL line %d: ", __LINE__); \
        printf(__VA_ARGS__); \
        printf("\n"); \
    } \
} while (0)

@interface DarlingTestDateFormatterSubclass : NSDateFormatter
@end
@implementation DarlingTestDateFormatterSubclass
@end

int main(void)
{
    setvbuf(stdout, NULL, _IONBF, 0);
    @autoreleasepool {
        NSDate *date = [NSDate dateWithTimeIntervalSince1970:1709078400.0]; // 2024-02-28 00:00:00 UTC
        NSTimeZone *utc = [NSTimeZone timeZoneWithName:@"UTC"];
        NSLocale *enUS = [[[NSLocale alloc] initWithLocaleIdentifier:@"en_US_POSIX"] autorelease];

        // 1. Copy is mutable, independent, and preserves subclass.
        DarlingTestDateFormatterSubclass *orig = [[DarlingTestDateFormatterSubclass alloc] init];
        orig.locale = enUS;
        orig.timeZone = utc;
        orig.dateFormat = @"yyyy-MM-dd";
        orig.dateStyle = NSDateFormatterNoStyle;
        CK([[orig stringFromDate:date] isEqualToString:@"2024-02-28"], "orig format");

        DarlingTestDateFormatterSubclass *copy = [orig copy];
        CK(copy != nil && [copy isKindOfClass:[DarlingTestDateFormatterSubclass class]], "copy preserves subclass");
        copy.dateFormat = @"yyyy/MM/dd";
        copy.dateStyle = NSDateFormatterShortStyle;
        copy.timeZone = [NSTimeZone timeZoneForSecondsFromGMT:3600];
        copy.formattingContext = NSFormattingContextStandalone;
        CK([[orig dateFormat] isEqualToString:@"yyyy-MM-dd"], "orig dateFormat unchanged after mutating copy");
        CK([orig dateStyle] == NSDateFormatterNoStyle, "orig dateStyle unchanged");
        CK([[orig timeZone] isEqual:utc], "orig timeZone unchanged");
        CK([orig formattingContext] == NSFormattingContextUnknown, "orig context unchanged");
        CK([[copy dateFormat] isEqualToString:@"yyyy/MM/dd"], "copy dateFormat updated");
        CK([copy dateStyle] == NSDateFormatterShortStyle, "copy dateStyle updated");
        CK([copy formattingContext] == NSFormattingContextStandalone, "copy context updated");
        [copy release];
        [orig release];

        // 2. veryShortWeekdaySymbols survives regeneration and does not touch standalone month symbols.
        NSDateFormatter *symFmt = [[NSDateFormatter alloc] init];
        symFmt.locale = enUS;
        NSArray *customWeekdays = [NSArray arrayWithObjects:@"S0", @"M1", @"T2", @"W3", @"T4", @"F5", @"S6", nil];
        NSArray *customStandaloneMonths = [NSArray arrayWithObjects:@"M01", @"M02", @"M03", @"M04", @"M05", @"M06", @"M07", @"M08", @"M09", @"M10", @"M11", @"M12", nil];
        symFmt.veryShortStandaloneMonthSymbols = customStandaloneMonths;
        symFmt.veryShortWeekdaySymbols = customWeekdays;
        symFmt.dateStyle = NSDateFormatterShortStyle;
        CK([[symFmt veryShortWeekdaySymbols] isEqualToArray:customWeekdays], "veryShortWeekdaySymbols survives regen");
        CK([[symFmt veryShortStandaloneMonthSymbols] isEqualToArray:customStandaloneMonths], "veryShortStandaloneMonthSymbols unaffected");
        [symFmt release];

        // 3. nil arguments and out-of-bounds range.
        NSDateFormatter *nilFmt = [[NSDateFormatter alloc] init];
        nilFmt.locale = enUS;
        nilFmt.timeZone = utc;
        nilFmt.dateFormat = @"yyyy-MM-dd";
        CK([nilFmt stringFromDate:nil] == nil, "stringFromDate:nil");
        CK([nilFmt dateFromString:nil] == nil, "dateFromString:nil");
        CK([NSDateFormatter localizedStringFromDate:nil dateStyle:NSDateFormatterShortStyle timeStyle:NSDateFormatterShortStyle] == nil, "localizedStringFromDate:nil");
        CK([NSDateFormatter dateFormatFromTemplate:nil options:0 locale:enUS] == nil, "dateFormatFromTemplate:nil");

        NSError *err = nil;
        id parsed = nil;
        CK(![nilFmt getObjectValue:&parsed forString:nil range:NULL error:&err] && err != nil, "getObjectValue:nil");

        NSString *errDesc = nil;
        CK(![nilFmt getObjectValue:&parsed forString:nil errorDescription:&errDesc] && errDesc != nil, "getObjectValue:errorDescription:nil");

        NSRange oob = NSMakeRange(10, 5);
        err = nil;
        CK(![nilFmt getObjectValue:&parsed forString:@"2024" range:&oob error:&err] && err != nil, "getObjectValue OOB range");

        NSRange ovf = NSMakeRange(2, NSUIntegerMax);
        err = nil;
        CK(![nilFmt getObjectValue:&parsed forString:@"2024" range:&ovf error:&err] && err != nil, "getObjectValue overflow range");

        // 4. Setting previously-set properties to nil after materialization does not crash and reverts.
        NSArray *customMonths = [NSArray arrayWithObjects:@"J1", @"F2", @"M3", @"A4", @"M5", @"J6", @"J7", @"A8", @"S9", @"O10", @"N11", @"D12", nil];
        nilFmt.dateStyle = NSDateFormatterShortStyle;
        nilFmt.defaultDate = date;
        nilFmt.twoDigitStartDate = date;
        nilFmt.AMSymbol = @"CUSTOMAM";
        nilFmt.monthSymbols = customMonths;
        nilFmt.calendar = [NSCalendar calendarWithIdentifier:NSCalendarIdentifierGregorian];
        CK([nilFmt stringFromDate:date] != nil, "materialize formatter");
        nilFmt.timeZone = nil;
        nilFmt.defaultDate = nil;
        nilFmt.twoDigitStartDate = nil;
        nilFmt.AMSymbol = nil;
        nilFmt.monthSymbols = nil;
        nilFmt.calendar = nil;
        nilFmt.dateFormat = nil;
        nilFmt.locale = nil;
        NSString *afterReset = [nilFmt stringFromDate:date];
        CK(afterReset != nil && [afterReset length] > 0, "still formats after nil resets");
        CK([nilFmt dateFormat] != nil && [[nilFmt dateFormat] length] > 0, "dateFormat regenerated from style after nil reset");
        CK([nilFmt defaultDate] == nil, "defaultDate cleared to nil");
        CK(![[nilFmt AMSymbol] isEqualToString:@"CUSTOMAM"], "AMSymbol reverted from custom value");
        [nilFmt release];

        // 5. defaultFormatterBehavior respected by init; localizedStringFromDate stays 10_4.
        NSDateFormatterBehavior prev = [NSDateFormatter defaultFormatterBehavior];
        NSString *expected104 = [NSDateFormatter localizedStringFromDate:date dateStyle:NSDateFormatterShortStyle timeStyle:NSDateFormatterShortStyle];
        [NSDateFormatter setDefaultFormatterBehavior:NSDateFormatterBehavior10_0];
        NSDateFormatter *b10 = [[NSDateFormatter alloc] init];
        CK([b10 formatterBehavior] == NSDateFormatterBehavior10_0, "init respects defaultFormatterBehavior");
        NSString *locStr = [NSDateFormatter localizedStringFromDate:date dateStyle:NSDateFormatterShortStyle timeStyle:NSDateFormatterShortStyle];
        CK(locStr != nil && [locStr isEqualToString:expected104], "localizedStringFromDate uses 10_4 even when default is 10_0");
        [b10 release];
        [NSDateFormatter setDefaultFormatterBehavior:prev];

        // 6. Mutable input isolation.
        NSDateFormatter *mutFmt = [[NSDateFormatter alloc] init];
        mutFmt.locale = enUS;
        NSMutableString *fmtStr = [NSMutableString stringWithString:@"yyyy-MM-dd"];
        mutFmt.dateFormat = fmtStr;
        [fmtStr setString:@"HH:mm"];
        CK([[mutFmt dateFormat] isEqualToString:@"yyyy-MM-dd"], "dateFormat copied");

        NSMutableString *amStr = [NSMutableString stringWithString:@"ANTE"];
        mutFmt.AMSymbol = amStr;
        [amStr setString:@"MUTATED"];
        CK([[mutFmt AMSymbol] isEqualToString:@"ANTE"], "AMSymbol copied");

        NSMutableArray *months = [NSMutableArray arrayWithObjects:@"J1", @"F2", @"M3", @"A4", @"M5", @"J6", @"J7", @"A8", @"S9", @"O10", @"N11", @"D12", nil];
        mutFmt.monthSymbols = months;
        [months replaceObjectAtIndex:0 withObject:@"BAD"];
        CK([[[mutFmt monthSymbols] objectAtIndex:0] isEqualToString:@"J1"], "monthSymbols copied");
        [mutFmt release];

        // 7. doesRelativeDateFormatting + explicit dateFormat keeps custom format across materialization and live resets.
        NSDateFormatter *relFmt = [[NSDateFormatter alloc] init];
        relFmt.locale = enUS;
        relFmt.timeZone = utc;
        relFmt.dateStyle = NSDateFormatterShortStyle;
        relFmt.dateFormat = @"yyyy-MM-dd";
        relFmt.doesRelativeDateFormatting = YES;
        CK([[relFmt stringFromDate:date] isEqualToString:@"2024-02-28"], "custom dateFormat survives doesRelativeDateFormatting");
        relFmt.timeZone = [NSTimeZone timeZoneForSecondsFromGMT:3600];
        CK([[relFmt stringFromDate:date] isEqualToString:@"2024-02-28"], "custom dateFormat survives live timeZone change with relative formatting");
        [relFmt release];

        NSDateFormatter *relFmt2 = [[NSDateFormatter alloc] init];
        relFmt2.locale = enUS;
        relFmt2.timeZone = utc;
        relFmt2.dateStyle = NSDateFormatterShortStyle;
        relFmt2.dateFormat = @"yyyy-MM-dd";
        CK([[relFmt2 stringFromDate:date] isEqualToString:@"2024-02-28"], "materialize before doesRelativeDateFormatting");
        relFmt2.doesRelativeDateFormatting = YES;
        CK([[relFmt2 stringFromDate:date] isEqualToString:@"2024-02-28"], "custom dateFormat survives live doesRelativeDateFormatting toggle");
        [relFmt2 release];

        printf("nsdateformatter-lazy-and-bugs: %d checks, %d failures\n%s\n", checks, fails, fails ? "FAIL" : "PASS");
    }
    return fails != 0;
}
