// Copyright (C) 2026 Lubos Dolezel
// standardizedURL results for "." and ".." segments, as observed on macOS 10.14.4.
#import <Foundation/Foundation.h>
#include <stdio.h>

int main(void) {
	@autoreleasepool {
		static const char *cases[][2] = {
			{"https://example.com/a/..", "https://example.com"},
			{"https://example.com/a/../", "https://example.com/"},
			{"https://example.com/a/b/..", "https://example.com/a"},
			{"https://example.com/a/b/../", "https://example.com/a/"},
			{"https://example.com/a/.", "https://example.com/a/"},
			{"https://example.com/a/./", "https://example.com/a/"},
			{"https://example.com/..", "https://example.com/"},
			{"https://example.com/.", "https://example.com/"},
			{"https://example.com/a/../..", "https://example.com/"},
			{"https://example.com/a/..?q=1", "https://example.com?q=1"},
			{"https://example.com/a/b/../c", "https://example.com/a/c"},
			{"https://example.com/a//..", "https://example.com/a"},
			{"a/..", ""},
			{"a/b/..", "a"},
			{"a/.", "a/"},
			{"/a/..", ""},
			{"file:///a/..", "file://"},
			{"file:///a/b/..", "file:///a"},
		};
		int failures = 0;
		for (size_t i = 0; i < sizeof(cases) / sizeof(cases[0]); i++) {
			NSURL *url = [NSURL URLWithString:[NSString stringWithUTF8String:cases[i][0]]];
			NSString *got = [[url standardizedURL] absoluteString];
			if (![got isEqualToString:[NSString stringWithUTF8String:cases[i][1]]]) {
				printf("FAIL %s: \"%s\", expected \"%s\"\n", cases[i][0], [got UTF8String], cases[i][1]);
				failures++;
			}
		}
		printf("%d failed\n", failures);
		return failures != 0;
	}
}
