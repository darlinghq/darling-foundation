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

#import <Foundation/NSClassDescription.h>
#include <MacTypes.h>

@class NSScriptCommandDescription;

@interface NSScriptClassDescription : NSClassDescription
{
    struct _NSScriptClassDescriptionState *_state;
}

- (instancetype)initWithSuiteName:(NSString *)suiteName className:(NSString *)className dictionary:(NSDictionary *)classDeclaration;
+ (NSScriptClassDescription *)classDescriptionForClass:(Class)aClass;
- (BOOL)matchesAppleEventCode:(FourCharCode)appleEventCode;
- (NSString *)typeForKey:(NSString *)key;
- (NSScriptClassDescription *)classDescriptionForKey:(NSString *)key;
- (FourCharCode)appleEventCodeForKey:(NSString *)key;
- (NSString *)keyWithAppleEventCode:(FourCharCode)appleEventCode;
- (BOOL)hasPropertyForKey:(NSString *)key;
- (BOOL)hasReadablePropertyForKey:(NSString *)key;
- (BOOL)hasWritablePropertyForKey:(NSString *)key;
- (BOOL)hasOrderedToManyRelationshipForKey:(NSString *)key;
- (BOOL)isReadOnlyKey:(NSString *)key;
- (BOOL)isLocationRequiredToCreateForKey:(NSString *)toManyRelationshipKey;
- (BOOL)supportsCommand:(NSScriptCommandDescription *)commandDescription;
- (SEL)selectorForCommand:(NSScriptCommandDescription *)commandDescription;

@property (copy, readonly) NSString *suiteName;
@property (copy, readonly) NSString *className;
@property (copy, readonly) NSString *implementationClassName;
@property (readonly) FourCharCode appleEventCode;
@property (retain, readonly) NSScriptClassDescription *superclassDescription;
@property (copy, readonly) NSString *defaultSubcontainerAttributeKey;

@end

// Declared here for FourCharCode; the other NSObject scripting methods are in NSObjectScripting.h.
@interface NSObject (NSScriptClassCode)
@property (readonly) FourCharCode classCode;
@end
