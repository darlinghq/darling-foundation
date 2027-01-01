//
//  NSValueTransformer.m
//  Foundation
//
//  Copyright (c) 2014 Apportable. All rights reserved.
//

#import <Foundation/NSValueTransformer.h>
#include "CFOnce.h"

#import <Foundation/NSArray.h>
#import <Foundation/NSData.h>
#import <Foundation/NSDate.h>
#import <Foundation/NSDictionary.h>
#import <Foundation/NSError.h>
#import <Foundation/NSException.h>
#import <Foundation/NSKeyedArchiver.h>
#import <Foundation/NSNull.h>
#import <Foundation/NSSet.h>
#import <Foundation/NSString.h>
#import <Foundation/NSURL.h>
#import <Foundation/NSUUID.h>
#import <Foundation/NSValue.h>

#if !DARLING_NO_LIBDISPATCH
#import <dispatch/dispatch.h>
#endif
#import <libkern/OSAtomic.h>

#import "NSArchiver.h"
#include "darling-ustring.h"

@interface _NSSharedValueTransformer : NSValueTransformer
@end

CF_PRIVATE
@interface _NSNegateBooleanTransformer : _NSSharedValueTransformer
@end

CF_PRIVATE
@interface _NSIsNilTransformer : _NSNegateBooleanTransformer
@end

CF_PRIVATE
@interface _NSIsNotNilTransformer : _NSNegateBooleanTransformer
@end

CF_PRIVATE
@interface _NSKeyedUnarchiveFromDataTransformer : _NSSharedValueTransformer
@end

CF_PRIVATE
@interface _NSUnarchiveFromDataTransformer : _NSSharedValueTransformer
@end

NSString *const NSNegateBooleanTransformerName = @"NSNegateBoolean";
NSString *const NSIsNilTransformerName = @"NSIsNil";
NSString *const NSIsNotNilTransformerName = @"NSIsNotNil";
NSString *const NSUnarchiveFromDataTransformerName = @"NSUnarchiveFromData";
NSString *const NSKeyedUnarchiveFromDataTransformerName = @"NSKeyedUnarchiveFromData";
NSString *const NSSecureUnarchiveFromDataTransformerName = @"NSSecureUnarchiveFromData";

@implementation NSValueTransformer

static OSSpinLock registryLock = OS_SPINLOCK_INIT;

+ (NSMutableDictionary *)_transformerRegistry
{
    static NSMutableDictionary *transformerRegistry = nil;
    static __CFOnceToken once = 0L;
    CF_ONCE_BEGIN(once)
        transformerRegistry = [[NSMutableDictionary alloc] init];
        [transformerRegistry setObject:[_NSNegateBooleanTransformer new] forKey:NSNegateBooleanTransformerName];
        [transformerRegistry setObject:[_NSIsNilTransformer new] forKey:NSIsNilTransformerName];
        [transformerRegistry setObject:[_NSIsNotNilTransformer new] forKey:NSIsNotNilTransformerName];
        [transformerRegistry setObject:[_NSUnarchiveFromDataTransformer new] forKey:NSUnarchiveFromDataTransformerName];
        [transformerRegistry setObject:[_NSKeyedUnarchiveFromDataTransformer new] forKey:NSKeyedUnarchiveFromDataTransformerName];
        NSSecureUnarchiveFromDataTransformer *secure = [[NSSecureUnarchiveFromDataTransformer alloc] init];
        [transformerRegistry setObject:secure forKey:NSSecureUnarchiveFromDataTransformerName];
        [secure release];
    CF_ONCE_END(once);
    return transformerRegistry;
}

static NSString *_copyCanonicalTransformerName(NSString *name)
{
    if ([name isKindOfClass:[NSString class]])
    {
        return [[NSString alloc] initWithString:name];
    }
    return [name copy];
}

