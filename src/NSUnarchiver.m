/*
Copyright (C) 2015 Frank Illenberger
Copyright (C) 2020 Lubos Dolezel

*/

#import <Foundation/NSArchiver.h>
#include "CFOnce.h"
#import <Foundation/NSRaise.h>
#import <Foundation/NSData.h>
#import <Foundation/NSMutableArray.h>
#import <Foundation/NSByteOrder.h>
#import <Foundation/NSGeometry.h>
#include <CoreFoundation/CFSet.h>
#include <string.h>
#include <ctype.h>
#if !DARLING_NO_LIBDISPATCH
#include <dispatch/dispatch.h>
#endif
#include <objc/runtime.h>

static NSMutableDictionary<NSString*,NSString*>* globalClassNameMap;

#import "NSTypedStream.h"

//#define DEBUG_NSUNARCHIVER
#ifndef DEBUG_NSUNARCHIVER
#  define NSUDEBUG(...)
#else
#  define NSUDEBUG NSLog
#endif

static const char* uniqueString(const char* str);

@interface NSUnarchiver (DarlingSwapPrototypes)
- (float)swappedFloat:(NSSwappedFloat)value;
- (double)swappedDouble:(NSSwappedDouble)value;
@end

@implementation NSUnarchiver

+ (id)unarchiveObjectWithFile:(NSString *)path
{
   NSData* data= [NSData dataWithContentsOfFile: path];

   if (data == nil)
      return nil;

   NSUnarchiver* unarchiver = [[[NSUnarchiver alloc] initForReadingWithData: data] autorelease];

   return [unarchiver decodeObject];
}

+ (id)unarchiveObjectWithData:(NSData *)data
{
   NSUnarchiver* unarchiver = [[[NSUnarchiver alloc] initForReadingWithData: data] autorelease];
   return [unarchiver decodeObject];
}

- (NSData *)decodeDataObject
{
   int length = 0;
   NSMutableData* data;

   [self decodeValuesOfObjCTypes: "i", &length];
   if (length < 0)
      [NSException raise:NSInvalidArgumentException format:@"NSUnarchiver decodeDataObject: negative length %d", length];

   data = [[NSMutableData alloc] initWithLength: length];

   [self decodeArrayOfObjCType: "c" count: length at: [data mutableBytes]];

   return [data autorelease];
}

-(NSZone *)objectZone
{
   return _objectZone;
}

-(NSData*)data
{
   return _data;
}

-(void)setObjectZone:(NSZone *) zone
{
   _objectZone = zone;
}

+(void)initialize
{
	globalClassNameMap = [[NSMutableDictionary alloc] init];
}

- (void)dealloc
{
    [_sharedStrings release];
    [_sharedObjects release];
    [_versionByClassName release];
    [_classNameMap release];
    [_data release];

    [super dealloc];
}

- (id)initForReadingWithData:(NSData*)data
{
    NSParameterAssert(data.length > 0);
    
    if(self = [super init])
    {
        _data = [data copy];
        _pos = 0;
        _sharedObjects = [[NSMutableDictionary alloc] init];
        _sharedStrings = [[NSMutableArray alloc] init];
        _versionByClassName = [[NSMutableDictionary alloc] init];
        if(![self readHeader])
            return nil;
    }
    return self;
}

- (BOOL)isAtEnd
{
    return _pos >= _data.length;
}
- (Class)classForName:(NSString*)className
{
   NSParameterAssert(className);

   NSString* replacement = [self classNameDecodedForArchiveClassName: className];
   if (replacement == className)
      replacement = [NSUnarchiver classNameDecodedForArchiveClassName: className];
    
   return NSClassFromString(replacement);
}

- (BOOL)readHeader
{
    signed char streamerVersion;
    if(![self decodeChar:&streamerVersion])
        return NO;
    _streamerVersion = streamerVersion;
    NSAssert(streamerVersion == 4, nil);    // we currently only support v4
    
    NSString* header;
    if(![self decodeCharsAsString:&header])
        return NO;
    
    BOOL isBig = (NSHostByteOrder() == NS_BigEndian);
    if([header isEqualToString:@"typedstream"])
        _swap = !isBig;
    else if([header isEqualToString:@"streamtyped"])
        _swap = isBig;
    else
        return NO;
    
    if(![self decodeInt: (int*)&_systemVersion])
        return NO;
    
    return YES;
}

