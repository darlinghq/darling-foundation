//
//  NSKeyedArchiver.m
//  Foundation
//
//  Copyright (c) 2014 Apportable. All rights reserved.
//

#import <CoreFoundation/CFPropertyList.h>
#include "CFOnce.h"

#import <Foundation/NSKeyedArchiver.h>
#import "NSArchiver.h"
#import <Foundation/NSArray.h>
#import <Foundation/NSDecimalNumber.h>

#import "NSCoderInternal.h"
#import <Foundation/NSDictionary.h>
#import <Foundation/NSFileManager.h>
#import <Foundation/NSError.h>
#import <Foundation/NSException.h>
#import <Foundation/NSNull.h>
#import <Foundation/NSSet.h>
#import <Foundation/NSURL.h>
#import "NSTemporaryDirectory.h"
#import "NSObjectInternal.h"
#import "ForFoundationOnly.h"
#if !DARLING_NO_LIBDISPATCH
#import <dispatch/dispatch.h>
#endif
#import <objc/runtime.h>
#import <stdlib.h>

NSString *const NSInvalidArchiveOperationException = @"NSInvalidArchiveOperationException";
NSString *const NSKeyedArchiveRootObjectKey = @"root";

@implementation NSObject (NSKeyedArchiverObjectSubstitution)

+ (id)classFallbacksForKeyedArchiver
{
    return nil;
}

- (id)replacementObjectForKeyedArchiver:(NSKeyedArchiver *)archiver
{
    return [self replacementObjectForCoder:archiver];
}

- (Class)classForKeyedArchiver
{
    return [self classForArchiver];
}

@end

@implementation NSObject (NSKeyedUnarchiverObjectSubstitution)

+ (Class)classForKeyedUnarchiver
{
    return self;
}

@end

static __CFOnceToken archiverClassesOnce = 0L;
static NSMutableDictionary *archiverClasses = nil;

static void setOrRemoveClassName(NSMutableDictionary *map, NSString *codedName, Class cls)
{
    if (codedName != nil)
    {
        [map setObject:codedName forKey:(id<NSCopying>)cls];
    }
    else
    {
        [map removeObjectForKey:cls];
    }
}

@implementation NSKeyedArchiver
// Declared in the header; the accessors are the methods of this class.
@dynamic delegate, outputFormat;

static NSString *escapeKey(NSString *key)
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
        return [@"$" stringByAppendingString:key];
    }

    return key;
}

static NSString *freshGenericKey(NSKeyedArchiver *archiver)
{
    NSUInteger key = archiver->_genericKey++;
    return [NSString stringWithFormat:@"$%lu", (unsigned long)key];
}

static BOOL raiseIfFinished(NSKeyedArchiver *archiver)
{
    if ((archiver->_flags & NSArchiverFinished) != 0)
    {
        [NSException raise:NSInvalidArchiveOperationException format:@"Tried to encode after archiver has completed"];
        return YES;
    }
    return NO;
}

// The name a class is archived under: the archiver's own mapping, then the
// class-wide one, then the real class name.
static NSString *codedClassName(NSKeyedArchiver *archiver, Class class)
{
    NSString *name = [archiver classNameForClass:class];
    if (name == nil)
    {
        name = [[archiver class] classNameForClass:class];
    }
    return name != nil ? name : NSStringFromClass(class);
}

static void encodeFinalValue(NSKeyedArchiver *archiver, id value, NSString *key)
{
    if (value == nil)
    {
        return;
    }

    NSUInteger containersCount = [archiver->_containers count];
    id container = [archiver->_containers objectAtIndex:containersCount - 1];

    if (key == nil || (archiver->_flags & NSKeyedArchiverKeyFlag) != 0)
    {
        [container addObject:value];
    }
    else
    {
        if ([container objectForKey:key])
        {
            RELEASE_LOG("NSKeyedArchiver warning: replacing existing value for key '%s'. Likely duplication of encoding keys", [key UTF8String]);
        }
        [container setObject:value forKey:key];
    }
}

static CFKeyedArchiverUIDRef _NSKeyedArchiverUIDCreateCached(NSKeyedArchiver *archiver, NSUInteger index)
{
    if (archiver->_cacheSize == 0)
    {
        archiver->_cacheSize = 0x100;
        archiver->_cache = (CFKeyedArchiverUIDRef *)calloc(archiver->_cacheSize, sizeof(CFKeyedArchiverUIDRef));
    }
    if (index >= archiver->_cacheSize)
    {
        size_t newSize = index * 4 * sizeof(CFKeyedArchiverUIDRef);
        archiver->_cache = (CFKeyedArchiverUIDRef *)realloc(archiver->_cache, newSize);
        memset(&archiver->_cache[archiver->_cacheSize], 0, newSize - archiver->_cacheSize * sizeof(CFKeyedArchiverUIDRef));
        archiver->_cacheSize = index * 4;
    }

    CFKeyedArchiverUIDRef val = archiver->_cache[index];
    if (val == NULL)
    {
        val = archiver->_cache[index] = _CFKeyedArchiverUIDCreate(NULL, index);
    }
    return CFRetain(val);
#warning TODO find CFRelease point for UID cache
}

// Conditional references to an object that has not been encoded (yet) are written as $null and
// remembered in _conditionals (object -> retained CFArray of [container, key] pairs). If the object
// is later encoded unconditionally, the recorded keys are pointed at it.
// Slots of objects that are being encoded hold this placeholder until their final value is
// known. It is a distinct string instance, compared by identity, so that an archived string
// whose contents are "$null" is not mistaken for an unresolved slot.
static NSString *objectPlaceholder(void)
{
    static NSString *placeholder;
    static __CFOnceToken once;
    CF_ONCE_BEGIN(once)
        placeholder = [[NSString alloc] initWithCharacters:(const unichar[]){'$', 'n', 'u', 'l', 'l'} length:5];
    CF_ONCE_END(once);
    return placeholder;
}

