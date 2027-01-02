//
//  NSKeyedUnarchiver.m
//  Foundation
//
//  Copyright (c) 2014 Apportable. All rights reserved.
//

#import <Foundation/NSKeyedArchiver.h>
#include "CFOnce.h"
#import "NSArchiver.h"
#import <Foundation/NSArray.h>
#import "NSCoderInternal.h"
#import "CFInternal.h"
#import <Foundation/NSDictionary.h>
#import <Foundation/NSFileManager.h>
#import <Foundation/NSException.h>
#import <Foundation/NSSet.h>
#import <Foundation/NSURL.h>
#import "NSTemporaryDirectory.h"
#import <CoreFoundation/CFDictionary.h>
#import <CoreFoundation/CFNumber.h>
#import <CoreFoundation/CFStream.h>
#import "ForFoundationOnly.h"
#if !DARLING_NO_LIBDISPATCH
#import <dispatch/dispatch.h>
#endif
#import <objc/runtime.h>
#import <stdlib.h>

static NSMutableDictionary *archiverClasses = nil;

NSString *const NSInvalidUnarchiveOperationException = @"NSInvalidUnarchiveOperationException";

@interface _NSKeyedUnarchiverHelper : NSObject
{
@public
    NSArray *_white;
    NSUInteger _lastRef;
    NSMutableArray *_allowedClasses;
    NSError *_error;
    BOOL _setsErrorOnFailure;
    BOOL _strictSecureDecoding;
    BOOL _allowDecodingCyclesInSecureMode;
}
- (BOOL)classNameAllowed:(Class)class;
- (void)setAllowedClassNames:(NSArray *)classNames;
- (NSArray *)allowedClassNames;
- (void)dealloc;
- (id)init;
@end

@interface NSKeyedUnarchiver (StrictSecureDecoding)
- (void)_enableStrictSecureDecodingMode;
- (void)_allowDecodingCyclesInSecureMode;
@end

@implementation _NSKeyedUnarchiverHelper

- (void)dealloc
{
    if (_white != nil)
    {
        [_white release];
    }
    [_allowedClasses release];
    [_error release];

    [super dealloc];
}

- (id)init
{
    self = [super init];
    if (self != nil)
    {
        _allowedClasses = [[NSMutableArray alloc] init];
    }
    return self;
}

- (BOOL)classNameAllowed:(Class)class
{
    if (_white == nil)
    {
        return YES;
    }

    while (class != Nil)
    {
        NSString *className = NSStringFromClass(class);
        if ([_white containsObject:className])
        {
            return YES;
        }
        class = class_getSuperclass(class);
    }

    return NO;
}

- (void)setAllowedClassNames:(NSArray *)classNames
{
    if (_white == classNames)
    {
        return;
    }
    if (_white != nil)
    {
        [_white release];
    }
    _white = [classNames copy];
}

- (NSArray *)allowedClassNames
{
    return [[_white retain] autorelease];
}

@end

typedef struct offsetDataStruct {
    CFBinaryPlistTrailer trailer;
    uint64_t offset;
    uint64_t valueOffset;
} offsetDataStruct;

@implementation NSKeyedUnarchiver
// Declared in the header; the accessors are the methods of this class.
@dynamic delegate;

static NSString *unescapeKey(NSString *key)
{
    if (key == nil)
    {
        return nil;
    }

    if ([key length] == 0)
    {
        return key;
    }

    if ([key characterAtIndex:0] == '$')
    {
        return [key substringFromIndex:1];
    }

    return key;
}

static NSString *freshGenericKey(NSKeyedUnarchiver *unarchiver)
{
    NSUInteger key = unarchiver->_genericKey++;
    return [NSString stringWithFormat:@"$%lu", (unsigned long)key];
}

// The keys of values decoded without a key ($0, $1, ...) count from 0 in each object, as they
// were encoded.
static id initObjectWithCoder(id allocated, NSKeyedUnarchiver *unarchiver)
{
    int savedGenericKey = unarchiver->_genericKey;
    unarchiver->_genericKey = 0;
    @try
    {
        return [allocated initWithCoder:unarchiver];
    }
    @finally
    {
        unarchiver->_genericKey = savedGenericKey;
    }
}

static BOOL raiseIfFinished(NSKeyedUnarchiver *unarchiver)
{
    if ((unarchiver->_flags & NSArchiverFinished) != 0)
    {
        [NSException raise:NSInvalidUnarchiveOperationException format:@"Tried to decode after unarchiver has completed"];
        return YES;
    }
    return NO;
}

// get int value and update buffer pointer 
static int64_t _getInt(uint8_t **ptrptr)
{
    uint8_t *ptr = *ptrptr;
    uint8_t encodeKey = *ptr++;
    if (encodeKey == kCFBinaryPlistMarkerInt)
    {
        *ptrptr += 2;
        return *ptr;
    }
    if (encodeKey == (kCFBinaryPlistMarkerInt | 1))
    {
        *ptrptr += 3;
        return ((*ptr << 8) + *(ptr + 1));
    }
    if (encodeKey == (kCFBinaryPlistMarkerInt | 2))
    {
        *ptrptr += 5;
        return ((uint32_t)ptr[0] << 24) | ((uint32_t)ptr[1] << 16) | ((uint32_t)ptr[2] << 8) | ptr[3];
    }
    if  (encodeKey == (kCFBinaryPlistMarkerInt | 3)) {  // long long encoding, including all negative values
        *ptrptr += 9;
        uint64_t acc = 0;
        for (int i = 0; i < 8; i++)
        {
            acc <<= 8;
            acc += ptr[i];
        }
        return (int64_t)acc;
    }
    [NSException raise:NSInvalidUnarchiveOperationException format:@"Did not find integer, marker 0x%02x", encodeKey];
    return 0;
}

static BOOL _getOffsetForNestedValueWrap(NSKeyedUnarchiver *unarchiver, NSString *key, uint64_t offset, uint64_t *offsetPtr)
{
    return __CFBinaryPlistGetOffsetForValueFromDictionary3((const uint8_t *)unarchiver->_bytes, unarchiver->_len, offset, 
        &unarchiver->_offsetData->trailer, key, NULL, offsetPtr, NO, unarchiver->_reservedDictionary);
}

static BOOL _getOffsetForValueWrap(NSKeyedUnarchiver *unarchiver, NSString *key, uint64_t *offsetPtr)
{
    return _getOffsetForNestedValueWrap(unarchiver, key, unarchiver->_offsetData->offset, offsetPtr);
}

static inline id getXMLVal(NSKeyedUnarchiver *unarchiver, NSString *key)
{
    CFDictionaryRef dict = CFArrayGetValueAtIndex(unarchiver->_containers, CFArrayGetCount(unarchiver->_containers) - 1);
    if (CFGetTypeID(dict) == CFArrayGetTypeID())
    {
        id uid = (id)CFArrayGetValueAtIndex((CFArrayRef)dict, 0);
        uid = [[uid retain] autorelease];
        CFArrayRemoveValueAtIndex((CFMutableArrayRef)dict, 0);
        return uid;
    }
    id val = (id)CFDictionaryGetValue(dict, key);
    return [[val retain] autorelease];
}

static int64_t _decodeInt(NSKeyedUnarchiver *unarchiver, NSString *key)
{
    if (unarchiver->_containers)
    {
        // XML
        id val = getXMLVal(unarchiver, key);
        int64_t intVal = -1;
        if (val == nil)
        {
            return 0;
        }
        if (CFGetTypeID(val) != CFNumberGetTypeID())
        {
            [NSException raise:NSInvalidUnarchiveOperationException format:@"Did not find number for key %@", key];
            return 0;
        }
        if (CFNumberIsFloatType((CFNumberRef)val))
        {
            [NSException raise:NSInvalidUnarchiveOperationException format:@"Expected an integer, not a float, for key %@", key];
            return 0;
        }
        if (!CFNumberGetValue((CFNumberRef)val, kCFNumberSInt64Type, &intVal))
        {
            @throw [NSException exceptionWithName:NSInvalidUnarchiveOperationException reason:[NSString stringWithFormat:@"Did not find value for key %@", key] userInfo:nil];
        }
        return intVal;
    }
    uint64_t voffset;
    if (!_getOffsetForValueWrap(unarchiver, key, &voffset))
    {
        return 0; // Does not distinguish failure from return 0 !
    }
    uint8_t *ptr = (uint8_t *)(unarchiver->_bytes + voffset);
    return _getInt(&ptr);
}


static BOOL _decodeBool(NSKeyedUnarchiver *unarchiver, NSString *key)
{
    if (unarchiver->_containers)
    {
        // XML
        id val = getXMLVal(unarchiver, key);
        if (val == nil)
        {
            return NO;
        }
        // QUIRK: decodeBoolForKey: accepts an integer-typed value (non-zero is YES). Not documented.
        // Reason: nib archives store booleans as integers. Applies to the binary and XML readers.
        // Test: tests/keyed-archive-decode.m (test_quirk_decode_bool_from_integer)
        if (CFGetTypeID(val) == CFNumberGetTypeID() && !CFNumberIsFloatType((CFNumberRef)val))
        {
            int64_t intVal = 0;
            CFNumberGetValue((CFNumberRef)val, kCFNumberSInt64Type, &intVal);
            return intVal != 0;
        }
        if (CFGetTypeID(val) != CFBooleanGetTypeID())
        {
            [NSException raise:NSInvalidUnarchiveOperationException format:@"Did not find bool value for key %@", key];
            return 0;
        }
        return CFBooleanGetValue((CFBooleanRef)val);
    }

    uint64_t voffset;
    if (!_getOffsetForValueWrap(unarchiver, key, &voffset))
    {
        return NO; // Does not distinguish failure from return NO !
    }
    uint8_t encodedVal = *(uint8_t *)(unarchiver->_bytes + voffset);
    if (encodedVal == kCFBinaryPlistMarkerTrue)
    {
        return YES;
    }
    else if (encodedVal == kCFBinaryPlistMarkerFalse)
    {
        return NO;
    }
    // QUIRK: integer-typed value accepted as a bool, see the XML branch above.
    if (encodedVal >= kCFBinaryPlistMarkerInt && encodedVal <= (kCFBinaryPlistMarkerInt | 3))
    {
        uint8_t *ptr = (uint8_t *)(unarchiver->_bytes + voffset);
        return _getInt(&ptr) != 0;
    }
    [NSException raise:NSInvalidUnarchiveOperationException format:@"Did not find bool value for key %@", key];
    return NO;
}