+ (void)setValueTransformer:(NSValueTransformer *)transformer forName:(NSString *)name
{
    if (name == nil)
    {
        [NSException raise:NSInvalidArgumentException format:@"transformer name cannot be nil"];
        return;
    }
    NSString *nameCopy = _copyCanonicalTransformerName(name);
    if (nameCopy == nil)
    {
        [NSException raise:NSInvalidArgumentException format:@"transformer name copy cannot be nil"];
        return;
    }
    NSMutableDictionary *registry = [self _transformerRegistry];
    NSValueTransformer * volatile old = nil;
    @try
    {
        OSSpinLockLock(&registryLock);
        @try
        {
            old = [[registry objectForKey:nameCopy] retain];
            if (transformer == nil)
            {
                [registry removeObjectForKey:nameCopy];
            }
            else
            {
                [registry setObject:transformer forKey:nameCopy];
            }
        }
        @finally
        {
            OSSpinLockUnlock(&registryLock);
        }
    }
    @finally
    {
        [old release];
        [nameCopy release];
    }
}

+ (NSValueTransformer *)valueTransformerForName:(NSString *)name
{
    if (name == nil)
    {
        return nil;
    }

    NSString *nameCopy = _copyCanonicalTransformerName(name);
    if (nameCopy == nil)
    {
        return nil;
    }

    NSMutableDictionary *registry = [self _transformerRegistry];
    NSValueTransformer * volatile transformer = nil;
    @try
    {
        OSSpinLockLock(&registryLock);
        @try
        {
            transformer = [[registry objectForKey:nameCopy] retain];
        }
        @finally
        {
            OSSpinLockUnlock(&registryLock);
        }
        if (transformer != nil)
        {
            return [transformer autorelease];
        }

        // An unregistered name of an NSValueTransformer subclass gets an instance of that class, registered under the
        // name. The class is sent its first message without the lock held: its +initialize may register transformers,
        // and then a transformer it registered under this name is replaced by the new instance, as on macOS.
        Class cls = NSClassFromString(nameCopy);
        if (cls == Nil || ![cls isSubclassOfClass:[NSValueTransformer class]])
        {
            return nil;
        }
        transformer = [[cls alloc] init];
        if (transformer != nil)
        {
            NSValueTransformer * volatile old = nil;
            @try
            {
                OSSpinLockLock(&registryLock);
                @try
                {
                    old = [[registry objectForKey:nameCopy] retain];
                    [registry setObject:transformer forKey:nameCopy];
                }
                @finally
                {
                    OSSpinLockUnlock(&registryLock);
                }
            }
            @catch (id exc)
            {
                [transformer release];
                @throw;
            }
            @finally
            {
                [old release];
            }
        }
        return [transformer autorelease];
    }
    @finally
    {
        [nameCopy release];
    }
}

+ (NSArray *)valueTransformerNames
{
    NSMutableDictionary *registry = [self _transformerRegistry];
    NSArray * volatile keys = nil;
    OSSpinLockLock(&registryLock);
    @try
    {
        keys = [registry allKeys];
    }
    @finally
    {
        OSSpinLockUnlock(&registryLock);
    }
    return keys;
}

+ (Class)transformedValueClass
{
    return Nil;
}

+ (BOOL)allowsReverseTransformation
{
    return YES;
}

- (id)transformedValue:(id)value
{
    return value;
}

- (id)reverseTransformedValue:(id)value
{
    if (![[self class] allowsReverseTransformation])
    {
        [NSException raise:NSInternalInconsistencyException
                    format:@"%@ does not allow reverse transformation", NSStringFromClass([self class])];
        return nil;
    }
    return [self transformedValue:value];
}

@end

@implementation _NSSharedValueTransformer

- (BOOL)_isBooleanTransformer
{
    return NO;
}

- (id)copyWithZone:(NSZone *)zone
{
    return self;
}

- (id)copy
{
    return self;
}

- (BOOL)_tryRetain
{
    return YES;
}

- (BOOL)_isDeallocating
{
    return NO;
}

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wobjc-missing-super-calls"
- (oneway void)release
{

}
#pragma clang diagnostic pop

- (id)autorelease
{
    return self;
}

- (id)retain
{
    return self;
}

@end

@implementation _NSNegateBooleanTransformer

+ (Class)transformedValueClass
{
    return [NSNumber class];
}

- (BOOL)_isBooleanTransformer
{
    return YES;
}

- (id)description
{
    return @"<shared NSNegateBoolean transformer>";
}

- (id)transformedValue:(id)value
{
    BOOL val = [(NSNumber *)value boolValue];
    return [NSNumber numberWithBool:!val];
}

// NSIsNil and NSIsNotNil inherit this and do not raise, although they refuse reverse transformation
// (observed on macOS 26.7.3).
- (id)reverseTransformedValue:(id)value
{
    return [self transformedValue:value];
}

