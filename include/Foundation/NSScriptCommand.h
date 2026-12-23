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

#import <Foundation/NSObject.h>

@class NSAppleEventDescriptor, NSDictionary, NSScriptCommandDescription, NSScriptObjectSpecifier, NSString;

// The numbers follow the declaration in Apple's archived class reference.
CF_ENUM(NSInteger) {
    NSNoScriptError = 0,
    NSReceiverEvaluationScriptError,
    NSKeySpecifierEvaluationScriptError,
    NSArgumentEvaluationScriptError,
    NSReceiversCantHandleCommandScriptError,
    NSRequiredArgumentsMissingScriptError,
    NSArgumentsWrongScriptError,
    NSUnknownKeyScriptError,
    NSInternalScriptError,
    NSOperationNotSupportedForKeyScriptError,
    NSCannotCreateScriptCommandError
};

@interface NSScriptCommand : NSObject <NSCoding>
{
    struct _NSScriptCommandState *_state;
}

- (instancetype)initWithCommandDescription:(NSScriptCommandDescription *)commandDescription;

// Documented as returning nil when no command is being executed; not marked nullable because this header has no nullability annotations at all.
+ (NSScriptCommand *)currentCommand;
- (id)performDefaultImplementation;
- (id)executeCommand;
- (void)suspendExecution;
- (void)resumeExecutionWithResult:(id)result;

@property (retain, readonly) NSScriptCommandDescription *commandDescription;
@property (retain) id directParameter;
@property (retain) NSScriptObjectSpecifier *receiversSpecifier;
@property (copy) NSDictionary *arguments;
@property (copy, readonly) NSDictionary *evaluatedArguments;
@property (retain, readonly) id evaluatedReceivers;
@property (readonly, getter=isWellFormed) BOOL wellFormed;
@property NSInteger scriptErrorNumber;
@property (copy) NSString *scriptErrorString;
@property (retain) NSAppleEventDescriptor *scriptErrorOffendingObjectDescriptor;
@property (retain) NSAppleEventDescriptor *scriptErrorExpectedTypeDescriptor;
@property (copy, readonly) NSAppleEventDescriptor *appleEvent;

@end