static void resolveConditionalReferences(NSKeyedArchiver *archiver, id object, int uidIndex)
{
    CFArrayRef pending = NULL;
    if (!CFDictionaryGetValueIfPresent(archiver->_conditionals, object, (const void **)&pending))
    {
        return;
    }

    CFKeyedArchiverUIDRef cka = _NSKeyedArchiverUIDCreateCached(archiver, uidIndex);
    CFIndex count = CFArrayGetCount(pending);
    for (CFIndex i = 0; i < count; i++)
    {
        NSArray *reference = (NSArray *)CFArrayGetValueAtIndex(pending, i);
        [(NSMutableDictionary *)[reference objectAtIndex:0] setObject:(id)cka forKey:[reference objectAtIndex:1]];
    }
    CFRelease(cka);

    CFRetain(pending);
    CFDictionaryRemoveValue(archiver->_conditionals, object);
    CFRelease(pending); // the reference held by _conditionals
    CFRelease(pending);
}

static BOOL delegateReplacesObjects(NSKeyedArchiver *archiver)
{
    return [archiver->_delegate respondsToSelector:@selector(archiver:willEncodeObject:)];
}

// What is encoded in place of object: the recorded replacement, else the object's own one and then the delegate's
// answer. The answer is recorded, even when it changes nothing, so that the delegate is asked once per object.
static id replacementForObject(NSKeyedArchiver *archiver, id object)
{
    id replacement = nil;
    if (CFDictionaryGetValueIfPresent(archiver->_replacementMap, object, (const void **)&replacement))
    {
        return replacement;
    }

    // QUIRK: the delegate does not hear of the object's own replacement, and a
    // delegate that then replaces that is reported for the original object. Not
    // documented. Evidence: black-box observation on macOS 26.7.3 (tier 2).
    // Test: tests/nskeyedarchiver-delegate-encode.m.
    replacement = [object replacementObjectForKeyedArchiver:archiver];
    if (replacement)
    {
        id delegate = archiver->_delegate;
        archiver->_delegate = nil;
        [archiver replaceObject:object withObject:replacement];
        archiver->_delegate = delegate;
    }
    else
    {
        replacement = object;
    }

    // An object that is already part of the archive is not asked about.
    if (replacement == nil || !delegateReplacesObjects(archiver) ||
        CFDictionaryContainsKey(archiver->_objRefMap, replacement))
    {
        return replacement;
    }

    id answer = nil;
    if (replacement == object ||
        !CFDictionaryGetValueIfPresent(archiver->_replacementMap, replacement, (const void **)&answer))
    {
        // Recorded before the question, so that a delegate that encodes the object in answering is not asked again.
        CFDictionarySetValue(archiver->_replacementMap, replacement, replacement);
        answer = [archiver->_delegate archiver:archiver willEncodeObject:replacement];
        if (answer == replacement)
        {
            // QUIRK: a delegate that calls -replaceObject:withObject: and keeps
            // the object has it written this once; later references get the
            // replacement. Not documented. Evidence: black-box observation on
            // macOS 26.7.3 (tier 2). Test: tests/nskeyedarchiver-replacements.m.
            id recorded = nil;
            if (CFDictionaryGetValueIfPresent(archiver->_replacementMap, replacement, (const void **)&recorded) &&
                recorded != replacement)
            {
                return replacement;
            }
        }
        else
        {
            [archiver replaceObject:object withObject:answer];
        }
        CFDictionarySetValue(archiver->_replacementMap, replacement, answer);
    }
    CFDictionarySetValue(archiver->_replacementMap, object, answer);
    return answer;
}

