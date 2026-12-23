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

// The defaults of the scripting methods every object has.

#import <Foundation/NSObjectScripting.h>
#import <Foundation/NSArray.h>
#import <Foundation/NSDictionary.h>
#import <Foundation/NSException.h>
#import <Foundation/NSKeyValueCoding.h>
#import <Foundation/NSNull.h>
#import <Foundation/NSScriptClassDescription.h>
#import <Foundation/NSScriptCoercionHandler.h>
#import <Foundation/NSScriptCommand.h>
#import <Foundation/NSScriptKeyValueCoding.h>
#import <Foundation/NSScriptObjectSpecifiers.h>
#import <Foundation/NSString.h>

#import "NSScriptSuitesPrivate.h"

// The failure goes to the command. Without one there is nobody to tell, so it raises (GUESS).
static void refuse(NSScriptCommand *command, NSInteger number, NSString *reason)
{
    if (command == nil)
        [NSException raise:NSInvalidArgumentException format:@"%@", reason];
    [command _fail:number reason:reason];
}

// Documented: every attribute and to-one relationship, inherited ones included, but not scriptingProperties.
static NSArray *propertyKeys(NSScriptClassDescription *description)
{
    if (description == nil)
        return [NSArray array];
    NSMutableArray *keys = [NSMutableArray arrayWithArray:[description attributeKeys]];
    [keys addObjectsFromArray:[description toOneRelationshipKeys]];
    [keys removeObject:@"scriptingProperties"];
    return keys;
}

// NO, and refused, unless every key is a writable property of the class.
static BOOL writableKeys(NSScriptClassDescription *description, NSDictionary *properties, NSScriptCommand *command)
{
    NSArray *keys = propertyKeys(description);
    for (id key in properties) {
        if (![keys containsObject:key] || ![description hasWritablePropertyForKey:key]) {
            refuse(command, NSOperationNotSupportedForKeyScriptError, @"The properties cannot all be set.");
            return NO;
        }
    }
    return YES;
}

// A list is a value only where the declared class is an array: _NSScriptValueConformsToType takes one for any
// class if its elements fit, so an empty one always.
BOOL _NSScriptValueFitsProperty(id value, NSString *type)
{
    if ([value isKindOfClass:[NSArray class]]) {
        NSRange bracket = [type rangeOfString:@"<"];
        NSString *name = bracket.location != NSNotFound ? [type substringToIndex:bracket.location] : type;
        if (![NSClassFromString(name) isSubclassOfClass:[NSArray class]])
            return NO;
    }
    return type == nil || _NSScriptValueConformsToType(value, type);
}

// Documented: what a command passes to -setScriptingProperties: is coerced already. GUESS: one bad key or value
// refuses them all.
NSDictionary *_NSScriptCoercedProperties(id object, NSDictionary *properties, NSScriptCommand *command)
{
    if (![properties isKindOfClass:[NSDictionary class]]) {
        refuse(command, NSArgumentsWrongScriptError, @"The properties are not a record.");
        return nil;
    }
    NSScriptClassDescription *description = [NSScriptClassDescription classDescriptionForClass:[object class]];
    if (!writableKeys(description, properties, command))
        return nil;
    NSMutableDictionary *values = [NSMutableDictionary dictionary];
    for (NSString *key in properties) {
        id value = [properties objectForKey:key];
        if (value != [NSNull null]) {
            value = [object coerceValue:value forKey:key];
            if (value == nil || !_NSScriptValueFitsProperty(value, [description typeForKey:key])) {
                refuse(command, NSArgumentsWrongScriptError, @"A property value is of the wrong type.");
                return nil;
            }
        }
        [values setObject:value forKey:key];
    }
    return values;
}

// Gives an object just made its properties, coerced here as these hooks get them uncoerced, and says whether it
// may be used.
static BOOL takeProperties(id object, NSDictionary *properties)
{
    NSScriptCommand *command = [NSScriptCommand currentCommand];
    if ([properties count] != 0) {
        NSDictionary *values = _NSScriptCoercedProperties(object, properties, command);
        if (values == nil)
            return NO;
        [object setScriptingProperties:values];
    }
    return [command scriptErrorNumber] == NSNoScriptError;
}

// An object that was there before the properties were asked for must not be changed by them.
static void refuseExisting(void)
{
    [[NSScriptCommand currentCommand] _fail:NSOperationNotSupportedForKeyScriptError
                                     reason:@"The object cannot be given properties without changing another."];
}