static double _decodeDouble(NSKeyedUnarchiver *unarchiver, NSString *key)
{
    if (unarchiver->_containers)
    {
        // XML
        id val = getXMLVal(unarchiver, key);
        if (val == nil)
        {
            return 0;
        }
        if (CFGetTypeID(val) != CFNumberGetTypeID())
        {
            [NSException raise:NSInvalidUnarchiveOperationException format:@"Did not find number for key %@", key];
            return 0;
        }
        double doubleVal = -1.0;
        if (!CFNumberGetValue((CFNumberRef)val, kCFNumberFloat64Type, &doubleVal))
        {
            @throw [NSException exceptionWithName:NSInvalidUnarchiveOperationException reason:[NSString stringWithFormat:@"Did not find value for key %@", key] userInfo:nil];
        }
        return doubleVal;
    }
    uint64_t voffset;
    if (!_getOffsetForValueWrap(unarchiver, key, &voffset))
    {
        return 0.0; // Does not distinguish failure from return NO !
    }
    uint8_t *ptr = (uint8_t *)(unarchiver->_bytes + voffset);
    if (*ptr == kCFBinaryPlistMarkerReal + 3) // 8 byte float encoding
    {
        CFSwappedFloat64 swapped64;
        memmove(&swapped64, ptr + 1, 8);
        return CFConvertFloat64SwappedToHost(swapped64);
    }
    if (*ptr == kCFBinaryPlistMarkerReal + 2) // 4 byte float encoding
    {
        CFSwappedFloat32 swapped32;
        memmove(&swapped32, ptr + 1, 4);
        return (double)CFConvertFloat32SwappedToHost(swapped32);
    }
    // QUIRK: decodeDoubleForKey:/decodeFloatForKey: accept an integer-typed value and convert it.
    // Not documented. Reason: archives written by other encoders (nib files) store integral
    // values such as priorities as integers; the integer is converted as is.
    // Test: tests/keyed-archive-decode.m (test_quirk_decode_double_from_integer)
    if (*ptr >= kCFBinaryPlistMarkerInt && *ptr <= (kCFBinaryPlistMarkerInt | 3))
    {
        return (double)_getInt(&ptr);
    }
    [NSException raise:NSInvalidUnarchiveOperationException format:@"Did not find number for key %@", key];
    return 0.0;
}

// Lengths come from the archive, which may be damaged or hostile: nothing outside it is returned.
static const uint8_t *_decodeBytes(NSKeyedUnarchiver *unarchiver, NSString * key, NSUInteger *lenPtr)
{
    if (lenPtr != NULL)
    {
        *lenPtr = 0;
    }

    if (unarchiver->_containers)
    {
        // XML
        id val = getXMLVal(unarchiver, key);
        if (val == nil)
        {
            return NULL;
        }
        CFTypeID typeID = CFGetTypeID(val);
        if (typeID == CFStringGetTypeID() && CFEqual(val, @"$null"))
        {
            return nil;
        }
        if (typeID != CFDataGetTypeID())
        {
            @throw [NSException exceptionWithName:NSInvalidUnarchiveOperationException reason:[NSString stringWithFormat:@"Did not find byte array for key %@", key] userInfo:nil];
            return NULL;
        }
        if (lenPtr != NULL)
        {
            *lenPtr = CFDataGetLength((CFDataRef)val);
        }
        return CFDataGetBytePtr((CFDataRef)val);
    }
    uint64_t voffset;
    if (!_getOffsetForValueWrap(unarchiver, key, &voffset))
    {
        return NULL; // Does not distinguish failure from return NO !
    }
    if (voffset >= unarchiver->_len)
    {
        [NSException raise:NSInvalidUnarchiveOperationException format:@"Byte array for key %@ is outside the archive", key];
    }
    uint8_t *ptr = (uint8_t *)(unarchiver->_bytes + voffset);
    const uint8_t *end = (const uint8_t *)unarchiver->_bytes + unarchiver->_len;
    uint8_t encodeKey = *ptr++;

    if ((encodeKey & 0xf0) == kCFBinaryPlistMarkerASCIIString)
    {
        CFPropertyListRef string;
        if (!__CFBinaryPlistCreateObject((const uint8_t *)unarchiver->_bytes, unarchiver->_len, voffset, &unarchiver->_offsetData->trailer, NULL, 0, unarchiver->_reservedDictionary, &string) ||
            string == nil)
        {
            return nil; // bad encoding
        }
        BOOL isNull = CFEqual(@"$null", string);
        CFRelease(string);
        if (isNull)
        {
            return nil;
        }
    }
    else if ((encodeKey & 0xf0) == kCFBinaryPlistMarkerData)
    {
        uint64_t length = encodeKey & 0xf;
        if (length == 0xf) // longer than 14, an integer object holds the length
        {
            // Its marker gives its own size, 1 to 8 bytes.
            if (ptr >= end || (*ptr & 0xfc) != kCFBinaryPlistMarkerInt || end - ptr <= (1 << (*ptr & 3)))
            {
                [NSException raise:NSInvalidUnarchiveOperationException format:@"Bad byte array length for key %@", key];
            }
            length = (uint64_t)_getInt(&ptr);
        }
        if (length > (uint64_t)(end - ptr))
        {
            [NSException raise:NSInvalidUnarchiveOperationException format:@"Byte array for key %@ is truncated", key];
        }
        if (lenPtr != NULL)
        {
            *lenPtr = (NSUInteger)length;
        }
        return ptr;
    }
    [NSException raise:NSInvalidUnarchiveOperationException format:@"Did not find byte array for key %@", key];
    return NULL;
}

static uint64_t _getSizedInt(const uint8_t *data, uint8_t valSize) {
#if defined(__i386__) || defined(__x86_64__)
    if (valSize == 1) {
        return (uint64_t)*data;
    } else if (valSize == 2) {
        uint16_t val = *(uint16_t *)data;
        return (uint64_t)CFSwapInt16BigToHost(val);
    } else if (valSize == 4) {
        uint32_t val = *(uint32_t *)data;
        return (uint64_t)CFSwapInt32BigToHost(val);
    } else if (valSize == 8) {
        uint64_t val = *(uint64_t *)data;
        return CFSwapInt64BigToHost(val);
    }
#endif
    // Compatability with existing archives, including anything with a non-power-of-2 
    // size and 16-byte values, and architectures that don't support unaligned access
    uint64_t res = 0;
    for (CFIndex idx = 0; idx < valSize; idx++) {
        res = (res << 8) + data[idx];
    }
    return res;
}

static BOOL _getUIDFromData(uint8_t *ptr, NSUInteger *returnVal)
{
    if ((*ptr & 0xf0) != kCFBinaryPlistMarkerUID)
    {
        return NO;
    }
    NSUInteger cnt = (*ptr & 0xf) + 1;

    uint64_t bigint = _getSizedInt(++ptr, cnt);
    if (UINT32_MAX < bigint) 
    {
        return NO;
    }
    *returnVal = (NSUInteger)bigint;
    return YES;
}

// A class is allowed if it is one of the allowed classes or a subclass of one.
// In strict secure decoding mode (-_enableStrictSecureDecodingMode) a class is allowed only
// when it is one of the allowed classes itself; otherwise its subclasses are allowed too.
// Observed on macOS 26.7.3: strictly, an archived Sub is refused when only its superclass Base
// is allowed, and an NSMutableArray when only NSArray is. Test:
// tests/nskeyedunarchiver-strict-decoding.m in Darling's main repository.
static BOOL _classIsAllowed(NSKeyedUnarchiver *unarchiver, Class class, NSSet *allowedClasses)
{
    if (unarchiver->_helper->_strictSecureDecoding)
    {
        return [allowedClasses containsObject:class];
    }
    for (Class allowedClass in allowedClasses)
    {
        if ([class isSubclassOfClass:allowedClass])
        {
            return YES;
        }
    }
    return NO;
}

static NSException *_secureDecodingException(NSString *reason)
{
    return [NSException exceptionWithName:NSInvalidUnarchiveOperationException
                                   reason:reason
                                 userInfo:[NSDictionary dictionaryWithObjects:(id[]){ [NSNumber numberWithInt:4864] } forKeys:(id[]){ @"__NSCoderInternalErrorCode" } count:1]];
}

// The class in the superclass chain of `class` whose own implementation of `sel` is the one
// `class` uses, or Nil when there is none.
static Class _classProvidingMethod(Class class, SEL sel, BOOL classMethod)
{
    Method method = classMethod ? class_getClassMethod(class, sel) : class_getInstanceMethod(class, sel);
    if (method == NULL)
    {
        return Nil;
    }
    IMP imp = method_getImplementation(method);
    for (Class super = class_getSuperclass(class); super != Nil; super = class_getSuperclass(super))
    {
        Method inherited = classMethod ? class_getClassMethod(super, sel) : class_getInstanceMethod(super, sel);
        if (inherited == NULL || method_getImplementation(inherited) != imp)
        {
            break;
        }
        class = super;
    }
    return class;
}

// With secure coding, only classes that adopt NSSecureCoding and answer YES to
// +supportsSecureCoding are instantiated. A class whose -initWithCoder: comes from below the
// class that implements +supportsSecureCoding has not declared that this initializer is
// secure, and is refused too, as on macOS (where all three are documented requirements of
// NSSecureCoding). Returns nil when the class may be decoded.
static NSException *_secureCodingRefusal(Class class)
{
    NSString *name = NSStringFromClass(class);
    if (![class conformsToProtocol:@protocol(NSSecureCoding)])
    {
        return _secureDecodingException([NSString stringWithFormat:@"This decoder will only decode classes that adopt NSSecureCoding. Class '%@' does not adopt it.", name]);
    }
    if (![class respondsToSelector:@selector(supportsSecureCoding)] || ![class supportsSecureCoding])
    {
        return _secureDecodingException([NSString stringWithFormat:@"Class '%@' disallows secure coding. It must return YES from supportsSecureCoding.", name]);
    }
    Class declaresSecure = _classProvidingMethod(class, @selector(supportsSecureCoding), YES);
    Class initializes = _classProvidingMethod(class, @selector(initWithCoder:), NO);
    if (declaresSecure != Nil && initializes != Nil && initializes != declaresSecure && [initializes isSubclassOfClass:declaresSecure])
    {
        return _secureDecodingException([NSString stringWithFormat:@"Class '%@' has a superclass that supports secure coding, but '%@' overrides -initWithCoder: and does not override +supportsSecureCoding. The class must implement +supportsSecureCoding and return YES to verify that its implementation of -initWithCoder: is secure coding compliant.", name, name]);
    }
    return nil;
}

