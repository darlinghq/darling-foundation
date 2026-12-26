//
//  NSUUID.m
//  Foundation
//
//  Copyright (c) 2014 Apportable. All rights reserved.
//

#import <Foundation/NSUUID.h>

#import <Foundation/NSCoder.h>
#import <Foundation/NSString.h>
#import <stdint.h>
#import <string.h>
#import "NSObjectInternal.h"
#import "NSUUIDInternal.h"

static NSString * const NSUUIDBytesKey = @"NS.uuidbytes";

static inline int _nsuuidHexDigit(unichar c)
{
    if (c >= '0' && c <= '9')
        return c - '0';
    if (c >= 'a' && c <= 'f')
        return 10 + (c - 'a');
    if (c >= 'A' && c <= 'F')
        return 10 + (c - 'A');
    return -1;
}

static BOOL _nsuuidParseChars(const unichar chars[36], uint8_t out[16])
{
    if (chars[8] != '-' || chars[13] != '-' || chars[18] != '-' || chars[23] != '-')
        return NO;

    static const uint8_t offsets[16] = {
        0, 2, 4, 6, 9, 11, 14, 16, 19, 21, 24, 26, 28, 30, 32, 34
    };
    for (int i = 0; i < 16; i++)
    {
        int hi = _nsuuidHexDigit(chars[offsets[i]]);
        int lo = _nsuuidHexDigit(chars[offsets[i] + 1]);
        if (hi < 0 || lo < 0)
            return NO;
        out[i] = (uint8_t)((hi << 4) | lo);
    }
    return YES;
}

static inline NSUInteger _nsuuidHashBytes(const uint8_t b[16])
{
    uint64_t lo = 0, hi = 0;
    memcpy(&lo, b, 8);
    memcpy(&hi, b + 8, 8);
    uint64_t h = lo ^ (hi * 0x9e3779b97f4a7c15ULL);
    h ^= h >> 30;
    h *= 0xbf58476d1ce4e5b9ULL;
    h ^= h >> 27;
    h *= 0x94d049bb133111ebULL;
    h ^= h >> 31;
    return (NSUInteger)h;
}

static inline CFUUIDRef _nsuuidCreateCFUUID(const uint8_t b[16])
{
    return CFUUIDCreateWithBytes(kCFAllocatorDefault,
                                 b[0],  b[1],  b[2],  b[3],
                                 b[4],  b[5],  b[6],  b[7],
                                 b[8],  b[9],  b[10], b[11],
                                 b[12], b[13], b[14], b[15]);
}

@implementation NSUUID
// Declared in the header; the accessors are the methods of this class.
@dynamic UUIDString;

+ (id)allocWithZone:(NSZone *)zone
{
    if (self == [NSUUID class])
    {
        return [__NSConcreteUUID allocWithZone:zone];
    }
    else
    {
        return [super allocWithZone:zone];
    }
}

+ (FOUNDATION_INSTANCETYPE)UUID
{
    return [[[self alloc] init] autorelease];
}

- (FOUNDATION_INSTANCETYPE)init
{
    return [super init];
}

- (FOUNDATION_INSTANCETYPE)initWithUUIDString:(NSString *)string
{
    NSRequestConcreteImplementation();
    [self release];
    return nil;
}

- (FOUNDATION_INSTANCETYPE)initWithUUIDBytes:(const uuid_t)bytes
{
    NSRequestConcreteImplementation();
    [self release];
    return nil;
}

- (void)getUUIDBytes:(uuid_t)uuid
{
    if (uuid == NULL)
        return;
    bzero(uuid, sizeof(uuid_t));
}

- (NSString *)UUIDString
{
    return @"";
}

+ (BOOL)supportsSecureCoding
{
    return YES;
}

- (BOOL)isEqual:(id)other
{
    if (other == self)
        return YES;
    if (other == nil || ![other isKindOfClass:[NSUUID class]])
        return NO;
    uuid_t u1, u2;
    [self getUUIDBytes:u1];
    [other getUUIDBytes:u2];
    return memcmp(u1, u2, sizeof(uuid_t)) == 0;
}

- (NSUInteger)hash
{
    uuid_t u;
    [self getUUIDBytes:u];
    return _nsuuidHashBytes(u);
}

- (id)copyWithZone:(NSZone *)zone
{
    uuid_t uuid;
    [self getUUIDBytes:uuid];
    return [[[self class] allocWithZone:zone] initWithUUIDBytes:uuid];
}