static void _encodeObject(NSKeyedArchiver *archiver, id object, NSString *key)
{
    BOOL visited = NO;
    object = replacementForObject(archiver, object);

    Class class = [object classForKeyedArchiver];
    if (object != nil && [archiver requiresSecureCoding])
    {
        Class objectClass = [object class];
        if (![object conformsToProtocol:@protocol(NSSecureCoding)] ||
            ![objectClass respondsToSelector:@selector(supportsSecureCoding)] ||
            ![objectClass supportsSecureCoding])
        {
            [NSException raise:NSInvalidArchiveOperationException
                format:@"%@ does not support secure coding", NSStringFromClass(objectClass)];
        }
    }
    int end = CFArrayGetCount((CFArrayRef)archiver->_objects);
    if (object == nil)
    {
        CFKeyedArchiverUIDRef cka = _NSKeyedArchiverUIDCreateCached(archiver, 0);
        encodeFinalValue(archiver, (id)cka, key);
        CFRelease(cka);
    }
    else
    {
        id mapObject;
        int uidIndex;
        if (CFDictionaryGetValueIfPresent(archiver->_objRefMap, object, (const void **)&mapObject))
        {
            // This object has already been encoded
            uidIndex = (int)mapObject;
            visited = YES;
        }
        else
        {
            CFArrayAppendValue((CFMutableArrayRef)archiver->_objects, objectPlaceholder()); // placeholder
            CFDictionarySetValue(archiver->_objRefMap, object, (const void *)end);
            uidIndex = end;
            resolveConditionalReferences(archiver, object, uidIndex);
        }
        CFKeyedArchiverUIDRef cka = _NSKeyedArchiverUIDCreateCached(archiver, uidIndex);
        encodeFinalValue(archiver, (id)cka, key);
        CFRelease(cka);

        if (visited)
        {
            return;
        }

        // A string or data object is written as a plain property list value only when it archives
        // as NSString or NSData itself; a mutable one (classForKeyedArchiver NSMutableString or
        // NSMutableData) is written as an object of that class, so that it decodes mutable and is
        // checked as that class. Observed on macOS 26.7.3: a mutable string archives as
        // {$class: NSMutableString, NS.string: ...}. Test: tests/nskeyedarchiver-mutable-values.m
        // in Darling's main repository.
        if ([object isNSString__] && class == [NSString class])
        {
            if ([object length] == 5)
            {
                // TODO - handle @"$null" -- _genericKey and fall through to main object code?
            }
            CFArraySetValueAtIndex((CFMutableArrayRef)archiver->_objects, end, object);
        }
        // A decimal number is an object of its own: a property list number cannot hold it.
        else if (([object isNSNumber__] && ![object isKindOfClass:[NSDecimalNumber class]]) ||
                 ([object isNSData__] && class == [NSData class]))
        {
            CFArraySetValueAtIndex((CFMutableArrayRef)archiver->_objects, end, object);
        }
        else
        {
            NSMutableDictionary *dict = [NSMutableDictionary new];
            [archiver->_containers addObject:dict];
            [dict release];
            NSUInteger count = CFArrayGetCount((CFArrayRef)archiver->_containers);
            // The keys of values encoded without a key ($0, $1, ...) count from 0 in each object
            NSUInteger savedGenericKey = archiver->_genericKey;
            archiver->_genericKey = 0;
            @try
            {
                [object encodeWithCoder:archiver];
            }
            @finally
            {
                archiver->_genericKey = savedGenericKey;
            }

            BOOL inContainer = NO;
            if (CFDictionaryGetValueIfPresent(archiver->_objRefMap, class, (const void **)&mapObject))
            {
                // This class has already been encoded
                uidIndex = (int)mapObject;
                inContainer = YES;
            } 
            else
            {
                if (CFDictionaryGetValueIfPresent(archiver->_conditionals, object, (const void **)&mapObject))
                {
                    // TODO
                }
                CFArrayAppendValue((CFMutableArrayRef)archiver->_objects, objectPlaceholder()); // Another placeholder
                uidIndex = CFArrayGetCount((CFArrayRef)archiver->_objects) - 1;
                CFDictionarySetValue(archiver->_objRefMap, class, (const void *)uidIndex);
            }
            cka = _NSKeyedArchiverUIDCreateCached(archiver, uidIndex);
            encodeFinalValue(archiver, (id)cka, @"$class");
            CFRelease(cka);

            if (!inContainer)
            {
                dict = [NSMutableDictionary new];
                [archiver->_containers addObject:dict];
                [dict release];

                NSString *codedName = codedClassName(archiver, class);
                encodeFinalValue(archiver, codedName, @"$classname");

                // The names the class offers for a reader that does not have it. A class archived
                // under another name gets none (observed on macOS 10.14.4 and 26.7.3).
                NSArray *fallbacks = [class classFallbacksForKeyedArchiver];
                if ([fallbacks count] != 0 && [codedName isEqualToString:NSStringFromClass(class)])
                {
                    encodeFinalValue(archiver, fallbacks, @"$classhints");
                }

                NSMutableArray *classes = [NSMutableArray new];
                do
                {
                    CFArrayAppendValue((CFMutableArrayRef)classes, codedClassName(archiver, class));
                    class = [class superclass];
                } 
                while (class != nil);

                encodeFinalValue(archiver, classes, @"$classes");
                [classes release];
            }
            int index = CFArrayGetCount((CFArrayRef)archiver->_containers);
            int objectsIndex = CFArrayGetCount((CFArrayRef)archiver->_objects) - 1;
            while (index-- >= count)
            {
                const void *val = CFArrayGetValueAtIndex((CFArrayRef)archiver->_containers, index);
                for (;;)
                {
                    id obj = CFArrayGetValueAtIndex((CFArrayRef)archiver->_objects, objectsIndex);
                    if (obj == objectPlaceholder())
                    {
                        break;
                    }
                    objectsIndex--;
                    if (objectsIndex <= 0) DEBUG_BREAK();  // Should never happen
                }
                CFArraySetValueAtIndex((CFMutableArrayRef)archiver->_objects, objectsIndex, val);
                [archiver->_containers removeObjectAtIndex:index];
            }
        }
    }

    // Reached once per written object; later references have returned above.
    // QUIRK: not sent for nil. Not documented. Evidence: black-box observation
    // on macOS 26.7.3 (tier 2). Test: tests/nskeyedarchiver-delegate-encode.m.
    if (object != nil && [archiver->_delegate respondsToSelector:@selector(archiver:didEncodeObject:)])
    {
        [archiver->_delegate archiver:archiver didEncodeObject:object];
    }
}

static unsigned long long conditionalSequence;

static void encodeConditionalObject(NSKeyedArchiver *archiver, id object, NSString *key)
{
    id mapObject;
    // The reference is to the replacement: all references to an object that is encoded must resolve.
    object = replacementForObject(archiver, object);

    if (object != nil && CFDictionaryGetValueIfPresent(archiver->_objRefMap, object, (const void **)&mapObject))
    {
        // Already encoded unconditionally: reference it.
        CFKeyedArchiverUIDRef cka = _NSKeyedArchiverUIDCreateCached(archiver, (int)mapObject);
        encodeFinalValue(archiver, (id)cka, key);
        CFRelease(cka);
        return;
    }

    // Not (yet) part of the archive: encode nil for now.
    CFKeyedArchiverUIDRef null = _NSKeyedArchiverUIDCreateCached(archiver, 0);
    encodeFinalValue(archiver, (id)null, key);
    CFRelease(null);

    id container = [archiver->_containers lastObject];
    if (object == nil || key == nil || ![container isKindOfClass:[NSMutableDictionary class]])
    {
        return;
    }

    CFMutableArrayRef pending = NULL;
    if (!CFDictionaryGetValueIfPresent(archiver->_conditionals, object, (const void **)&pending))
    {
        pending = CFArrayCreateMutable(kCFAllocatorDefault, 0, &kCFTypeArrayCallBacks);
        CFDictionarySetValue(archiver->_conditionals, object, pending); // takes the create reference
    }
    // The third element orders the references by when they were encoded.
    NSNumber *sequence = [NSNumber numberWithUnsignedLongLong:__sync_add_and_fetch(&conditionalSequence, 1)];
    NSArray *reference = [[NSArray alloc] initWithObjects:container, key, sequence, nil];
    CFArrayAppendValue(pending, reference);
    [reference release];
}

