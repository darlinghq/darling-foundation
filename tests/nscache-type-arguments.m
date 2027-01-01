// Copyright (C) 2027 Lê Đình Quốc Hưng (@bobbyshop-vui)
//
// NSCache takes the types of its keys and objects, as in the macOS SDK, so that an object comes out with its type and
// Swift imports the class as NSCache<KeyType, ObjectType>. Without the type arguments this does not compile.
//
// Build: clang -framework Foundation nscache-type-arguments.m
#import <Foundation/Foundation.h>
#include <stdio.h>

int main(void) {
    int failures = 0;
    @autoreleasepool {
        NSCache<NSString *, NSNumber *> *cache = [[[NSCache alloc] init] autorelease];
        [cache setObject: @7 forKey: @"seven"];
        [cache setObject: @8 forKey: @"eight" cost: 1];
        // the dot needs the type of the object
        if ([cache objectForKey: @"seven"].intValue != 7 || [cache objectForKey: @"eight"].intValue != 8)
            failures++;
        [cache removeObjectForKey: @"seven"];
        if ([cache objectForKey: @"seven"] != nil || [cache objectForKey: @"eight"] == nil)
            failures++;
    }
    printf(failures ? "FAIL\n" : "PASS\n");
    return failures != 0;
}
