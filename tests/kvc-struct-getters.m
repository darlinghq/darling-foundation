// Copyright (C) 2026 Lubos Dolezel
// CFLAGS: -framework Foundation
// valueForKey: on a getter that returns a struct boxes the value, for structs the ABI returns in
// registers and for those it returns through memory alike (on i386, a CGPoint or NSRange comes back
// in registers, a CGRect through a hidden pointer). The getter gets its own selector as _cmd, which one
// that serves several properties needs.
#import <Foundation/Foundation.h>

@interface Holder : NSObject
- (CGPoint)point;
- (CGSize)size;
- (CGRect)rect;
- (NSRange)range;
@end

static SEL called;

@implementation Holder
- (CGPoint)point { called = _cmd; return CGPointMake(3, 4); }
- (CGSize)size { called = _cmd; return CGSizeMake(5, 6); }
- (CGRect)rect { called = _cmd; return CGRectMake(1, 2, 3, 4); }
- (NSRange)range { called = _cmd; return NSMakeRange(7, 8); }
@end

static int failures;
#define CHECK(c) do { if (!(c)) { printf("FAIL: %s (line %d)\n", #c, __LINE__); failures++; } } while (0)

int main(void) {
	@autoreleasepool {
		Holder *h = [[Holder alloc] init];
		CGPoint p; CGSize s; CGRect r; NSRange n;
		[[h valueForKey:@"point"] getValue:&p];
		CHECK(called == @selector(point));
		[[h valueForKey:@"size"] getValue:&s];
		CHECK(called == @selector(size));
		[[h valueForKey:@"rect"] getValue:&r];
		CHECK(called == @selector(rect));
		[[h valueForKey:@"range"] getValue:&n];
		CHECK(called == @selector(range));
		CHECK(p.x == 3 && p.y == 4);
		CHECK(s.width == 5 && s.height == 6);
		CHECK(r.origin.x == 1 && r.origin.y == 2 && r.size.width == 3 && r.size.height == 4);
		CHECK(n.location == 7 && n.length == 8);
	}
	printf(failures ? "FAILED\n" : "PASS\n");
	return failures != 0;
}