static void releaseConditionalReferences(const void *key, const void *value, void *context)
{
    CFRelease(value);
}

static void collectConditionalReferences(const void *key, const void *value, void *context)
{
    [(NSMutableArray *)context addObjectsFromArray:(NSArray *)value];
}

static NSComparisonResult compareConditionalReferences(NSArray *first, NSArray *second, void *context)
{
    return [[first objectAtIndex:2] compare:[second objectAtIndex:2]];
}

// QUIRK: a conditionally encoded object that is not encoded unconditionally anywhere in the archive
// is written as a separate "$null" string object for each reference (not as the archive's nil entry).
// Decoding reads such a reference as nil, so this is only visible in the archive. Not documented.
// Evidence: black-box observation on macOS 26.7.3 and 10.14.4 (tier 2), probe
// vd-upstream/mac-probes/maptable-conditional-null.m.
// Test: test_quirk_weak_table_members_are_conditional in tests/maptable-archive-fixtures.m
static void writeUnresolvedConditionals(NSKeyedArchiver *archiver)
{
    NSMutableArray *references = [NSMutableArray array];
    CFDictionaryApplyFunction(archiver->_conditionals, collectConditionalReferences, references);
    [references sortUsingFunction:compareConditionalReferences context:NULL];
    for (NSArray *reference in references)
    {
        // A distinct instance, so that the property list writer cannot merge it with the nil entry
        NSString *null = [[NSString alloc] initWithCharacters:(const unichar[]){'$', 'n', 'u', 'l', 'l'} length:5];
        CFArrayAppendValue((CFMutableArrayRef)archiver->_objects, null);
        CFKeyedArchiverUIDRef uid = _NSKeyedArchiverUIDCreateCached(archiver, (int)CFArrayGetCount((CFArrayRef)archiver->_objects) - 1);
        [(NSMutableDictionary *)[reference objectAtIndex:0] setObject:(id)uid forKey:[reference objectAtIndex:1]];
        CFRelease(uid);
        [null release];
    }
}

static void encodeBytes(NSKeyedArchiver *archiver, const uint8_t *buffer, NSUInteger len, NSString *key)
{
    if (buffer == NULL)
    {
        encodeFinalValue(archiver, @"$null", key);
    }
    else
    {
        CFDataRef data = CFDataCreate(NULL, buffer, len);
        encodeFinalValue(archiver, (id)data, key);
        CFRelease(data);
    }
}

static void encodeInt32(NSKeyedArchiver *archiver, int32_t i, NSString *key)
{
    NSNumber *number = (NSNumber *)CFNumberCreate(kCFAllocatorDefault, kCFNumberSInt32Type, &i);
    encodeFinalValue(archiver, number, key);
    [number release];
}

static void encodeInt64(NSKeyedArchiver *archiver, int64_t i, NSString *key)
{
    NSNumber *number = (NSNumber *)CFNumberCreate(kCFAllocatorDefault, kCFNumberSInt64Type, &i);
    encodeFinalValue(archiver, number, key);
    [number release];
}

static void encodeInt(NSKeyedArchiver *archiver, int i, NSString *key)
{
    NSNumber *number = (NSNumber *)CFNumberCreate(kCFAllocatorDefault, kCFNumberIntType, &i);
    encodeFinalValue(archiver, number, key);
    [number release];
}

static void encodeLong(NSKeyedArchiver *archiver, long l, NSString *key)
{
    NSNumber *number = (NSNumber *)CFNumberCreate(kCFAllocatorDefault, kCFNumberLongType, &l);
    encodeFinalValue(archiver, number, key);
    [number release];
}

static void encodeLongLong(NSKeyedArchiver *archiver, long long ll, NSString *key)
{
    NSNumber *number = (NSNumber *)CFNumberCreate(kCFAllocatorDefault, kCFNumberLongLongType, &ll);
    encodeFinalValue(archiver, number, key);
    [number release];
}

static void encodeBool(NSKeyedArchiver *archiver, BOOL b, NSString *key)
{
    CFBooleanRef boolean = b ? kCFBooleanTrue : kCFBooleanFalse;
    encodeFinalValue(archiver, (id) boolean, key);
}

static void encodeFloat(NSKeyedArchiver *archiver, float f, NSString *key)
{
    NSNumber *number = (NSNumber *)CFNumberCreate(kCFAllocatorDefault, kCFNumberFloatType, &f);
    encodeFinalValue(archiver, number, key);
    [number release];
}

static void encodeDouble(NSKeyedArchiver *archiver, double d, NSString *key)
{
    NSNumber *number = (NSNumber *)CFNumberCreate(kCFAllocatorDefault, kCFNumberDoubleType, &d);
    encodeFinalValue(archiver, number, key);
    [number release];
}

+ (void)initialize
{
#warning TODO -- https://code.google.com/p/apportable/issues/detail?id=528
    // [NSKeyedArchiver setClassName:@"NSLocalTimeZone" forClass:NSClassFromString(@"__NSLocalTimeZone")];
}

+ (NSString *)classNameForClass:(Class)cls
{
    CF_ONCE_BEGIN(archiverClassesOnce)
            archiverClasses = [[NSMutableDictionary alloc] init];
        CF_ONCE_END(archiverClassesOnce);
    return [archiverClasses objectForKey:cls];
}

