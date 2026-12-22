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
#import <Foundation/NSCoder.h>
#import <Foundation/NSException.h>
#import <Foundation/NSInvocation.h>
#import <Foundation/NSMethodSignature.h>
#import <Foundation/NSNull.h>
#import <Foundation/NSScriptClassDescription.h>
#import <Foundation/NSScriptCommandDescription.h>
#import <Foundation/NSScriptObjectSpecifiers.h>
#import <Foundation/NSString.h>
#import <Foundation/NSThread.h>
#import <Foundation/NSDictionary.h>

#include <stdlib.h>
#include <string.h>

#import "NSScriptSuitesPrivate.h"

struct _NSScriptCommandState {
    NSScriptCommandDescription *description;
    id directParameter;
    NSScriptObjectSpecifier *receiversSpecifier;
    // For the standard commands: their subclasses must stay the size of this class.
    NSScriptObjectSpecifier *keySpecifier;
    NSDictionary *arguments;
    // GUESS: kept once evaluated, as the command may change what the specifiers would find.
    NSDictionary *evaluatedArguments;
    id evaluatedReceivers;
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
BOOL _NSScriptValueConformsToType(id value, NSString *type)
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
        if (!_NSScriptValueConformsToType(element, type))
            return NO;
    }
    return YES;
}

static void addReceivers(id value, NSMutableArray *list)
{
    if ([value isKindOfClass:[NSArray class]]) {
        for (id element in value)
            addReceivers(element, list);
    } else if (value != nil && value != [NSNull null]) {
        [list addObject:value];
    }
}

// The receivers one by one: those of several containers come as nested arrays, with NSNull where one had none.
NSArray *_NSScriptFlatList(id receivers)
{
    NSMutableArray *list = [NSMutableArray array];
    addReceivers(receivers, list);
    return list;
}

// The type without qualifiers such as the one oneway adds.
static char plainType(const char *type)
{
    while (*type != '\0' && strchr("rnNoORV", *type) != NULL)
        type++;
    return *type;
}

