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

#import <Foundation/NSScriptCommand.h>

@class NSDictionary, NSScriptClassDescription;

// The numbers follow the declaration in Apple's archived class reference.
typedef NS_ENUM(NSUInteger, NSSaveOptions) {
    NSSaveOptionsYes = 0,
    NSSaveOptionsNo,
    NSSaveOptionsAsk
};

@interface NSCreateCommand : NSScriptCommand

@property (retain, readonly) NSScriptClassDescription *createClassDescription;
@property (copy, readonly) NSDictionary *resolvedKeyDictionary;

@end

@interface NSCloneCommand : NSScriptCommand

@property (retain, readonly) NSScriptObjectSpecifier *keySpecifier;

@end

@interface NSDeleteCommand : NSScriptCommand

@property (retain, readonly) NSScriptObjectSpecifier *keySpecifier;

@end

@interface NSMoveCommand : NSScriptCommand

@property (retain, readonly) NSScriptObjectSpecifier *keySpecifier;

@end

@interface NSSetCommand : NSScriptCommand

@property (retain, readonly) NSScriptObjectSpecifier *keySpecifier;

@end

@interface NSCountCommand : NSScriptCommand

@end

@interface NSExistsCommand : NSScriptCommand

@end

@interface NSGetCommand : NSScriptCommand

@end

@interface NSCloseCommand : NSScriptCommand

@property (readonly) NSSaveOptions saveOptions;

@end

@interface NSQuitCommand : NSScriptCommand

@property (readonly) NSSaveOptions saveOptions;

@end
