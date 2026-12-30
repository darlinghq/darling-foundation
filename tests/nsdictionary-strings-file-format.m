// Copyright (C) 2026 Lubos Dolezel
//
// -descriptionInStringsFileFormat takes values that aren't strings, and sorts the keys. Expected values: macOS 26.7.3.
#import <Foundation/Foundation.h>

static int failures;

static void check(NSDictionary *dictionary, NSString *expected)
{
	NSString *result = nil;
	@try { result = [dictionary descriptionInStringsFileFormat]; }
	@catch (NSException *e) { result = [e name]; }
	BOOL ok = [result isEqualToString:expected];
	printf("%s: %s\n", ok ? "ok" : "FAIL", [result UTF8String]);
	failures += !ok;
}

int main(void)
{
	@autoreleasepool {
		check(@{}, @"");
		check(@{@"a": @1}, @"\"a\" = 1;\n");
		check(@{@"a": @1.5}, @"\"a\" = 1.5;\n");
		check(@{@"a": @NO}, @"\"a\" = 0;\n");
		check(@{@"a": [NSNull null]}, @"\"a\" = <null>;\n");
		check(@{@"a": @""}, @"\"a\" = \"\";\n");
		check(@{@"k y": @"v\"x"}, @"\"k y\" = \"v\\\"x\";\n");
		check(@{@"a": @[@"b", @2]}, @"\"a\" = (\n    b,\n    2\n);\n");
		check(@{@"a": @{@"b": @"c"}}, @"\"a\" = {\n    b = c;\n};\n");
		check(@{@"b": @"1", @"a": @"2", @"B": @"3", @"aa": @"4", @"10": @"5", @"9": @"6"},
			@"\"10\" = \"5\";\n\"9\" = \"6\";\n\"B\" = \"3\";\n\"a\" = \"2\";\n\"aa\" = \"4\";\n\"b\" = \"1\";\n");
		check(@{@1: @"x"}, NSInvalidArgumentException);
	}
	printf("%s\n", failures ? "FAILED" : "ALL PASSED");
	return failures != 0;
}
