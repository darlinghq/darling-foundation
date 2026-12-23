// CFLAGS: -framework Foundation
/*
 * -[NSString dataUsingEncoding:] and the methods that write a string to a
 * file start UTF-16 and UTF-32 with a byte order mark. Encodings that name
 * their byte order, UTF-8 and the byte counts do not have one.
 */

#import <Foundation/Foundation.h>
#include <stdio.h>
#include <unistd.h>

static int failures;

static void expect(NSData *data, const char *bytes, NSUInteger length, const char *what)
{
	int ok = [data isEqualToData:[NSData dataWithBytes:bytes length:length]];

	printf("%s: %s: %s\n", ok ? "PASS" : "FAIL", what, [[data description] UTF8String]);
	if (!ok)
		failures++;
}

static void expectCount(NSUInteger count, NSUInteger expected, const char *what)
{
	printf("%s: %s: %lu\n", count == expected ? "PASS" : "FAIL", what, (unsigned long)count);
	if (count != expected)
		failures++;
}

int main(void)
{
	@autoreleasepool {
		NSString *text = @"a\u00e9";

		expect([text dataUsingEncoding:NSUTF16StringEncoding], "\xff\xfe" "a\0\xe9\0", 6, "UTF-16");
		expect([text dataUsingEncoding:NSUTF32StringEncoding], "\xff\xfe\0\0" "a\0\0\0\xe9\0\0\0", 12, "UTF-32");
		expect([text dataUsingEncoding:NSUTF16StringEncoding allowLossyConversion:YES], "\xff\xfe" "a\0\xe9\0", 6,
			"UTF-16, lossy");
		expect([text dataUsingEncoding:NSUTF16LittleEndianStringEncoding], "a\0\xe9\0", 4, "UTF-16LE");
		expect([text dataUsingEncoding:NSUTF16BigEndianStringEncoding], "\0a\0\xe9", 4, "UTF-16BE");
		expect([text dataUsingEncoding:NSUTF32LittleEndianStringEncoding], "a\0\0\0\xe9\0\0\0", 8, "UTF-32LE");
		expect([text dataUsingEncoding:NSUTF32BigEndianStringEncoding], "\0\0\0a\0\0\0\xe9", 8, "UTF-32BE");
		expect([text dataUsingEncoding:NSUTF8StringEncoding], "a\xc3\xa9", 3, "UTF-8");

		expectCount([text lengthOfBytesUsingEncoding:NSUTF16StringEncoding], 4, "byte count of UTF-16");
		expectCount([text lengthOfBytesUsingEncoding:NSUTF32StringEncoding], 8, "byte count of UTF-32");

		NSString *back = [[[NSString alloc] initWithData:[text dataUsingEncoding:NSUTF16StringEncoding]
						encoding:NSUTF16StringEncoding] autorelease];
		expectCount([back isEqualToString:text], 1, "the mark is not part of the text that is read back");

		NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:
			[NSString stringWithFormat:@"nsstring-byte-order-mark-%d", getpid()]];
		[text writeToFile:path atomically:NO encoding:NSUTF16StringEncoding error:NULL];
		expect([NSData dataWithContentsOfFile:path], "\xff\xfe" "a\0\xe9\0", 6, "UTF-16 file");
		unlink([path fileSystemRepresentation]);
	}
	return failures != 0;
}