+ (void)setClassName:(NSString *)codedName forClass:(Class)cls
{
    CF_ONCE_BEGIN(archiverClassesOnce)
        archiverClasses = [[NSMutableDictionary alloc] init];
    CF_ONCE_END(archiverClassesOnce);
    setOrRemoveClassName(archiverClasses, codedName, cls);
}

- (NSString *)classNameForClass:(Class)cls
{
    return [_classNameMap objectForKey:cls];
}

- (void)setClassName:(NSString *)codedName forClass:(Class)cls
{
    if (_classNameMap == nil)
    {
        _classNameMap = [[NSMutableDictionary alloc] init];
    }
    setOrRemoveClassName(_classNameMap, codedName, cls);
}

+ (BOOL)archiveRootObject:(id)rootObject toFile:(NSString *)path
{
    BOOL success = NO;
    NS_AUTORELEASEPOOL_BEGIN
        NSString *tempPath = nil;
        NSString *tempDir = nil;
        if (_NSTempFileCreate(path, &tempPath, &tempDir, NULL))
        {
            NSURL *url = [NSURL fileURLWithPath:tempPath isDirectory:NO];
            CFWriteStreamRef writeStream = CFWriteStreamCreateWithFile(kCFAllocatorDefault, (CFURLRef)url);
            if (CFWriteStreamOpen(writeStream))
            {
                NSKeyedArchiver *archiver = [[NSKeyedArchiver alloc] _initWithOutput:(NSOutputStream *)writeStream];
                [archiver encodeObject:rootObject forKey:NSKeyedArchiveRootObjectKey];
                [archiver finishEncoding];
                CFWriteStreamClose(writeStream);
                [archiver release];
            }
            success = _NSTempFileSwap(tempPath, path);
            _NSTempCleanup(tempDir);
            CFRelease(writeStream);
        }
    NS_AUTORELEASEPOOL_END
    return success;
}

+ (NSData *)archivedDataWithRootObject:(id)object requiringSecureCoding:(BOOL)requiresSecureCoding error:(NSError * _Nullable *)error {
    NSMutableDictionary<NSErrorUserInfoKey,id> *child_info = [[[NSMutableDictionary alloc] init] autorelease];
    BOOL data_invalid = NO;
    
    // If the users requires secure coding, there will need to be a few checks. However if the
    // object is nil, the secure coding checking will not occur.
    
    if (requiresSecureCoding && object) {
        if (![object conformsToProtocol:@protocol(NSSecureCoding)]) {
            [child_info
                setObject: [NSString stringWithFormat:@"%@ %@ %@",
                    @"This decoder requires the class to conform to NSSecuringCoding.",
                    [object className],
                    @"does not conform to it."]
                forKey:NSDebugDescriptionErrorKey];
            data_invalid = YES;
        }
        
        else if (![[object class] respondsToSelector:@selector(supportsSecureCoding)] ||
                 ![[object class] supportsSecureCoding]) {
            [child_info
             setObject: [NSString stringWithFormat:@"%@ %@ %@",
                         [object className],
                         @"does not return YES for the property supportsSecureCoding.",
                         @"NSSecureCoding requires YES to be returned."]
             forKey:NSDebugDescriptionErrorKey];
            data_invalid = YES;
        }
    }
    
    // There may be a situation where an exception does occur during the archiving process.
    // If so, we much store that exception into a NSError.
    
    if (!data_invalid) {
        @try {
            NSMutableData *data = [NSMutableData data];
            NSKeyedArchiver *archiver = [[NSKeyedArchiver alloc] initForWritingWithMutableData:data];
            @try {
                [archiver setRequiresSecureCoding:requiresSecureCoding];
                [archiver encodeObject:object forKey:NSKeyedArchiveRootObjectKey];
                [archiver finishEncoding];
                return data;
            }
            @finally {
                [archiver release];
            }
        }
        
        @catch (NSException *exception) {
            [child_info
             setObject: [NSString stringWithFormat:@"%@ '%@': %@\n%@",
                         @"Exception occured while archiving",
                         [object className],
                         [exception reason],
                         [NSThread callStackSymbols]]
             forKey:NSDebugDescriptionErrorKey];
        }
    }
    
    // The following code below will execute if either 'data_invalid' is 'YES' or if an exception
    // has occured. Under normal circumstances, this section should not be reached.
    
    if (error != nil) {
        NSMutableDictionary<NSErrorUserInfoKey,id> *parent_info = [[[NSMutableDictionary alloc] init] autorelease];
        
        NSError *child_error = [NSError errorWithDomain:NSCocoaErrorDomain code:4864 userInfo:child_info];
        [parent_info setObject:child_error forKey:NSUnderlyingErrorKey];
        *error = [NSError errorWithDomain:NSCocoaErrorDomain code:4866 userInfo:parent_info];
    }

    return nil;
}

+ (NSData *)archivedDataWithRootObject:(id)rootObject
{
    NSMutableData *data = [[NSMutableData alloc] initWithLength:0];
    NS_AUTORELEASEPOOL_BEGIN
        NSKeyedArchiver *archiver = [[[NSKeyedArchiver alloc] initForWritingWithMutableData:data] autorelease];
        [archiver encodeObject:rootObject forKey:NSKeyedArchiveRootObjectKey];
        [archiver finishEncoding];
    NS_AUTORELEASEPOOL_END
    return [data autorelease];
}

- (id)init
{
    NSMutableData* data = [[NSMutableData alloc] initWithCapacity: 0];
    self = [self _initWithOutput:(CFTypeRef) data];
    [data release];
    return self;
}

- (id)initForWritingWithMutableData:(NSMutableData *)data
{
    return [self _initWithOutput:(CFTypeRef)data];
}

- (id)initRequiringSecureCoding:(BOOL)requiringSecureCoding
{
    self = [self init];
    if (self) [self setRequiresSecureCoding:requiringSecureCoding];
    return self;
}