@end

@implementation _NSIsNilTransformer

+ (BOOL)allowsReverseTransformation
{
    return NO;
}

- (id)description
{
    return @"<shared NSIsNil transformer>";
}

- (id)transformedValue:(id)value
{
    return [NSNumber numberWithBool:value == nil];
}

@end

@implementation _NSIsNotNilTransformer

+ (BOOL)allowsReverseTransformation
{
    return NO;
}

- (id)description
{
    return @"<shared NSIsNotNil transformer>";
}

- (id)transformedValue:(id)value
{
    return [NSNumber numberWithBool:value != nil];
}

@end

@implementation _NSKeyedUnarchiveFromDataTransformer

- (id)description
{
    return @"<shared NSKeyedUnarchiveFromData transformer>";
}

- (id)reverseTransformedValue:(id)value
{
    return [NSKeyedArchiver archivedDataWithRootObject:value];
}

- (id)transformedValue:(id)value
{
    if (value == nil)
    {
        return nil;
    }

    return [NSKeyedUnarchiver unarchiveObjectWithData:value];
}

@end

@implementation _NSUnarchiveFromDataTransformer

- (id)description
{
    return @"<shared NSUnarchiveFromData transformer>";
}

- (id)reverseTransformedValue:(id)value
{
    return [NSArchiver archivedDataWithRootObject:value];
}

- (id)transformedValue:(id)value
{
    if (value == nil)
    {
        return nil;
    }

    return [NSUnarchiver unarchiveObjectWithData:value];
}

@end

@implementation NSSecureUnarchiveFromDataTransformer

+ (NSArray *)allowedTopLevelClasses
{
    Class cls = [self transformedValueClass];
    if (cls != Nil)
    {
        return [NSArray arrayWithObject:cls];
    }
    return [NSArray arrayWithObjects:[NSArray class], [NSDictionary class], [NSSet class], [NSString class],
        [NSNumber class], [NSDate class], [NSData class], [NSURL class], [NSUUID class], [NSNull class], nil];
}

+ (BOOL)_allowsTopLevelObject:(id)object
{
    for (Class cls in [self allowedTopLevelClasses])
    {
        if ([object isKindOfClass:cls])
        {
            return YES;
        }
    }
    return NO;
}

// QUIRK: both directions raise for a value they refuse, which the documentation does not say. An archived plain
// string or number is returned even if the list lacks its class, which contradicts the documentation.
// Observed on macOS 26.7.3 with a public-API program (black box):
// https://github.com/cristim/darling/actions/runs/51264169904.
// Test: tests/nssecureunarchivefromdatatransformer.m.
// GUESS: an archive of nil raises too, and archived plain data is returned like a string.
- (id)transformedValue:(id)value
{
    if (value == nil)
    {
        return nil;
    }
    if (![value isKindOfClass:[NSData class]])
    {
        [NSException raise:NSInvalidArgumentException format:@"Only NSData can be turned back into an object"];
    }

    NSError *error = nil;
    NSSet *classes = [NSSet setWithArray:[[self class] allowedTopLevelClasses]];
    id object = [NSKeyedUnarchiver unarchivedObjectOfClasses:classes fromData:value error:&error];
    if (object == nil)
    {
        NSLog(@"%@: refused an archive: %@", [self class], error);
        [NSException raise:NSInvalidUnarchiveOperationException
                    format:@"The data holds no object of an allowed class, or is damaged"];
    }
    return object;
}

// Nested objects are not compared with the list, as on macOS, so -transformedValue: can refuse the result.
- (id)reverseTransformedValue:(id)value
{
    if (value == nil)
    {
        return nil;
    }
    if (![[self class] _allowsTopLevelObject:value])
    {
        [NSException raise:NSInvalidArgumentException
                    format:@"%@ objects cannot be archived here, only these: %@", [value class],
                           [[self class] allowedTopLevelClasses]];
    }

    NSError *error = nil;
    NSData *data = [NSKeyedArchiver archivedDataWithRootObject:value requiringSecureCoding:YES error:&error];
    if (data == nil)
    {
        NSLog(@"%@: cannot archive: %@", [self class], error);
        [NSException raise:NSInvalidArchiveOperationException
                    format:@"The object could not be turned into data"];
    }
    return data;
}

@end
