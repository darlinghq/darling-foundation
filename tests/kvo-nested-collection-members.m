/* KVO: a key path that crosses an NSArray or NSSet relationship observes the members instead of
   raising from -[NSArray addObserver:forKeyPath:options:context:], and removing the observer works. */
#import <Foundation/Foundation.h>

static int failures;
#define CHECK(c, ...) do { if (!(c)) { printf("FAIL: line %d: ", __LINE__); printf(__VA_ARGS__); printf("\n"); failures++; } } while (0)

@interface Obs : NSObject { @public int hits; }
@end
@implementation Obs
- (void)observeValueForKeyPath:(NSString *)k ofObject:(id)o change:(NSDictionary *)c context:(void *)ctx { hits++; }
@end

@interface Member : NSObject { NSString *_name; }
@property (copy) NSString *name;
@end
@implementation Member
@synthesize name = _name;
@end

@interface Owner : NSObject { NSArray *_items; NSSet *_tags; }
@property (retain) NSArray *items;
@property (retain) NSSet *tags;
@end
@implementation Owner
@synthesize items = _items;
@synthesize tags = _tags;
@end

static void checkPath(Owner *owner, NSString *path, Member *member, const char *what)
{
    Obs *o = [Obs new];
    @try {
        [owner addObserver:o forKeyPath:path options:NSKeyValueObservingOptionNew context:NULL];
    } @catch (id e) {
        printf("FAIL: %s: addObserver threw %s\n", what, [[e description] UTF8String]);
        failures++;
        return;
    }
    member.name = [NSString stringWithFormat:@"changed %s", what];
    CHECK(o->hits >= 1, "%s: hits=%d after a member changed, want >= 1", what, o->hits);
    @try {
        [owner removeObserver:o forKeyPath:path];
    } @catch (id e) {
        printf("FAIL: %s: removeObserver threw %s\n", what, [[e description] UTF8String]);
        failures++;
        return;
    }
    o->hits = 0;
    member.name = @"after removal";
    CHECK(o->hits == 0, "%s: hits=%d after removeObserver, want 0", what, o->hits);
}

int main(void) {
    @autoreleasepool {
        Member *a = [Member new];
        Member *b = [Member new];
        Owner *owner = [Owner new];
        owner.items = [NSArray arrayWithObjects:a, b, nil];
        owner.tags = [NSSet setWithObjects:a, b, nil];
        checkPath(owner, @"items.name", a, "array");
        checkPath(owner, @"tags.name", b, "set");
    }
    if (failures) return 1;
    printf("PASS: kvo_nested_collection_members\n");
    return 0;
}