- (unsigned)systemVersion
{
    return _systemVersion;
}

- (BOOL)readObject:(id*)outObject
{
    NSString* string;
    *outObject = nil;

    if(![self decodeSharedString:&string])
    {
       NSUDEBUG(@"NSUnarchiver readObject: decodeSharedString failed\n");
        return NO;
    }
    if(![string isEqualToString:@"@"])
    {
       NSUDEBUG(@"NSUnarchiver readObject: unexpected type: %@\n", string);
        return NO;
    }
    
    return [self _readObject:outObject];
}

- (NSNumber*)nextSharedObjectLabel
{
    return [NSNumber numberWithUnsignedInteger:_sharedObjectCounter++];
}

- (BOOL)_readObject:(id*)outObject
{
    NSParameterAssert(outObject);

    *outObject = nil;
    
    signed char ch;
    if(![self decodeChar:&ch])
    {
       NSUDEBUG(@"NSUnarchiver _readObject: failed to decode char\n");
        return NO;
    }
    
    switch(ch)
    {
        case NullLabel:
            NSUDEBUG(@"readObject -> nil\n");
            *outObject = nil;
            return YES;
            
        case NewLabel:
        {
            NSNumber* label = [self nextSharedObjectLabel];
            NSUDEBUG(@"NSUnarchiver _readObject: new label %@, outObject at %p\n", label, outObject);
            Class objectClass;
            if(![self readClass:&objectClass])
            {
               NSUDEBUG(@"NSUnarchiver _readObject: failed to read class!\n");
                return NO;
            }
            NSUDEBUG(@"Will now initWithCoder on class %@\n", NSStringFromClass(objectClass));

            id object = [objectClass alloc];
            if(!object)
                return NO;
            [_sharedObjects setObject:object forKeyedSubscript:label];

            id object2 = [object initWithCoder:self];
            if (object2 != object)
               NSUDEBUG(@"NSUnarchiver: This may not work out, instance changed\n");

            id objectAfterAwake = [object2 awakeAfterUsingCoder:self];
            if(objectAfterAwake && objectAfterAwake != object2)
                object2 = objectAfterAwake;
            
            [_sharedObjects setObject:object2 forKeyedSubscript:label];

            // We want to have _sharedObjects be the owner of this object. Whether we allocated it ourselves via [objectClass alloc],
            // or if a different object was allocated in initWithCoder/awakeAfterUsingCoder, we need to release it, as inserting it
            // into _sharedObjects doesn't transfer ownership, but increases the retain count further.
            [object2 release];

            NSUDEBUG(@"Saving %p into outObject at %p\n", object2, outObject);
            *outObject = object2;
            
            signed char endMarker;
            if(![self decodeChar:&endMarker] || endMarker != EndOfObjectLabel)
            {
                NSLog(@"BUG: End of object label not found! This means [%@ initWithCoder:] (or super-class) isn't properly implemented.\n", NSStringFromClass(objectClass));
                NSLog(@"Decoded byte had value 0x%02x (should be 0x86)\n", ((unsigned) endMarker) & 0xff);

                uint8_t buf[8];
                [_data getBytes:buf range:NSMakeRange(_pos, 8)];
                NSLog(@"Following bytes: 0x%02x 0x%02x 0x%02x 0x%02x 0x%02x 0x%02x 0x%02x 0x%02x\n", buf[0], buf[1], buf[2], buf[3], buf[4], buf[5], buf[6], buf[7]);

                // Should be NSInconsistentArchiveException
                [NSException raise:NSInvalidArgumentException format:@"Fix [%@ initWithCoder:]", NSStringFromClass(objectClass)];

                __builtin_unreachable();
            }
            
            return YES;
        }
            
        default:
        {
            NSUDEBUG(@"readObject -> sharedObject\n");
            int label;
            if(![self finishDecodeInt:&label withChar:ch])
            {
               NSUDEBUG(@"readObject -> sharedObject: FAILED to decode int\n");
                return NO;
            }
            label = BIAS(label);
            *outObject = [_sharedObjects objectForKey:[NSNumber numberWithInt:label]];
            if (!*outObject)
            {
               NSUDEBUG(@"readObject -> sharedObject: non-existent shared obj for label %d\n", label);
               return NO;
            }
            else
                NSUDEBUG(@"sharedObject is %p\n", *outObject);
            return YES;
        }
    }
}

