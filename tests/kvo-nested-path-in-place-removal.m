/* KVO: a key path that crosses a to-many relationship stays correctly observed when the relationship is
   mutated in place through -mutableArrayValueForKey: (the container object is the same before and after the
   change). A removed member must stop being observed, a member added must start being observed. */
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

/* the to-many accessors mutate the one array in place; the getter hands out that same array */
@interface Owner : NSObject { NSMutableArray *_items; }
@property (readonly) NSMutableArray *items;
@end
@implementation Owner
- (id)init { if ((self = [super init])) _items = [NSMutableArray new]; return self; }
- (NSMutableArray *)items { return _items; }
- (NSUInteger)countOfItems { return [_items count]; }
- (id)objectInItemsAtIndex:(NSUInteger)i { return [_items objectAtIndex:i]; }
- (void)insertObject:(id)o inItemsAtIndex:(NSUInteger)i { [_items insertObject:o atIndex:i]; }
- (void)removeObjectFromItemsAtIndex:(NSUInteger)i { [_items removeObjectAtIndex:i]; }
@end

static int hitsFor(Obs *o, Member *m)
{
    o->hits = 0;
    m.name = [NSString stringWithFormat:@"%p", (void *)o];  /* differs from the previous name each time */
    m.name = [m.name stringByAppendingString:@"x"];
    return o->hits;
}

int main(void) {
    @autoreleasepool {
        Member *a = [Member new], *b = [Member new], *c = [Member new];
        Owner *owner = [Owner new];
        [[owner mutableArrayValueForKey:@"items"] addObject:a];
        [[owner mutableArrayValueForKey:@"items"] addObject:b];
        Obs *o = [Obs new];
        [owner addObserver:o forKeyPath:@"items.name" options:0 context:NULL];
        CHECK(hitsFor(o, a) > 0, "a is observed before the removal");

        /* the proxy is fetched for each mutation: one made before the observer was added does not notify */
        [[owner mutableArrayValueForKey:@"items"] removeObjectAtIndex:0];  /* a leaves */
        CHECK(hitsFor(o, a) == 0, "a was removed but its observer is still registered");
        CHECK(hitsFor(o, b) > 0, "b stays observed after a was removed");

        [[owner mutableArrayValueForKey:@"items"] addObject:c];
        CHECK(hitsFor(o, c) > 0, "c is observed after it was added");

        [[owner mutableArrayValueForKey:@"items"] removeAllObjects];
        CHECK(hitsFor(o, b) == 0, "b was removed but its observer is still registered");
        CHECK(hitsFor(o, c) == 0, "c was removed but its observer is still registered");

        @try {
            [owner removeObserver:o forKeyPath:@"items.name"];
        } @catch (id e) {
            printf("FAIL: removeObserver threw %s\n", [[e description] UTF8String]);
            failures++;
        }
        /* releasing a member that still has an observer only logs here; the checks above are what fail */
        [a release]; [b release]; [c release];
    }
    if (failures) return 1;
    printf("PASS: kvo_nested_path_in_place_removal\n");
    return 0;
}
