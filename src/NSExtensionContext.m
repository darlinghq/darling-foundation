/*
 This file is part of Darling.

 Copyright (C) 2019 Lubos Dolezel

 Darling is free software: you can redistribute it and/or modify
 it under the terms of the GNU General Public License as published by
 the Free Software Foundation, either version 3 of the License, or
 (at your option) any later version.

 Darling is distributed in the hope that it will be useful,
 but WITHOUT ANY WARRANTY; without even the implied warranty of
 MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 GNU General Public License for more details.

 You should have received a copy of the GNU General Public License
 along with Darling.  If not, see <http://www.gnu.org/licenses/>.
*/

#import <Foundation/NSExtensionContext.h>
#import <Foundation/NSArray.h>
#import <Foundation/NSMethodSignature.h>
#import <Foundation/NSInvocation.h>
#import <Foundation/NSAutoreleasePool.h>
#import <Foundation/NSRunLoop.h>
#include <stdlib.h>
#import "NSStubSignature.h"

NSString * const NSExtensionItemsAndErrorsKey = @"NSExtensionItemsAndErrorsKey";

/* Undocumented */
NSString * const NSExtensionPointName = @"NSExtensionPointName";
NSString * const NSExtensionPointUIServices = @"com.apple.ui-services"; // measured on macOS 26.7.3
/* End undocumented */

@implementation NSExtensionContext

- (NSArray *)inputItems
{
    // There is no extension host to supply input items.
    return [NSArray array];
}

- (void)cancelRequestWithError:(NSError *)error
{
    // There is no pending host request to cancel.
}

#if __BLOCKS__
- (void)completeRequestReturningItems:(NSArray *)items completionHandler:(void (^)(BOOL))completionHandler
{
    // Without a host, there is no request in which to return these items, and nobody who ends the extension's time early.
    if (completionHandler != nil)
        completionHandler(NO);
}

- (void)openURL:(NSURL *)URL completionHandler:(void (^)(BOOL))completionHandler
{
    if (completionHandler != nil)
        completionHandler(NO);
}
#endif

- (NSMethodSignature *)methodSignatureForSelector:(SEL)aSelector {
    return _NSStubSignature([super methodSignatureForSelector:aSelector], aSelector);
}

- (void)forwardInvocation:(NSInvocation *)anInvocation {
    NSLog(@"Stub called: %@ in %@", NSStringFromSelector([anInvocation selector]), [self class]);
}

@end

// A private class; the SDK's headers do not declare it.
@interface NSExtension : NSObject
@end

@implementation NSExtension

- (NSMethodSignature *)methodSignatureForSelector:(SEL)aSelector {
    return _NSStubSignature([super methodSignatureForSelector:aSelector], aSelector);
}

- (void)forwardInvocation:(NSInvocation *)anInvocation {
    NSLog(@"Stub called: %@ in %@", NSStringFromSelector([anInvocation selector]), [self class]);
}

@end

// The entry point that app extension executables are linked with. Darling has no extension host, so no request ever
// arrives and the principal class is not instantiated: run the main run loop, as a service waiting for work does, and
// report failure if it has nothing to wait for.
FOUNDATION_EXPORT int NSExtensionMain(int argc, char *argv[])
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    [[NSRunLoop mainRunLoop] run];
    [pool release];
    return EXIT_FAILURE;
}
