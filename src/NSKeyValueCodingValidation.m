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

// NSObject key-value coding validation and the deprecated key-value coding names (-validateValue:forKey:error:,
// -validateValue:forKeyPath:error:, -valuesForKeys:, -takeValue:forKeyPath:, -takeValuesFromDictionary:) and the
// default -observeValueForKeyPath:ofObject:change:context:, from the public headers and documentation.

#import <Foundation/Foundation.h>

@implementation NSObject (NSKeyValueCodingValidation)

// Documented: a subclass overrides this to receive change notifications; an observer that does not has a bug, and the
// default implementation raises. The exception text follows the one Cocoa documentation shows for this case.
// QUIRK: the exception name (NSInternalInconsistencyException) is not in the documentation. Evidence tier: inference.
// Test: tests/nsobject-key-value-coding.m
- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object change:(NSDictionary *)change context:(void *)context
{
    [NSException raise:NSInternalInconsistencyException format:@"<%@: %p>: An -observeValueForKeyPath:ofObject:change:context: message was received but not handled.\nKey path: %@\nObserved object: %@\nChange: %@\nContext: %p", NSStringFromClass([self class]), self, keyPath, object, change, context];
}

// Documented: looks for a -validate<Key>:error: method; without one the value is valid.
- (BOOL)validateValue:(id *)ioValue forKey:(NSString *)key error:(NSError **)outError
{
    if ([key length] == 0)
        return YES;
    NSString *capital = [[[key substringToIndex:1] uppercaseString] stringByAppendingString:[key substringFromIndex:1]];
    SEL validator = NSSelectorFromString([NSString stringWithFormat:@"validate%@:error:", capital]);
    if (![self respondsToSelector:validator])
        return YES;
    BOOL (*imp)(id, SEL, id *, NSError **) = (BOOL (*)(id, SEL, id *, NSError **))[self methodForSelector:validator];
    return imp(self, validator, ioValue, outError);
}

// Documented: the key path is followed to the object that owns the last key, which validates the value.
- (BOOL)validateValue:(id *)ioValue forKeyPath:(NSString *)keyPath error:(NSError **)outError
{
    NSRange dot = [keyPath rangeOfString:@"." options:NSBackwardsSearch];
    if (dot.location == NSNotFound)
        return [self validateValue:ioValue forKey:keyPath error:outError];
    id owner = [self valueForKeyPath:[keyPath substringToIndex:dot.location]];
    if (owner == nil)
    {
        // QUIRK: the documentation does not say what a key path through a nil relationship does; it is reported as a
        // validation failure with an error rather than as success or a bare NO. Evidence tier: inference.
        if (outError)
            *outError = [NSError errorWithDomain:NSCocoaErrorDomain code:NSKeyValueValidationError userInfo:@{NSLocalizedDescriptionKey: [NSString stringWithFormat:@"The key path \"%@\" has no object to validate against.", keyPath]}];
        return NO;
    }
    return [owner validateValue:ioValue forKey:[keyPath substringFromIndex:dot.location + 1] error:outError];
}

// The deprecated NSDeprecatedKeyValueCoding names: -valuesForKeys: is -dictionaryWithValuesForKeys:, takeValue:forKeyPath:
// is -setValue:forKeyPath: and takeValuesFromDictionary: is -setValuesForKeysWithDictionary:. QUIRK: that the older
// names behave as their replacements is the documented migration path, not a statement about edge cases (nil values
// are NSNull entries in the dictionary as in -dictionaryWithValuesForKeys:). Evidence tier: documentation.
- (NSDictionary *)valuesForKeys:(NSArray *)keys
{
    return [self dictionaryWithValuesForKeys:keys];
}

- (void)takeValue:(id)value forKeyPath:(NSString *)keyPath
{
    [self setValue:value forKeyPath:keyPath];
}

- (void)takeValuesFromDictionary:(NSDictionary *)properties
{
    [self setValuesForKeysWithDictionary:properties];
}

@end
