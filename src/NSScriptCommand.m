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

#import <Foundation/NSScriptCommand.h>
#import <Foundation/NSArray.h>
#import <Foundation/NSScriptCommandDescription.h>
#import <Foundation/NSScriptObjectSpecifiers.h>
#import <Foundation/NSString.h>
#import <Foundation/NSThread.h>
#import <Foundation/NSDictionary.h>

#include <stdlib.h>

struct _NSScriptCommandState {
    NSScriptCommandDescription *description;
    id directParameter;
    NSScriptObjectSpecifier *receiversSpecifier;
    NSDictionary *arguments;
    NSInteger errorNumber;
    NSString *errorString;
    NSAppleEventDescriptor *offendingObject;
    NSAppleEventDescriptor *expectedType;
};

static void setObject(id *slot, id object)
{
    [object retain];
    [*slot release];
    *slot = object;
}

// Whether a value is of a declared argument type, or is a list of such values.
static BOOL conformsToType(id value, NSString *type)
{
    // GUESS: what follows "<" does not belong to the class name, and a type that names no class, as a
    // "Suite.Class" name does not, accepts any value.
    NSRange bracket = [type rangeOfString:@"<"];
    if (bracket.location != NSNotFound)
        type = [type substringToIndex:bracket.location];
    Class expected = NSClassFromString(type);
    if (expected == Nil || [value isKindOfClass:expected])
        return YES;
    if (![value isKindOfClass:[NSArray class]])
        return NO;
    for (id element in value) {
        if (!conformsToType(element, type))
            return NO;
    }
    return YES;
}

@implementation NSScriptCommand

static NSString *const kCurrentCommandKey = @"org.darlinghq.Foundation.NSScriptCommand.current";

+ (NSScriptCommand *)currentCommand {
    // Documented: the command being executed on this thread, nil when none is. -executeCommand below maintains it.
    return [[[NSThread currentThread] threadDictionary] objectForKey:kCurrentCommandKey];
}

- (instancetype)init
{
    self = [super init];
    if (self != nil)
        _state = calloc(1, sizeof(*_state));
    return self;
}

- (instancetype)initWithCommandDescription:(NSScriptCommandDescription *)commandDescription
{
    // Not through -init: a subclass may override that to come here.
    self = [super init];
    if (self != nil) {
        _state = calloc(1, sizeof(*_state));
        _state->description = [commandDescription retain];
    }
    return self;
}

- (void)dealloc
{
    if (_state != NULL) {
        [_state->description release];
        [_state->directParameter release];
        [_state->receiversSpecifier release];
        [_state->arguments release];
        [_state->errorString release];
        [_state->offendingObject release];
        [_state->expectedType release];
        free(_state);
    }
    [super dealloc];
}

- (NSScriptCommandDescription *)commandDescription
{
    return _state->description;
}

// GUESS: the direct parameter and the arguments are kept apart; neither is filled from the other.
- (id)directParameter
{
    return _state->directParameter;
}

- (void)setDirectParameter:(id)directParameter
{
    setObject(&_state->directParameter, directParameter);
}

- (NSScriptObjectSpecifier *)receiversSpecifier
{
    return _state->receiversSpecifier;
}

- (void)setReceiversSpecifier:(NSScriptObjectSpecifier *)specifier
{
    setObject(&_state->receiversSpecifier, specifier);
}

- (NSDictionary *)arguments
{
    return _state->arguments != nil ? _state->arguments : [NSDictionary dictionary];
}

- (void)setArguments:(NSDictionary *)arguments
{
    NSDictionary *copy = [arguments copy];
    [_state->arguments release];
    _state->arguments = copy;
}

- (NSInteger)scriptErrorNumber
{
    return _state->errorNumber;
}

- (void)setScriptErrorNumber:(NSInteger)number
{
    _state->errorNumber = number;
}

- (NSString *)scriptErrorString
{
    return _state->errorString;
}

- (void)setScriptErrorString:(NSString *)string
{
    NSString *copy = [string copy];
    [_state->errorString release];
    _state->errorString = copy;
}

- (NSAppleEventDescriptor *)scriptErrorOffendingObjectDescriptor
{
    return _state->offendingObject;
}

- (void)setScriptErrorOffendingObjectDescriptor:(NSAppleEventDescriptor *)descriptor
{
    setObject(&_state->offendingObject, descriptor);
}

- (NSAppleEventDescriptor *)scriptErrorExpectedTypeDescriptor
{
    return _state->expectedType;
}

- (void)setScriptErrorExpectedTypeDescriptor:(NSAppleEventDescriptor *)descriptor
{
    setObject(&_state->expectedType, descriptor);
}

// No command is built from an Apple event here.
- (NSAppleEventDescriptor *)appleEvent
{
    return nil;
}

// What makes the command not match its description: NSNoScriptError if nothing does, else the error number
// and the argument concerned. GUESS: only declared arguments, all the required ones, and values of the declared
// classes. The argument "" is the direct parameter, which a description does not list.
- (NSInteger)_argumentProblem:(NSString **)name
{
    NSScriptCommandDescription *description = _state->description;
    NSDictionary *arguments = [self arguments];
    for (id key in arguments) {
        *name = key;
        if ([key isEqual:@""])
            continue;
        NSString *type = [key isKindOfClass:[NSString class]] ? [description typeForArgumentWithName:key] : nil;
        id value = [arguments objectForKey:key];
        // A specifier's type is checked once it has been evaluated.
        if (type == nil
            || (![value isKindOfClass:[NSScriptObjectSpecifier class]] && !conformsToType(value, type)))
            return NSArgumentsWrongScriptError;
    }
    for (NSString *key in [description argumentNames]) {
        *name = key;
        if (![description isOptionalArgumentWithName:key] && [arguments objectForKey:key] == nil)
            return NSRequiredArgumentsMissingScriptError;
    }
    return NSNoScriptError;
}

- (BOOL)isWellFormed
{
    NSString *name;
    return _state->description != nil && [self _argumentProblem:&name] == NSNoScriptError;
}

// Suspending applies to a command run by Cocoa scripting's Apple event handling only, and there is none here:
// both methods do nothing, as documented outside it. Event dispatch has to change this.
- (void)suspendExecution
{
}

- (void)resumeExecutionWithResult:(id)result
{
}

- (id)performDefaultImplementation {
    // Documented: the default implementation does nothing and returns nil; command subclasses override it.
    return nil;
}

- (id)executeCommand {
    // Documented: executes the command and returns its result. Receiver specifiers are not evaluated here yet, so
    // the command always runs its default implementation. While it runs it is the thread's current command;
    // the previous one (a command executing another) is restored afterwards, also when the implementation raises.
    NSMutableDictionary *threadDictionary = [[NSThread currentThread] threadDictionary];
    NSScriptCommand *previous = [[threadDictionary objectForKey:kCurrentCommandKey] retain];
    [threadDictionary setObject:self forKey:kCurrentCommandKey];
    @try {
        return [self performDefaultImplementation];
    }
    @finally {
        if (previous != nil) {
            [threadDictionary setObject:previous forKey:kCurrentCommandKey];
        } else {
            [threadDictionary removeObjectForKey:kCurrentCommandKey];
        }
        [previous release];
    }
}

- (instancetype)initWithCoder:(NSCoder *)aDecoder
{
	NSLog(@"[NSScriptCommand initWithCoder:]");
	return [self init];
}

- (void)encodeWithCoder:(NSCoder *)aCoder
{
	NSLog(@"[NSScriptCommand encodeWithCoder:");
}

@end
