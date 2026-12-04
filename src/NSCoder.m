//
//  NSCoder.m
//  Foundation
//
//  Copyright (c) 2014 Apportable. All rights reserved.
//  Copyright (c) 2020 Lubos Dolezel
//

#import "NSCoderInternal.h"
#include "CFOnce.h"
#import <Foundation/NSSet.h>
#import <Foundation/NSData.h>
#import <Foundation/NSDate.h>
#import <Foundation/NSArray.h>
#import <Foundation/NSDictionary.h>
#import <Foundation/NSString.h>
#import <Foundation/NSException.h>
#import <Foundation/NSError.h>
#import <Foundation/FoundationErrors.h>
#import <Foundation/NSGeometry.h>
#import <Foundation/NSSerializer.h>
#import "NSExternals.h"
#import "NSObjectInternal.h"

@implementation NSCoder

- (void)_validateAllowedClass:(Class)cls forKey:(NSString *)key allowingInvocations:(BOOL)allowInv
{
#warning TODO: Fixme
}

- (void)validateAllowedClass:(Class)cls forKey:(NSString *)key
{
    [self _validateAllowedClass:cls forKey:key allowingInvocations:NO];
}

- (void)setAllowedClasses:(NSSet *)classes
{

}

- (long)decodeLongForKey:(NSString *)key
{
    return [self decodeInt32ForKey:key];
}

- (void)encodeLong:(long)value forKey:(NSString *)key
{
    [self encodeInt32:value forKey:key];
}

- (void)encodeValueOfObjCType:(const char *)type at:(const void *)addr
{
    NSRequestConcreteImplementation();
}

- (void)encodeDataObject:(NSData *)data
{
    NSRequestConcreteImplementation();
}

- (void)decodeValueOfObjCType:(const char *)type at:(void *)data
{
    NSRequestConcreteImplementation();
}

- (void)decodeValueOfObjCType:(const char *)type at:(void *)data size:(NSUInteger)size
{
    NSParameterAssert(type);
    NSUInteger needed = 0;
    NSGetSizeAndAlignment(type, &needed, NULL);
    if (needed > size)
    {
        [NSException raise:NSInvalidArgumentException
                    format:@"*** -[%@ decodeValueOfObjCType:at:size:]: the type '%s' needs %lu bytes, but only %lu were provided",
                           NSStringFromClass([self class]), type, (unsigned long)needed, (unsigned long)size];
        return;
    }
    [self decodeValueOfObjCType:type at:data];
}

- (NSData *)decodeDataObject
{
    NSRequestConcreteImplementation();
    return nil;
}

- (NSInteger)versionForClassName:(NSString *)className
{
    NSRequestConcreteImplementation();
    return 0;
}

- (void)encodeObject:(id)obj
{
    [self encodeValueOfObjCType:@encode(id) at:&obj];
}

- (void)encodeRootObject:(id)root
{
    [self encodeObject:root];
}

- (void)encodeBycopyObject:(id)obj
{
    [self encodeObject:obj];
}

- (void)encodeByrefObject:(id)obj
{
    [self encodeObject:obj];
}

- (void)encodeConditionalObject:(id)obj
{
    [self encodeObject:obj];
}

static inline const char *nextType(const char *type)
{
    if (*type == _C_CONST)
    {
        type++;
    }
    switch (*type)
    {
        case _C_ID:
            type++;
            if (*type != '"')
            {
                return type;
            }
            else
            {
                type++;
                while (*type != '"' && *type != '\0')
                {
                    type++;
                }
                return ++type;
            }
        case _C_CLASS:
        case _C_SEL:
        case _C_CHR:
        case _C_UCHR:
        case _C_CHARPTR:
        case _C_ATOM:
        case _C_SHT:
        case _C_USHT:
        case _C_INT:
        case _C_UINT:
        case _C_LNG:
        case _C_ULNG:
        case _C_LNG_LNG:
        case _C_ULNG_LNG:
        case _C_FLT:
        case _C_DBL:
        case _C_VOID:
        case _C_UNDEF:
            return ++type;
        case _C_PTR:
            return nextType(++type);
        case _C_ARY_B:
            type++;
            while (isdigit(*type))
            {
                type++;
            }
            if (*type == _C_ARY_E)
            {
                return ++type;
            }
            else
            {
                return NULL;
            }
        case _C_STRUCT_B:
            while (*type != _C_STRUCT_E)
            {
                type++;
                if (*type == '=')
                {
                    type++;
                    type = nextType(type);
                    if (type == NULL)
                    {
                        return NULL;
                    }
                }
            }
            return ++type;
        case _C_UNION_B:
            while (*type != _C_UNION_E)
            {
                type++;
                if (*type == '=')
                {
                    type++;
                    type = nextType(type);
                    if (type == NULL)
                    {
                        return NULL;
                    }
                }
            }
            return ++type;
        default:
            return NULL;
    }
}

