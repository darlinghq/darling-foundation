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

#import <Foundation/NSScriptCommandDescription.h>
#import <Foundation/NSArray.h>
#import <Foundation/NSCoder.h>
#import <Foundation/NSDictionary.h>
#import <Foundation/NSException.h>
#import <Foundation/NSScriptCommand.h>
#import <Foundation/NSScriptSuiteRegistry.h>
#import <Foundation/NSString.h>
#import <Foundation/NSValue.h>

#import <objc/runtime.h>

#include <stdlib.h>

#import "NSScriptSuitesPrivate.h"

struct _NSScriptCommandDescriptionState {
    NSString *suiteName;
    NSString *commandName;
    NSString *commandClassName;
    FourCharCode appleEventClassCode; // 0: that of the suite
    FourCharCode appleEventCode;
    NSString *returnType;
    FourCharCode returnCode;
    NSDictionary *arguments; // name -> parsed entry
};

// A code that may be left out: 0 then, and NO if what is there is not one.
static BOOL optionalCode(id string, FourCharCode *code)
{
    *code = _NSScriptFourCharCode(string);
    return string == nil || *code != 0;
}

// The arguments of a declaration, or nil if any of them is incomplete or mistyped.
static NSDictionary *parseArguments(id declared)
{
    if (declared != nil && ![declared isKindOfClass:[NSDictionary class]])
        return nil;
    NSMutableDictionary *arguments = [NSMutableDictionary dictionary];
    for (id name in declared) {
        NSDictionary *entry = [declared objectForKey:name];
        if (![name isKindOfClass:[NSString class]] || ![entry isKindOfClass:[NSDictionary class]])
            return nil;
        id type = [entry objectForKey:@"Type"];
        FourCharCode code = _NSScriptFourCharCode([entry objectForKey:@"AppleEventCode"]);
        id optional = [entry objectForKey:@"Optional"];
        // GUESS: an argument without a type or code, or with a flag that has no truth value, fails the whole
        // description, as a mistyped one is documented to.
        if (![type isKindOfClass:[NSString class]] || [type length] == 0 || code == 0
            || (optional != nil && ![optional respondsToSelector:@selector(boolValue)]))
            return nil;
        [arguments setObject:[NSDictionary dictionaryWithObjectsAndKeys:[[type copy] autorelease], @"Type",
                                  [NSNumber numberWithUnsignedInt:code], @"AppleEventCode",
                                  [NSNumber numberWithBool:[optional boolValue]], @"Optional", nil]
                      forKey:name];
    }
    return arguments;
}

@implementation NSScriptCommandDescription

- (instancetype)initWithSuiteName:(NSString *)suiteName commandName:(NSString *)commandName dictionary:(NSDictionary *)commandDeclaration
{
    self = [super init];
    if (self == nil)
        return nil;

    id className = nil, returnType = nil;
    NSDictionary *arguments = nil;
    FourCharCode code = 0, eventClass = 0, returnCode = 0;
    BOOL valid = [suiteName isKindOfClass:[NSString class]] && [commandName isKindOfClass:[NSString class]]
        && [commandDeclaration isKindOfClass:[NSDictionary class]];
    if (valid) {
        className = [commandDeclaration objectForKey:@"CommandClass"];
        returnType = [commandDeclaration objectForKey:@"Type"];
        arguments = parseArguments([commandDeclaration objectForKey:@"Arguments"]);
        code = _NSScriptFourCharCode([commandDeclaration objectForKey:@"AppleEventCode"]);
        // GUESS: a class code or result code that is there and is not four bytes fails. A result type without a
        // result code is accepted, although the suite format asks for both.
        valid = [className isKindOfClass:[NSString class]] && [className length] != 0 && code != 0
            && (returnType == nil || [returnType isKindOfClass:[NSString class]]) && arguments != nil
            && optionalCode([commandDeclaration objectForKey:@"AppleEventClassCode"], &eventClass)
            && optionalCode([commandDeclaration objectForKey:@"ResultAppleEventCode"], &returnCode);
    }
    if (!valid) {
        [self release];
        return nil;
    }

    _state = calloc(1, sizeof(*_state));
    _state->suiteName = [suiteName copy];
    _state->commandName = [commandName copy];
    _state->commandClassName = [className copy];
    _state->appleEventClassCode = eventClass;
    _state->appleEventCode = code;
    // The suite format writes "" for no result.
    _state->returnType = [returnType length] != 0 ? [returnType copy] : nil;
    _state->returnCode = returnCode;
    _state->arguments = [arguments copy];

    // Last, so that a failed init registers nothing.
    [[NSScriptSuiteRegistry sharedScriptSuiteRegistry] registerCommandDescription:self];
    return self;
}

