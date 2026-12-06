// Copyright (C) 2026 Darling Team
//
// Guest test: the property KVO builds for an observed key with dependent keys (+keyPathsForValuesAffecting<Key>)
// owns its list of affecting properties exactly once. The list was copied and then retained again by a retaining
// setter, so it was never freed. The leak cannot be seen through the public API (properties live as long as their
// class is observed), so the test reads the internal property object of the observation and checks the retain count
// of that list. It uses Foundation internals (-observationInfo observances, the property and its
// affectingProperties) and is specific to this implementation. Guest test, no ARC.
#import <Foundation/Foundation.h>
#import <objc/runtime.h>

static int failures;

static void report(const char *name, BOOL ok)
{
    printf("%s: %s\n", ok ? "PASS" : "FAIL", name);
    fflush(stdout);
    if (!ok)
        failures++;
}

@interface Sum : NSObject {
    int _a, _b;
}
@property int a;
@property int b;
@property (readonly) int total;
@end
@implementation Sum
@synthesize a = _a, b = _b;
- (int)total { return _a + _b; }
+ (NSSet *)keyPathsForValuesAffectingTotal { return [NSSet setWithObjects:@"a", @"b", nil]; }
@end

@interface Watcher : NSObject
@end
@implementation Watcher
- (void)observeValueForKeyPath:(NSString *)k ofObject:(id)o change:(NSDictionary *)c context:(void *)ctx {}
@end

int main(void)
{
    setvbuf(stdout, NULL, _IONBF, 0);
    @autoreleasepool {
        Sum *s = [[[Sum alloc] init] autorelease];
        Watcher *w = [[[Watcher alloc] init] autorelease];
        [s addObserver:w forKeyPath:@"total" options:NSKeyValueObservingOptionNew context:NULL];

        id info = (id)[s observationInfo];
        NSArray *observances = [info respondsToSelector:@selector(observances)] ? [info performSelector:@selector(observances)] : nil;
        report("the observation has one observance", [observances count] == 1);
        id observance = [observances firstObject];
        id property = [observance respondsToSelector:@selector(property)] ? [observance performSelector:@selector(property)] : nil;
        report("the observance has a property object", property != nil);
        report("the property exposes its affecting properties", [property respondsToSelector:@selector(affectingProperties)]);
        if ([property respondsToSelector:@selector(affectingProperties)]) {
            NSArray *affecting = [property performSelector:@selector(affectingProperties)];
            report("the property has the two affecting properties", [affecting count] == 2);
            NSUInteger rc = [affecting retainCount];
            printf("retain count of the affecting properties list: %lu\n", (unsigned long)rc);
            report("the property owns its affecting properties list exactly once", rc == 1);
        }
        [s removeObserver:w forKeyPath:@"total"];
    }
    printf("%s: kvo_dependent_key_affecting_properties_ownership\n", failures ? "FAIL" : "PASS");
    return failures ? 1 : 0;
}