- (void)encodeValuesOfObjCTypes:(const char *)types, ...
{
    va_list ap;
    va_start(ap, types);
    while (types != NULL && *types)
    {
        [self encodeValueOfObjCType:types at:va_arg(ap, void *)];
        types = nextType(types);
    }
    va_end(ap);
}

- (void)encodeArrayOfObjCType:(const char *)type count:(NSUInteger)count at:(const void *)array
{
    size_t typelen = strlen(type);
    size_t len = typelen + 14; // enough space for the type and NSUIntegerMax and the braces
    char buffer[len];
    snprintf(buffer, len, "[%lu%s]", (unsigned long)count, type);
    [self encodeValueOfObjCType:buffer at:array];
    
}

- (void)encodeBytes:(const void *)addr length:(NSUInteger)len
{
    [self encodeValueOfObjCType:@encode(NSUInteger) at:&len];
    [self encodeArrayOfObjCType:@encode(char) count:len at:addr];
}

- (id)decodeObject
{
    id obj = nil;
    [self decodeValueOfObjCType:@encode(id) at:&obj];
    return [obj autorelease];
}

- (void)decodeValuesOfObjCTypes:(const char *)types, ...
{
    va_list ap;
    va_start(ap, types);
    while (types != NULL && *types)
    {
        [self decodeValueOfObjCType:types at:va_arg(ap, void *)];
        types = nextType(types);
    }
    va_end(ap);
}

- (void)decodeArrayOfObjCType:(const char *)type count:(NSUInteger)count at:(void *)array
{
    size_t typelen = strlen(type);
    size_t len = typelen + 14; // enough space for the type and NSUIntegerMax and the braces
    char buffer[len];
    snprintf(buffer, len, "[%lu%s]", (unsigned long)count, type);
    [self decodeValueOfObjCType:buffer at:array];
}

- (void *)decodeBytesWithReturnedLength:(NSUInteger *)len
{
    NSUInteger length = 0;
    [self decodeValueOfObjCType:@encode(NSUInteger) at:&length];
    NSMutableData *data = [NSMutableData dataWithLength:length];
    void *bytes = [data mutableBytes];
    [self decodeArrayOfObjCType:@encode(char) count:length at:bytes];
    if (len != NULL)
    {
        *len = length;
    }
    return bytes;
}

- (void)setObjectZone:(NSZone *)zone
{

}

- (NSZone *)objectZone
{
    return NSDefaultMallocZone();
}

- (unsigned)systemVersion
{
    return NSCoderSystemVersion;
}

- (BOOL)allowsKeyedCoding
{
    return NO;
}

- (void)encodeObject:(id)obj forKey:(NSString *)key
{
    NSRequestConcreteImplementation();
}

- (void)encodeConditionalObject:(id)obj forKey:(NSString *)key
{
    NSRequestConcreteImplementation();
}

- (void)encodeBool:(BOOL)value forKey:(NSString *)key
{
    NSRequestConcreteImplementation();
}

- (void)encodeInt:(int)value forKey:(NSString *)key
{
    NSRequestConcreteImplementation();
}

- (void)encodeInt32:(int32_t)value forKey:(NSString *)key
{
    NSRequestConcreteImplementation();
}

- (void)encodeInt64:(int64_t)value forKey:(NSString *)key
{
    NSRequestConcreteImplementation();
}

- (void)encodeFloat:(float)value forKey:(NSString *)key
{
    NSRequestConcreteImplementation();
}

- (void)encodeDouble:(double)value forKey:(NSString *)key
{
    NSRequestConcreteImplementation();
}

- (void)encodeBytes:(const uint8_t *)buffer length:(NSUInteger)len forKey:(NSString *)key
{
    NSRequestConcreteImplementation();
}

- (BOOL)containsValueForKey:(NSString *)key
{
    NSRequestConcreteImplementation();
    return NO;
}

- (id)decodeObjectForKey:(NSString *)key
{
    NSRequestConcreteImplementation();
    return nil;
}

- (BOOL)decodeBoolForKey:(NSString *)key
{
    NSRequestConcreteImplementation();
    return NO;
}

- (int)decodeIntForKey:(NSString *)key
{
    NSRequestConcreteImplementation();
    return 0;
}

- (int32_t)decodeInt32ForKey:(NSString *)key
{
    NSRequestConcreteImplementation();
    return 0;
}

- (int64_t)decodeInt64ForKey:(NSString *)key
{
    NSRequestConcreteImplementation();
    return 0;
}

