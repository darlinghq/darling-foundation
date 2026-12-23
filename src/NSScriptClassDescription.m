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
#import <Foundation/NSValue.h>
#import <Foundation/NSScriptCommandDescription.h>
#import <Foundation/NSScriptSuiteRegistry.h>
#import <Foundation/NSSet.h>
#import <Foundation/NSString.h>

#import <objc/runtime.h>

#include <stdlib.h>

#import "NSScriptSuitesPrivate.h"

// The property sections of a class declaration, in the order in which they are searched.
// GUESS: a key listed in two sections of one declaration counts as the first of these.
enum { kAttributes, kToOne, kToMany, kSectionCount };
static NSString *const kSections[kSectionCount] = { @"Attributes", @"ToOneRelationships", @"ToManyRelationships" };

struct _NSScriptClassDescriptionState {
    NSString *suiteName;
    NSString *className;
    FourCharCode appleEventCode;
    NSString *superclassName;
    NSString *defaultSubcontainerAttributeKey;
    NSDictionary *properties[kSectionCount]; // key -> parsed entry
    NSDictionary *commands;                  // supported command -> method name, "" for the default
    NSMutableSet *synonymCodes;              // guarded by @synchronized on the description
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

    for (NSUInteger section = 0; section < kSectionCount; section++) {
        NSDictionary *entries = [declaration objectForKey:kSections[section]];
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

// Copies what is used, so that the caller may change its dictionaries and strings afterwards.
static NSDictionary *parseProperties(NSDictionary *entries, NSUInteger section, NSString *className)
{
    NSMutableDictionary *properties = [NSMutableDictionary dictionary];
    for (id key in entries) {
        NSDictionary *entry = [entries objectForKey:key];
        id type = [entry objectForKey:@"Type"];
        FourCharCode code = _NSScriptFourCharCode([entry objectForKey:@"AppleEventCode"]);
        id readOnly = [entry objectForKey:@"ReadOnly"];
        id location = [entry objectForKey:@"LocationRequiredToCreate"];
        // GUESS: a key that is not a string, an incomplete entry and one with a flag that has no truth value are
        // skipped; the class is still created.
        if (![key isKindOfClass:[NSString class]] || ![type isKindOfClass:[NSString class]] || code == 0
            || (readOnly != nil && ![readOnly respondsToSelector:@selector(boolValue)])
            || (location != nil && ![location respondsToSelector:@selector(boolValue)])) {
            NSLog(@"NSScriptClassDescription: skipped property %@ of class %@", key, className);
            continue;
        }
        // GUESS: without the entry a to-many key requires a location, so nothing goes where nobody chose.
        BOOL needsLocation = section == kToMany && (location == nil || [location boolValue]);
        NSDictionary *property = [NSDictionary dictionaryWithObjectsAndKeys:[[type copy] autorelease], @"Type",
                                      [NSNumber numberWithUnsignedInt:code], @"AppleEventCode",
                                      [NSNumber numberWithUnsignedInteger:section], @"Section",
                                      [NSNumber numberWithBool:[readOnly boolValue]], @"ReadOnly",
                                      [NSNumber numberWithBool:needsLocation], @"LocationRequiredToCreate", nil];
        [properties setObject:property forKey:key];
    }
    return properties;
}

// The entries of SupportedCommands whose command and method are strings.
static NSDictionary *parseCommands(NSDictionary *entries, NSString *className)
{
    NSMutableDictionary *commands = [NSMutableDictionary dictionary];
    for (id name in entries) {
        id method = [entries objectForKey:name];
        if ([name isKindOfClass:[NSString class]] && [method isKindOfClass:[NSString class]])
            [commands setObject:[[method copy] autorelease] forKey:name];
        else
            NSLog(@"NSScriptClassDescription: skipped command %@ of class %@", name, className);
    }
    return commands;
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
    for (NSUInteger section = 0; section < kSectionCount; section++)
        _state->properties[section] = [parseProperties([classDeclaration objectForKey:kSections[section]], section, className) retain];

    _state->commands = [parseCommands([classDeclaration objectForKey:@"SupportedCommands"], className) retain];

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
        for (NSUInteger section = 0; section < kSectionCount; section++)
            [_state->properties[section] release];
        [_state->commands release];
        [_state->synonymCodes release];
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
    if (appleEventCode == 0)
        return NO;
    // Through the accessor, which a subclass may override; only synonyms need the state.
    if (appleEventCode == [self appleEventCode])
        return YES;
    if (_state == NULL)
        return NO;
    @synchronized (self) {
        return [_state->synonymCodes containsObject:[NSNumber numberWithUnsignedInt:appleEventCode]];
    }
}

- (NSString *)_toManyKeyForClass:(NSScriptClassDescription *)inserted
{
    for (NSScriptClassDescription *wanted in [inserted _superclassChain]) {
        NSString *match = nil;
        NSUInteger matches = 0;
        for (NSString *key in [self toManyRelationshipKeys]) {
            if ([self classDescriptionForKey:key] == wanted) {
                match = key;
                matches++;
            }
        }
        if (matches != 0)
            return matches == 1 ? match : nil;
    }
    return nil;
}

- (void)_addSynonymCode:(FourCharCode)code
{
    if (_state == NULL)
        return;
    @synchronized (self) {
        if (_state->synonymCodes == nil)
            _state->synonymCodes = [[NSMutableSet alloc] init];
        [_state->synonymCodes addObject:[NSNumber numberWithUnsignedInt:code]];
    }
}

// Looked up on every call: the superclass may be registered after the receiver.
- (NSScriptClassDescription *)_namedSuperclassDescription
{
    if (_state == NULL || _state->superclassName == nil)
        return nil;
    return [[NSScriptSuiteRegistry sharedScriptSuiteRegistry] _classDescriptionNamed:_state->superclassName
                                                                             inSuite:_state->suiteName
                                                                           excluding:self];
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

- (NSDictionary *)_ownPropertyForKey:(NSString *)key
{
    if (_state == NULL)
        return nil;
    for (NSUInteger section = 0; section < kSectionCount; section++) {
        NSDictionary *property = [_state->properties[section] objectForKey:key];
        if (property != nil)
            return property;
    }
    return nil;
}

// The entry of the first description in a superclass chain that lists the key.
static NSDictionary *propertyInChain(NSArray *chain, NSString *key)
{
    for (NSScriptClassDescription *description in chain) {
        NSDictionary *property = [description _ownPropertyForKey:key];
        if (property != nil)
            return property;
    }
    return nil;
}

- (NSDictionary *)_propertyForKey:(NSString *)key
{
    return propertyInChain([self _superclassChain], key);
}

- (NSString *)typeForKey:(NSString *)key
{
    return [[self _propertyForKey:key] objectForKey:@"Type"];
}

- (FourCharCode)appleEventCodeForKey:(NSString *)key
{
    return [[[self _propertyForKey:key] objectForKey:@"AppleEventCode"] unsignedIntValue];
}

- (NSString *)keyWithAppleEventCode:(FourCharCode)appleEventCode
{
    // One chain for the whole walk: another thread may register a superclass again.
    NSArray *chain = [self _superclassChain];
    for (NSScriptClassDescription *description in chain) {
        if (description->_state == NULL)
            continue;
        // GUESS: of two keys with one code, attributes come before to-one and to-many, then keys in order.
        for (NSUInteger section = 0; section < kSectionCount; section++) {
            NSDictionary *properties = description->_state->properties[section];
            for (NSString *key in [[properties allKeys] sortedArrayUsingSelector:@selector(compare:)]) {
                NSDictionary *property = [properties objectForKey:key];
                // An entry hidden by a nearer one does not count.
                if ([[property objectForKey:@"AppleEventCode"] unsignedIntValue] == appleEventCode
                    && propertyInChain(chain, key) == property)
                    return key;
            }
        }
    }
    return nil;
}

- (NSScriptClassDescription *)classDescriptionForKey:(NSString *)key
{
    for (NSScriptClassDescription *description in [self _superclassChain]) {
        NSString *type = [[description _ownPropertyForKey:key] objectForKey:@"Type"];
        if (type == nil)
            continue;
        // GUESS: what follows "<" does not belong to the class name.
        NSRange bracket = [type rangeOfString:@"<"];
        if (bracket.location != NSNotFound)
            type = [type substringToIndex:bracket.location];
        // GUESS: an inherited Type is looked up starting with the suite of the class that declares the key.
        return [[NSScriptSuiteRegistry sharedScriptSuiteRegistry] _classDescriptionNamed:type
                                                                                 inSuite:[description suiteName]
                                                                               excluding:nil];
    }
    return nil;
}

// GUESS: a to-many key is a property too, and every property can be read.
- (BOOL)hasPropertyForKey:(NSString *)key
{
    return [self _propertyForKey:key] != nil;
}

- (BOOL)hasReadablePropertyForKey:(NSString *)key
{
    return [self hasPropertyForKey:key];
}

- (BOOL)hasWritablePropertyForKey:(NSString *)key
{
    // GUESS: every listed key that is not read only can be written.
    NSDictionary *property = [self _propertyForKey:key];
    return property != nil && ![[property objectForKey:@"ReadOnly"] boolValue];
}

- (BOOL)isReadOnlyKey:(NSString *)key
{
    // GUESS: ReadOnly counts for a to-many key as it does for a property.
    return [[[self _propertyForKey:key] objectForKey:@"ReadOnly"] boolValue];
}

- (BOOL)hasOrderedToManyRelationshipForKey:(NSString *)key
{
    // GUESS: every to-many relationship is ordered.
    NSDictionary *property = [self _propertyForKey:key];
    return property != nil && [[property objectForKey:@"Section"] unsignedIntegerValue] == kToMany;
}

- (BOOL)isLocationRequiredToCreateForKey:(NSString *)toManyRelationshipKey
{
    // GUESS: NO for an unknown key and for one that is not to-many.
    return [[[self _propertyForKey:toManyRelationshipKey] objectForKey:@"LocationRequiredToCreate"] boolValue];
}

// GUESS: inherited keys come first, each key is listed once, and no keys make an empty array.
- (NSArray *)_keysInSection:(NSUInteger)section
{
    NSMutableArray *keys = [NSMutableArray array];
    NSArray *chain = [self _superclassChain];
    for (NSScriptClassDescription *description in [chain reverseObjectEnumerator]) {
        if (description->_state == NULL)
            continue;
        for (NSString *key in description->_state->properties[section]) {
            // A nearer entry may have moved the key to another section.
            if (![keys containsObject:key]
                && [[propertyInChain(chain, key) objectForKey:@"Section"] unsignedIntegerValue] == section)
                [keys addObject:key];
        }
    }
    return keys;
}

- (NSArray *)attributeKeys
{
    return [self _keysInSection:kAttributes];
}

- (NSArray *)toOneRelationshipKeys
{
    return [self _keysInSection:kToOne];
}

- (NSArray *)toManyRelationshipKeys
{
    return [self _keysInSection:kToMany];
}

// The method name listed for a command by the receiver or else a superclass, or nil if none lists it. A
// command of another suite than the listing class's is written "Suite.command".
- (NSString *)_methodForCommand:(NSScriptCommandDescription *)commandDescription
{
    NSString *suiteName = [commandDescription suiteName], *commandName = [commandDescription commandName];
    if (suiteName == nil || commandName == nil)
        return nil;
    NSString *qualified = [NSString stringWithFormat:@"%@.%@", suiteName, commandName];
    for (NSScriptClassDescription *description in [self _superclassChain]) {
        if (description->_state == NULL)
            continue;
        NSString *method = [description->_state->commands objectForKey:qualified];
        if (method == nil && [description->_state->suiteName isEqualToString:suiteName])
            method = [description->_state->commands objectForKey:commandName];
        if (method != nil)
            return method;
    }
    return nil;
}

- (BOOL)supportsCommand:(NSScriptCommandDescription *)commandDescription
{
    return [self _methodForCommand:commandDescription] != nil;
}

- (SEL)selectorForCommand:(NSScriptCommandDescription *)commandDescription
{
    // GUESS: a nearer entry asking for the default implementation hides an inherited method.
    NSString *method = [self _methodForCommand:commandDescription];
    return [method length] != 0 ? NSSelectorFromString(method) : NULL;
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

@end
