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

#import <Foundation/NSScriptClassDescription.h>

#import <Foundation/NSArray.h>
#import <Foundation/NSData.h>
#import <Foundation/NSDictionary.h>
#import <Foundation/NSInvocation.h>
#import <Foundation/NSMethodSignature.h>
#import <Foundation/NSScriptSuiteRegistry.h>
#import <Foundation/NSString.h>

#import <objc/runtime.h>

#include <stdlib.h>

#import "NSScriptSuitesPrivate.h"

struct _NSScriptClassDescriptionState {
    NSString *suiteName;
    NSString *className;
    FourCharCode appleEventCode;
    NSString *superclassName;
    NSString *defaultSubcontainerAttributeKey;
};

FourCharCode _NSScriptFourCharCode(id string)
{
    // GUESS: anything but exactly four Mac OS Roman bytes is no code.
    if (![string isKindOfClass:[NSString class]])
        return 0;
    NSData *data = [string dataUsingEncoding:NSMacOSRomanStringEncoding];
    if ([data length] != 4)
        return 0;
    const unsigned char *bytes = [data bytes];
    return ((FourCharCode)bytes[0] << 24) | ((FourCharCode)bytes[1] << 16) | ((FourCharCode)bytes[2] << 8) | bytes[3];
}

// The optional entries of a class declaration must have the documented types.
static BOOL hasValidTypes(NSDictionary *declaration)
{
    id superclassName = [declaration objectForKey:@"Superclass"];
    if (superclassName != nil && ![superclassName isKindOfClass:[NSString class]])
        return NO;
    // GUESS: a default subcontainer attribute that is not a string fails too.
    id subcontainer = [declaration objectForKey:@"DefaultSubcontainerAttribute"];
    if (subcontainer != nil && ![subcontainer isKindOfClass:[NSString class]])
        return NO;

    NSArray *sections = [NSArray arrayWithObjects:@"Attributes", @"ToOneRelationships", @"ToManyRelationships", nil];
    for (NSString *section in sections) {
        NSDictionary *entries = [declaration objectForKey:section];
        if (entries == nil)
            continue;
        if (![entries isKindOfClass:[NSDictionary class]])
            return NO;
        for (id name in entries) {
            if (![[entries objectForKey:name] isKindOfClass:[NSDictionary class]])
                return NO;
        }
    }
    id commands = [declaration objectForKey:@"SupportedCommands"];
    return commands == nil || [commands isKindOfClass:[NSDictionary class]];
}

@implementation NSScriptClassDescription

- (instancetype)initWithSuiteName:(NSString *)suiteName className:(NSString *)className dictionary:(NSDictionary *)classDeclaration
{
    self = [super init];
    if (self == nil)
        return nil;

    // GUESS: nil for a missing or mistyped name or declaration, and for a code that is not four bytes.
    FourCharCode code = 0;
    if ([suiteName isKindOfClass:[NSString class]] && [className isKindOfClass:[NSString class]]
        && [classDeclaration isKindOfClass:[NSDictionary class]] && hasValidTypes(classDeclaration))
        code = _NSScriptFourCharCode([classDeclaration objectForKey:@"AppleEventCode"]);
    if (code == 0) {
        [self release];
        return nil;
    }

    _state = calloc(1, sizeof(*_state));
    _state->suiteName = [suiteName copy];
    _state->className = [className copy];
    _state->appleEventCode = code;
    _state->superclassName = [[classDeclaration objectForKey:@"Superclass"] copy];
    _state->defaultSubcontainerAttributeKey = [[classDeclaration objectForKey:@"DefaultSubcontainerAttribute"] copy];

    // Last, so that a failed init registers nothing.
    [[NSScriptSuiteRegistry sharedScriptSuiteRegistry] registerClassDescription:self];
    return self;
}

- (void)dealloc
{
    if (_state != NULL) {
        [_state->suiteName release];
        [_state->className release];
        [_state->superclassName release];
        [_state->defaultSubcontainerAttributeKey release];
        free(_state);
    }
    [super dealloc];
}

- (NSString *)suiteName
{
    return _state ? _state->suiteName : nil;
}

- (NSString *)className
{
    return _state ? _state->className : nil;
}

- (NSString *)implementationClassName
{
    // The two differ only for sdef declarations.
    return [self className];
}

- (FourCharCode)appleEventCode
{
    return _state ? _state->appleEventCode : 0;
}

- (NSString *)defaultSubcontainerAttributeKey
{
    return _state ? _state->defaultSubcontainerAttributeKey : nil;
}

- (BOOL)matchesAppleEventCode:(FourCharCode)appleEventCode
{
    return appleEventCode != 0 && appleEventCode == [self appleEventCode];
}

// Looked up on every call: the superclass may be registered after the receiver.
- (NSScriptClassDescription *)_namedSuperclassDescription
{
    if (_state == NULL || _state->superclassName == nil)
        return nil;
    return [[NSScriptSuiteRegistry sharedScriptSuiteRegistry] _superclassDescriptionNamed:_state->superclassName
                                                                                 referrer:self];
}

- (NSArray *)_superclassChain
{
    NSMutableArray *chain = [NSMutableArray array];
    NSScriptClassDescription *description = self;
    while (description != nil && [chain indexOfObjectIdenticalTo:description] == NSNotFound) {
        [chain addObject:description];
        description = [description _namedSuperclassDescription];
    }
    return chain;
}

- (NSScriptClassDescription *)superclassDescription
{
    NSArray *chain = [self _superclassChain];
    // GUESS: a chain that comes back to the receiver counts as no superclass.
    if ([chain count] < 2 || [[chain lastObject] _namedSuperclassDescription] == self)
        return nil;
    return [chain objectAtIndex:1];
}

+ (NSScriptClassDescription *)classDescriptionForClass:(Class)aClass
{
    // No lock is held here: NSClassDescription posts its notification under its own lock.
    NSScriptSuiteRegistry *registry = [NSScriptSuiteRegistry sharedScriptSuiteRegistry];
    for (; aClass != Nil; aClass = class_getSuperclass(aClass)) {
        // GUESS: the registry is asked before NSClassDescription.
        NSScriptClassDescription *description = [registry _latestClassDescriptionNamed:NSStringFromClass(aClass)
                                                                            excluding:nil];
        if (description != nil)
            return description;
        NSClassDescription *other = [NSClassDescription classDescriptionForClass:aClass];
        if ([other isKindOfClass:[NSScriptClassDescription class]])
            return (NSScriptClassDescription *)other;
    }
    return nil;
}

- (NSMethodSignature *)methodSignatureForSelector:(SEL)aSelector
{
    return [NSMethodSignature signatureWithObjCTypes: "v@:"];
}

- (void)forwardInvocation:(NSInvocation *)anInvocation
{
    NSLog(@"Stub called: %@ in %@", NSStringFromSelector([anInvocation selector]), [self class]);
}

@end