- (float)decodeFloatForKey:(NSString *)key
{
    NSRequestConcreteImplementation();
    return 0.0f;
}

- (double)decodeDoubleForKey:(NSString *)key
{
    NSRequestConcreteImplementation();
    return 0.0;
}

- (const uint8_t *)decodeBytesForKey:(NSString *)key returnedLength:(NSUInteger *)len
{
    NSRequestConcreteImplementation();
    return NULL;
}

- (void)encodeInteger:(NSInteger)value forKey:(NSString *)key
{
    [self encodeInt64:value forKey:key];
}

- (NSInteger)decodeIntegerForKey:(NSString *)key
{
    return (NSInteger)[self decodeInt64ForKey:key];
}

- (BOOL)requiresSecureCoding
{
    return NO;
}

- (id)decodeObjectOfClass:(Class)aClass forKey:(NSString *)key
{
    return [self decodeObjectOfClasses:[NSSet setWithObject:aClass] forKey:key];
}

- (id)decodeObjectOfClasses:(NSSet<Class> *)classes forKey:(NSString *)key
{
    if (![self allowsKeyedCoding])
    {
        [NSException raise:NSInvalidArgumentException format:@"requires keyed coding"];
        return nil;
    }

    if ([self requiresSecureCoding])
    {
        NSRequestConcreteImplementation();
        return nil;
    }
    else
    {
        return [self decodeObjectForKey:key];
    }
}

// Runs a decode and reports a failure as an error: an exception raised while decoding becomes
// NSCoderReadCorruptError, and an error the coder recorded (NSKeyedUnarchiver failWithError:)
// is returned as it is. A failed decode returns nil.
#if __BLOCKS__
- (id)_decodeTopLevelWithError:(NSError **)error using:(id (^)(void))decode
{
    id result = nil;
    NSError *failure = nil;
    @try
    {
        result = decode();
    }
    @catch (NSException *exception)
    {
        NSString *reason = [exception reason];
        NSDictionary *info = reason != nil ? [NSDictionary dictionaryWithObject:reason forKey:NSDebugDescriptionErrorKey] : nil;
        failure = [NSError errorWithDomain:NSCocoaErrorDomain code:NSCoderReadCorruptError userInfo:info];
        result = nil;
    }
    if (failure == nil && [self respondsToSelector:@selector(error)])
    {
        failure = [self performSelector:@selector(error)];
    }
    if (failure != nil)
    {
        result = nil;
        if (error != NULL)
        {
            *error = failure;
        }
    }
    return result;
}
#endif /* __BLOCKS__ */

#if __BLOCKS__
- (id)decodeTopLevelObjectAndReturnError:(NSError **)error
{
    return [self _decodeTopLevelWithError:error using:^id{ return [self decodeObject]; }];
}
#endif /* __BLOCKS__ */

// A key that the archive does not contain is an error (NSCoderValueNotFoundError), unlike the
// plain decode, which returns nil.
- (BOOL)_reportMissingTopLevelKey:(NSString *)key error:(NSError **)error
{
    if (![self allowsKeyedCoding] || [self containsValueForKey:key])
    {
        return NO;
    }
    if (error != NULL)
    {
        NSString *reason = [NSString stringWithFormat:@"requested key: '%@'", key];
        *error = [NSError errorWithDomain:NSCocoaErrorDomain code:NSCoderValueNotFoundError userInfo:[NSDictionary dictionaryWithObject:reason forKey:NSDebugDescriptionErrorKey]];
    }
    return YES;
}

#if __BLOCKS__
- (id)decodeTopLevelObjectForKey:(NSString *)key error:(NSError **)error
{
    if ([self _reportMissingTopLevelKey:key error:error])
    {
        return nil;
    }
    return [self _decodeTopLevelWithError:error using:^id{ return [self decodeObjectForKey:key]; }];
}
#endif /* __BLOCKS__ */

- (id)decodeTopLevelObjectOfClass:(Class)aClass forKey:(NSString *)key error:(NSError **)error
{
    return [self decodeTopLevelObjectOfClasses:[NSSet setWithObject:aClass] forKey:key error:error];
}

#if __BLOCKS__
- (id)decodeTopLevelObjectOfClasses:(NSSet *)classes forKey:(NSString *)key error:(NSError **)error
{
    if ([self _reportMissingTopLevelKey:key error:error])
    {
        return nil;
    }
    return [self _decodeTopLevelWithError:error using:^id{ return [self decodeObjectOfClasses:classes forKey:key]; }];
}
#endif /* __BLOCKS__ */

// The collection class is added to the allowed classes next to the element classes; what is
// decoded is then what the coder's class checks (secure coding) let through.
- (NSArray *)decodeArrayOfObjectsOfClass:(Class)cls forKey:(NSString *)key
{
    return [self decodeArrayOfObjectsOfClasses:[NSSet setWithObject:cls] forKey:key];
}