-(NSData *)encodedData
{
    [self finishEncoding];
    if ([_stream isKindOfClass: [NSData class]])
        return [[(NSData *)_stream retain] autorelease];
    return nil;
}

static const void *_retain(CFAllocatorRef allocator, const void *value)
{
    // NULL is the recorded replacement of an object that is encoded as nil.
    return value != NULL ? CFRetain(value) : NULL;
}

static void _release(CFAllocatorRef allocator, const void *value)
{
    if (value != NULL)
    {
        CFRelease(value);
    }
}

- (id)_initWithOutput:(CFTypeRef)output
{
    self = [super init];
    if (self)
    {
        // Output can be NSData or a stream. We check via CF calls
        // since it does not respond to isKindOfClass or isNSData__.
        _stream = CFRetain(output);

        _flags = NSPropertyListBinaryFormat_v1_0 << 16;

        _objects = [NSMutableArray new];
        _CFArraySetCapacity((CFMutableArrayRef)_objects, 0x400);
        CFArrayAppendValue((CFMutableArrayRef)_objects, @"$null");

        CFDictionaryKeyCallBacks callbacks = {
            0,
            &_retain,
            &_release,
            NULL,
            NULL,
            NULL
        };
        CFDictionaryValueCallBacks valueCallbacks = {
            0,
            &_retain,
            &_release,
            NULL,
            NULL,
        };
        _objRefMap = CFDictionaryCreateMutable(kCFAllocatorDefault, 0, &callbacks, NULL);
        _conditionals = CFDictionaryCreateMutable(kCFAllocatorDefault, 0, &callbacks, NULL);
        _replacementMap = CFDictionaryCreateMutable(kCFAllocatorDefault, 0, &callbacks, &valueCallbacks);

        _containers = [NSMutableArray new];
        NSMutableDictionary *dict = [NSMutableDictionary new];
        [_containers addObject:dict];
        [dict release];
    }
    return self;
}

- (void)dealloc
{
    CFRelease(_stream);
    [_classNameMap release];
    [_containers release];
    [_objects release];
    CFRelease(_objRefMap);
    CFDictionaryApplyFunction(_conditionals, releaseConditionalReferences, NULL);
    CFRelease(_conditionals);
    CFRelease(_replacementMap);
    if (_cache != NULL)
    {
        free(_cache);
    }

    [super dealloc];
}

- (void)setRequiresSecureCoding:(BOOL)secured
{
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

- (unsigned)systemVersion
{
    return NSKeyedArchiverSystemVersion;
}

- (NSInteger)versionForClassName:(NSString *)className
{
    Class c = NSClassFromString(className);

    if (c != nil)
    {
        return [c version];
    }
    else
    {
        return NSNotFound;
    }
}

- (void)encodeArrayOfObjCType:(const char *)type count:(NSUInteger)count at:(const void *)array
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
            _NSKeyedCoderOldStyleArray *coderArray = [[_NSKeyedCoderOldStyleArray alloc] initWithObjCType:*type count:count at:array];
            [self encodeObject:coderArray];
            [coderArray release];
            break;
        }
    }
}

static size_t _encodeValueOfObjCType(NSKeyedArchiver *self, const char *type, const void *addr)
{
    switch (*type)
    {
        case _C_CLASS:
        {
            Class c = *(Class *)addr;
            NSString *className = NSStringFromClass(c);
            _encodeObject(self, className, freshGenericKey(self));
            return sizeof(Class);
        }

        case _C_ID:
        {
            id object = *(id *)addr;
            _encodeObject(self, object, freshGenericKey(self));
            return sizeof(id);
        }

        case _C_SEL:
        {
            SEL selector = *(SEL *)addr;
            NSString *selectorName = NSStringFromSelector(selector);
            _encodeObject(self, selectorName, freshGenericKey(self));
            return sizeof(SEL);
        }

        case _C_CHARPTR:
        case _C_ATOM:
        {
            const char *cString = *(const char **)addr;
            NSString *string = [NSString stringWithUTF8String:cString];
            _encodeObject(self, string, freshGenericKey(self));
            return sizeof(char *);
        }

        case _C_CHR:
        case _C_UCHR:
        {
            char c = *(char *)addr;
            int i = c;
            encodeInt(self, i, freshGenericKey(self));
            return sizeof(char);
        }

        case _C_BOOL:
        {
            // A C99 bool is archived as a boolean value, not as an integer (macOS 26.7.3 does the same).
            // Test: tests/keyed-archiver-objc-bool.m
            encodeBool(self, *(bool *)addr, freshGenericKey(self));
            return sizeof(bool);
        }

        case _C_SHT:
        case _C_USHT:
        {
            short s = *(short *)addr;
            int i = s;
            encodeInt(self, i, freshGenericKey(self));
            return sizeof(short);
        }

        case _C_INT:
        case _C_UINT:
        {
            int i = *(int *)addr;
            encodeInt(self, i, freshGenericKey(self));
            return sizeof(int);
        }

        case _C_LNG:
        case _C_ULNG:
        {
            long l = *(long *)addr;
            encodeLong(self, l, freshGenericKey(self));
            return sizeof(long);
        }

        case _C_LNG_LNG:
        case _C_ULNG_LNG:
        {
            long long ll = *(long long *)addr;
            encodeLongLong(self, ll, freshGenericKey(self));
            return sizeof(long long);
        }

        case _C_FLT:
        {
            float f = *(float *)addr;
            encodeFloat(self, f, freshGenericKey(self));
            return sizeof(float);
        }

        case _C_DBL:
        {
            double d = *(double *)addr;
            encodeDouble(self, d, freshGenericKey(self));
            return sizeof(double);
        }

        case _C_ARY_B:
        {
            char *elementType = NULL;
            NSUInteger count = strtol(type + 1, &elementType, 10);
            if (*elementType == _C_ARY_E)
            {
                [NSException raise:NSInvalidArgumentException format:@"Malformed array type encoding"];
                return 0;
            }

            [self encodeArrayOfObjCType:elementType count:count at:addr];
            switch (*(type + 1))
            {
                case _C_CLASS:
                    return count * sizeof(Class);
                case _C_ID:
                    return count * sizeof(id);
                case _C_SEL:
                    return count * sizeof(SEL);
                case _C_CHARPTR:
                case _C_ATOM:
                    return count * sizeof(char *);
                case _C_CHR:
                case _C_UCHR:
                    return count * sizeof(char);
                case _C_SHT:
                case _C_USHT:
                    return count * sizeof(short);
                case _C_INT:
                case _C_UINT:
                    return count * sizeof(int);
                case _C_LNG:
                case _C_ULNG:
                    return count * sizeof(long);
                case _C_LNG_LNG:
                case _C_ULNG_LNG:
                    return count * sizeof(long long);
                case _C_FLT:
                    return count * sizeof(float);
                case _C_DBL:
                    return count * sizeof(double);
            }
            // exception should have already been raised to get here...
            return 0;
        }

        case _C_STRUCT_B:
        {
            type++;
            size_t sz = 0;
            char *struct_addr = (char *)addr;
            while (*type != _C_STRUCT_E && *type != '=')
            {
                type++;
            }
            type++;
            while (*type != _C_STRUCT_E)
            {
                size_t s = _encodeValueOfObjCType(self, type, (const void *)struct_addr);
                struct_addr += s;
                sz += s;
                type++;
            }
            return sz;
        }
        case _C_UNION_B:
        default:
        {
            [NSException raise:NSInvalidArgumentException format:@"Unsupported type: %c", *type];
            return 0;
        }
    }
}

