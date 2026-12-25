/* Copyright (C) 2026 Lubos Dolezel */
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#include <stdio.h>

// Link nsbundle-principal-class-plugin.m as the bundle executable. Use the
// named class as the second argument for an explicit NSPrincipalClass. For a
// missing or unresolvable NSPrincipalClass, expect DarlingBundleRootPrincipal,
// which is the first class in the plug-in.

int main(int argc, char **argv)
{
    if (argc != 3)
        return 2;
    @autoreleasepool {
        NSBundle *bundle = [NSBundle bundleWithPath:@(argv[1])];
        Class principal = bundle.principalClass;
        Class expected = objc_lookUpClass(argv[2]);
        BOOL hasSelf = expected && class_respondsToSelector(object_getClass(expected), @selector(self));
        if (!bundle.isLoaded || !expected || principal != expected) {
            printf("FAIL loaded=%d class-registered=%d responds-to-self=%d principal-found=%d\n",
                   bundle.isLoaded, expected != Nil, hasSelf, principal != Nil);
            return 1;
        }
        printf("PASS designated principal class %s responds-to-self=%d\n", class_getName(principal), hasSelf);
        return 0;
    }
}