- (BOOL)readClass:(Class*)outClass
{
    NSParameterAssert(outClass);
    
    signed char ch;
    if(![self decodeChar:&ch])
    {
       NSUDEBUG(@"NSUnarchiver readClass: decodeChar failed\n");
        return NO;
    }
    
    switch(ch)
    {
        case NullLabel:
            *outClass = Nil;
            return YES;
            
        case NewLabel:
        {
            NSString* className;
            if(![self decodeSharedString:&className])
            {
               NSUDEBUG(@"NSUnarchiver readClass: decodeSharedString failed\n");
                return NO;
            }
            int version;
            if(![self decodeInt:&version])
            {
               NSUDEBUG(@"NSUnarchiver readClass: decodeInt failed\n");
                return NO;
            }
            
            [_versionByClassName setObject:[NSNumber numberWithInt:version] forKeyedSubscript:className];
            
            *outClass = [self classForName:className];
            if(!*outClass)
            {
               NSUDEBUG(@"NSUnarchiver readClass: classForName %@ failed\n", className);
                // An archive that names a class the process does not have is an
                // error that stops decoding, not a value to skip: callers
                // that decode into variables would otherwise use them unset.
                [NSException raise:@"NSArchiverArchiveInconsistency"
                            format:@"*** class error for '%@': class not loaded", className];
                return NO;
            }
            
            NSNumber* nextLabel = [self nextSharedObjectLabel];
            NSUDEBUG(@"NSUnarchiver readClass: next label %@ is for class %@\n", nextLabel, className);
            [_sharedObjects setObject:*outClass forKeyedSubscript:nextLabel];
            
            // We do not check the super-class
            Class superClass;
            if(![self readClass:&superClass])
            {
               NSUDEBUG(@"NSUnarchiver readClass: failed to read super class\n");
                return NO;
            }
            return YES;
        }
            
        default:
        {
            int label;
            if(![self finishDecodeInt:&label withChar:ch])
            {
               NSUDEBUG(@"NSUnarchiver readClass: finishDecodeInt failed\n");
                return NO;
            }
            label = BIAS(label);
            *outClass = [_sharedObjects objectForKey:[NSNumber numberWithInt:label]];
            if (!*outClass)
               return NO;
            return YES;
        }
    }
}

- (BOOL)readBytes:(void*)bytes length:(NSUInteger)length
{
    NSParameterAssert(bytes);
    
    if(_pos + length > _data.length)
        return NO;
    [_data getBytes:bytes range:NSMakeRange(_pos, length)];
    _pos += length;
    return YES;
}

- (BOOL)readData:(NSData**)outData length:(NSUInteger)length
{
    NSParameterAssert(outData);
    
    if(_pos + length > _data.length)
        return NO;
    *outData = [_data subdataWithRange:NSMakeRange(_pos, length)];
    _pos += length;
    return YES;
}

- (uint8_t)decodeByte
{
   uint8_t v = 0;
   [self decodeValuesOfObjCTypes: "c", &v];
   return v;
}

- (BOOL)decodeChar:(signed char*)outChar
{
    NSParameterAssert(outChar);
    return [self readBytes:outChar length:1];
}

- (BOOL)decodeFloat:(float*)outFloat
{
    NSParameterAssert(outFloat);
    
    signed char charValue;
    if(![self decodeChar:&charValue])
        return NO;
    if(charValue != RealLabel)
    {
        int intValue;
        if(![self finishDecodeInt:&intValue withChar:charValue])
            return NO;
        *outFloat = intValue;
        return YES;
    }
    NSSwappedFloat value;
    if(![self readBytes:&value length:sizeof(NSSwappedFloat)])
        return NO;
    
    *outFloat = [self swappedFloat:value];
    
    return YES;
}

