// CFLAGS: -framework Foundation
/*
 * A file or JSON data that starts with a byte order mark is read in that
 * encoding, and the mark is not part of the text. The encodings reported are
 * the ones observed on macOS 15.8.3, except for UTF-32, which macOS misreads.
 */

#import <Foundation/Foundation.h>
#include <stdio.h>
#include <unistd.h>

static int failures;

static void report(const char *what, BOOL ok, NSString *got, NSStringEncoding encoding)
{
	printf("%s: %s", ok ? "PASS" : "FAIL", what);
	if (!ok) {
		failures++;
		printf(": encoding 0x%lx, %lu characters:", (unsigned long)encoding, (unsigned long)[got length]);
		for (NSUInteger i = 0; i < [got length] && i < 8; i++)
			printf(" %04x", [got characterAtIndex:i]);
	}
	printf("\n");
}

static void file(const char *what, const char *bytes, NSUInteger length, NSString *text, NSStringEncoding expected)
{
	NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:
		[NSString stringWithFormat:@"nsstring-read-byte-order-mark-%d", getpid()]];
	NSStringEncoding encoding = 0;

	[[NSData dataWithBytes:bytes length:length] writeToFile:path atomically:NO];
	NSString *got = [NSString stringWithContentsOfFile:path usedEncoding:&encoding error:NULL];
	report(what, [got isEqualToString:text] && encoding == expected, got, encoding);
	got = [NSString stringWithContentsOfURL:[NSURL fileURLWithPath:path] usedEncoding:NULL error:NULL];
	report("  its URL, no encoding asked", [got isEqualToString:text], got, 0);
	unlink([path fileSystemRepresentation]);
}

static void json(const char *what, const char *bytes, NSUInteger length)
{
	id got = [NSJSONSerialization JSONObjectWithData:[NSData dataWithBytes:bytes length:length] options:0 error:NULL];

	report(what, [got isEqual:[NSArray arrayWithObject:[NSNumber numberWithInt:1]]], [got description], 0);
}

#define FILE_TEST(what, bytes, text, encoding) file(what, bytes, sizeof(bytes) - 1, text, encoding)
#define JSON_TEST(what, bytes) json(what, bytes, sizeof(bytes) - 1)

int main(void)
{
	@autoreleasepool {
		NSString *text = @"ab\u00e9";

		FILE_TEST("UTF-8", "\xef\xbb\xbf" "ab\xc3\xa9", text, NSUTF8StringEncoding);
		FILE_TEST("UTF-16LE", "\xff\xfe" "a\0b\0\xe9\0", text, NSUTF16StringEncoding);
		FILE_TEST("UTF-16BE", "\xfe\xff" "\0a\0b\0\xe9", text, NSUTF16StringEncoding);
		FILE_TEST("UTF-16LE, one character", "\xff\xfe" "a\0", @"a", NSUTF16StringEncoding);
		FILE_TEST("UTF-16LE, only the mark", "\xff\xfe", @"", NSUTF16StringEncoding);
		FILE_TEST("UTF-8, only the mark", "\xef\xbb\xbf", @"", NSUTF8StringEncoding);
		FILE_TEST("UTF-32LE", "\xff\xfe\0\0" "a\0\0\0", @"a", NSUTF32StringEncoding);
		FILE_TEST("UTF-32BE", "\0\0\xfe\xff" "\0\0\0a", @"a", NSUTF32StringEncoding);
		FILE_TEST("no mark", "ab\xc3\xa9 ab\xc3\xa9", @"ab\u00e9 ab\u00e9", NSUTF8StringEncoding);

		JSON_TEST("JSON in UTF-8", "\xef\xbb\xbf" "[1]");
		JSON_TEST("JSON in UTF-16LE", "\xff\xfe" "[\0" "1\0]\0");
		JSON_TEST("JSON in UTF-16BE", "\xfe\xff" "\0[\0" "1\0]");

		NSError *error = nil;
		id got = [NSJSONSerialization JSONObjectWithData:[NSData dataWithBytes:"\xfe\xff\0[\xd8\0\0]" length:8] options:0 error:&error];
		report("JSON in invalid UTF-16 gives an error", got == nil && error != nil, [got description], 0);
	}
	return failures != 0;
}