// A copy the caller owns, or nil with the current command failed. It is autoreleased until it is returned, so a
// setter that raises leaks nothing.
static id newCopy(id object, NSDictionary *properties)
{
    id copy = [object respondsToSelector:@selector(copyWithZone:)] ? [[object copyWithZone:NULL] autorelease] : nil;
    if (copy == nil) {
        [[NSScriptCommand currentCommand] _fail:NSInternalScriptError reason:@"An object cannot be copied."];
        return nil;
    }
    // GUESS: an immutable object is its own copy, and giving that properties would change the original.
    if (copy == object && [properties count] != 0) {
        refuseExisting();
        return nil;
    }
    return takeProperties(copy, properties) ? [copy retain] : nil;
}

@implementation NSObject (NSScripting)

// QUIRK: an object without a script class description has an empty dictionary, not nil. Black-box observation
// on macOS 10.14.4 and 26.7.3. Test: "no description, no properties" in tests/nsobjectscripting.m.
// GUESS: a property without a value is NSNull, as -dictionaryWithValuesForKeys: has it. Documented: exceptions from the getters pass through.
// https://developer.apple.com/documentation/objectivec/nsobject-swift.class/scriptingproperties
// https://developer.apple.com/library/archive/releasenotes/Foundation/RN-FoundationOlderNotes/index.html
- (NSDictionary *)scriptingProperties
{
    NSScriptClassDescription *description = [NSScriptClassDescription classDescriptionForClass:[self class]];
    if (description == nil)
        return [NSDictionary dictionary];
    NSMutableDictionary *properties = [NSMutableDictionary dictionary];
    for (NSString *key in propertyKeys(description)) {
        id value = [self valueForKey:key];
        [properties setObject:value != nil ? value : [NSNull null] forKey:key];
    }
    return properties;
}

// Documented (release notes): the values are coerced already and are set as they are, NSNull as nil. GUESS: one
// key that is no writable property, and nothing is set. A setter that raises leaves the earlier ones set; the
// pages say nothing about all or nothing.
// https://developer.apple.com/library/archive/releasenotes/Foundation/RN-FoundationOlderNotes/index.html
- (void)setScriptingProperties:(NSDictionary *)properties
{
    NSScriptClassDescription *description = [NSScriptClassDescription classDescriptionForClass:[self class]];
    if (!writableKeys(description, properties, [NSScriptCommand currentCommand]))
        return;
    for (NSString *key in properties) {
        id value = [properties objectForKey:key];
        [self setValue:value != [NSNull null] ? value : nil forKey:key];
    }
}

// The specifier is evaluated with the receiver as its container, and records its own errors. Evaluation sends
// this method only to a class that overrides it, and this default does not send it again.
// https://developer.apple.com/documentation/objectivec/nsobject-swift.class/scriptingvalue(for:)
- (id)scriptingValueForSpecifier:(NSScriptObjectSpecifier *)objectSpecifier
{
    return [objectSpecifier _objectsWithoutAskingContainer:self];
}

// Documented: copyWithZone:, sent to the value or to each object of a list, then the properties are set.
// GUESS: one object that fails gives nil for the whole list.
// https://developer.apple.com/documentation/objectivec/nsobject-swift.class/copyscriptingvalue(_:forkey:withproperties:)
// https://developer.apple.com/library/archive/releasenotes/Foundation/RN-FoundationOlderNotes/index.html
- (id)copyScriptingValue:(id)value forKey:(NSString *)key withProperties:(NSDictionary *)properties
{
    if (![value isKindOfClass:[NSArray class]])
        return newCopy(value, properties);
    NSMutableArray *copies = [NSMutableArray array];
    for (id object in value) {
        id copy = newCopy(object, properties);
        if (copy == nil)
            return nil;
        [copies addObject:copy];
        [copy release];
    }
    return [copies retain];
}

// Documented: alloc and init, or with a contents value the coercion handler's conversion of it to the class, then
// the properties are set. GUESS: a contents value that is already of the class is the object itself, so it takes
// no properties.
// https://developer.apple.com/documentation/objectivec/nsobject-swift.class/newscriptingobject(of:forvalueforkey:withcontentsvalue:properties:)
// https://developer.apple.com/documentation/foundation/nscreatecommand
- (id)newScriptingObjectOfClass:(Class)objectClass forValueForKey:(NSString *)key withContentsValue:(id)contentsValue
                     properties:(NSDictionary *)properties
{
    id object = nil;
    // The handler returns the value itself for no class.
    if (objectClass != Nil)
        object = contentsValue != nil
            ? [[NSScriptCoercionHandler sharedCoercionHandler] coerceValue:contentsValue toClass:objectClass]
            : [[[objectClass allocWithZone:NULL] init] autorelease];
    if (object == nil) {
        [[NSScriptCommand currentCommand] _fail:NSInternalScriptError reason:@"The object could not be made."];
        return nil;
    }
    if (object == contentsValue && [properties count] != 0) {
        refuseExisting();
        return nil;
    }
    return takeProperties(object, properties) ? [object retain] : nil;
}

@end
