// Copyright (C) 2026 Darling contributors
//
// The principal class of the main bundle is the one that its Info.plist names. A program without one, such as a command
// line tool, has no principal class; the first class it defines is not taken, as that of a loadable bundle is.
// Passes on macOS 26.7.3.
//
// Build: clang -framework Foundation nsbundle-principal-class-main.m
#import <Foundation/Foundation.h>
#include <stdio.h>

@interface First : NSObject
@end
@implementation First
@end

int main(void) {
    @autoreleasepool {
        Class principal = [[NSBundle mainBundle] principalClass];

        printf("%s: the principal class is %s\n", principal == Nil ? "PASS" : "FAIL",
               principal == Nil ? "Nil" : [NSStringFromClass(principal) UTF8String]);
        return principal != Nil;
    }
}