// The class an archived object decodes to (after setClass:forClassName: and
// +classForKeyedUnarchiver) has to be one of the classes allowed for the current decode, or a
// subclass of one, and has to support secure coding. `key` is the key the object was found
// under: the collection's key for its elements in binary archives and the empty string for
// them in XML archives, as on macOS.
static NSException *_secureDecodingRefusal(NSKeyedUnarchiver *unarchiver, Class class, NSString *key)
{
    if (![unarchiver requiresSecureCoding])
    {
        return nil;
    }
    NSSet *allowedClassSet = [unarchiver allowedClasses];
    if (!_classIsAllowed(unarchiver, class, allowedClassSet))
    {
        return _secureDecodingException([NSString stringWithFormat:@"value for key '%@' was of unexpected class '%@'. Allowed classes are '%@'.", key ?: @"", NSStringFromClass(class), allowedClassSet]);
    }
    return _secureCodingRefusal(class);
}


// In strict secure decoding mode, values archived as plain property-list scalars (strings,
// numbers, booleans, data), which carry no class name, are checked too: as the public class
// they were archived as, whatever their concrete class. Observed on macOS 26.7.3: strictly, a
// plain string decodes with {NSString} but not with {NSObject}. Test:
// tests/nskeyedunarchiver-strict-decoding.m in Darling's main repository. Outside strict mode
// they are not checked (see the QUIRK in _decodeObjectBinary). `value` is a +1 reference, which
// is dropped when the value is refused.
static id _strictScalarAllowed(NSKeyedUnarchiver *unarchiver, id value, NSString *key)
{
    if (value == nil || !unarchiver->_helper->_strictSecureDecoding)
    {
        return value;
    }
    Class class = [value class];
    if ([value isKindOfClass:[NSString class]])
        class = [NSString class];
    else if ([value isKindOfClass:[NSNumber class]])
        class = [NSNumber class];
    else if ([value isKindOfClass:[NSData class]])
        class = [NSData class];
    NSSet *allowedClassSet = [unarchiver allowedClasses];
    if (_classIsAllowed(unarchiver, class, allowedClassSet))
    {
        return value;
    }
    CFRelease(value);
    [_secureDecodingException([NSString stringWithFormat:@"value for key '%@' was of unexpected class '%@'. Allowed classes are '%@'.", key ?: @"", NSStringFromClass(class), allowedClassSet]) raise];
    return nil;
}

static Class _mappedOrLoadedClass(NSKeyedUnarchiver *unarchiver, NSString *className)
{
    Class class = [unarchiver classForClassName:className];
    if (class == nil)
    {
        class = [[unarchiver class] classForClassName:className];
    }
    if (class == nil)
    {
        class = NSClassFromString(className);
    }
    return class;
}

// The class for a name the program has neither mapped nor loaded: the first of the archive's
// $classhints (written from +classFallbacksForKeyedArchiver) that names a loaded class, else
// what the delegate offers. Hints are not looked up in the setClass:forClassName: maps, only an
// array of strings counts, and the delegate is asked after the hints (observed on macOS 10.14.4
// and 26.7.3; test: tests/keyed-unarchiver-class-hints.m).
static Class _substituteClass(NSKeyedUnarchiver *unarchiver, NSString *className, id hints, NSArray *classNames)
{
    if ([hints isKindOfClass:[NSArray class]])
    {
        for (id hint in (NSArray *)hints)
        {
            if (![hint isKindOfClass:[NSString class]])
            {
                break;
            }
            Class class = NSClassFromString(hint);
            if (class != nil)
            {
                return class;
            }
        }
    }
    id delegate = unarchiver->_delegate;
    if ([delegate respondsToSelector:@selector(unarchiver:cannotDecodeObjectOfClassName:originalClasses:)])
    {
        return [delegate unarchiver:unarchiver cannotDecodeObjectOfClassName:className originalClasses:classNames];
    }
    return nil;
}

static NSException *_missingClassException(NSString *className, NSString *key)
{
    return [NSException exceptionWithName:NSInvalidUnarchiveOperationException reason:[NSString stringWithFormat:@"Cannot decode object of class %@ for key %@: no such class is loaded", className, key ?: @""] userInfo:nil];
}

// A property list value inside a binary archive's class entry, or nil if the entry has none.
static id _copyClassEntryValue(NSKeyedUnarchiver *unarchiver, NSString *name, uint64_t classOffset) NS_RETURNS_RETAINED
{
    uint64_t offset;
    CFPropertyListRef value = NULL;
    if (!_getOffsetForNestedValueWrap(unarchiver, name, classOffset, &offset) ||
        !__CFBinaryPlistCreateObject((const uint8_t *)unarchiver->_bytes, unarchiver->_len, offset, &unarchiver->_offsetData->trailer, NULL, 0, unarchiver->_reservedDictionary, &value))
    {
        return nil;
    }
    return (id)value;
}

static id _decodeObjectBinary(NSKeyedUnarchiver *unarchiver, NSUInteger uid1, NSString *key) NS_RETURNS_RETAINED
{
    uint64_t voffset = unarchiver->_offsetData->valueOffset;
    NS_AUTORELEASEPOOL_BEGIN
        id mapObject = nil;
        if (CFDictionaryGetValueIfPresent(unarchiver->_refObjMap, (const void *)uid1, (const void **)&mapObject))
        {
            return [mapObject retain];
        }
        if (CFDictionaryGetValueIfPresent(unarchiver->_tmpRefObjMap, (const void *)uid1, (const void **)&mapObject))
        {
            // break infinite recursion
            return [mapObject retain];
        }
        uint64_t nestOffset;
        if (!__CFBinaryPlistGetOffsetForValueFromArray2((const uint8_t *)unarchiver->_bytes, unarchiver->_len, voffset, &unarchiver->_offsetData->trailer, uid1, &nestOffset, unarchiver->_reservedDictionary))
        {
            return nil;
        }

        //
        uint8_t *ptr = (uint8_t *)(unarchiver->_bytes + nestOffset);
        uint8_t marker = *ptr++;
        uint8_t markerTag = (marker & 0xf0);

        // QUIRK: with secure coding, values archived as plain property-list scalars
        // (strings, numbers, booleans and data are stored inline, without a class name) are
        // returned without checking them against the allowed classes: an NSNumber comes back
        // where only NSString is allowed, and an array of strings and numbers decodes with
        // only NSArray allowed. Objects archived with a class name (NSDate, NSURL, NSValue,
        // collections, ...) are always checked. Not documented. Evidence: black-box
        // observation on macOS 10.14.4 (x86_64, i386) and 26.7.3 (x86_64) (tier 2).
        // Test: test_quirk_plist_scalars_unchecked in tests/secure-unarchiver-allowed-classes.m
        if (marker == kCFBinaryPlistMarkerNull)
        {
            return nil;
        }
        else if (marker == kCFBinaryPlistMarkerTrue)
        {
            return _strictScalarAllowed(unarchiver, (id)kCFBooleanTrue, key);
        }
        else if (marker == kCFBinaryPlistMarkerFalse)
        {
            return _strictScalarAllowed(unarchiver, (id)kCFBooleanFalse, key);
        }
        else if (markerTag == kCFBinaryPlistMarkerASCIIString)
        {
            CFPropertyListRef string;
            if (!__CFBinaryPlistCreateObject((const uint8_t *)unarchiver->_bytes, unarchiver->_len, nestOffset, &unarchiver->_offsetData->trailer, NULL, 0, unarchiver->_reservedDictionary, &string) ||
                string == nil)
            {
                return nil;
            }
            if (CFEqual(@"$null", string))
            {
                return nil; // This is a success. nil is the correctly decoded value here.
            }
            return _strictScalarAllowed(unarchiver, (id)string, key);
        }
        else if (markerTag == kCFBinaryPlistMarkerInt || markerTag == kCFBinaryPlistMarkerReal || markerTag == kCFBinaryPlistMarkerData || markerTag == kCFBinaryPlistMarkerUnicode16String)
        {
            CFPropertyListRef obj = NULL;
            if (!__CFBinaryPlistCreateObject((const uint8_t *)unarchiver->_bytes, unarchiver->_len, nestOffset, &unarchiver->_offsetData->trailer, NULL, 0, unarchiver->_reservedDictionary, &obj))
            {
                return nil;
            }
            return _strictScalarAllowed(unarchiver, (id)obj, key);
        }
        else if (markerTag != kCFBinaryPlistMarkerDict)
        {
            RELEASE_LOG("Unimplemented marker 0x%x", markerTag);  // TODO https://code.google.com/p/apportable/issues/detail?id=153 
            return nil;
        }
        uint64_t doffset;
        if (!_getOffsetForNestedValueWrap(unarchiver, @"$class", nestOffset, &doffset))
        {
            return nil;
        }
        NSUInteger uid2;
        if (!_getUIDFromData((uint8_t *)(unarchiver->_bytes + doffset), &uid2))
        {
            return nil;
        }
        uint64_t classOffset;
        if (!__CFBinaryPlistGetOffsetForValueFromArray2((const uint8_t *)unarchiver->_bytes, unarchiver->_len, voffset, &unarchiver->_offsetData->trailer, uid2, &classOffset, unarchiver->_reservedDictionary))
        {
            return nil;
        }
        uint64_t voffset2;
        if (!_getOffsetForNestedValueWrap(unarchiver, @"$classname", classOffset, &voffset2))
        {
            return nil;
        }

        CFPropertyListRef className;
        if (!__CFBinaryPlistCreateObject((const uint8_t *)unarchiver->_bytes, unarchiver->_len, voffset2, &unarchiver->_offsetData->trailer, NULL, 0, unarchiver->_reservedDictionary, &className))
        {
            return nil;
        }
        uint64_t unused;
        if (!_getOffsetForNestedValueWrap(unarchiver, @"$classes", classOffset, &unused))
        {
            return nil;
        }
        Class class = _mappedOrLoadedClass(unarchiver, className);
        if (class == nil)
        {
            id hints = _copyClassEntryValue(unarchiver, @"$classhints", classOffset);
            id classNames = _copyClassEntryValue(unarchiver, @"$classes", classOffset);
            class = _substituteClass(unarchiver, (NSString *)className, hints, classNames);
            [hints release];
            [classNames release];
        }
        if (class == nil)
        {
            NSException *missing = _missingClassException((NSString *)className, key);
            CFRelease(className);
            [missing raise];
        }
#warning TODO implement classNameAllowed https://code.google.com/p/apportable/issues/detail?id=153
        // if (![helper classNameAllowed:class])
        // {
        //     return nil;
        // }
        class = [class classForKeyedUnarchiver];
        if (class == nil)
        {
            @throw [NSException exceptionWithName:NSInvalidUnarchiveOperationException reason:[NSString stringWithFormat:@"No classForKeyedUnarchiver class:%@", className] userInfo:nil];
            return nil;
        }
        NSException *exception = _secureDecodingRefusal(unarchiver, class, key);
        if (className != nil)
        {
            CFRelease(className); 
        }
        if (exception != nil) {
            [exception raise];
        }

        uint64_t pushOldOffset = unarchiver->_offsetData->offset;
        unarchiver->_offsetData->offset = nestOffset;

        id allocated = [class allocWithZone:nil];
        // save the allocated object into the temp map, because we don't want to retain it yet
        CFDictionarySetValue(unarchiver->_tmpRefObjMap, (const void *)uid1, allocated);
        CFDictionarySetValue(unarchiver->_objRefMap, (const void *)allocated, (const void *)uid1);
        id instance;
        @try
        {
            instance = initObjectWithCoder(allocated, unarchiver);
            if (instance != nil)
            {
                instance = [instance awakeAfterUsingCoder:unarchiver];

                NSCAssert(instance != nil, @"object was replaced as nil from awakeAfterUsingCoder:");

                if (unarchiver->_delegate != nil && [unarchiver->_delegate respondsToSelector:@selector(unarchiver:didDecodeObject:)])
                {
                    id delegateRes = [unarchiver->_delegate unarchiver: unarchiver didDecodeObject: instance];
                    if (delegateRes != nil)
                    {
                        instance = delegateRes;
                    }
                }
            }
        }
        @catch (id exception)
        {
            // a refused member (or any other failure) leaves the unarchiver's position as it was
            unarchiver->_offsetData->offset = pushOldOffset;
            CFDictionaryRemoveValue(unarchiver->_tmpRefObjMap, (const void *)uid1);
            CFDictionaryRemoveValue(unarchiver->_objRefMap, (const void *)allocated);
            @throw;
        }
        if (instance != nil)
        {
            // now that we have the actual instance, retain it by putting it into the proper map
            CFDictionarySetValue(unarchiver->_objRefMap, (const void *)instance, (const void *)uid1);
            CFDictionarySetValue(unarchiver->_refObjMap, (const void *)uid1, instance);
        }

        unarchiver->_offsetData->offset = pushOldOffset; // pop it back to handle multiple nested objects

        CFDictionaryRemoveValue(unarchiver->_tmpRefObjMap, (const void *)uid1);
        // if `instance` is a different object and nothing else has been allocated at `allocated` yet,
        // remove it from the map to save some memory
        if (allocated != instance && CFDictionaryGetValue(unarchiver->_objRefMap, (const void*)allocated) == (const void *)uid1) {
            CFDictionaryRemoveValue(unarchiver->_objRefMap, (const void*)allocated);
        }
        return instance;
    NS_AUTORELEASEPOOL_END
}