- (id)initWithCoder:(NSCoder *)aDecoder
{
    if (![aDecoder allowsKeyedCoding])
    {
        [self release];
        [NSException raise:NSInvalidArgumentException format:@"UUIDs can only be decoded by keyed coders"];
        return nil;
    }

    NSUInteger decodedLength = 0;
    const uint8_t *uuidBytes = [aDecoder decodeBytesForKey:NSUUIDBytesKey returnedLength:&decodedLength];
    if (uuidBytes != NULL && decodedLength == sizeof(uuid_t))
    {
        return [self initWithUUIDBytes:uuidBytes];
    }
    else
    {
        return [self init];
    }
}

- (void)encodeWithCoder:(NSCoder *)aCoder
{
    if (![aCoder allowsKeyedCoding])
    {
        [NSException raise:NSInvalidArgumentException format:@"UUIDs can only be encoded by keyed coders"];
        return;
    }

    uuid_t uuid;
    [self getUUIDBytes:uuid];
    [aCoder encodeBytes:uuid length:sizeof(uuid) forKey:NSUUIDBytesKey];
}

- (CFStringRef)_cfUUIDString
{
    return (CFStringRef)[[self UUIDString] retain];
}

- (CFTypeID)_cfTypeID
{
    return CFUUIDGetTypeID();
}

@end

@implementation __NSConcreteUUID

+ (BOOL)automaticallyNotifiesObserversForKey:(NSString *)key
{
    return NO;
}

- (id)copyWithZone:(NSZone *)zone
{
    return [self retain];
}

- (Class)classForCoder
{
    return [NSUUID class];
}

- (id)description
{
    return [NSString stringWithFormat:@"<%s %p> %@", object_getClassName(self), self, [self UUIDString]];
}

- (CFUUIDBytes)_cfUUIDBytes
{
    return CFUUIDGetUUIDBytes(_cfUUID);
}

- (void)getUUIDBytes:(uuid_t)bytes
{
    if (bytes == NULL)
        return;
    CFUUIDBytes uuid = [self _cfUUIDBytes];
    memcpy(bytes, &uuid, sizeof(uuid_t));
}

- (NSString *)UUIDString
{
    CFStringRef uuidString = CFUUIDCreateString(NULL, _cfUUID);
    return [(NSString *)uuidString autorelease];
}

- (BOOL)isEqual:(id)other
{
    if (other == self)
        return YES;
    if (other == nil)
        return NO;
    if (object_getClass(other) == [__NSConcreteUUID class])
    {
        __NSConcreteUUID *o = (__NSConcreteUUID *)other;
        if (_cfUUID == o->_cfUUID)
            return YES;
        CFUUIDBytes b1 = CFUUIDGetUUIDBytes(_cfUUID);
        CFUUIDBytes b2 = CFUUIDGetUUIDBytes(o->_cfUUID);
        return memcmp(&b1, &b2, sizeof(CFUUIDBytes)) == 0;
    }
    if ([other isKindOfClass:[NSUUID class]])
    {
        CFUUIDBytes b1 = CFUUIDGetUUIDBytes(_cfUUID);
        uuid_t u2;
        [other getUUIDBytes:u2];
        return memcmp(&b1, u2, sizeof(uuid_t)) == 0;
    }
    return NO;
}

- (id)initWithUUIDBytes:(const uuid_t)bytes
{
    if ((self = [super init]) == nil)
        return nil;
    if (bytes == NULL)
    {
        [self release];
        return nil;
    }
    _cfUUID = _nsuuidCreateCFUUID(bytes);
    if (_cfUUID == NULL)
    {
        [self release];
        return nil;
    }
    return self;
}

- (id)initWithUUIDString:(NSString *)string
{
    if ((self = [super init]) == nil)
        return nil;
    if (string == nil || [string length] != 36)
    {
        [self release];
        return nil;
    }
    unichar chars[36];
    [string getCharacters:chars range:NSMakeRange(0, 36)];
    uint8_t parsed[16];
    if (!_nsuuidParseChars(chars, parsed))
    {
        [self release];
        return nil;
    }
    _cfUUID = _nsuuidCreateCFUUID(parsed);
    if (_cfUUID == NULL)
    {
        [self release];
        return nil;
    }
    return self;
}

- (id)init
{
    if ((self = [super init]) == nil)
        return nil;
    _cfUUID = CFUUIDCreate(kCFAllocatorDefault);
    if (_cfUUID == NULL)
    {
        [self release];
        return nil;
    }
    return self;
}

- (void)dealloc
{
    if (_cfUUID != NULL)
    {
        CFRelease(_cfUUID);
        _cfUUID = NULL;
    }
    [super dealloc];
}

- (NSUInteger)hash
{
    CFUUIDBytes b = CFUUIDGetUUIDBytes(_cfUUID);
    uint8_t bytes[16];
    memcpy(bytes, &b, sizeof(bytes));
    return _nsuuidHashBytes(bytes);
}

@end
