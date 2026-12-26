// CFLAGS: -framework Foundation -fno-objc-arc
// Copyright (C) 2026 Lubos Dolezel
//
// -[NSObject setValuesForKeysWithDictionary:] sets nil for an NSNull in the dictionary, as documented and as on
// macOS 26.7.3. It is the counterpart of -dictionaryWithValuesForKeys:, which gives NSNull for nil.
#import <Foundation/Foundation.h>
#include <stdio.h>

static int failures;
#define CHECK(...) do { BOOL ok = !!(__VA_ARGS__); printf("%s %s\n", ok ? "PASS" : "FAIL", #__VA_ARGS__); failures += !ok; } while (0)

@interface Person : NSObject
@property (copy) NSString *name;
@property (copy) NSString *city;
@property int age;
@property (copy) NSString *cleared;
@end

@implementation Person
- (void)setNilValueForKey:(NSString *)key { self.cleared = key; }
@end

int main(void)
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    NSNull *null = [NSNull null];

    Person *person = [[[Person alloc] init] autorelease];
    person.name = @"old";
    [person setValuesForKeysWithDictionary:@{ @"name" : null, @"city" : @"Bern", @"age" : @7 }];
    CHECK(person.name == nil);
    CHECK([person.city isEqual:@"Bern"] && person.age == 7 && person.cleared == nil);
    [person setValuesForKeysWithDictionary:@{ @"age" : null }];
    CHECK([person.cleared isEqual:@"age"] && person.age == 7);

    NSArray *keys = @[ @"name", @"city" ];
    Person *copy = [[[Person alloc] init] autorelease];
    copy.name = @"other";
    [copy setValuesForKeysWithDictionary:[person dictionaryWithValuesForKeys:keys]];
    CHECK(copy.name == nil && [copy.city isEqual:@"Bern"]);

    NSMutableDictionary *dictionary = [NSMutableDictionary dictionaryWithObject:@1 forKey:@"a"];
    [dictionary setValuesForKeysWithDictionary:@{ @"a" : null, @"b" : @2 }];
    CHECK([dictionary isEqual:@{ @"b" : @2 }]);

    printf("%d failures\n", failures);
    [pool drain];
    return failures != 0;
}