static inline void deleteLastContainer(CFMutableArrayRef containers)
{
    uint32_t i = CFArrayGetCount(containers) - 1;
    const void *val = CFArrayGetValueAtIndex(containers, i);
    CFArrayRemoveValueAtIndex(containers, i);
    CFRelease(val);
}

static id _decodeObjectXML(NSKeyedUnarchiver *unarchiver, NSString *key)
{
    id val = getXMLVal(unarchiver, key);
    if (val == nil)
    {
        // Not an error condition for some reason?
        return nil;
    }
    if (CFGetTypeID(val) != _CFKeyedArchiverUIDGetTypeID())
    {
        @throw [NSException exceptionWithName:NSInvalidUnarchiveOperationException reason:[NSString stringWithFormat:@"Incorrect unarchiver object format"] userInfo:nil];
        return nil;
    }
    uint32_t uid = _CFKeyedArchiverUIDGetValue((CFKeyedArchiverUIDRef)val);
    if (uid == 0)
    {
        return nil;
    }

    id mapObject;
    if (CFDictionaryGetValueIfPresent(unarchiver->_refObjMap, (const void *)uid, (const void **)&mapObject))
    {
        return [mapObject retain];
    }
    if (CFDictionaryGetValueIfPresent(unarchiver->_tmpRefObjMap, (const void *)uid, (const void **)&mapObject))
    {
        // break infinite recursion
        return [mapObject retain];
    }

    id obj = CFArrayGetValueAtIndex(unarchiver->_objects, uid);
    CFTypeID typeID = CFGetTypeID(obj);
    if (typeID == CFStringGetTypeID() && CFEqual(obj, @"$null"))
    {
        return nil;
    }
    if (typeID == CFStringGetTypeID() || typeID == CFNumberGetTypeID() || typeID == CFBooleanGetTypeID() || typeID == CFDataGetTypeID())
    {
        // Not checked against the allowed classes except in strict mode, as in
        // _decodeObjectBinary (QUIRK there).
        return _strictScalarAllowed(unarchiver, [obj retain], key);
    }

    CFKeyedArchiverUIDRef keyedArchiverUID;
    if ((!(keyedArchiverUID = CFDictionaryGetValue((CFDictionaryRef)obj, @"$class"))) || CFGetTypeID(keyedArchiverUID) != _CFKeyedArchiverUIDGetTypeID())
    {
        @throw [NSException exceptionWithName:NSInvalidUnarchiveOperationException reason:[NSString stringWithFormat:@"Did not find $class in unarchiver"] userInfo:nil];
        return nil;
    }
    uint32_t innerUID = _CFKeyedArchiverUIDGetValue(keyedArchiverUID);
    CFDictionaryRef dict = CFArrayGetValueAtIndex(unarchiver->_objects, innerUID);
    NSString *className = (NSString *)CFDictionaryGetValue(dict, @"$classname");
    if (className == nil)
    {
        @throw [NSException exceptionWithName:NSInvalidUnarchiveOperationException reason:[NSString stringWithFormat:@"Failed to find $classname"] userInfo:nil];
        return nil;
    }
    Class class = _mappedOrLoadedClass(unarchiver, className);
    if (class == nil)
    {
        class = _substituteClass(unarchiver, className, (id)CFDictionaryGetValue(dict, @"$classhints"), (NSArray *)CFDictionaryGetValue(dict, @"$classes"));
    }
    if (class == nil)
    {
        [_missingClassException(className, key) raise];
    }
#warning TODO implement classNameAllowed https://code.google.com/p/apportable/issues/detail?id=153
    // if (![helper classNameAllowed:class])
    // {
    //     return nil;
    // }
    class = [class classForKeyedUnarchiver];
    if (class == nil)
    {
        @throw [NSException exceptionWithName:NSInvalidUnarchiveOperationException reason:[NSString stringWithFormat:@"No classForKeyedUnarchiver class:%@ key:%@", className, key] userInfo:nil];
        return nil;
    }
    // checked before the object becomes the current container, so a refusal leaves the
    // container stack as it was
    NSException *refusal = _secureDecodingRefusal(unarchiver, class, key);
    if (refusal != nil)
    {
        [refusal raise];
    }
    CFRetain(obj);
    CFArrayAppendValue(unarchiver->_containers, obj);

    id allocated = [class allocWithZone:nil];
    CFDictionarySetValue(unarchiver->_tmpRefObjMap, (const void *)uid, allocated);
    CFDictionarySetValue(unarchiver->_objRefMap, (const void *)allocated, (const void *)uid);
    id instance;
    @try
    {
        instance = initObjectWithCoder(allocated, unarchiver);
        if (instance != nil)
        {
            instance = [instance awakeAfterUsingCoder:unarchiver];

            NSCAssert(instance != nil, @"object was replaced as nil from awakeAfterUsingCoder:");
        }
    }
    @catch (id exception)
    {
        // a refused member (or any other failure) leaves the unarchiver's position as it was
        deleteLastContainer(unarchiver->_containers);
        CFDictionaryRemoveValue(unarchiver->_tmpRefObjMap, (const void *)uid);
        CFDictionaryRemoveValue(unarchiver->_objRefMap, (const void *)allocated);
        @throw;
    }
    deleteLastContainer(unarchiver->_containers);
    if (instance != nil)
    {
    #warning TODO flag update for arrays?   https://code.google.com/p/apportable/issues/detail?id=153
        // if (CFArrayCount(_containers) > 0)
        // {
        //     CFTypeRef cVal = CFArrayGetValueAtIndex(unarchiver->_containers, i - 1);
        //     if (CFGetTypeID(cVal) == CFArrayGetTypeID())
        //     {
        //         // TODO modify flags
        //         // Do something to _replacementMap
        //     }
        // }

        if (unarchiver->_delegate != nil && [unarchiver->_delegate respondsToSelector:@selector(unarchiver:didDecodeObject:)])
        {
            id delegateRes = [unarchiver->_delegate unarchiver: unarchiver didDecodeObject: instance];
            if (delegateRes != nil)
            {
                instance = delegateRes;
            }
        }
        CFDictionarySetValue(unarchiver->_objRefMap, (const void *)instance, (const void *)uid);
        CFDictionarySetValue(unarchiver->_refObjMap, (const void *)uid, instance);
    }

    CFDictionaryRemoveValue(unarchiver->_tmpRefObjMap, (const void *)uid);
    if (allocated != instance && CFDictionaryGetValue(unarchiver->_objRefMap, (const void*)allocated) == (const void*)uid) {
        CFDictionaryRemoveValue(unarchiver->_objRefMap, (const void*)allocated);
    }
    return instance;
}

static id _decodeObject(NSKeyedUnarchiver *unarchiver, NSString *key)
{
    if (unarchiver->_containers)
    {
        id xmlReturn;
        NS_AUTORELEASEPOOL_BEGIN
            xmlReturn = _decodeObjectXML(unarchiver, key);
        NS_AUTORELEASEPOOL_END
        return [xmlReturn autorelease];
    }
    uint64_t voffset;
    if (!_getOffsetForValueWrap(unarchiver, key, &voffset))
    {
        return nil;
    }

    NSUInteger uid1;
    if (!_getUIDFromData((uint8_t *)(unarchiver->_bytes + voffset), &uid1))
    {
        return nil;
    }
    id binaryReturn = nil;

    NS_AUTORELEASEPOOL_BEGIN
        binaryReturn = _decodeObjectBinary(unarchiver, uid1, key);
    NS_AUTORELEASEPOOL_END

    return [binaryReturn autorelease];
}

static void createArchiverClasses(void)
{
    static __CFOnceToken archiverClassesOnce = 0L;
    CF_ONCE_BEGIN(archiverClassesOnce)
        archiverClasses = [[NSMutableDictionary alloc] init];
    CF_ONCE_END(archiverClassesOnce);
}

static Class classForClassName(NSString *codedName)
{
    createArchiverClasses();
    return [archiverClasses objectForKey:codedName];
}

// A nil class removes the mapping.
static void setClassForClassName(Class cls, NSString *codedName)
{
    createArchiverClasses();
    if (cls != Nil)
    {
        [archiverClasses setObject:cls forKey:codedName];
    }
    else
    {
        [archiverClasses removeObjectForKey:codedName];
    }
}

