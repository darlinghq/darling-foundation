/*
 This file is part of Darling.

 Copyright (C) 2026 Darling Team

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

@class NSDictionary, NSScriptObjectSpecifier, NSString;

NS_ASSUME_NONNULL_BEGIN

@interface NSObject (NSScripting)
// The attributes and to-one relationships of the receiver's script class description, by key.
@property (copy, nullable) NSDictionary *scriptingProperties;
- (nullable id)scriptingValueForSpecifier:(NSScriptObjectSpecifier *)objectSpecifier;
// Both return objects the caller owns, or nil.
- (nullable id)copyScriptingValue:(nullable id)value forKey:(NSString *)key
                   withProperties:(NSDictionary *)properties;
- (nullable id)newScriptingObjectOfClass:(Class)objectClass forValueForKey:(NSString *)key
                       withContentsValue:(nullable id)contentsValue properties:(NSDictionary *)properties;
@end

NS_ASSUME_NONNULL_END
