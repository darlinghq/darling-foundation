#include "mock.h"

static int g_pass = 0, g_fail = 0;
static void check(const char *name, int ok) {
    if (ok) g_pass++;
    else { g_fail++; printf("FAIL: %s\n", name); }
}

@implementation NSObject
+ (id)alloc { return [self allocWithZone:nil]; }
+ (id)allocWithZone:(NSZone *)zone {
    (void)zone;
    id o = class_createInstance(self, 0);
    ((NSObject *)o)->_rc = 1;
    g_obj_live++;
    return o;
}
+ (Class)class { return self; }
- (Class)class { return isa; }
- (BOOL)isKindOfClass:(Class)cls {
    for (Class c = isa; c != Nil; c = class_getSuperclass(c))
        if (c == cls) return YES;
    return NO;
}
- (id)init { return self; }
- (id)retain { _rc++; return self; }
- (oneway void)release { if (--_rc <= 0) [self dealloc]; }
- (id)autorelease { return self; }
- (void)dealloc { g_obj_live--; object_dispose(self); }
- (BOOL)isEqual:(id)other { return self == other; }
- (NSUInteger)hash { return (NSUInteger)(uintptr_t)self; }
@end

@implementation MockConstString
- (id)retain { return self; }
- (oneway void)release {}
- (id)autorelease { return self; }
- (const char *)UTF8String { return _bytes ? _bytes : ""; }
- (NSUInteger)length { return _len; }
- (void)getCharacters:(unichar *)buf range:(NSRange)r {
    for (NSUInteger i = 0; i < r.length; i++)
        buf[i] = (unichar)(unsigned char)_bytes[r.location + i];
}
- (BOOL)isEqualToString:(id)other {
    if ((id)self == other) return YES;
    return other && strcmp([self UTF8String], [(NSString *)other UTF8String]) == 0;
}
- (BOOL)isEqual:(id)other { return [self isEqualToString:other]; }
- (Class)class { return isa; }
- (BOOL)isKindOfClass:(Class)cls { return cls == [NSString class] || cls == isa; }
@end

@implementation NSString
+ (id)stringWithUTF8String:(const char *)s {
    NSString *o = [[NSString alloc] init];
    o->_buf = strdup(s ? s : "");
    return o;
}
+ (id)stringWithFormat:(NSString *)fmt, ... { (void)fmt; return [NSString stringWithUTF8String:"fmt"]; }
- (void)dealloc { free(_buf); [super dealloc]; }
- (const char *)UTF8String { return _buf ? _buf : ""; }
- (NSUInteger)length { return _buf ? strlen(_buf) : 0; }
- (void)getCharacters:(unichar *)buf range:(NSRange)r {
    for (NSUInteger i = 0; i < r.length; i++)
        buf[i] = (unichar)(unsigned char)_buf[r.location + i];
}
- (BOOL)isEqualToString:(id)other {
    if (self == other) return YES;
    return other && strcmp([self UTF8String], [(NSString *)other UTF8String]) == 0;
}
@end

@implementation NSException
+ (void)raise:(NSString *)name format:(NSString *)fmt, ... { (void)fmt; @throw name; }
@end

@implementation NSCoder
- (BOOL)allowsKeyedCoding { return _keyed; }
- (const uint8_t *)decodeBytesForKey:(NSString *)k returnedLength:(NSUInteger *)len {
    (void)k;
    if (!_skipLenWrite && len) *len = _len;
    return _bytes;
}
- (void)encodeBytes:(const uint8_t *)b length:(NSUInteger)len forKey:(NSString *)k {
    (void)k;
    _encLen = len;
    if (b && len <= 16) memcpy(_encBytes, b, len);
}
@end

#define objc_lookUpClass mock_lookup_class
#define object_getClass mock_object_getClass
#include "nsuuid_body.inc"
#undef object_getClass
#undef objc_lookUpClass

@interface FakeClassSpoof : NSObject
@end
@implementation FakeClassSpoof
- (Class)class { return objc_getClass("__NSConcreteUUID"); }
@end

@interface BaseOnlyUUID : NSUUID
@end
@implementation BaseOnlyUUID
@end

@interface UTF16MockString : NSString {
@public
    unichar _u16[36];
}
@end
@implementation UTF16MockString
- (NSUInteger)length { return 36; }
- (void)getCharacters:(unichar *)buf range:(NSRange)r {
    memcpy(buf, _u16 + r.location, r.length * sizeof(unichar));
}
@end