- (BOOL)decodeDouble:(double*)outDouble
{
    NSParameterAssert(outDouble);
    
    signed char charValue;
    if(![self decodeChar:&charValue])
        return NO;
    if(charValue != RealLabel)
    {
        int intValue;
        if(![self finishDecodeInt:&intValue withChar:charValue])
            return NO;
        *outDouble = intValue;
        return YES;
    }
    NSSwappedDouble value;
    if(![self readBytes:&value length:sizeof(NSSwappedDouble)])
        return NO;
    
    *outDouble = [self swappedDouble:value];
    return YES;
}

- (BOOL)decodeCharsAsString:(NSString**)outString
{
    NSParameterAssert(outString);
    
    signed char charValue;
    if(![self decodeChar:&charValue])
        return NO;
    
    if(charValue == NullLabel)
    {
        *outString = nil;
        return YES;
    }
    
    int length;
    if(![self finishDecodeInt:&length
                     withChar:charValue])
        return NO;
    if(length < 0)
        return NO;
    
    NSData* bytes;
    if(![self readData:&bytes length:length])
        return NO;
    *outString = [[[NSString alloc] initWithData:bytes encoding:NSUTF8StringEncoding] autorelease];
    return *outString != nil;
}

- (BOOL)decodeString:(NSString**)outString
{
    NSParameterAssert(outString);
    
    signed char charValue;
    if(![self decodeChar:&charValue])
        return NO;

    switch(charValue)
    {
        case NullLabel:
            *outString = nil;
            return YES;
            
        case NewLabel:
            if(![self decodeSharedString:outString])
                return NO;
            NSAssert(*outString, nil);

            NSNumber* nextLabel = [self nextSharedObjectLabel];
            NSUDEBUG(@"NSunarchiver decodeString: new label %@ for string %@\n", nextLabel, *outString);
            [_sharedObjects setObject:*outString forKeyedSubscript:nextLabel];
            return YES;
        
        default:
        {
            int label;
            if(![self finishDecodeInt:&label withChar:charValue])
                return NO;
            label = BIAS(label);
            *outString = [_sharedObjects objectForKey:[NSNumber numberWithInt:label]];
            if (!*outString)
               return NO;
            return YES;
        }
    }
}

- (BOOL)decodeSharedString:(NSString**)outString
{
    NSParameterAssert(outString);

    signed char ch;
    if(![self decodeChar:&ch])
        return NO;
    if(ch == NullLabel)
    {
        *outString = nil;
        return YES;
    }
    if(ch == NewLabel)
    {
        if(![self decodeCharsAsString:outString])
            return NO;
        NSAssert(*outString, nil);
        [_sharedStrings addObject:*outString];
    }
    else
    {
        int stringIndex;
        if(![self finishDecodeInt:&stringIndex
                         withChar:ch])
            return NO;
        stringIndex = BIAS(stringIndex);
        if(stringIndex >= _sharedStrings.count)
            return NO;
        *outString = [_sharedStrings objectAtIndex:stringIndex];
    }
    return YES;
}

- (BOOL)decodeShort:(short*)outShort
{
    NSParameterAssert(outShort);
    
    signed char ch;
    if(![self decodeChar:&ch])
        return NO;
    
    if(ch != Long2Label)
    {
        *outShort = ch;
        return YES;
    }
    
    short value;
    if(![self readBytes:&value length:2])
        return NO;
    
    *outShort = [self swappedShort:value];
    
    return YES;
}

- (BOOL)decodeInt:(int*)outInt
{
    NSParameterAssert(outInt);
    signed char ch;
    if(![self decodeChar:&ch])
        return NO;
    return [self finishDecodeInt:outInt withChar:ch];
}

- (BOOL)decodeLongLong:(unsigned long long*)outValue signExtend:(BOOL)sign
{
    signed char ch;
    if(![self decodeChar:&ch])
        return NO;
    if(ch == Long8Label)
    {
        unsigned long long value;
        if(![self readBytes:&value length:8])
            return NO;
        *outValue = [self swappedLongLong:value];
        return YES;
    }
    int value;
    if(![self finishDecodeInt:&value withChar:ch])
        return NO;
    *outValue = sign ? (unsigned long long)(long long)value : (unsigned long long)(unsigned int)value;
    return YES;
}