+ (Class)classForClassName:(NSString *)codedName
{
    return classForClassName(codedName);
}

+ (void)setClass:(Class)cls forClassName:(NSString *)codedName
{
    setClassForClassName(cls, codedName);
}

+ (id)unarchiveObjectWithData:(NSData *)data
{
    id obj = nil;
    NS_AUTORELEASEPOOL_BEGIN
        NSKeyedUnarchiver *unarchiver = [[NSKeyedUnarchiver alloc] initForReadingWithData:data];
        obj = [[unarchiver decodeObjectForKey:@"root"] retain];
        [unarchiver finishDecoding];
        [unarchiver release];
    NS_AUTORELEASEPOOL_END
    return [obj autorelease];
}

+ (id)unarchiveObjectWithFile:(NSString *)path
{
    id obj = nil;
    NS_AUTORELEASEPOOL_BEGIN
        NSData *data = [NSData dataWithContentsOfMappedFile:path];
        NSKeyedUnarchiver *unarchiver = [[NSKeyedUnarchiver alloc] initForReadingWithData:data];
        obj = [[unarchiver decodeObjectForKey:@"root"] retain];
        [unarchiver finishDecoding];
        [unarchiver release];
    NS_AUTORELEASEPOOL_END
    return [obj autorelease];
}

+ (void)initialize
{
#warning TODO -- https://code.google.com/p/apportable/issues/detail?id=528
    //[NSKeyedArchiver setClassName:@"NSLocalTimeZone" forClass:NSClassFromString(@"__NSLocalTimeZone")];
}

- (id)initWithStream:(CFReadStreamRef)stream
{
    if (stream == nil || CFGetTypeID(stream) == CFReadStreamGetTypeID())
    {
        [NSException raise:NSInvalidArgumentException format:@"invalid stream"];
        [self release];
        return nil;
    }
    if (CFReadStreamGetStatus(stream) < kCFStreamStatusOpen)
    {
        [NSException raise:NSInvalidArgumentException format:@"stream is not open"];
        [self release];
        return nil;
    }
    CFIndex capacity = 1024;
    CFIndex length = 0;
    CFIndex amt = 0;
    UInt8 *buffer = malloc(capacity);
    if (buffer == NULL)
    {
        [self release];
        return nil;
    }
    do {
        if (capacity < 1024 + length)
        {
            capacity *= 2;
            UInt8 *newBuffer = realloc(buffer, capacity);
            if (newBuffer == NULL)
            {
                [self release];
                free(buffer);
                return nil;
            }
            buffer = newBuffer;
        }
        amt = CFReadStreamRead(stream, buffer + length, 1024);
        if (amt > 0)
        {
            length += amt;
        }
        else
        {
            if (amt < 0)
            {
                free(buffer);
                [self release];
                return nil;
            }
            break;
        }
    } while (amt > 0);
    NSData *data = [[NSData alloc] initWithBytesNoCopy:buffer length:length freeWhenDone:YES];
    self = [self initForReadingWithData:data];
    [data release];
    return self;
}

static CFDictionaryValueCallBacks sNSCFDictionaryValueCallBacks = {
    0,
    &_NSCFRetain2,
    &_NSCFRelease2,
    &_NSCFCopyDescription,
    &_NSCFEqual
};

- (id)_initWithStream:(CFReadStreamRef)stream data:(NSData *)data topDict:(CFDictionaryRef)masterDictionary
{
    _nameClassMap = CFDictionaryCreateMutable(kCFAllocatorSystemDefault, 0, &kCFTypeDictionaryKeyCallBacks, &sNSCFDictionaryValueCallBacks);
    _objRefMap = CFDictionaryCreateMutable(NULL, 0, NULL, NULL);
    _tmpRefObjMap = CFDictionaryCreateMutable(kCFAllocatorSystemDefault, 0, NULL, NULL);
    _refObjMap = CFDictionaryCreateMutable(NULL, 0, NULL, &sNSCFDictionaryValueCallBacks);
    return self;
}

- (id)initForReadingWithData:(NSData *)data
{
    if (data == nil)
    {
        [self release];
        return nil;
    }
    
    self = [super init];
    if (self)
    {
        [self setRequiresSecureCoding:NO];
        _helper = [[_NSKeyedUnarchiverHelper alloc] init];

        const uint8_t *bytePtr = CFDataGetBytePtr((CFDataRef)data);
        NSUInteger len = CFDataGetLength((CFDataRef)data);
        if (bytePtr == NULL || len == 0)
        {
            [self release];
            @throw [NSException exceptionWithName:NSInvalidUnarchiveOperationException reason:@"Failed to open archive" userInfo:nil];
            return nil;
        }
        if (len <= strlen("<?xml version="))
        {
            [self release];
            return nil;
        }
        if (bytePtr[1] == '\v')
        {
            // TODO
            [self release];
            return nil;
        }

        uint8_t marker;
        CFBinaryPlistTrailer trailer;
        uint64_t offset;
        if (!__CFBinaryPlistGetTopLevelInfo(bytePtr, len, &marker, &offset, &trailer))
        {
            //handle XML list
            CFPropertyListRef plist = CFPropertyListCreateWithData(kCFAllocatorSystemDefault, (CFDataRef)data, kCFPropertyListMutableContainers, NULL, NULL);
            if (plist == NULL)
            {
                [self release];
                return nil;
            }
            CFNumberRef version = CFDictionaryGetValue((CFDictionaryRef)plist, @"$version");

            int32_t intVal;
            if (version == NULL || CFGetTypeID(version) != CFNumberGetTypeID() || !CFNumberGetValue(version, kCFNumberSInt32Type, &intVal) || intVal != NSKeyedArchiverPlistVersion)
            {
                CFRelease(plist);
                RELEASE_LOG("NSKeyedArchiver: Failed to open archive");
                [self release];
                return nil;
            }
            id top = CFDictionaryGetValue((CFDictionaryRef)plist, @"$top");
            _objects = CFDictionaryGetValue((CFDictionaryRef)plist, @"$objects");
            CFRetain(_objects);

            if (top == NULL || _objects == NULL)
            {
                [self release];
                @throw [NSException exceptionWithName:NSInvalidUnarchiveOperationException reason:@"Improperly formatted archive" userInfo:nil];
                return nil;
            }
            _containers = CFArrayCreateMutable(NULL, 0, NULL);
            if (_containers == NULL)
            {
                // TODO error
                CFRelease(plist);
                [self release];
                return nil;
            }
            
            CFRetain(top);
            CFArrayAppendValue(_containers, top);

            [self _initWithStream:nil data:nil topDict:(CFDictionaryRef)plist];
            CFRelease(plist);
        }
        else
        {
            // Binary plist
            uint64_t voffset;
            CFPropertyListRef plist;

            if (!__CFBinaryPlistGetOffsetForValueFromDictionary3(bytePtr, len, offset, &trailer, @"$version", NULL, &voffset, NO, NULL) ||
                !__CFBinaryPlistCreateObject(bytePtr, len, voffset, &trailer, NULL, 0, NULL, &plist))
            {
                [self release];
                return nil;
            }
            [(id)plist autorelease];
            int32_t intVal;
            if (CFGetTypeID(plist) != CFNumberGetTypeID() || !CFNumberGetValue((CFNumberRef)plist, kCFNumberSInt32Type, &intVal) || intVal != NSKeyedArchiverPlistVersion)
            {
                [self release];
                return nil;
            }

            _offsetData = (offsetDataStruct *)malloc(sizeof(offsetDataStruct));
            memcpy(_offsetData, &trailer, sizeof(CFBinaryPlistTrailer));

            if (!__CFBinaryPlistGetOffsetForValueFromDictionary3(bytePtr, len, offset, &trailer, @"$top", NULL, &_offsetData->offset, NO, NULL))
            {
                [self release];
                return nil;
            }
            if (!__CFBinaryPlistGetOffsetForValueFromDictionary3(bytePtr, len, offset, &trailer, @"$objects", NULL, &_offsetData->valueOffset, NO, NULL))
            {
                [self release];
                return nil;
            }

            _data = CFRetain(data);
            _bytes = (const char *)bytePtr;
            _len = len;

            _nameClassMap = CFDictionaryCreateMutable(kCFAllocatorSystemDefault, 0, &kCFTypeDictionaryKeyCallBacks, &sNSCFDictionaryValueCallBacks);
            _objRefMap = CFDictionaryCreateMutable(NULL, 0, NULL, NULL);
            _tmpRefObjMap = CFDictionaryCreateMutable(kCFAllocatorSystemDefault, 0, NULL, NULL);
            _refObjMap = CFDictionaryCreateMutable(NULL, 0, NULL, &sNSCFDictionaryValueCallBacks);
            _reservedDictionary = CFDictionaryCreateMutable(NULL, 0, NULL, &sNSCFDictionaryValueCallBacks);
        }
    }
    return self;
}

- (id)initForReadingFromData:(NSData *)data error:(NSError **)error
{
    if (error != NULL)
    {
        *error = nil;
    }
    id unarchiver = nil;
    @try
    {
        unarchiver = [self initForReadingWithData: data];
    }
    @catch (NSException *exception)
    {
        unarchiver = nil;
    }
    if (unarchiver == nil)
    {
        if (error != NULL)
        {
            *error = [NSError errorWithDomain:NSCocoaErrorDomain code:NSCoderReadCorruptError userInfo:[NSDictionary dictionaryWithObjects:(id[]){ @"The saved data cannot be read." } forKeys:(id[]){ NSLocalizedDescriptionKey } count:1]];
        }
        return nil;
    }
    // This initializer requires secure coding and reports decoding failures through -error,
    // not by raising (both documented for it).
    [(NSKeyedUnarchiver *)unarchiver setRequiresSecureCoding:YES];
    [(NSKeyedUnarchiver *)unarchiver setDecodingFailurePolicy:NSDecodingFailurePolicySetErrorAndReturn];
    return unarchiver;
}

- (NSDecodingFailurePolicy)decodingFailurePolicy
{
    return _helper->_setsErrorOnFailure ? NSDecodingFailurePolicySetErrorAndReturn : NSDecodingFailurePolicyRaiseException;
}

- (void)setDecodingFailurePolicy:(NSDecodingFailurePolicy)policy
{
    _helper->_setsErrorOnFailure = (policy == NSDecodingFailurePolicySetErrorAndReturn);
}

