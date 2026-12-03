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
// QUIRK: the accessor names are the documented Cocoa scripting conventions as recalled from the scripting guide, not
// from a header; the mutable-array-proxy fallback is the documented key-value coding behaviour. An out-of-range
// index in -valueAtIndex:inPropertyWithKey: gives nil, while the proxy-based insert, remove and replace raise
// NSRangeException as the array proxy does. Evidence tier: inference. Test: tests/nsobject-script-key-value-coding.m
// -coerceValue:forKey: is not implemented here: it needs the scripting class description registry, and is not declared.

#import <Foundation/Foundation.h>
#import <objc/message.h>

NSString * const NSOperationNotSupportedForKeyException = @"NSOperationNotSupportedForKeyException";

static NSString *DarlingCapitalised(NSString *key)
{
    return [key length] ? [[[key substringToIndex:1] uppercaseString] stringByAppendingString:[key substringFromIndex:1]] : key;
}

static SEL DarlingScriptingSelector(id object, NSString *format, NSString *key)
{
    SEL sel = NSSelectorFromString([NSString stringWithFormat:format, DarlingCapitalised(key)]);
    return [object respondsToSelector:sel] ? sel : NULL;
}

@implementation NSObject (NSScriptKeyValueCoding)

- (id)valueAtIndex:(NSUInteger)index inPropertyWithKey:(NSString *)key
{
    SEL accessor = DarlingScriptingSelector(self, @"valueIn%@AtIndex:", key);
    if (accessor)
        return ((id (*)(id, SEL, NSUInteger))objc_msgSend)(self, accessor, index);
    id collection = [self valueForKey:key];
    if ([collection isKindOfClass:[NSArray class]])
        return index < [collection count] ? [collection objectAtIndex:index] : nil;
    return index == 0 ? collection : nil;
}

- (id)valueWithName:(NSString *)name inPropertyWithKey:(NSString *)key
{
    SEL accessor = DarlingScriptingSelector(self, @"valueIn%@WithName:", key);
    if (accessor)
        return ((id (*)(id, SEL, id))objc_msgSend)(self, accessor, name);
    for (id item in [self valueForKey:key])
        if ([[item valueForKey:@"name"] isEqual:name])
            return item;
    return nil;
}

- (id)valueWithUniqueID:(id)uniqueID inPropertyWithKey:(NSString *)key
{
    SEL accessor = DarlingScriptingSelector(self, @"valueIn%@WithUniqueID:", key);
    if (accessor)
        return ((id (*)(id, SEL, id))objc_msgSend)(self, accessor, uniqueID);
    for (id item in [self valueForKey:key])
        if ([[item valueForKey:@"uniqueID"] isEqual:uniqueID])
            return item;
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
        [[self mutableArrayValueForKey:key] addObject:value];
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

@end
