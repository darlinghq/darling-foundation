/*
 This file is part of Darling.

 Copyright (C) 2019 Lubos Dolezel

 Darling is free softwareyou can redistribute it and/or modify
 it under the terms of the GNU General Public License as published by
 the Free Software Foundation, either version 3 of the License, or
 (at your option) any later version.

 Darling is distributed in the hope that it will be useful,
 but WITHOUT ANY WARRANTY; without even the implied warranty of
 MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 GNU General Public License for more details.

 You should have received a copy of the GNU General Public License
 along with Darling.  If not, see <http//www.gnu.org/licenses/>.
*/

#import <Foundation/NSScriptObjectSpecifiers.h>
#import <Foundation/NSArray.h>
#import <Foundation/NSInvocation.h>
#import <Foundation/NSMethodSignature.h>
#import <Foundation/NSScriptClassDescription.h>
#import <Foundation/NSString.h>

#include <stdlib.h>

struct _NSScriptObjectSpecifierState {
    NSScriptObjectSpecifier *container; // retained
    NSScriptObjectSpecifier *child;     // not retained: the child retains its container
    NSScriptClassDescription *containerClassDescription;
    NSString *key;
    BOOL containerIsObjectBeingTested;
    BOOL containerIsRangeContainerObject;
};

@implementation NSScriptObjectSpecifier

- (instancetype)initWithContainerClassDescription:(NSScriptClassDescription *)classDesc
                               containerSpecifier:(NSScriptObjectSpecifier *)container
                                              key:(NSString *)property
{
    self = [super init];
    if (self == nil)
        return nil;
    // GUESS: a nil class description is accepted, though the documentation says never to pass one.
    _state = calloc(1, sizeof(*_state));
    _state->containerClassDescription = [classDesc retain];
    _state->key = [property copy];
    [self setContainerSpecifier:container];
    return self;
}

- (instancetype)initWithContainerSpecifier:(NSScriptObjectSpecifier *)container key:(NSString *)property
{
    return [self initWithContainerClassDescription:[container keyClassDescription]
                                containerSpecifier:container
                                               key:property];
}

- (instancetype)init
{
    return [self initWithContainerClassDescription:nil containerSpecifier:nil key:nil];
}

- (void)dealloc
{
    if (_state != NULL) {
        [self setContainerSpecifier:nil];
        [_state->containerClassDescription release];
        [_state->key release];
        free(_state);
    }
    [super dealloc];
}

- (NSScriptObjectSpecifier *)childSpecifier
{
    return _state->child;
}

- (void)setChildSpecifier:(NSScriptObjectSpecifier *)child
{
    _state->child = child;
}

- (NSScriptObjectSpecifier *)containerSpecifier
{
    return _state->container;
}

- (void)setContainerSpecifier:(NSScriptObjectSpecifier *)container
{
    [container retain];
    // The old container must not keep pointing at a child that left it.
    if ([_state->container childSpecifier] == self)
        [_state->container setChildSpecifier:nil];
    [_state->container release];
    _state->container = container;
    [container setChildSpecifier:self];
}

- (NSScriptClassDescription *)containerClassDescription
{
    return _state->containerClassDescription;
}

- (void)setContainerClassDescription:(NSScriptClassDescription *)classDesc
{
    [classDesc retain];
    [_state->containerClassDescription release];
    _state->containerClassDescription = classDesc;
}

- (NSString *)key
{
    return _state->key;
}

- (void)setKey:(NSString *)key
{
    NSString *copy = [key copy];
    [_state->key release];
    _state->key = copy;
}

- (NSScriptClassDescription *)keyClassDescription
{
    return [_state->containerClassDescription classDescriptionForKey:_state->key];
}

- (BOOL)containerIsObjectBeingTested
{
    return _state->containerIsObjectBeingTested;
}

- (void)setContainerIsObjectBeingTested:(BOOL)flag
{
    _state->containerIsObjectBeingTested = flag;
}

- (BOOL)containerIsRangeContainerObject
{
    return _state->containerIsRangeContainerObject;
}

- (void)setContainerIsRangeContainerObject:(BOOL)flag
{
    _state->containerIsRangeContainerObject = flag;
}

- (instancetype)initWithCoder:(NSCoder *)aDecoder
{
	return [self init];
}

- (void)encodeWithCoder:(NSCoder *)aCoder
{
}

