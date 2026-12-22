/*
 This file is part of Darling.

 Copyright (C) 2025 Darling Developers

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

#import <Foundation/NSScriptStandardSuiteCommands.h>
#import <Foundation/NSMethodSignature.h>
#import <Foundation/NSInvocation.h>
#import <Foundation/NSScriptObjectSpecifiers.h>
#import <Foundation/NSString.h>

#import "NSScriptSuitesPrivate.h"

// The specifier's container names the receivers, and the specifier stays what names the objects or the property
// in them. It is not changed and keeps its container. This departs from the page of -[NSCloneCommand keySpecifier],
// where the container of that specifier is nil: evaluating it by itself or in the evaluated receivers finds the
// right objects either way, and the caller's specifier is left as it was. GUESS: a specifier without a container
// leaves no receivers specifier.
// https://developer.apple.com/documentation/foundation/nsdeletecommand/setreceiversspecifier(_:)
#define SPLITS_RECEIVERS_SPECIFIER \
    - (void)setReceiversSpecifier:(NSScriptObjectSpecifier *)specifier \
    { \
        [self _setKeySpecifier:specifier]; \
        [super setReceiversSpecifier:[specifier containerSpecifier]]; \
    } \
    - (NSScriptObjectSpecifier *)keySpecifier \
    { \
        return [self _keySpecifier]; \
    }

@implementation NSCreateCommand

- (NSMethodSignature *)methodSignatureForSelector:(SEL)aSelector
{
    return [NSMethodSignature signatureWithObjCTypes: "v@:"];
}

- (void)forwardInvocation:(NSInvocation *)anInvocation
{
    NSLog(@"Stub called: %@ in %@", NSStringFromSelector([anInvocation selector]), [self class]);
}

@end

// The remaining standard suite commands. Scriptable applications subclass them, so the
// classes have to exist; like NSCreateCommand, unimplemented methods only log.

@implementation NSCloneCommand

SPLITS_RECEIVERS_SPECIFIER

- (NSMethodSignature *)methodSignatureForSelector:(SEL)aSelector
{
    return [NSMethodSignature signatureWithObjCTypes: "v@:"];
}

- (void)forwardInvocation:(NSInvocation *)anInvocation
{
    NSLog(@"Stub called: %@ in %@", NSStringFromSelector([anInvocation selector]), [self class]);
}

@end

@implementation NSDeleteCommand

SPLITS_RECEIVERS_SPECIFIER

- (NSMethodSignature *)methodSignatureForSelector:(SEL)aSelector
{
    return [NSMethodSignature signatureWithObjCTypes: "v@:"];
}

- (void)forwardInvocation:(NSInvocation *)anInvocation
{
    NSLog(@"Stub called: %@ in %@", NSStringFromSelector([anInvocation selector]), [self class]);
}

@end

@implementation NSMoveCommand

SPLITS_RECEIVERS_SPECIFIER

- (NSMethodSignature *)methodSignatureForSelector:(SEL)aSelector
{
    return [NSMethodSignature signatureWithObjCTypes: "v@:"];
}

- (void)forwardInvocation:(NSInvocation *)anInvocation
{
    NSLog(@"Stub called: %@ in %@", NSStringFromSelector([anInvocation selector]), [self class]);
}

@end

@implementation NSSetCommand

SPLITS_RECEIVERS_SPECIFIER

@end