- (BOOL)_recordDecodeFailure:(NSException *)exception
{
    if (![[exception name] isEqualToString:NSInvalidUnarchiveOperationException])
    {
        return NO;
    }
    // QUIRK: with the set-error-and-return failure policy (the default of
    // -initForReadingFromData:error:) a refused class or malformed value does not
    // raise: the decode returns nil (or zero for scalar decodes) and -error holds a
    // read-corrupt error (code 4864). This applies to binary and XML property list
    // archives alike. Not documented in detail. Evidence: black-box observation on
    // macOS 26.7.3 (tier 2), MC26.13.
    // Test: test_quirk_set_error_policy_returns_nil in tests/secure-coding-conformance.m
    NSError *failure = [NSError errorWithDomain:NSCocoaErrorDomain code:NSCoderReadCorruptError userInfo:[NSDictionary dictionaryWithObjects:(id[]){ @"The saved data cannot be read.", [exception reason] ?: @"" } forKeys:(id[]){ NSLocalizedDescriptionKey, NSDebugDescriptionErrorKey } count:2]];
    _helper->_error = [failure retain];
    return YES;
}

- (NSError *)error
{
    return _helper->_error;
}

- (void)failWithError:(NSError *)error
{
    if (_helper->_error == nil)
    {
        _helper->_error = [error retain];
    }
    if (!_helper->_setsErrorOnFailure)
    {
        [NSException raise:NSInvalidUnarchiveOperationException format:@"%@", [error localizedDescription]];
    }
}

- (id)init
{
    [NSException raise:NSInvalidArgumentException format:@"Cannot use -init on %@", [self class]];
    [self release];
    return nil;
}

- (void)dealloc
{
    [_helper release];
    if (_offsetData) {
        free(_offsetData); //CFBinaryPlistTrailers are not CFTypes.
    }
    if (_data) {
        CFRelease(_data);
    }
    if (_nameClassMap) {
        CFRelease(_nameClassMap);
    }
    if (_objRefMap) {
        CFRelease(_objRefMap);
    }
    if (_tmpRefObjMap) {
        CFRelease(_tmpRefObjMap);
    }
    if (_reservedDictionary) {
        CFRelease(_reservedDictionary);
    }
    if (_containers) {
        CFIndex count = CFArrayGetCount(_containers);
        for (int i = 0; i < count; i++)
        {
            const void *val = CFArrayGetValueAtIndex(_containers, i);
            CFRelease(val);
        }
        CFRelease(_containers);
    }
    if (_objects) {
        CFRelease(_objects);
    }
    if (_refObjMap) {
        CFRelease(_refObjMap);
    }

    [super dealloc];
}

- (NSUInteger)systemVersion
{
    return NSKeyedArchiverSystemVersion;
}

- (NSInteger)versionForClassName:(NSString *)className
{
    if (className == nil)
    {
        return NSNotFound;
    }
    Class c = _mappedOrLoadedClass(self, className);
    return c != Nil ? [c version] : NSNotFound;
}

- (void)decodeArrayOfObjCType:(const char *)type count:(NSUInteger)count at:(void *)array
{
    if (raiseIfFinished(self))
    {
        return;
    }
    if (type == NULL)
    {
        [NSException raise:NSInvalidArgumentException format:@"NULL type"];
        return;
    }
    if (array == NULL)
    {
        [NSException raise:NSInvalidArgumentException format:@"NULL array"];
        return;
    }
    if (count == 0)
    {
        [NSException raise:NSInvalidArgumentException format:@"Zero count"];
        return;
    }

    switch (*type)
    {
        case _C_STRUCT_B:
        case _C_UNION_B:
        case _C_ARY_B:
            [NSException raise:NSInvalidArgumentException format:@"Unsupported type"];
            return;

        default:
        {
            // The values are archived as an object of their own, which a secure unarchiver
            // decodes whatever classes the caller allows.
            id objects;
            [_helper->_allowedClasses addObject:[NSSet setWithObject:[_NSKeyedCoderOldStyleArray class]]];
            @try
            {
                objects = [self decodeObject];
            }
            @finally
            {
                [_helper->_allowedClasses removeLastObject];
            }
            if (![objects isKindOfClass:[_NSKeyedCoderOldStyleArray class]])
            {
                [NSException raise:NSInvalidUnarchiveOperationException format:@"Decoded object was not an array of objects"];
                return;
            }
            [objects fillObjCType:*type count:count at:array];
        }
    }
}

- (void)decodeValueOfObjCType:(const char *)type at:(void *)addr
{
    if (raiseIfFinished(self))
    {
        return;
    }
    if (type == NULL)
    {
        [NSException raise:NSInvalidArgumentException format:@"NULL type"];
        return;
    }
    if (addr == NULL)
    {
        [NSException raise:NSInvalidArgumentException format:@"NULL address"];
        return;
    }

    switch (*type)
    {
        case _C_CLASS:
        {
            id className = _decodeObject(self, freshGenericKey(self));
            Class class = NSClassFromString((NSString *)className);
            *(Class *)addr = class;
            break;
        }

        case _C_ID:
        {
            id object = _decodeObject(self, freshGenericKey(self));
            *(id *)addr = object;
            break;
        }

        case _C_SEL:
        {
            id selectorName = _decodeObject(self, freshGenericKey(self));
            SEL selector = NSSelectorFromString((NSString *)selectorName);
            *(SEL *)addr = selector;
            break;
        }

        case _C_CHARPTR:
        case _C_ATOM:
        {
            id string = _decodeObject(self, freshGenericKey(self));
            const char *cString = [(NSString *)string UTF8String];
            *(const char **)addr = cString;
            break;
        }

        case _C_CHR:
        case _C_UCHR:
        {
            *(char *)addr = (char)_decodeInt(self, freshGenericKey(self));
            break;
        }

        case _C_SHT:
        case _C_USHT:
        {
            *(short *)addr = (short)_decodeInt(self, freshGenericKey(self));
            break;
        }

        case _C_INT:
        case _C_UINT:
        {
            *(int *)addr = (int)_decodeInt(self, freshGenericKey(self));
            break;
        }

        case _C_LNG:
        case _C_ULNG:
        {
            *(long *)addr = (long)_decodeInt(self, freshGenericKey(self));
            break;
        }

        case _C_LNG_LNG:
        case _C_ULNG_LNG:
        {
            *(long long *)addr = (long long)_decodeInt(self, freshGenericKey(self));
            break;
        }

        case _C_BOOL:
        {
            *(bool *)addr = _decodeBool(self, freshGenericKey(self)) != NO;
            break;
        }

        case _C_FLT:
        {
            *(float *)addr = (float)_decodeDouble(self, freshGenericKey(self));
            break;
        }

        case _C_DBL:
        {
            *(double *)addr = _decodeDouble(self, freshGenericKey(self));
            break;
        }

        case _C_ARY_B:
        {
            char *elementType = NULL;
            NSUInteger count = strtol(type + 1, &elementType, 10);
            if (*elementType == ']')
            {
                [NSException raise:NSInvalidArgumentException format:@"Malformed array type encoding"];
                return;
            }

            [self decodeArrayOfObjCType:elementType count:count at:addr];

            break;
        }

        case _C_STRUCT_B:
        case _C_UNION_B:
        default:
        {
            [NSException raise:NSInvalidArgumentException format:@"Unsupported type: %c", *type];
            return;
        }
    }
}

- (void)decodeValuesOfObjCTypes:(const char *)types, ...
{
    va_list addrs;
    va_start(addrs, types);

    while (*types)
    {
        void *addr = va_arg(addrs, void *);
        [self decodeValueOfObjCType:types at:addr];
        // Note that this method only supports primitive types, so we
        // can simply increment the pointer, as all allowed types have
        // one character encodings.
        types++;
    }

    va_end(addrs);
}

- (void *)decodeBytesWithReturnedLength:(NSUInteger *)len
{
    NSUInteger length = 0;
    // -[NSKeyedArchiver encodeBytes:length:] stores the bytes under the next generic key.
    const uint8_t *bytes = [self decodeBytesForKey:freshGenericKey(self) returnedLength:&length];
    if (len != NULL)
    {
        *len = length;
    }
    // A copy, so that it lasts until the autorelease pool is drained, whatever becomes of the unarchiver.
    return bytes != NULL ? [[NSMutableData dataWithBytes:bytes length:length] mutableBytes] : NULL;
}

- (NSData *)decodeDataObject
{
    return [self decodeObject];
}

- (id)decodeObject
{
    return _decodeObject(self, freshGenericKey(self));
}

- (unsigned int)_currentUniqueIdentifier
{
#warning TODO
    DEBUG_BREAK();
    return 0;
}

- (id)_decodePropertyListForKey:(NSString *)key
{
    id obj = nil;
    if (_containers)
    {
        CFIndex count = CFArrayGetCount(_containers);
        CFTypeRef last = (CFTypeRef)CFArrayGetValueAtIndex(_containers, count - 1);
        CFTypeID type = CFGetTypeID(last);
        if (type == CFArrayGetTypeID())
        {
            obj = [[(id)CFArrayGetValueAtIndex((CFArrayRef)last, 0) retain] autorelease];
        }
        else
        {
            obj = [[(id)CFDictionaryGetValue((CFDictionaryRef)last, key) retain] autorelease];
        }
    }
    else
    {
        uint64_t voffset;
        if (__CFBinaryPlistGetOffsetForValueFromDictionary3((const uint8_t *)_bytes, _len, _offsetData->offset, &_offsetData->trailer, key, NULL, &voffset, NO, _reservedDictionary))
        {
            CFPropertyListRef value = NULL;
            if (!__CFBinaryPlistCreateObject((const uint8_t *)_bytes, _len, voffset, &_offsetData->trailer, NULL, 0, _reservedDictionary, &value))
            {
                [(id)value release];
                [NSException raise:NSInvalidUnarchiveOperationException format:@"data is corrupted?"];
                return nil;
            }
            obj = [(id)value autorelease];
        }
    }
    return obj;
}

- (const uint8_t *)decodeBytesForKey:(NSString *)key returnedLength:(NSUInteger *)len
{
    _flags |= NSKeyedArchivingStarted;

    if (raiseIfFinished(self))
    {
        return NULL;
    }
    if (!_helper->_setsErrorOnFailure)
    {
        return _decodeBytes(self, key, len);
    }
    if (_helper->_error != nil)
    {
        return NULL;
    }
    @try
    {
        return _decodeBytes(self, key, len);
    }
    @catch (NSException *exception)
    {
        if (![self _recordDecodeFailure:exception])
        {
            @throw;
        }
        return NULL;
    }
}

- (double)decodeDoubleForKey:(NSString *)key
{
    _flags |= NSKeyedArchivingStarted;

    if (raiseIfFinished(self))
    {
        return 0.0;
    }

    if (!_helper->_setsErrorOnFailure)
    {
        return _decodeDouble(self, unescapeKey(key));
    }
    if (_helper->_error != nil)
    {
        return 0.0;
    }
    @try
    {
        return _decodeDouble(self, unescapeKey(key));
    }
    @catch (NSException *exception)
    {
        if (![self _recordDecodeFailure:exception])
        {
            @throw;
        }
        return 0.0;
    }
}