- (void)encodeValueOfObjCType:(const char *)type at:(const void *)addr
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

    _encodeValueOfObjCType(self, type, addr);
}

- (void)encodeValuesOfObjCTypes:(const char *)types, ...
{
    va_list addrs;
    va_start(addrs, types);

    while (*types)
    {
        const void *addr = va_arg(addrs, const void *);
        [self encodeValueOfObjCType:types at:addr];
        // Note that this method only supports primitive types, so we
        // can simply increment the pointer, as all allowed types have
        // one character encodings.
        types++;
    }

    va_end(addrs);
}

- (void)encodeBytes:(const void *)addr length:(NSUInteger)len
{
    if (raiseIfFinished(self))
    {
        return;
    }

    if (addr == NULL && len != 0)
    {
        [NSException raise:NSInvalidArgumentException format:@"Tried to encode NULL address with nonzero length"];
        return;
    }

    encodeBytes(self, addr, len, freshGenericKey(self));
}

- (void)encodeDataObject:(NSData *)data
{
    [self encodeObject:data];
}

- (void)encodeRootObject:(id)root
{
    [self encodeObject:root];
}

- (void)encodeByrefObject:(id)obj
{
    [self encodeObject:obj];
}

- (void)encodeBycopyObject:(id)obj
{
    [self encodeObject:obj];
}

- (void)encodeConditionalObject:(id)object
{
    if (raiseIfFinished(self))
    {
        return;
    }

    encodeConditionalObject(self, object, freshGenericKey(self));
}

- (void)encodeObject:(id)obj
{
    if (raiseIfFinished(self))
    {
        return;
    }

    _encodeObject(self, obj, freshGenericKey(self));
}

- (void)_encodePropertyList:(id)plistObject forKey:(NSString *)key
{
    if (raiseIfFinished(self))
    {
        return;
    }

    encodeFinalValue(self, plistObject, escapeKey(key));
}

- (void)encodeBytes:(const uint8_t *)buffer length:(NSUInteger)len forKey:(NSString *)key
{
    if (raiseIfFinished(self))
    {
        return;
    }

    if (buffer == NULL && len != 0)
    {
        [NSException raise:NSInvalidArgumentException format:@"Tried to encode NULL buffer with nonzero length"];
        return;
    }

    encodeBytes(self, buffer, len, escapeKey(key));
}

- (void)encodeDouble:(double)realv forKey:(NSString *)key
{
    if (raiseIfFinished(self))
    {
        return;
    }

    encodeDouble(self, realv, escapeKey(key));
}

- (void)encodeFloat:(float)realv forKey:(NSString *)key
{
    if (raiseIfFinished(self))
    {
        return;
    }

    encodeFloat(self, realv, escapeKey(key));
}

- (void)encodeInt64:(int64_t)intv forKey:(NSString *)key
{
    if (raiseIfFinished(self))
    {
        return;
    }

    encodeInt64(self, intv, escapeKey(key));
}

- (void)encodeInt32:(int32_t)intv forKey:(NSString *)key
{
    if (raiseIfFinished(self))
    {
        return;
    }

    encodeInt32(self, intv, escapeKey(key));
}

- (void)encodeInt:(int)intv forKey:(NSString *)key
{
    if (raiseIfFinished(self))
    {
        return;
    }

    encodeInt(self, intv, escapeKey(key));
}

- (void)encodeBool:(BOOL)boolv forKey:(NSString *)key
{
    if (raiseIfFinished(self))
    {
        return;
    }

    encodeBool(self, boolv, escapeKey(key));
}

- (void)_encodeArrayOfObjects:(NSArray *)objects forKey:(NSString *)key
{
    if (raiseIfFinished(self))
    {
        return;
    }

    NSMutableArray *copyOfObjects = [NSMutableArray array];
    [_containers addObject:copyOfObjects];

    for (id object in objects)
    {
        _encodeObject(self, object, nil);
    }
    NSUInteger index = CFArrayGetCount((CFArrayRef)_containers);
    if (index > 0)
    {
        index--;
        id obj = CFArrayGetValueAtIndex((CFArrayRef)_containers, index);
        if (obj != copyOfObjects)
        {
            // this should be impossible
            DEBUG_BREAK();
        }
        CFRetain(obj);
        [_containers removeObjectAtIndex:index];
        encodeFinalValue(self, obj, escapeKey(key));
        CFRelease(obj);
    }
}