- (NSArray *)decodeArrayOfObjectsOfClasses:(NSSet *)classes forKey:(NSString *)key
{
    NSSet *allowed = [classes setByAddingObject:[NSArray class]];
    id result = [self decodeObjectOfClasses:allowed forKey:key];
    return result;
}

- (NSDictionary *)decodeDictionaryWithKeysOfClass:(Class)keyCls objectsOfClass:(Class)objectCls forKey:(NSString *)key
{
    return [self decodeDictionaryWithKeysOfClasses:[NSSet setWithObject:keyCls] objectsOfClasses:[NSSet setWithObject:objectCls] forKey:key];
}

- (NSDictionary *)decodeDictionaryWithKeysOfClasses:(NSSet *)keyClasses objectsOfClasses:(NSSet *)objectClasses forKey:(NSString *)key
{
    NSSet *allowed = [[keyClasses setByAddingObjectsFromSet:objectClasses] setByAddingObject:[NSDictionary class]];
    id result = [self decodeObjectOfClasses:allowed forKey:key];
    return result;
}

- (id)decodePropertyListForKey:(NSString *)key
{
    if (![self allowsKeyedCoding])
    {
        [NSException raise:NSInvalidArgumentException format:@"requires keyed coding"];
        return nil;
    }
    static NSSet *plistClasses = nil;
    static __CFOnceToken once = 0L;
    CF_ONCE_BEGIN(once)
        plistClasses = [[NSSet alloc] initWithObjects:[NSData class], [NSString class], [NSArray class], [NSDictionary class], [NSDate class], [NSNumber class], nil];
    CF_ONCE_END(once);
    return [self decodeObjectOfClasses:plistClasses forKey:key];
}

-(id) decodePropertyList
{
    return [NSDeserializer deserializePropertyListFromData: [self decodeDataObject] mutableContainers: NO];
}

- (NSSet<Class> *)allowedClasses
{
    return nil;
}

@end

@implementation NSCoder (NSGeometryCoding)

- (CGRect)decodeRect
{
    float x, y, width, height;
    [self decodeValuesOfObjCTypes:"ffff", &x, &y, &width, &height];
    return CGRectMake(x, y, width, height);
}

- (void)encodeRect:(CGRect)r
{
    float x = r.origin.x, y = r.origin.y, width = r.size.width, height = r.size.height;
    [self encodeValuesOfObjCTypes:"ffff", &x, &y, &width, &height];
}

- (CGSize)decodeSize
{
    float width, height;
    [self decodeValuesOfObjCTypes:"ff", &width, &height];
    return CGSizeMake(width, height);
}

- (void)encodeSize:(CGSize)sz
{
    float width = sz.width, height = sz.height;
    [self encodeValuesOfObjCTypes:"ff", &width, &height];
}

- (CGPoint)decodePoint
{
    CGPoint pt;
    [self decodeValuesOfObjCTypes:@encode(CGPoint), &pt];
    return pt;
}

- (void)encodePoint:(CGPoint)pt
{
    [self encodeValuesOfObjCTypes:@encode(CGPoint), &pt];
}

@end

@implementation NSCoder (NSKeyedGeometryCoding)

- (CGRect)decodeRectForKey:(NSString *)key
{
    NSString *string = [self decodeObjectOfClass:[NSString class] forKey:key];
    return string ? NSRectToCGRect(NSRectFromString(string)) : NSRectToCGRect(NSZeroRect);
}

- (CGSize)decodeSizeForKey:(NSString *)key
{
    NSString *string = [self decodeObjectOfClass:[NSString class] forKey:key];
    return string ? NSSizeToCGSize(NSSizeFromString(string)) : NSSizeToCGSize(NSZeroSize);
}

- (CGPoint)decodePointForKey:(NSString *)key
{
    NSString *string = [self decodeObjectOfClass:[NSString class] forKey:key];
    return string ? NSPointToCGPoint(NSPointFromString(string)) : NSPointToCGPoint(NSZeroPoint);
}

- (void)encodeRect:(CGRect)r forKey:(NSString *)key
{
    [self encodeObject:NSStringFromRect(NSRectFromCGRect(r)) forKey:key];
}

- (void)encodeSize:(CGSize)sz forKey:(NSString *)key
{
    [self encodeObject:NSStringFromSize(NSSizeFromCGSize(sz)) forKey:key];
}

- (void)encodePoint:(CGPoint)pt forKey:(NSString *)key
{
    [self encodeObject:NSStringFromPoint(NSPointFromCGPoint(pt)) forKey:key];
}

@end