- (BOOL)finishDecodeInt:(int*)outInt
               withChar:(signed char)charValue
{
    NSParameterAssert(outInt);
    
    switch(charValue)
    {
        case Long2Label:
        {
            short value;
            if(![self readBytes:&value length:2])
                return NO;
            *outInt = (short)[self swappedShort:value];
            break;
        }
            
        case Long4Label:
        {
            int value;
            if(![self readBytes:&value length:4])
                return NO;
            *outInt = [self swappedInt:value];
            break;
        }
            
        default:
            *outInt = charValue;
            break;
    }
    return YES;
}

- (unsigned short)swappedShort:(unsigned short)value
{
    return _swap ? NSSwapShort(value) : value;
}

- (unsigned int)swappedInt:(unsigned int)value
{
    return _swap ? NSSwapInt(value) : value;
}

- (unsigned long long)swappedLongLong:(unsigned long long)value
{
    return _swap ? NSSwapLongLong(value) : value;
}

- (float)swappedFloat:(NSSwappedFloat)value
{
    return _swap ? NSConvertSwappedFloatToHost(NSSwapFloat(value)) : NSConvertSwappedFloatToHost(value);
}

- (double)swappedDouble:(NSSwappedDouble)value
{
    return _swap ? NSConvertSwappedDoubleToHost(NSSwapDouble(value)) : NSConvertSwappedDoubleToHost(value);
}

- (BOOL)readType:(const char*)type data:(void*)data
{
   return [self readType: type data: data outType: NULL];
}

- (BOOL)readType:(const char*)type data:(void*)data outType:(const char**)outType
{
    NSParameterAssert(type);
    NSParameterAssert(data);
    
    BOOL rv = TRUE;
    char ch = type[0];
    type++;

    switch(ch)
    {
        case 'c':
        case 'C':
        {
            signed char value;
            if(![self decodeChar:&value])
            {
                rv = NO;
                break;
            }
            *((char*)data) = (char)value;
            break;
        }
            
        case 's':
        case 'S':
        {
            short value;
            if(![self decodeShort:&value])
            {
                rv = NO;
                break;
            }
            *((short*)data) = value;
            break;
        }
            
        case 'i':
        case 'I':
        case 'l':
        case 'L':
        {
            int value;
            if(![self decodeInt:&value])
            {
                rv = NO;
                break;
            }
            *((int*)data) = value;
            break;
        }

        // 64-bit values use the integer encoding when they fit it, else a label and 8 bytes.
        case 'q':
        case 'Q':
        {
            unsigned long long value;
            if(![self decodeLongLong:&value signExtend:(ch == 'q')])
            {
                rv = NO;
                break;
            }
            *((unsigned long long*)data) = value;
            break;
        }

        case 'f':
        {
            float value;
            if(![self decodeFloat:&value])
            {
                rv = NO;
                break;
            }
            *((float*)data) = value;
            break;
        }
            
        case 'd':
        {
            double value;
            if(![self decodeDouble:&value])
            {
                rv = NO;
                break;
            }
            *((double*)data) = value;
            break;
        }
            
        case '@':
        {
            id obj;
            if(![self _readObject:&obj])
            {
                NSUDEBUG(@"_readObject failure reported to readType\n");
                rv = NO;
                break;
            }
            *((__strong id*)data) = obj;
            break;
        }
            
        case '*':
        {
            // A C string is a shared object (a label, then a shared string), not a bare shared string.
            NSString* string;
            if(![self decodeString:&string])
            {
                rv = NO;
                break;
            }
            *((char**)data) = string ? strdup(string.UTF8String) : NULL;
            break;
        }
        case '#':
            // a class value is a class record, as for an object's class
            rv = [self readClass:(Class*)data];
            break;

        case '%':
        case ':':
        {
            NSString* string;
            if(![self decodeSharedString:&string])
            {
                rv = NO;
                break;
            }

            const char* cString = string.UTF8String;
            if (ch == '%')
               *((const char**)data) = cString ? uniqueString(cString) : NULL;
            else
               *((SEL*) data) = cString ? sel_registerName(cString) : NULL;
            break;
        }

        case '[':
        {
            unsigned int size, align;
            unsigned int i, count = 0;
            const char* elemType;

            while ('0' <= *type && *type <= '9')
            {
               count = 10 * count + (*type - '0');
               type++;
            }

            elemType = type;
            type = sizeofType(elemType, &size, &align);
            NSUDEBUG(@"size and alignment of %s is %d, %d\n", elemType, size, align);

            for (unsigned int i = 0; i < count; i++)
               [self readType: elemType data:((char*) data)+(i*size)];

            ch = *type;
            type++;
            if (ch != ']')
               NSUDEBUG(@"Missing ] terminator");
            break;
        }

        case '{':
        {
           unsigned int off = 0;
           type = skipStructName(type);

           while (*type != '}')
           {
              unsigned int s, a;

              sizeofType(type, &s, &a);
              off = roundUp(off, a);
              [self readType:type data:((char*) data)+off outType:&type];
              off += s;
           }
           type++;
           break;
        }

        case '(':
        {
            unsigned int s, a;
            type = sizeofType(type - 1, &s, &a);

            for (unsigned int i = 0; i < s; i++)
               [self readType:"C" data:((char*) data) + i];
            break;
        }
            
        default:
            NSLog(@"unsupported archiving type %c", ch);
            rv = NO;
    }

    if (outType)
      *outType = type;
    return rv;
}