- (void)dealloc
{
    if (_state != NULL) {
        [_state->suiteName release];
        [_state->commandName release];
        [_state->commandClassName release];
        [_state->returnType release];
        [_state->arguments release];
        free(_state);
    }
    [super dealloc];
}

- (NSString *)suiteName
{
    return _state ? _state->suiteName : nil;
}

- (NSString *)commandName
{
    return _state ? _state->commandName : nil;
}

- (NSString *)commandClassName
{
    return _state ? _state->commandClassName : nil;
}

- (FourCharCode)appleEventClassCode
{
    if (_state == NULL)
        return 0;
    if (_state->appleEventClassCode != 0)
        return _state->appleEventClassCode;
    return [[NSScriptSuiteRegistry sharedScriptSuiteRegistry] appleEventCodeForSuite:_state->suiteName];
}

// For a suite loaded into a registry other than the shared one, which does not know its code.
- (void)_setDefaultEventClassCode:(FourCharCode)code
{
    if (_state != NULL && _state->appleEventClassCode == 0)
        _state->appleEventClassCode = code;
}

- (FourCharCode)appleEventCode
{
    return _state ? _state->appleEventCode : 0;
}

- (NSString *)returnType
{
    return _state ? _state->returnType : nil;
}

- (FourCharCode)appleEventCodeForReturnType
{
    return _state ? _state->returnCode : 0;
}

- (NSArray *)argumentNames
{
    // GUESS: the names are listed in order.
    NSArray *names = _state ? [_state->arguments allKeys] : [NSArray array];
    return [names sortedArrayUsingSelector:@selector(compare:)];
}

- (NSDictionary *)_argumentWithName:(NSString *)name
{
    return _state ? [_state->arguments objectForKey:name] : nil;
}

- (NSString *)typeForArgumentWithName:(NSString *)argumentName
{
    return [[self _argumentWithName:argumentName] objectForKey:@"Type"];
}

- (FourCharCode)appleEventCodeForArgumentWithName:(NSString *)argumentName
{
    // GUESS: 0 for an argument that is not declared.
    return [[[self _argumentWithName:argumentName] objectForKey:@"AppleEventCode"] unsignedIntValue];
}

- (BOOL)isOptionalArgumentWithName:(NSString *)argumentName
{
    return [[[self _argumentWithName:argumentName] objectForKey:@"Optional"] boolValue];
}

- (NSScriptCommand *)createCommandInstance
{
    return [self createCommandInstanceWithZone:NULL];
}

// GUESS: autoreleased, as the name is not one that gives the caller ownership. A class name that names no
// NSScriptCommand or subclass gives nil.
- (NSScriptCommand *)createCommandInstanceWithZone:(NSZone *)zone
{
    Class commandClass = NSClassFromString([self commandClassName]);
    Class ancestor = commandClass;
    // Asked of the runtime, as an unrelated class may not answer messages.
    while (ancestor != Nil && ancestor != [NSScriptCommand class])
        ancestor = class_getSuperclass(ancestor);
    if (ancestor == Nil) {
        NSLog(@"NSScriptCommandDescription: %@ is not a script command class", [self commandClassName]);
        return nil;
    }
    return [[[commandClass allocWithZone:zone] initWithCommandDescription:self] autorelease];
}

// Only keyed archives are supported. A description is stored by suite and command name, and decoding gives the
// one registered under them. GUESS: the keys are Darling's own, and one that is not registered gives nil.
- (instancetype)initWithCoder:(NSCoder *)coder
{
    if (![coder allowsKeyedCoding])
        [NSException raise:NSInvalidArgumentException format:@"Command descriptions need a keyed coder"];
    id suiteName = [coder decodeObjectOfClass:[NSString class] forKey:@"DSSuite"];
    id commandName = [coder decodeObjectOfClass:[NSString class] forKey:@"DSName"];
    NSScriptCommandDescription *registered = nil;
    if ([suiteName isKindOfClass:[NSString class]] && [commandName isKindOfClass:[NSString class]]) {
        registered = [[[NSScriptSuiteRegistry sharedScriptSuiteRegistry] commandDescriptionsInSuite:suiteName]
            objectForKey:commandName];
    }
    [self release];
    return [registered retain];
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    if (![coder allowsKeyedCoding])
        [NSException raise:NSInvalidArgumentException format:@"Command descriptions need a keyed coder"];
    if (_state != NULL) {
        [coder encodeObject:_state->suiteName forKey:@"DSSuite"];
        [coder encodeObject:_state->commandName forKey:@"DSName"];
    }
}

@end
