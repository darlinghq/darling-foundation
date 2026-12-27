/*
 * Copyright (C) 2026 Lubos Dolezel
 *
 * NSDateIntervalFormatter writes what the ends of an interval share only once,
 * in the configured style or template, locale and time zone. The expected
 * strings are what macOS 10.14.4 and 26.7.3 return.
 */
#import <Foundation/Foundation.h>
#include <stdio.h>

static int failures;

// The spaces around the dash and before AM differ between ICU versions.
static NSString *plain(NSString *s)
{
	s = [s stringByReplacingOccurrencesOfString:@"\u2009" withString:@" "];
	return [s stringByReplacingOccurrencesOfString:@"\u202F" withString:@" "];
}
#define CHECK(cond) do { if (!(cond)) { printf("FAIL line %d: %s\n", __LINE__, #cond); failures++; } } while (0)

int main(void)
{
	@autoreleasepool {
		NSDateIntervalFormatter *f = [[NSDateIntervalFormatter alloc] init];
		CHECK(f.dateStyle == NSDateIntervalFormatterShortStyle && f.timeStyle == NSDateIntervalFormatterShortStyle);
		f.locale = [NSLocale localeWithLocaleIdentifier:@"en_US"];
		f.timeZone = [NSTimeZone timeZoneForSecondsFromGMT:0];

		double t = 1000000000; /* 2001-09-09 01:46:40 UTC, a Sunday */
#define D(seconds) [NSDate dateWithTimeIntervalSince1970:t + (seconds)]
#define IS(seconds, expected) CHECK([plain([f stringFromDate:D(0) toDate:D(seconds)]) isEqualToString:expected])

		IS(3600, @"9/9/01, 1:46 \u2013 2:46 AM");

		f.dateStyle = NSDateIntervalFormatterMediumStyle;
		f.timeStyle = NSDateIntervalFormatterNoStyle;
		IS(0, @"Sep 9, 2001");
		IS(3 * 86400, @"Sep 9 \u2013 12, 2001");
		IS(40 * 86400, @"Sep 9 \u2013 Oct 19, 2001");
		IS(400 * 86400, @"Sep 9, 2001 \u2013 Oct 14, 2002");
		CHECK([f.dateTemplate isEqualToString:@"MMM d, y"]);
		NSDateInterval *interval = [[NSDateInterval alloc] initWithStartDate:D(0) endDate:D(3 * 86400)];
		CHECK([plain([f stringFromDateInterval:interval]) isEqualToString:@"Sep 9 \u2013 12, 2001"]);
		CHECK([plain([f stringForObjectValue:interval]) isEqualToString:@"Sep 9 \u2013 12, 2001"]);
		CHECK([f stringForObjectValue:@"x"] == nil);

		f.dateStyle = NSDateIntervalFormatterNoStyle;
		f.timeStyle = NSDateIntervalFormatterShortStyle;
		IS(0, @"1:46 AM");
		IS(12 * 3600, @"1:46 AM \u2013 1:46 PM");
		IS(-3600, @"1:46 \u2013 12:46 AM");

		f.dateTemplate = @"MMMd";
		IS(3 * 86400, @"Sep 9 \u2013 12");
		CHECK([f.dateTemplate isEqualToString:@"MMMd"]);
		NSDateIntervalFormatter *copy = [f copy];
		CHECK([plain([copy stringFromDate:D(0) toDate:D(3 * 86400)]) isEqualToString:@"Sep 9 \u2013 12"]);
		f.locale = [NSLocale localeWithLocaleIdentifier:@"de_DE"];
		CHECK([f.dateTemplate isEqualToString:@"MMMd"]);

		f.dateStyle = NSDateIntervalFormatterMediumStyle;
		f.timeStyle = NSDateIntervalFormatterNoStyle;
		CHECK([f.dateTemplate isEqualToString:@"dd.MM.y"]);

		f.dateTemplate = @"";
		IS(3600, @"");

		f.dateStyle = NSDateIntervalFormatterNoStyle;
		IS(3600, @"");
	}
	if (failures == 0)
		printf("PASS: NSDateIntervalFormatter shared fields once\n");
	return failures != 0;
}