#pragma mark - Convenience Methods

+ (id) compatibilityUnarchiveObjectWithData:(NSData*)data
                            decodeClassName:(NSString*)archiveClassName
                                asClassName:(NSString*)className
{
    NSParameterAssert(!archiveClassName || className);
    
    if(!data)
        return nil;
    
    NSUnarchiver* unarchiver = [[NSUnarchiver alloc] initForReadingWithData:data];
    if(archiveClassName)
        [unarchiver decodeClassName:archiveClassName asClassName:className];
    return [unarchiver decodeObject];
}

// Decides whether the type encoding found in the archive can be decoded into the type the caller asks for.
// Characters are compared as before (ignoring case). A struct tag is the name between '{' and '=': two tags
// must be equal, except that the anonymous tag "?" on either side is compatible with any tag, so an archive
// written from a named struct decodes into an anonymous one and the other way round.
// QUIRK: the tag handling is not documented. Evidence: black-box observation on macOS 27 (tier 2, probe
// vd-upstream/mac-probes/v214-unarchiver-tags.m): the tags "{Foo=dd}" and "{?=dd}" are interchangeable in
// either direction, "{Foo=dd}" against "{Bar=dd}" or "{foo=dd}" raises, and nested tags follow the same rule.
// Test: unarchiver-struct-tags.m (test_quirk_struct_tag_anonymous_matches_named)
static BOOL typesAreCompatible(const char *archived, const char *requested)
{
    while (*archived && *requested)
    {
        if (*archived == '{' && *requested == '{')
        {
            const char *archivedTag = archived + 1;
            const char *requestedTag = requested + 1;
            size_t archivedTagLength = strcspn(archivedTag, "=}");
            size_t requestedTagLength = strcspn(requestedTag, "=}");
            BOOL archivedAnonymous = archivedTagLength == 1 && *archivedTag == '?';
            BOOL requestedAnonymous = requestedTagLength == 1 && *requestedTag == '?';
            if (!archivedAnonymous && !requestedAnonymous &&
                (archivedTagLength != requestedTagLength || strncmp(archivedTag, requestedTag, archivedTagLength) != 0))
            {
                return NO;
            }
            archived = archivedTag + archivedTagLength;
            requested = requestedTag + requestedTagLength;
            continue;
        }
        if (tolower((unsigned char)*archived) != tolower((unsigned char)*requested))
        {
            return NO;
        }
        archived++;
        requested++;
    }
    return *archived == *requested;
}

#pragma mark - NSCoder methods