// An invocation of a receiver's handler for a command, or nil if it has no method of a usable form.
static NSInvocation *handlerInvocation(id receiver, SEL selector)
{
    if (![receiver respondsToSelector:selector])
        return nil;
    NSMethodSignature *signature = [receiver methodSignatureForSelector:selector];
    if (signature == nil || [signature numberOfArguments] != 3)
        return nil;
    char result = plainType([signature methodReturnType]);
    if (plainType([signature getArgumentTypeAtIndex:2]) != '@' || (result != '@' && result != 'v'))
        return nil;
    NSInvocation *invocation = [NSInvocation invocationWithMethodSignature:signature];
    [invocation setTarget:receiver];
    [invocation setSelector:selector];
    return invocation;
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
        [_state->keySpecifier release];
        [_state->arguments release];
        [_state->evaluatedArguments release];
        [_state->evaluatedReceivers release];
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
    setObject(&_state->evaluatedReceivers, nil);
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
    setObject(&_state->evaluatedArguments, nil);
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

- (NSScriptObjectSpecifier *)_keySpecifier
{
    return _state->keySpecifier;
}

- (void)_setKeySpecifier:(NSScriptObjectSpecifier *)specifier
{
    setObject(&_state->keySpecifier, specifier);
}

- (BOOL)_acceptsMissingReceivers:(NSInteger)specifierError
{
    return NO;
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
            || (![value isKindOfClass:[NSScriptObjectSpecifier class]] && !_NSScriptValueConformsToType(value, type)))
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

// The first failure of a command is the one kept. GUESS: also from an earlier evaluation, and the number and
// message chosen for each failure.
- (void)_fail:(NSInteger)number reason:(NSString *)reason
{
    if (_state->errorNumber != NSNoScriptError)
        return;
    [self setScriptErrorNumber:number];
    if (_state->errorString == nil)
        [self setScriptErrorString:reason];
}

- (NSDictionary *)evaluatedArguments
{
    if (_state->evaluatedArguments != nil)
        return _state->evaluatedArguments;
    // GUESS: a command without a description has no types to evaluate by, which is an internal error.
    if (_state->description == nil) {
        [self _fail:NSInternalScriptError reason:@"The command has no description."];
        return nil;
    }
    NSString *name = nil;
    NSInteger problem = [self _argumentProblem:&name];
    if (problem != NSNoScriptError) {
        [self _fail:problem reason:[NSString stringWithFormat:@"The argument \"%@\" is missing or wrong.", name]];
        return nil;
    }

    NSDictionary *arguments = [self arguments];
    NSMutableDictionary *evaluated = [NSMutableDictionary dictionary];
    // In order, so that the failure reported does not vary.
    for (NSString *key in [[arguments allKeys] sortedArrayUsingSelector:@selector(compare:)]) {
        id value = [arguments objectForKey:key];
        if ([value isKindOfClass:[NSScriptObjectSpecifier class]]) {
            NSScriptObjectSpecifier *specifier = value;
            value = [specifier objectsByEvaluatingSpecifier];
            // GUESS: a failure over only some containers fails the argument too.
            if (value == nil || [specifier evaluationErrorNumber] != NSNoSpecifierError) {
                [self _fail:NSArgumentEvaluationScriptError
                     reason:[NSString stringWithFormat:@"The argument \"%@\" could not be found.", key]];
                return nil;
            }
            if (![key isEqualToString:@""]
                && !_NSScriptValueConformsToType(value, [_state->description typeForArgumentWithName:key])) {
                [self _fail:NSArgumentsWrongScriptError
                     reason:[NSString stringWithFormat:@"The argument \"%@\" is of the wrong type.", key]];
                return nil;
            }
        }
        [evaluated setObject:value forKey:key];
    }
    _state->evaluatedArguments = [evaluated copy];
    return _state->evaluatedArguments;
}

// The objects the receivers specifier names, whether or not they accept the command.
- (id)_receivers
{
    if (_state->evaluatedReceivers != nil || _state->receiversSpecifier == nil)
        return _state->evaluatedReceivers;
    id receivers = [_state->receiversSpecifier objectsByEvaluatingSpecifier];
    NSInteger error = [_state->receiversSpecifier evaluationErrorNumber];
    if (receivers == nil || error != NSNoSpecifierError) {
        if (![self _acceptsMissingReceivers:error])
            [self _fail:NSReceiverEvaluationScriptError reason:@"The receivers could not be found."];
        return nil;
    }
    _state->evaluatedReceivers = [receivers retain];
    return receivers;
}

// GUESS: the value is what the specifier gives, so from several containers it is nested.
- (id)evaluatedReceivers
{
    id receivers = [self _receivers];
    // GUESS: the page of this method gives nil for a receiver that does not accept the command, and that of
    // -performDefaultImplementation has that method run when the receivers' classes do not support it. So that
    // an override can still work on them, only a command without its own default implementation is refused.
    // https://developer.apple.com/documentation/foundation/nsscriptcommand/evaluatedreceivers
    // https://developer.apple.com/documentation/foundation/nsscriptcommand/performdefaultimplementation()
    if (receivers == nil || _state->description == nil
        || [self methodForSelector:@selector(performDefaultImplementation)]
            != [NSScriptCommand instanceMethodForSelector:@selector(performDefaultImplementation)])
        return receivers;
    // GUESS: a receiver accepts the command if its script class lists it, and all of several must.
    for (id receiver in _NSScriptFlatList(receivers)) {
        if (![[NSScriptClassDescription classDescriptionForClass:[receiver class]]
                supportsCommand:_state->description]) {
            [self _fail:NSReceiversCantHandleCommandScriptError reason:@"The receivers do not support the command."];
            return nil;
        }
    }
    return receivers;
}

// Runs the receivers' handlers if their classes name them, else the default implementation.
- (id)_performWithReceivers:(id)receivers
{
    BOOL several = [receivers isKindOfClass:[NSArray class]];
    // A list of its own, so that a handler that removes a later receiver from its collection does not free it.
    NSArray *list = _NSScriptFlatList(receivers);
    NSMutableArray *invocations = [NSMutableArray array];
    for (id receiver in list) {
        SEL selector = [[NSScriptClassDescription classDescriptionForClass:[receiver class]]
            selectorForCommand:_state->description];
        if (selector == NULL)
            continue;
        NSInvocation *invocation = handlerInvocation(receiver, selector);
        if (invocation == nil) {
            [self _fail:NSReceiversCantHandleCommandScriptError reason:@"A receiver does not implement its handler."];
            return nil;
        }
        [invocations addObject:invocation];
    }
    // GUESS: a command that is no subclass also runs this, doing nothing without an error, if its receivers do not
    // list it. Asked for its receivers, it says they cannot handle it.
    if ([invocations count] == 0)
        return [self performDefaultImplementation];
    // GUESS: nothing is run if only some have a handler; the Cocoa Scripting Guide leaves the outcome for such
    // mixed receivers open.
    if ([invocations count] != [list count]) {
        [self _fail:NSReceiversCantHandleCommandScriptError reason:@"Only some receivers have a handler."];
        return nil;
    }

    NSScriptCommand *command = self;
    NSMutableArray *results = [NSMutableArray array];
    BOOL any = NO;
    for (NSInvocation *invocation in invocations) {
        [invocation setArgument:&command atIndex:2];
        [invocation invoke];
        id result = nil;
        if (plainType([[invocation methodSignature] methodReturnType]) == '@')
            [invocation getReturnValue:&result];
        any = any || result != nil;
        [results addObject:result != nil ? result : [NSNull null]];
        // Documented: an error stops the command from reaching more receivers.
        if (_state->errorNumber != NSNoScriptError)
            break;
    }
    // GUESS: several receivers give a flat array of their results, NSNull standing for none, or nil if none had one.
    if (!any)
        return nil;
    return several ? results : [results objectAtIndex:0];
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
    // Documented: executes the command and returns its result, after evaluating its specifiers and checking its
    // arguments. A command without a description runs its default implementation only. While it runs it is the thread's current command;
    // the previous one (a command executing another) is restored afterwards, also when the implementation raises.
    NSMutableDictionary *threadDictionary = [[NSThread currentThread] threadDictionary];
    NSScriptCommand *previous = [[threadDictionary objectForKey:kCurrentCommandKey] retain];
    [threadDictionary setObject:self forKey:kCurrentCommandKey];
    @try {
        // GUESS: an execution starts without the error of an earlier one, or of an earlier question.
        [self setScriptErrorNumber:NSNoScriptError];
        [self setScriptErrorString:nil];
        [self setScriptErrorOffendingObjectDescriptor:nil];
        [self setScriptErrorExpectedTypeDescriptor:nil];
        if (_state->description == nil)
            return [self performDefaultImplementation];
        if ([self evaluatedArguments] == nil)
            return nil;
        id receivers = [self _receivers];
        if (receivers == nil && _state->receiversSpecifier != nil
            && ![self _acceptsMissingReceivers:[_state->receiversSpecifier evaluationErrorNumber]])
            return nil;
        return [self _performWithReceivers:receivers];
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

// Only keyed archives are supported: the description, the receivers specifier, the direct parameter and the
// arguments. Errors and evaluated values are not kept. GUESS: the keys are Darling's own, and an archive that
// is damaged, or in which the command holds itself, gives nil.
- (instancetype)initWithCoder:(NSCoder *)coder
{
    if (![coder allowsKeyedCoding])
        [NSException raise:NSInvalidArgumentException format:@"Script commands need a keyed coder"];
    self = [self init];
    if (self == nil)
        return nil;

    id description = [coder decodeObjectOfClass:[NSScriptCommandDescription class] forKey:@"DSDescription"];
    id receivers = [coder decodeObjectOfClass:[NSScriptObjectSpecifier class] forKey:@"DSReceivers"];
    id keySpecifier = [coder decodeObjectOfClass:[NSScriptObjectSpecifier class] forKey:@"DSKeySpecifier"];
    id direct = [coder decodeObjectForKey:@"DSDirectParameter"];
    id arguments = [coder decodeObjectForKey:@"DSArguments"];
    BOOL valid = (description != nil ? [description isKindOfClass:[NSScriptCommandDescription class]]
                                     : ![coder containsValueForKey:@"DSDescription"])
        && (receivers != nil ? [receivers isKindOfClass:[NSScriptObjectSpecifier class]]
                             : ![coder containsValueForKey:@"DSReceivers"])
        && (keySpecifier != nil ? [keySpecifier isKindOfClass:[NSScriptObjectSpecifier class]]
                                : ![coder containsValueForKey:@"DSKeySpecifier"])
        && (direct != nil || ![coder containsValueForKey:@"DSDirectParameter"])
        && direct != self
        && [arguments isKindOfClass:[NSDictionary class]];
    if (valid) {
        for (id key in arguments)
            valid = valid && [key isKindOfClass:[NSString class]] && [arguments objectForKey:key] != self;
    }
    if (!valid) {
        [self release];
        return nil;
    }

    // -init may be a subclass's that gave a description, and the standard commands split a specifier that is
    // set, which the archived one already was.
    setObject(&_state->description, description);
    setObject(&_state->receiversSpecifier, receivers);
    setObject(&_state->keySpecifier, keySpecifier);
    [self setDirectParameter:direct];
    [self setArguments:arguments];
    return self;
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    if (![coder allowsKeyedCoding])
        [NSException raise:NSInvalidArgumentException format:@"Script commands need a keyed coder"];
    if (_state->description != nil)
        [coder encodeObject:_state->description forKey:@"DSDescription"];
    if (_state->receiversSpecifier != nil)
        [coder encodeObject:_state->receiversSpecifier forKey:@"DSReceivers"];
    if (_state->keySpecifier != nil)
        [coder encodeObject:_state->keySpecifier forKey:@"DSKeySpecifier"];
    if (_state->directParameter != nil)
        [coder encodeObject:_state->directParameter forKey:@"DSDirectParameter"];
    // Always there, so that an archive without it is known to be damaged.
    [coder encodeObject:[self arguments] forKey:@"DSArguments"];
}

@end