- (float)decodeFloatForKey:(NSString *)key
{
    _flags |= NSKeyedArchivingStarted;

    if (raiseIfFinished(self))
    {
        return 0.0f;
    }

    if (!_helper->_setsErrorOnFailure)
    {
        return (float)_decodeDouble(self, unescapeKey(key));
    }
    if (_helper->_error != nil)
    {
        return 0.0f;
    }
    @try
    {
        return (float)_decodeDouble(self, unescapeKey(key));
    }
    @catch (NSException *exception)
    {
        if (![self _recordDecodeFailure:exception])
        {
            @throw;
        }
        return 0.0f;
    }
}

- (long long)decodeInt64ForKey:(NSString *)key
{
    _flags |= NSKeyedArchivingStarted;

    if (raiseIfFinished(self))
    {
        return 0ll;
    }

    if (!_helper->_setsErrorOnFailure)
    {
        return (long long)_decodeInt(self, unescapeKey(key));
    }
    if (_helper->_error != nil)
    {
        return 0ll;
    }
    @try
    {
        return (long long)_decodeInt(self, unescapeKey(key));
    }
    @catch (NSException *exception)
    {
        if (![self _recordDecodeFailure:exception])
        {
            @throw;
        }
        return 0ll;
    }
}

- (int)decodeInt32ForKey:(NSString *)key
{
    _flags |= NSKeyedArchivingStarted;

    if (raiseIfFinished(self))
    {
        return 0;
    }

    if (!_helper->_setsErrorOnFailure)
    {
        return (int)_decodeInt(self, unescapeKey(key));
    }
    if (_helper->_error != nil)
    {
        return 0;
    }
    @try
    {
        return (int)_decodeInt(self, unescapeKey(key));
    }
    @catch (NSException *exception)
    {
        if (![self _recordDecodeFailure:exception])
        {
            @throw;
        }
        return 0;
    }
}

- (int)decodeIntForKey:(NSString *)key
{
    _flags |= NSKeyedArchivingStarted;

    if (raiseIfFinished(self))
    {
        return 0;
    }

    if (!_helper->_setsErrorOnFailure)
    {
        return _decodeInt(self, unescapeKey(key));
    }
    if (_helper->_error != nil)
    {
        return 0;
    }
    @try
    {
        return _decodeInt(self, unescapeKey(key));
    }
    @catch (NSException *exception)
    {
        if (![self _recordDecodeFailure:exception])
        {
            @throw;
        }
        return 0;
    }
}

- (BOOL)decodeBoolForKey:(NSString *)key
{
    _flags |= NSKeyedArchivingStarted;

    if (raiseIfFinished(self))
    {
        return NO;
    }

    if (!_helper->_setsErrorOnFailure)
    {
        return _decodeBool(self, unescapeKey(key));
    }
    if (_helper->_error != nil)
    {
        return NO;
    }
    @try
    {
        return _decodeBool(self, unescapeKey(key));
    }
    @catch (NSException *exception)
    {
        if (![self _recordDecodeFailure:exception])
        {
            @throw;
        }
        return NO;
    }
}

- (NSArray *)_decodeArrayOfObjectsForKey:(NSString *)key
{
    if (raiseIfFinished(self))
    {
        return nil;
    }

    if (_containers)
    {
        // XML
        NSArray *array = getXMLVal(self, key);
        if (array == nil)
        {
            return nil;
        }
        if (CFGetTypeID((id)array) != CFArrayGetTypeID())
        {
            @throw [NSException exceptionWithName:NSInvalidUnarchiveOperationException reason:[NSString stringWithFormat:@"Did not find array for key %@", key] userInfo:nil];
            return nil;
        }
        int len = [array count];

        if (len == 0)
        {
            return [NSArray array];
        }

        id objs[256];
        id *elements = objs;
        if (len > 256)
        {
            elements = (id *)malloc(len * sizeof(id));
            if (elements == NULL)
            {
                @throw [NSException exceptionWithName:NSInvalidUnarchiveOperationException reason:[NSString stringWithFormat:@"Failed to allocate memory for %@", key] userInfo:nil];
                return nil;
            }
        }
        
        CFRetain(array);
        CFArrayAppendValue(_containers, array);

#warning TODO _flags management
        // An element that raises must not leave the caller, who may catch that, reading from this array.
        @try
        {
            for (int i = 0; i < len; i++)
            {
                elements[i] = _decodeObjectXML(self, nil);
            }
        }
        @finally
        {
            deleteLastContainer(_containers);
        }

#warning TODO _flags management
        // CFTypeRef tbd = CFArrayGetValueAtIndex(_containers, index - 1);

        NSArray *retVal = [[NSArray alloc] initWithObjects:elements count:len];
        for (int i = len - 1; i >= 0; i--)
        {
            [elements[i] release];
        }
        if (elements != objs)
        {
            free(elements);
        }
        return [retVal autorelease];
    }

    uint64_t voffset;
    if (!_getOffsetForValueWrap(self, unescapeKey(key), &voffset))
    {
        return nil;
    }

    uint8_t *ptr = (uint8_t *)(_bytes + voffset);
    uint8_t encodeKey = *ptr++;

    if ((encodeKey & 0xf0) != kCFBinaryPlistMarkerArray)
    {
        [NSException raise:NSInvalidUnarchiveOperationException format:@"Did not find array for key %@", key];
        return nil;
    }
    int len = encodeKey & 0xf;
    if (len == 0xf)
    {
        len = (int)_getInt(&ptr);
    }

    if (len == 0) {
        return [NSArray array];
    }
    id objs[256];
    id *elements = &objs[0];
    if (len > 256)
    {
        elements = (id *)malloc(len * sizeof(id));
        if (elements == NULL)
        {
            @throw [NSException exceptionWithName:NSInvalidUnarchiveOperationException reason:[NSString stringWithFormat:@"Failed to allocate memory for %@", key] userInfo:nil];
            return nil;
        }
    }
    BOOL error = NO;
    int errorIndex = 0;
    const int elementCount = len;   // len is truncated to the failing index below

    for (int i = 0; i < len; i++)
    {
        uint64_t offset2;
        if (!__CFBinaryPlistGetOffsetForValueFromArray2((const uint8_t *)_bytes, _len, voffset, &_offsetData->trailer, i, &offset2, _reservedDictionary))
        {
            error = YES;
        }
        NSUInteger uid1 = 0;
        if (!error && !_getUIDFromData((uint8_t *)(_bytes + offset2), &uid1))
        {
            error = YES;
        }
        if (!error)
        {
            elements[i] = _decodeObjectBinary(self, uid1, key);
            if (elements[i] == nil)
            {
                error = YES;
            }
        }
        if (error)
        {
            errorIndex = i;
            len = i;
            break;
        }
    }

    NSArray *array = error ? nil : [[NSArray alloc] initWithObjects:elements count:len];

    for (int i = len - 1; i >= 0; i--)
    {
        [elements[i] release];
    }
    if (elements != &objs[0])
    {
        free(elements);
    }
    if (error)
    {
        // Callers pair this array with another decoded array by index, so returning a short
        // one lets a decode failure read as data and surface much later as a range exception.
        [NSException raise:NSInvalidUnarchiveOperationException
                    format:@"Failed to decode element %d of %d in array for key %@",
                           errorIndex, elementCount, key];
    }
    return [array autorelease];
}

- (void)setRequiresSecureCoding:(BOOL)secured
{
    if (_flags & NSKeyedArchivingStarted) {
        [NSException raise:NSInvalidUnarchiveOperationException
                    format:@"%s: %@, %@",
                    __PRETTY_FUNCTION__,
                    @"The unarchiver process has started",
                    @"you can no longer set the secure coding."];
    }
    
    if (secured)
    {
        _flags |= NSSecureCodingFlag;
    }
    else
    {
        _flags &= ~NSSecureCodingFlag;
    }
}

- (BOOL)requiresSecureCoding
{
    return (_flags & NSSecureCodingFlag) != 0;
}

- (void)_enableStrictSecureDecodingMode
{
    [self setRequiresSecureCoding:YES];
    _helper->_strictSecureDecoding = YES;
}

- (void)_allowDecodingCyclesInSecureMode
{
    _helper->_allowDecodingCyclesInSecureMode = YES;
}

- (NSSet<Class> *)allowedClasses
{
    if ([self requiresSecureCoding])
    {
        return [_helper->_allowedClasses lastObject];
    }
    else
    {
        return [super allowedClasses];
    }
}

- (id)decodeObjectOfClasses:(NSSet<Class> *)classes forKey:(NSString *)key
{
    if ([self requiresSecureCoding])
    {
        if (classes == nil)
        {
            return [self decodeObjectForKey:key];
        }
        else
        {
            // The classes apply to this object and, unless they ask for other classes, to the
            // objects its -initWithCoder: decodes; they stop applying however the decode ends.
            [_helper->_allowedClasses addObject:classes];
            @try
            {
                return [self decodeObjectForKey:key];
            }
            @finally
            {
                [_helper->_allowedClasses removeLastObject];
            }
        }
    }
    else
    {
        return [super decodeObjectOfClasses:classes forKey:key];
    }
}

- (id)decodeObjectOfClass:(Class)cls forKey:(NSString *)key
{
    _flags |= NSKeyedArchivingStarted;

    if ([self requiresSecureCoding])
    {
        NSSet *classSet = nil;
        if (cls != Nil)
        {
            classSet = [NSSet setWithObject:cls];
        }
        return [self decodeObjectOfClasses:classSet forKey:key];
    }
    else
    {
        return [super decodeObjectOfClass:cls forKey:key];
    }
}

- (id)decodeObjectForKey:(NSString *)key
{
    _flags |= NSKeyedArchivingStarted;

    if (!_helper->_setsErrorOnFailure)
    {
        return _decodeObject(self, unescapeKey(key));
    }
    if (_helper->_error != nil)
    {
        return nil; // after a failure every decode returns nil
    }
    @try
    {
        id object = _decodeObject(self, unescapeKey(key));
        // A refused member decoded inside this object's initializer returned nil and recorded the
        // failure; the object built around it is not handed out.
        return _helper->_error != nil ? nil : object;
    }
    @catch (NSException *exception)
    {
        if (![self _recordDecodeFailure:exception])
        {
            @throw;
        }
        return nil;
    }
}

- (BOOL)containsValueForKey:(NSString *)key
{
    NSString *uKey = unescapeKey(key);
    if (_containers != nil)
    {
        // XML
        return getXMLVal(self, uKey) != nil;
    }
    return _getOffsetForValueWrap(self, uKey, NULL);
}