- (void)decodeValueOfObjCType:(const char*)type at:(void*)data
{
    NSParameterAssert(type);
    NSParameterAssert(data);
    
    // Make sure that even under iOS BOOLs are read with 'c' type.
    if(strcmp(type, @encode(BOOL)) == 0)
        type = "c";
    
    NSString* string;
    if(![self decodeSharedString:&string] || string.length == 0)
        return;
    
    const char* str = string.UTF8String;
    if(!typesAreCompatible(str, type))
    {
        NSLog(@"wrong type in archive '%s', expected '%s'", str, type);
        [NSException raise:NSInvalidArgumentException format:@"NSUnarchiver decodeValueOfObjCType: wrong type in archive '%s', expected '%s'", str, type];
        return;
    }
    
    BOOL isObject = str[0] == '@';
    BOOL didRead = [self readType:str data:data];

    if (didRead && isObject)
    {
        [*((id*)data) retain];
    }
}

- (void)decodeValuesOfObjCTypes:(const char*)types, ...
{
    NSString* string;
    if(![self decodeSharedString:&string])
        return;

    NSUDEBUG(@"decodeValuesOfObjCTypes:%s at offset 0x%x\n", types, _pos);
    
    if(strcasecmp([string cStringUsingEncoding:NSASCIIStringEncoding], types) != 0)
    {
        NSLog(@"wrong types in archive '%@', expected '%s'", string, types);
        [NSException raise:NSInvalidArgumentException format:@"NSUnarchiver decodeValuesOfObjCTypes: wrong types in archive '%@', expected '%s'", string, types];
        return;
    }

    va_list argList;
    va_start (argList, types);
    
    const char* type = types;
    while(*type != '\0')
    {
        void* data = va_arg(argList, void*);
        BOOL isObject = type[0] == '@';
        NSUDEBUG(@"next type is %c, data is %p\n", *type, data);
        BOOL didRead = [self readType:type data:data outType:&type];

        if (didRead && isObject)
        {
            [*((id*)data) retain];
        }
    }
    
    va_end (argList);
}

// Archives written by 32-bit code store points and sizes as "ff" and rects as "ffff".
- (void)_decodeGeometry:(CGFloat*)values count:(unsigned)count type:(const char*)type legacyType:(const char*)legacyType
{
    NSString* string;
    const char* str = [self decodeSharedString:&string] ? [string cStringUsingEncoding:NSASCIIStringEncoding] : NULL;
    BOOL legacy = str && strcmp(str, legacyType) == 0;
    BOOL ok = legacy || (str && strcmp(str, type) == 0);

    for(unsigned i = 0; i < count && ok; i++)
    {
        if(legacy)
        {
            float value;
            if((ok = [self decodeFloat:&value]))
                values[i] = value;
        }
        else
            ok = [self readType:@encode(CGFloat) data:&values[i]];
    }

    if(!ok)
        [NSException raise:NSInvalidArgumentException format:@"NSUnarchiver: cannot decode geometry of type '%s', expected '%s' or '%s'", str ? str : "", type, legacyType];
}

- (CGPoint)decodePoint
{
    CGFloat v[2];
    [self _decodeGeometry:v count:2 type:@encode(CGPoint) legacyType:"ff"];
    return CGPointMake(v[0], v[1]);
}

- (CGSize)decodeSize
{
    CGFloat v[2];
    [self _decodeGeometry:v count:2 type:@encode(CGSize) legacyType:"ff"];
    return CGSizeMake(v[0], v[1]);
}

- (CGRect)decodeRect
{
    CGFloat v[4];
    [self _decodeGeometry:v count:4 type:@encode(CGRect) legacyType:"ffff"];
    return CGRectMake(v[0], v[1], v[2], v[3]);
}

// Old NeXT archives record data bytes as an "i" length followed by a "[<length>c]" array of raw bytes.
- (BOOL)_decodeByteArrayTypeOfLength:(int)length
{
    NSString* type;
    return [self decodeSharedString:&type] && [type isEqualToString:[NSString stringWithFormat:@"[%dc]", length]];
}

- (void*)decodeBytesWithReturnedLength:(NSUInteger*)outLength
{
    NSParameterAssert(outLength);
    
    *outLength = 0;
    NSString* string;
    if(![self decodeSharedString:&string])
        return NULL;
    BOOL legacy = [string isEqualToString:@"i"];
    if(!legacy && ![string isEqualToString:@"+"])
        return NULL;

    int length;
    if(![self decodeInt:&length])
        return NULL;
    if(legacy && ![self _decodeByteArrayTypeOfLength:length])
        return NULL;

    NSData* data;
    if(![self readData:&data length:length])
        return NULL;
    
    *outLength = length;
    return (void*)data.bytes;
}

