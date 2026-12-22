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

// NSObject scripting key-value coding (NSScriptKeyValueCoding): index, name and unique-ID access to to-many
// properties, and their insertion, removal and replacement. Each method uses the scripting accessor the Cocoa
// scripting accessor naming convention gives when the receiver implements it (-valueIn<Key>AtIndex:,
// -valueIn<Key>WithName:, -valueIn<Key>WithUniqueID:, -insertIn<Key>:atIndex:, -insertIn<Key>:, -removeFrom<Key>AtIndex:,
// -replaceIn<Key>:atIndex:), and otherwise goes through the mutable array proxy of the key.
// QUIRK: the accessor names are the Cocoa scripting conventions; what a class without them gets was probed on macOS
// 26.7.3 (evidence tier 2). -valueAtIndex:inPropertyWithKey:, -insertValue:atIndex:inPropertyWithKey:,
// -removeValueAtIndex:fromPropertyWithKey: and -replaceValueAtIndex:inPropertyWithKey:withValue: work on the key's
// array (the mutable array proxy for the changes) and raise NSRangeException for an index outside it;
// -valueWithName:inPropertyWithKey:, -valueWithUniqueID:inPropertyWithKey: and -insertValue:inPropertyWithKey: have
// no such fallback and raise NSUnknownKeyException naming the accessor that is missing.
// Test: tests/nsobject-script-key-value-coding.m

#import <Foundation/Foundation.h>
#import <Foundation/NSScriptCoercionHandler.h>
#import <objc/message.h>

#import "NSScriptSuitesPrivate.h"

// The string is the one macOS 26.7.3 has for this constant (it lacks the "Exception" suffix of the name).
NSString * const NSOperationNotSupportedForKeyException = @"NSOperationNotSupportedForKey";

static NSString *DarlingCapitalised(NSString *key)
{
    return [key length] ? [[[key substringToIndex:1] uppercaseString] stringByAppendingString:[key substringFromIndex:1]] : key;
}

SEL DarlingScriptingSelector(id object, NSString *format, NSString *key)
{
    SEL sel = NSSelectorFromString([NSString stringWithFormat:format, DarlingCapitalised(key)]);
    return [object respondsToSelector:sel] ? sel : NULL;
}

// The exception for an accessor a class has to implement itself.
static void DarlingRaiseMissingAccessor(id object, SEL caller, NSString *format, NSString *key, BOOL appropriate)
{
    [NSException raise:NSUndefinedKeyException format:@"[<%@ %p> %@]: lookup of unknown key: '%@'.\nThis class does not have %@ method of the name %@",
        NSStringFromClass([object class]), object, NSStringFromSelector(caller), key, appropriate ? @"an appropriate" : @"a",
        [NSString stringWithFormat:format, DarlingCapitalised(key)]];
}

@implementation NSObject (NSScriptKeyValueCoding)

- (id)valueAtIndex:(NSUInteger)index inPropertyWithKey:(NSString *)key
{
    SEL accessor = DarlingScriptingSelector(self, @"valueIn%@AtIndex:", key);
    if (accessor)
        return ((id (*)(id, SEL, NSUInteger))objc_msgSend)(self, accessor, index);
    id collection = [self valueForKey:key];
    if ([collection isKindOfClass:[NSArray class]])
        return [collection objectAtIndex:index];
    return index == 0 ? collection : nil;
}

- (id)valueWithName:(NSString *)name inPropertyWithKey:(NSString *)key
{
    SEL accessor = DarlingScriptingSelector(self, @"valueIn%@WithName:", key);
    if (accessor)
        return ((id (*)(id, SEL, id))objc_msgSend)(self, accessor, name);
    DarlingRaiseMissingAccessor(self, _cmd, @"valueIn%@WithName:", key, NO);
    return nil;
}

- (id)valueWithUniqueID:(id)uniqueID inPropertyWithKey:(NSString *)key
{
    SEL accessor = DarlingScriptingSelector(self, @"valueIn%@WithUniqueID:", key);
    if (accessor)
        return ((id (*)(id, SEL, id))objc_msgSend)(self, accessor, uniqueID);
    DarlingRaiseMissingAccessor(self, _cmd, @"valueIn%@WithUniqueID:", key, YES);
    return nil;
}

- (void)insertValue:(id)value atIndex:(NSUInteger)index inPropertyWithKey:(NSString *)key
{
    SEL accessor = DarlingScriptingSelector(self, @"insertIn%@:atIndex:", key);
    if (accessor)
        ((void (*)(id, SEL, id, NSUInteger))objc_msgSend)(self, accessor, value, index);
    else
        [[self mutableArrayValueForKey:key] insertObject:value atIndex:index];
}

- (void)insertValue:(id)value inPropertyWithKey:(NSString *)key
{
    SEL accessor = DarlingScriptingSelector(self, @"insertIn%@:", key);
    if (accessor)
        ((void (*)(id, SEL, id))objc_msgSend)(self, accessor, value);
    else
        DarlingRaiseMissingAccessor(self, _cmd, @"insertIn%@:", key, NO);
}

- (void)removeValueAtIndex:(NSUInteger)index fromPropertyWithKey:(NSString *)key
{
    SEL accessor = DarlingScriptingSelector(self, @"removeFrom%@AtIndex:", key);
    if (accessor)
        ((void (*)(id, SEL, NSUInteger))objc_msgSend)(self, accessor, index);
    else
        [[self mutableArrayValueForKey:key] removeObjectAtIndex:index];
}

- (void)replaceValueAtIndex:(NSUInteger)index inPropertyWithKey:(NSString *)key withValue:(id)value
{
    SEL accessor = DarlingScriptingSelector(self, @"replaceIn%@:atIndex:", key);
    if (accessor)
        ((void (*)(id, SEL, id, NSUInteger))objc_msgSend)(self, accessor, value, index);
    else
        [[self mutableArrayValueForKey:key] replaceObjectAtIndex:index withObject:value];
}

// The receiver's -coerceValueFor<Key>: where it has one, else the coercion handler with the class that its class
// description declares for the key. nil means the value cannot be converted.
// https://developer.apple.com/documentation/objectivec/nsobject-swift.class/coercevalue(_:forkey:)
- (id)coerceValue:(id)value forKey:(NSString *)key
{
    SEL own = DarlingScriptingSelector(self, @"coerceValueFor%@:", key);
    if (own != NULL)
        return ((id (*)(id, SEL, id))objc_msgSend)(self, own, value);
    // GUESS: without a declared type, or with one that names no class (the handler returns the value for Nil),
    // no conversion is needed.
    NSString *type = [[NSScriptClassDescription classDescriptionForClass:[self class]] typeForKey:key];
    if (type == nil)
        return value;
    // GUESS: what follows "<" does not belong to the class name.
    NSRange bracket = [type rangeOfString:@"<"];
    if (bracket.location != NSNotFound)
        type = [type substringToIndex:bracket.location];
    return [[NSScriptCoercionHandler sharedCoercionHandler] coerceValue:value toClass:NSClassFromString(type)];
}

@end