- (void)encodeConditionalObject:(id)objv forKey:(NSString *)key
{
    if (raiseIfFinished(self))
    {
        return;
    }

    encodeConditionalObject(self, objv, escapeKey(key));
}

- (void)encodeObject:(id)objv forKey:(NSString *)key
{
    if (raiseIfFinished(self))
    {
        return;
    }

    _encodeObject(self, objv, escapeKey(key));
}

- (void)replaceObject:(id)object withObject:(id)replacement
{
    if (raiseIfFinished(self))
    {
        return;
    }

    if (object == replacement)
    {
        return;
    }

    if (_delegate != nil && [_delegate respondsToSelector:sel_registerName("archiver:willReplaceObject:withObject:")])
    {
        [_delegate archiver:self willReplaceObject:object withObject:replacement];
    }

    id objectRef = nil;
    if (CFDictionaryGetValueIfPresent(_objRefMap, object, (const void**)&objectRef))
    {
        CFDictionaryRemoveValue(_objRefMap, object);
        CFDictionarySetValue(_objRefMap, replacement, objectRef);
    }

    CFDictionarySetValue(_replacementMap, object, replacement);

    // Conditional references recorded for object are now references to its replacement.
    CFMutableArrayRef pending = NULL;
    if (replacement != nil && CFDictionaryGetValueIfPresent(_conditionals, object, (const void **)&pending))
    {
        CFMutableArrayRef others = NULL;
        if (CFDictionaryGetValueIfPresent(_conditionals, replacement, (const void **)&others))
        {
            CFArrayAppendArray(others, pending, CFRangeMake(0, CFArrayGetCount(pending)));
            CFRelease(pending);
        }
        else
        {
            CFDictionarySetValue(_conditionals, replacement, pending);
        }
        CFDictionaryRemoveValue(_conditionals, object);

        const void *uid;
        if (CFDictionaryGetValueIfPresent(_objRefMap, replacement, &uid))
        {
            resolveConditionalReferences(self, replacement, (int)(intptr_t)uid);
        }
    }
}

- (void)finishEncoding
{
    if ((_flags & NSArchiverFinished) != 0)
    {
        return;
    }

    _flags |= NSArchiverFinished;

    writeUnresolvedConditionals(self);

    NSInteger value = NSKeyedArchiverPlistVersion;
    CFNumberRef version = CFNumberCreate(NULL, kCFNumberSInt32Type, &value);
    CFMutableDictionaryRef dictionary = CFDictionaryCreateMutable(NULL, 8, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    CFDictionarySetValue(dictionary, @"$archiver", (CFStringRef)NSStringFromClass([self class]));
    CFDictionarySetValue(dictionary, @"$version", version);
    CFDictionarySetValue(dictionary, @"$objects", _objects);
    CFDictionarySetValue(dictionary, @"$top", CFArrayGetValueAtIndex((CFArrayRef)_containers, 0));
    CFRelease(version);

    if ((_delegate != nil) && [_delegate respondsToSelector:@selector(archiverWillFinish:)])
    {
        [_delegate archiverWillFinish:self];
    }

    switch ([self outputFormat])
    {
        case NSPropertyListXMLFormat_v1_0:
        {
            CFDataRef encoding = _CFPropertyListCreateXMLDataWithExtras(NULL, dictionary);
            // TODO verify _stream is a CFData
            const uint8_t *bytePtr = CFDataGetBytePtr(encoding);
            NSUInteger len = CFDataGetLength(encoding);
            CFDataAppendBytes((CFMutableDataRef)_stream, bytePtr, len);
            break;
        }

        case NSPropertyListBinaryFormat_v1_0:
        {
            __CFBinaryPlistWriteToStream(dictionary, _stream); // or __CFBinaryPlistWriteToStreamWithOptions(dictionary, _stream, _estimatedCount, 0)
            break;
        }

        default:
        {
            [NSException raise:NSInternalInconsistencyException format:@"Invalid NSPropertyListFormat"];
            return;
        }
    }

    if ((_delegate != nil) && [_delegate respondsToSelector:@selector(archiverDidFinish:)])
    {
        [_delegate archiverDidFinish:self];
    }
    CFRelease(dictionary);
}

- (NSUInteger)getAndIncrementGenericKey
{
    return _genericKey++;
}

- (NSPropertyListFormat)outputFormat
{
    return _flags >> 16;
}

- (void)setOutputFormat:(NSPropertyListFormat)format
{
    switch (format)
    {
        case NSPropertyListXMLFormat_v1_0:
        case NSPropertyListBinaryFormat_v1_0:
        {
            unsigned int newFlags = _flags & 0xffff;
            newFlags |= format << 16;
            _flags = newFlags;
            break;
        }

        default:
        {
            [NSException raise:NSInvalidArgumentException format:@"Invalid NSPropertyListFormat"];
            return;
        }
    }
}

- (id <NSKeyedArchiverDelegate>)delegate
{
    return _delegate;
}

- (void)setDelegate:(id <NSKeyedArchiverDelegate>)delegate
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

- (NSString *)description
{
    return [super description];
}

- (id)_blobForCurrentObject
{
    NSUInteger currentIndex = [_containers count] - 1;
    return [_containers objectAtIndex:currentIndex];
}

- (void)_setBlobForCurrentObject:(id)blob
{
    NSUInteger currentIndex = [_containers count] - 1;
    [_containers removeObjectAtIndex:currentIndex];
    [_containers addObject:blob];
}

@end
