// Copyright (C) 2026 Lubos Dolezel
// CFLAGS: -framework Foundation
// valueForKey: on a class with countOf<Key>, enumeratorOf<Key> and memberOf<Key>: gives a set that
// asks these accessors. -member: calls memberOf<Key>: with the object, and returns what it returns.
#import <Foundation/Foundation.h>

@interface Shelf : NSObject
@end

static NSSet *books;
static int memberCalls;

@implementation Shelf
- (NSUInteger)countOfBooks { return books.count; }
- (NSEnumerator *)enumeratorOfBooks { return books.objectEnumerator; }
- (id)memberOfBooks:(id)object { memberCalls++; return [books member:object]; }
@end

static int failures;
#define CHECK(c) do { if (!(c)) { printf("FAIL: %s (line %d)\n", #c, __LINE__); failures++; } } while (0)

int main(void) {
	setvbuf(stdout, NULL, _IONBF, 0);
	@autoreleasepool {
		NSString *stored = [NSMutableString stringWithString:@"atlas"];
		books = [[NSSet alloc] initWithObjects:stored, @"novel", nil];
		NSSet *proxy = [[[Shelf alloc] init] valueForKey:@"books"];
		CHECK(proxy.count == 2);
		CHECK([proxy member:@"atlas"] == stored);
		CHECK(memberCalls == 1);
		CHECK([proxy member:@"poem"] == nil);
		CHECK([proxy containsObject:@"novel"] && ![proxy containsObject:@"poem"]);
	}
	printf(failures ? "FAILED\n" : "PASS\n");
	return failures != 0;
}
