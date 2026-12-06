// Copyright (C) 2026 Darling Team
//
// KVO: an observer on a key whose keyPathsForValuesAffecting set names a nested path ("inner.v") must survive the
// intermediate relationship being replaced. willChange keeps the related object the nested property saw (the old inner,
// or NSNull when it was nil); didChange has to hand it back to THAT property, not message it as if it were a property.
// Public contract: key-value observing with dependent keys (+keyPathsForValuesAffectingValueForKey:).
#import <Foundation/Foundation.h>

static int failures;
#define CHECK(c, ...) do { if (!(c)) { printf("FAIL: line %d: ", __LINE__); printf(__VA_ARGS__); printf("\n"); failures++; } } while (0)

@interface Obs : NSObject { @public int hits; int last; }
@end
@implementation Obs
- (void)observeValueForKeyPath:(NSString *)k ofObject:(id)o change:(NSDictionary *)c context:(void *)ctx {
	hits++;
	id n = [c objectForKey:NSKeyValueChangeNewKey];
	if ([n isKindOfClass:[NSNumber class]]) last = [n intValue];
}
@end

@interface Inner : NSObject { int _v; }
@property int v;
@end
@implementation Inner
@synthesize v = _v;
@end

@interface Outer : NSObject { Inner *_inner; int _w; }
@property (retain) Inner *inner;
@property int w;
@property (readonly) int sum;
@end
@implementation Outer
@synthesize inner = _inner;
@synthesize w = _w;
- (int)sum { return _w + _inner.v; }
+ (NSSet *)keyPathsForValuesAffectingSum { return [NSSet setWithObjects:@"w", @"inner.v", nil]; }
@end

static Inner *inner(int v) { Inner *i = [[Inner new] autorelease]; i.v = v; return i; }

int main(void)
{
	@autoreleasepool {
		Outer *o = [[Outer new] autorelease];
		Inner *a = inner(1), *b = inner(10);
		o.inner = a;
		Obs *ob = [[Obs new] autorelease];
		[o addObserver:ob forKeyPath:@"sum" options:NSKeyValueObservingOptionNew context:NULL];

		BOOL threw = NO;
		@try { o.inner = b; } @catch (id e) { printf("exception replacing inner: %s\n", [[e description] UTF8String]); threw = YES; }
		CHECK(!threw, "replacing the intermediate object raised");
		CHECK(ob->hits == 1 && ob->last == 10, "after inner=b hits=%d last=%d, want 1 and 10", ob->hits, ob->last);

		ob->hits = 0;
		b.v = 11;
		CHECK(ob->hits == 1 && ob->last == 11, "new inner change: hits=%d last=%d, want 1 and 11", ob->hits, ob->last);
		ob->hits = 0;
		a.v = 99;
		CHECK(ob->hits == 0, "old inner change still notifies: hits=%d, want 0", ob->hits);

		// the related object was nil: willChange stores NSNull for it
		threw = NO;
		ob->hits = 0;
		@try { o.inner = nil; } @catch (id e) { printf("exception setting nil: %s\n", [[e description] UTF8String]); threw = YES; }
		CHECK(!threw, "setting the intermediate object to nil raised");
		CHECK(ob->hits == 1 && ob->last == 0, "after inner=nil hits=%d last=%d, want 1 and 0", ob->hits, ob->last);
		ob->hits = 0;
		@try { o.inner = a; } @catch (id e) { printf("exception from nil: %s\n", [[e description] UTF8String]); threw = YES; }
		CHECK(!threw, "replacing a nil intermediate object raised");
		CHECK(ob->hits == 1 && ob->last == 99, "after inner=a hits=%d last=%d, want 1 and 99", ob->hits, ob->last);
		ob->hits = 0;
		a.v = 5;
		CHECK(ob->hits == 1 && ob->last == 5, "inner change after nil round trip: hits=%d last=%d, want 1 and 5", ob->hits, ob->last);

		[o removeObserver:ob forKeyPath:@"sum"];
	}
	if (failures) return 1;
	printf("PASS: kvo_dependent_nested_key_related_object\n");
	return 0;
}