- (void)_replaceObject:(id)obj withObject:(id)replacement
{
#warning TODO https://code.google.com/p/apportable/issues/detail?id=153
    DEBUG_BREAK();
}

- (void)replaceObject:(id)obj withObject:(id)replacement
{
    if (_delegate != nil && [_delegate respondsToSelector:@selector(unarchiver:willReplaceObject:withObject:)])
    {
        [_delegate unarchiver: self willReplaceObject: obj withObject: replacement];
    }
    if (obj != replacement)
    {
        void *uid = CFDictionaryGetValue(_objRefMap, obj);
        CFDictionaryRemoveValue(_tmpRefObjMap, (const void *)uid);
        CFDictionarySetValue(_refObjMap, uid, replacement);
        CFDictionarySetValue(_objRefMap, replacement, uid);
    }
}

- (void)finishDecoding
{
    if ((_flags & NSArchiverFinished) != 0)
    {
        return;
    }

    _flags |= NSArchiverFinished;

    if ((_delegate != nil) && [_delegate respondsToSelector:@selector(unarchiverWillFinish:)])
    {
        [_delegate unarchiverWillFinish:self];
    }

    if ((_delegate != nil) && [_delegate respondsToSelector:@selector(unarchiverDidFinish:)])
    {
        [_delegate unarchiverDidFinish:self];
    }
}

- (void)setAllowedClasses:(NSArray *)classes
{
    [self _setAllowedClassNames:classes];
}

- (void)_setAllowedClassNames:(NSArray *)classNames
{
    [_helper setAllowedClassNames:classNames];
}

- (NSArray *)_allowedClassNames
{
    return [_helper allowedClassNames];
}

- (Class)classForClassName:(NSString *)className
{
    if (_nameClassMap == NULL || className == nil)
    {
        return Nil;
    }
    return (Class)CFDictionaryGetValue(_nameClassMap, className);
}

- (void)setClass:(Class)cls forClassName:(NSString *)name
{
    if (cls != Nil)
    {
        CFDictionarySetValue(_nameClassMap, name, cls);
    }
    else
    {
        CFDictionaryRemoveValue(_nameClassMap, name);
    }
}

- (id)delegate
{
    return _delegate;
}

- (void)setDelegate:(id <NSKeyedUnarchiverDelegate>)delegate
{
    if (_delegate != delegate)
    {
        _delegate = delegate;
    }
}

- (BOOL)allowsKeyedCoding
{
    return YES;
}

- (id)description
{
    return [super description];
}

- (id)_blobForCurrentObject
{
#warning TODO
    DEBUG_BREAK();
    return nil;
}

@end

// Decodes the root object with secure coding, as on macOS: every object decoded, the root
// included, must be of one of the given classes (no property list classes are added), except
// values archived as plain property-list scalars, which are not checked (see the QUIRK in
// _decodeObjectBinary). Observed on macOS 10.14.4 and 26.7.3: an archived string decodes with
// {NSNumber}, {NSDate} or an empty set of classes, and an array of dates with {NSArray} fails
// with NSCoderReadCorruptError. Tests: tests/nskeyedunarchiver-strict-decoding.m in Darling's
// main repository, tests/keyed-archive-decode.m.
@implementation NSKeyedUnarchiver (NSUnarchivingOfClasses)

static NSError *unarchivingError(NSInteger code, NSString *description)
{
    return [NSError errorWithDomain: NSCocoaErrorDomain
                               code: code
                           userInfo: [NSDictionary dictionaryWithObjects:(id[]){ description } forKeys:(id[]){ NSLocalizedDescriptionKey } count:1]];
}

static id unarchiveRootObject(NSSet *classes, NSData *data, BOOL strict, NSError **error)
{
    if (error)
        *error = nil;
    if (data == nil || classes == nil || (strict && [classes count] == 0)) {
        if (error)
            *error = unarchivingError(NSCoderReadCorruptError, @"The saved data or the expected classes are missing.");
        return nil;
    }

    id object = nil;
    NSKeyedUnarchiver *unarchiver = nil;
    @try {
        unarchiver = [[NSKeyedUnarchiver alloc] initForReadingWithData: data];
        if (unarchiver == nil) {
            // Data that is not a keyed archive is corrupt, not merely lacking a root object.
            if (error)
                *error = unarchivingError(NSCoderReadCorruptError, @"The saved data cannot be read.");
            return nil;
        }
        if (strict)
            [unarchiver _enableStrictSecureDecodingMode];
        else
            [unarchiver setRequiresSecureCoding: YES];
        object = [[unarchiver decodeObjectOfClasses: classes forKey: NSKeyedArchiveRootObjectKey] retain];
        [unarchiver finishDecoding];
    } @catch (NSException *exception) {
        [object release];
        object = nil;
        if (error)
            *error = [NSError errorWithDomain: NSCocoaErrorDomain
                                         code: NSCoderReadCorruptError
                                     userInfo: [NSDictionary dictionaryWithObjects:(id[]){ @"The saved data cannot be read.", [exception reason] ?: @"" } forKeys:(id[]){ NSLocalizedDescriptionKey, NSDebugDescriptionErrorKey } count:2]];
    }
    [unarchiver release];

    if (object == nil) {
        if (error && *error == nil)
            *error = unarchivingError(NSCoderValueNotFoundError, @"The data doesn't contain a root object.");
        return nil;
    }

    return [object autorelease];
}

+ (id)unarchivedObjectOfClasses:(NSSet *)classes fromData:(NSData *)data error:(NSError **)error
{
    return unarchiveRootObject(classes, data, NO, error);
}

// As +unarchivedObjectOfClasses:fromData:error:, in strict secure decoding mode: every object in
// the archive must be of one of the classes the decoding asks for, not a subclass, and the property
// list classes are not allowed unless asked for. Observed on macOS 26.7.3: a dictionary of strings
// with {NSDictionary} alone fails with NSCoderReadCorruptError, as do nil data and an empty set.
// Test: tests/nskeyedunarchiver-strict-decoding.m in Darling's main repository.
+ (id)_strictlyUnarchivedObjectOfClasses:(NSSet *)classes fromData:(NSData *)data error:(NSError **)error
{
    return unarchiveRootObject(classes, data, YES, error);
}

+ (id)unarchivedObjectOfClass:(Class)cls fromData:(NSData *)data error:(NSError **)error
{
    return [self unarchivedObjectOfClasses: cls ? [NSSet setWithObject: cls] : nil
                                  fromData: data
                                     error: error];
}

@end

// Top-level and collection decoding, from the public header documentation.
//
// -unarchiveTopLevelObjectWithData:error: (deprecated since macOS 10.13) decodes the root object without requiring
// secure coding. The collection methods decode securely (+unarchivedObjectOfClasses:fromData:error:) with the container
// class and the element classes (for a dictionary, the key and the value classes) allowed together, and nothing else is
// checked.
// QUIRK: the documentation names the classes but not the mechanism. A black-box probe of macOS 26.7.3 (evidence tier
// 2, the only OS that has these methods) showed no per-position check and no strict class matching: an array of a
// string and a number decoded with only the string class succeeds, so do a dictionary with numbers for strings, swapped
// key and value classes, a mutable string for the string class, and an archive whose root is a string; data whose root
// class is not among the allowed ones (a dictionary for the array method), and nil data, fail with
// NSCoderReadCorruptError. Not reproduced: macOS also refuses an array nested in an array although the array class is
// allowed. Test: tests/nskeyedunarchiver-collections.m
@implementation NSKeyedUnarchiver (NSUnarchivingOfCollections)

+ (id)unarchiveTopLevelObjectWithData:(NSData *)data error:(NSError **)error
{
    // QUIRK: macOS 26.7.3 answers nil without an error for nil, empty and unreadable data (black-box probe, evidence
    // tier 2), so the error argument is only cleared. Test: tests/nskeyedunarchiver-collections.m
    if (error)
        *error = nil;
    if (data == nil)
        return nil;
    id object = nil;
    NSKeyedUnarchiver *unarchiver = nil;
    @try {
        unarchiver = [[NSKeyedUnarchiver alloc] initForReadingWithData:data];
        if (unarchiver == nil)
            return nil;
        [unarchiver setRequiresSecureCoding:NO];
        // The object must outlive the unarchiver that owns it.
        object = [[unarchiver decodeObjectForKey:NSKeyedArchiveRootObjectKey] retain];
        [unarchiver finishDecoding];
    } @catch (NSException *exception) {
        [object release];
        object = nil;
    }
    [unarchiver release];
    return [object autorelease];
}

static id unarchiveCollection(Class container, NSSet *keyClasses, NSSet *valueClasses, NSData *data, NSError **error)
{
    NSMutableSet *allowed = [NSMutableSet setWithObject:container];
    [allowed unionSet:keyClasses ?: [NSSet set]];
    [allowed unionSet:valueClasses ?: [NSSet set]];
    // QUIRK: macOS 26.7.3 accepts numbers and (mutable) strings in these archives whatever classes are named (black-box
    // probe, evidence tier 2), while this decoder asks for them to be listed; they are always allowed here.
    [allowed addObject:[NSNumber class]];
    [allowed addObject:[NSString class]];
    [allowed addObject:[NSMutableString class]];
    return [NSKeyedUnarchiver unarchivedObjectOfClasses:allowed fromData:data error:error];
}

+ (NSArray *)unarchivedArrayOfObjectsOfClasses:(NSSet *)classes fromData:(NSData *)data error:(NSError **)error
{
    return unarchiveCollection([NSArray class], nil, classes, data, error);
}

+ (NSArray *)unarchivedArrayOfObjectsOfClass:(Class)cls fromData:(NSData *)data error:(NSError **)error
{
    return [self unarchivedArrayOfObjectsOfClasses:(cls ? [NSSet setWithObject:cls] : nil) fromData:data error:error];
}

+ (NSDictionary *)unarchivedDictionaryWithKeysOfClasses:(NSSet *)keyClasses objectsOfClasses:(NSSet *)valueClasses fromData:(NSData *)data error:(NSError **)error
{
    return unarchiveCollection([NSDictionary class], keyClasses, valueClasses, data, error);
}

+ (NSDictionary *)unarchivedDictionaryWithKeysOfClass:(Class)keyClass objectsOfClass:(Class)valueClass fromData:(NSData *)data error:(NSError **)error
{
    return [self unarchivedDictionaryWithKeysOfClasses:(keyClass ? [NSSet setWithObject:keyClass] : nil) objectsOfClasses:(valueClass ? [NSSet setWithObject:valueClass] : nil) fromData:data error:error];
}

@end