+ (BOOL)supportsSecureCoding
{
	return YES;
}

@end

@implementation NSObject (NSScriptObjectSpecifiers)

// Scriptable classes override these two.
- (NSScriptObjectSpecifier *)objectSpecifier
{
    return nil;
}

- (NSArray *)indicesOfObjectsByEvaluatingObjectSpecifier:(NSScriptObjectSpecifier *)specifier
{
    return nil;
}

@end

@implementation NSIndexSpecifier

- (NSMethodSignature *)methodSignatureForSelector:(SEL)aSelector {
    return [NSMethodSignature signatureWithObjCTypes: "v@:"];
}

- (void)forwardInvocation:(NSInvocation *)anInvocation {
    NSLog(@"Stub called: %@ in %@", NSStringFromSelector([anInvocation selector]), [self class]);
}

@end

@implementation NSMiddleSpecifier

- (NSMethodSignature *)methodSignatureForSelector:(SEL)aSelector {
    return [NSMethodSignature signatureWithObjCTypes: "v@:"];
}

- (void)forwardInvocation:(NSInvocation *)anInvocation {
    NSLog(@"Stub called: %@ in %@", NSStringFromSelector([anInvocation selector]), [self class]);
}

@end

@implementation NSNameSpecifier

- (NSMethodSignature *)methodSignatureForSelector:(SEL)aSelector {
    return [NSMethodSignature signatureWithObjCTypes: "v@:"];
}

- (void)forwardInvocation:(NSInvocation *)anInvocation {
    NSLog(@"Stub called: %@ in %@", NSStringFromSelector([anInvocation selector]), [self class]);
}

@end

@implementation NSPositionalSpecifier

- (NSMethodSignature *)methodSignatureForSelector:(SEL)aSelector {
    return [NSMethodSignature signatureWithObjCTypes: "v@:"];
}

- (void)forwardInvocation:(NSInvocation *)anInvocation {
    NSLog(@"Stub called: %@ in %@", NSStringFromSelector([anInvocation selector]), [self class]);
}

// NSObject's objectSpecifier would otherwise answer in place of the stub.
- (NSScriptObjectSpecifier *)objectSpecifier {
    NSLog(@"Stub called: objectSpecifier in %@", [self class]);
    return nil;
}

@end

@implementation NSPropertySpecifier
@end

@implementation NSRandomSpecifier

- (NSMethodSignature *)methodSignatureForSelector:(SEL)aSelector {
    return [NSMethodSignature signatureWithObjCTypes: "v@:"];
}

- (void)forwardInvocation:(NSInvocation *)anInvocation {
    NSLog(@"Stub called: %@ in %@", NSStringFromSelector([anInvocation selector]), [self class]);
}

@end

@implementation NSRangeSpecifier

- (NSMethodSignature *)methodSignatureForSelector:(SEL)aSelector {
    return [NSMethodSignature signatureWithObjCTypes: "v@:"];
}

- (void)forwardInvocation:(NSInvocation *)anInvocation {
    NSLog(@"Stub called: %@ in %@", NSStringFromSelector([anInvocation selector]), [self class]);
}

@end

@implementation NSRelativeSpecifier

- (NSMethodSignature *)methodSignatureForSelector:(SEL)aSelector {
    return [NSMethodSignature signatureWithObjCTypes: "v@:"];
}

- (void)forwardInvocation:(NSInvocation *)anInvocation {
    NSLog(@"Stub called: %@ in %@", NSStringFromSelector([anInvocation selector]), [self class]);
}

@end

@implementation NSUniqueIDSpecifier

- (NSMethodSignature *)methodSignatureForSelector:(SEL)aSelector {
    return [NSMethodSignature signatureWithObjCTypes: "v@:"];
}

- (void)forwardInvocation:(NSInvocation *)anInvocation {
    NSLog(@"Stub called: %@ in %@", NSStringFromSelector([anInvocation selector]), [self class]);
}

@end

@implementation NSWhoseSpecifier

- (NSMethodSignature *)methodSignatureForSelector:(SEL)aSelector {
    return [NSMethodSignature signatureWithObjCTypes: "v@:"];
}

- (void)forwardInvocation:(NSInvocation *)anInvocation {
    NSLog(@"Stub called: %@ in %@", NSStringFromSelector([anInvocation selector]), [self class]);
}

@end