@interface SubUUID : NSUUID {
    uuid_t _b;
}
@end
@implementation SubUUID
- (id)initWithUUIDBytes:(const uuid_t)bytes {
    if ((self = [super init]) != nil) {
        if (bytes) memcpy(_b, bytes, 16);
        else memset(_b, 0, 16);
    }
    return self;
}
- (void)getUUIDBytes:(uuid_t)uuid {
    if (uuid) memcpy(uuid, _b, 16);
}
@end

int main(void) {
    /* 1. Invalid UUID strings all return nil with 0 leaks. */
    check("nil string", [[NSUUID alloc] initWithUUIDString:nil] == nil);
    check("empty string", [[NSUUID alloc] initWithUUIDString:(NSString *)@""] == nil);
    check("garbage", [[NSUUID alloc] initWithUUIDString:(NSString *)@"not-a-uuid"] == nil);
    check("short 35", [[NSUUID alloc] initWithUUIDString:(NSString *)@"12345678-1234-1234-1234-1234567890A"] == nil);
    check("long 37", [[NSUUID alloc] initWithUUIDString:(NSString *)@"12345678-1234-1234-1234-1234567890ABC"] == nil);
    check("bad dash", [[NSUUID alloc] initWithUUIDString:(NSString *)@"12345678_1234-1234-1234-1234567890AB"] == nil);
    check("bad dash 13", [[NSUUID alloc] initWithUUIDString:(NSString *)@"12345678-1234_1234-1234-1234567890AB"] == nil);
    check("bad dash 18", [[NSUUID alloc] initWithUUIDString:(NSString *)@"12345678-1234-1234_1234-1234567890AB"] == nil);
    check("bad dash 23", [[NSUUID alloc] initWithUUIDString:(NSString *)@"12345678-1234-1234-1234_1234567890AB"] == nil);
    check("non-hex low", [[NSUUID alloc] initWithUUIDString:(NSString *)@"12345678-1234-1234-1234-1234567890AG"] == nil);
    check("non-hex high", [[NSUUID alloc] initWithUUIDString:(NSString *)@"12345678-1234-1234-1234-1234567890ZA"] == nil);
    UTF16MockString *u16 = [[UTF16MockString alloc] init];
    const char *tpl = "00112233-4455-6677-8899-AABBCCDDEEFF";
    for (int i = 0; i < 36; i++) u16->_u16[i] = (unichar)(unsigned char)tpl[i];
    u16->_u16[0] = 0xFF10;
    check("fullwidth digit rejected", [[NSUUID alloc] initWithUUIDString:u16] == nil);
    u16->_u16[0] = '0'; u16->_u16[8] = 0x2010;
    check("unicode hyphen rejected", [[NSUUID alloc] initWithUUIDString:u16] == nil);
    [u16 release];
    check("no CFUUIDCreateFromString used", g_cfuuid_from_string_calls == 0);

    /* 2. Valid uppercase, lowercase, mixed-case parsing and round-trip. */
    NSUUID *uUp = [[NSUUID alloc] initWithUUIDString:(NSString *)@"00112233-4455-6677-8899-AABBCCDDEEFF"];
    NSUUID *uLo = [[NSUUID alloc] initWithUUIDString:(NSString *)@"00112233-4455-6677-8899-aabbccddeeff"];
    NSUUID *uMx = [[NSUUID alloc] initWithUUIDString:(NSString *)@"00112233-4455-6677-8899-AaBbCcDdEeFf"];
    uuid_t expect = { 0x00,0x11,0x22,0x33,0x44,0x55,0x66,0x77,0x88,0x99,0xaa,0xbb,0xcc,0xdd,0xee,0xff };
    uuid_t got = { 0 };
    [uLo getUUIDBytes:got];
    check("valid parse exact bytes", memcmp(got, expect, 16) == 0);
    NSString *s = [uLo UUIDString];
    check("UUIDString uppercase", strcmp([s UTF8String], "00112233-4455-6677-8899-AABBCCDDEEFF") == 0);
    [s release];

    /* 3. isEqual:/hash without objc_lookUpClass, across concrete and subclass. */
    g_lookup_class_calls = 0;
    check("concrete equal (non-interned)", [uUp isEqual:uLo] && [uLo isEqual:uMx]);
    check("concrete equal self", [uUp isEqual:uUp]);
    g_intern_cfuuid = 1;
    NSUUID *ui1 = [[NSUUID alloc] initWithUUIDBytes:expect];
    NSUUID *ui2 = [[NSUUID alloc] initWithUUIDBytes:expect];
    g_intern_cfuuid = 0;
    check("concrete equal (interned _cfUUID)", [ui1 isEqual:ui2]);
    [ui1 release]; [ui2 release];
    check("concrete not equal nil/non-UUID", ![uUp isEqual:nil] && ![uUp isEqual:(id)@"x"]);
    check("concrete not equal its Class object", ![uUp isEqual:(id)[uUp class]]);
    FakeClassSpoof *spoof = [[FakeClassSpoof alloc] init];
    check("concrete not equal spoofed -class", ![uUp isEqual:spoof]);
    [spoof release];
    NSUUID *uDiff = [[NSUUID alloc] init];
    check("concrete unequal", ![uUp isEqual:uDiff]);
    check("isEqual avoids objc_lookUpClass", g_lookup_class_calls == 0);
    SubUUID *sub = [[SubUUID alloc] initWithUUIDBytes:expect];
    check("cross-class isEqual both ways", [uUp isEqual:sub] && [sub isEqual:uUp] && ![sub isEqual:uDiff]);
    check("cross-class hash identical", [sub hash] == [uUp hash] && [uUp hash] == [uLo hash]);
    id subCopy = [sub copyWithZone:nil];
    check("copyWithZone preserves subclass", [subCopy class] == [SubUUID class] && [subCopy isEqual:sub]);
    [subCopy release]; [sub release]; [uDiff release];

    /* 4. NULL guards & CFUUIDCreate NULL failure (no CFRelease(NULL)). */
    check("initWithUUIDBytes:NULL nil", [[NSUUID alloc] initWithUUIDBytes:NULL] == nil);
    [uUp getUUIDBytes:NULL];
    BaseOnlyUUID *baseOnly = [[BaseOnlyUUID alloc] init];
    [baseOnly getUUIDBytes:NULL];
    [baseOnly release];
    g_fail_cfuuid_create = 1;
    check("init CFUUIDCreate NULL nil", [[NSUUID alloc] init] == nil);
    check("initWithUUIDBytes CFUUIDCreate NULL nil", [[NSUUID alloc] initWithUUIDBytes:expect] == nil);
    check("initWithUUIDString CFUUIDCreate NULL nil", [[NSUUID alloc] initWithUUIDString:(NSString *)@"00112233-4455-6677-8899-AABBCCDDEEFF"] == nil);
    g_fail_cfuuid_create = 0;
    check("no CFRelease(NULL)", g_cfrelease_null == 0);

    /* 5. Coder: uninitialized decodedLength/NULL bytes fallback, valid round-trip, non-keyed throw. */
    NSCoder *c = [[NSCoder alloc] init];
    c->_keyed = YES; c->_bytes = NULL; c->_len = 16; c->_skipLenWrite = NO;
    NSUUID *cNullBytes = [[NSUUID alloc] initWithCoder:c];
    check("coder NULL bytes with len=16 falls back", cNullBytes != nil);
    [cNullBytes release];
    c->_bytes = c->_encBytes; c->_len = 15;
    NSUUID *cShort = [[NSUUID alloc] initWithCoder:c];
    check("coder len=15 falls back", cShort != nil);
    [cShort release];
    c->_bytes = NULL; c->_len = 0; c->_skipLenWrite = YES;
    NSUUID *cFallback = [[NSUUID alloc] initWithCoder:c];
    check("coder NULL bytes without len write falls back", cFallback != nil);
    [cFallback release];
    c->_skipLenWrite = NO;
    [uUp encodeWithCoder:c];
    c->_bytes = c->_encBytes; c->_len = c->_encLen;
    NSUUID *cDec = [[NSUUID alloc] initWithCoder:c];
    check("coder keyed round-trip", cDec != nil && [cDec isEqual:uUp]);
    [cDec release];
    c->_keyed = NO;
    int caught = 0;
    @try { [[NSUUID alloc] initWithCoder:c]; } @catch (id e) { (void)e; caught = (e == NSInvalidArgumentException); }
    check("coder non-keyed init throws NSInvalidArgumentException", caught);
    caught = 0;
    @try { [uUp encodeWithCoder:c]; } @catch (id e) { (void)e; caught = (e == NSInvalidArgumentException); }
    check("coder non-keyed encode throws NSInvalidArgumentException", caught);
    [c release];

    [uUp release]; [uLo release]; [uMx release];
    check("zero leaks", g_cfuuid_live == 0 && g_obj_live == 0);
    printf("PASS=%d FAIL=%d cfuuid_live=%d obj_live=%d lookup_calls=%d\n",
           g_pass, g_fail, g_cfuuid_live, g_obj_live, g_lookup_class_calls);
    return g_fail != 0;
}