- (id)decodeObject
{
    id obj;
    if (![self readObject:&obj])
    {
      NSUDEBUG(@"NSUnarchive readObject failed\n");
      return nil;
    }
    return obj;
}

- (NSInteger)versionForClassName:(NSString *)className
{
    NSParameterAssert(className);
    // A class the archive does not mention has no recorded version, which
    // differs from a recorded version 0.
    NSNumber *version = [_versionByClassName objectForKey:className];
    return version != nil ? version.integerValue : NSNotFound;
}

-(void)decodeClassName:(NSString *)archiveName asClassName:(NSString *)runtimeName {
	if (_classNameMap == nil)
		_classNameMap = [[NSMutableDictionary alloc] init];
	[_classNameMap setObject:runtimeName forKeyedSubscript:archiveName];
}

-(NSString *)classNameDecodedForArchiveClassName:(NSString *)className {
	if (_classNameMap == nil)
		return className;
	NSString* mapped = [_classNameMap objectForKey:className];
	if (mapped != nil)
		return mapped;
	return className;
}

+(void)decodeClassName:(NSString *)archiveName asClassName:(NSString *)runtimeName {
	[globalClassNameMap setObject:runtimeName forKeyedSubscript:archiveName];
}

+(NSString *)classNameDecodedForArchiveClassName:(NSString *)className {
	NSString* mapped = [globalClassNameMap objectForKey:className];
	if (mapped != nil)
		return mapped;
	return className;
}

// QUIRK: -_setAllowedClasses: is a private selector that callers send to an NSUnarchiver before
// decoding; it is accepted and ignored. Not documented. Evidence: black-box observation on macOS 27
// (tier 2, probe mac-probes/mc15-setallowedclasses.m): the selector exists there and makes decoding
// raise NSInvalidArgumentException for a class that is not in the set. We deliberately do not
// enforce the restriction (compatibility over enforcement); without the method callers would
// hit an unrecognized selector instead.
// Test: tests/nsunarchiver-allowed-classes.m (test_quirk_set_allowed_classes_is_accepted)
-(void)_setAllowedClasses:(NSSet *)classes {
}

// Whether the next item of the archive closes the object being decoded; lets a decoder tell
// optional trailing values apart without consuming anything.
-(BOOL)_atEndOfObject {
   if (_pos >= _data.length)
      return NO;
   uint8_t next;
   [_data getBytes:&next range:NSMakeRange(_pos, 1)];
   return (signed char)next == EndOfObjectLabel;
}

// Documented (NSUnarchiver): later references in the archive to the already decoded object decode
// to the replacement instead. References are kept as shared-object labels, so the entries that
// hold the original are repointed; pointers the object that asked already received are unchanged.
-(void)replaceObject:original withObject:replacement {
   if (original == nil)
      return;

   NSArray *labels = [_sharedObjects allKeysForObject:original];
   for (NSNumber *label in labels)
      [_sharedObjects setObject:replacement forKeyedSubscript:label];
}

@end

static Boolean stringsEqual(const void* s1, const void* s2)
{
   return strcmp((const char*) s1, (const char*) s2) == 0;
}

static CFHashCode stringHash(const void* s)
{
   const char* str = (const char*) s;
   CFHashCode hash = 5381;
   int c;

   while ((c = *str++))
      hash = ((hash << 5) + hash) + c;

   return hash;
}

static const void* stringRetain(CFAllocatorRef allocator, const void* s)
{
   return strdup((char*) s);
}

// Returns a permanently allocated string (atom).
// Atoms can be compared with ==.
static const char* uniqueString(const char* str)
{
   static CFMutableSetRef atoms;
   static __CFOnceToken once;

   CF_ONCE_BEGIN(once)
      CFSetCallBacks cb = {
         .equal = stringsEqual,
         .hash = stringHash,
         .retain = stringRetain,
      };
      atoms = CFSetCreateMutable(NULL, 0, &cb);
   CF_ONCE_END(once);

   if (!CFSetContainsValue(atoms, str))
      CFSetAddValue(atoms, str);

   return (const char*) CFSetGetValue(atoms, str);
}
