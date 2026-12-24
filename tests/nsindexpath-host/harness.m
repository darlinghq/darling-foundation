#include "mock.h"

static int g_pass = 0, g_fail = 0;
static void check(const char *name, int ok) {
    if (ok) g_pass++;
    else { g_fail++; printf("FAIL: %s\n", name); }
}

extern Class class_getSuperclass(Class cls);

@implementation NSObject
+ (id)alloc {
    id o = class_createInstance(self, 0);
    ((NSObject *)o)->_rc = 1;
    g_live_objs++;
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
- (void)dealloc { g_live_objs--; object_dispose(self); }
- (BOOL)isEqual:(id)other { return self == other; }
@end

@implementation MockConstString
- (id)retain { return self; }
- (oneway void)release {}
- (const char *)UTF8String { return _bytes ? _bytes : ""; }
- (BOOL)isEqualToString:(id)other {
    if ((id)self == other) return YES;
    return other && strcmp([self UTF8String], [(MockConstString *)other UTF8String]) == 0;
}
- (BOOL)isEqual:(id)other { return [self isEqualToString:other]; }
- (BOOL)isKindOfClass:(Class)cls { return cls == [NSString class] || cls == objc_getClass("MockConstString"); }
@end

@implementation NSString
- (const char *)UTF8String { return ""; }
@end

@implementation NSData
+ (id)dataWithBytes:(const void *)b length:(NSUInteger)n {
    NSData *d = [[NSData alloc] init];
    d->_len = n;
    d->_cap = n;
    d->_bytes = n ? (uint8_t *)malloc(n) : NULL;
    if (n && b) memcpy(d->_bytes, b, n);
    return d;
}
- (void)dealloc { free(_bytes); [super dealloc]; }
- (const void *)bytes { return _bytes; }
- (NSUInteger)length { return _len; }
@end

@implementation NSException
+ (void)raise:(NSString *)name format:(NSString *)fmt, ... { (void)fmt; @throw name; }
@end

@implementation NSMutableData
+ (id)data { return [self dataWithCapacity:16]; }
+ (id)dataWithCapacity:(NSUInteger)cap {
    if (g_fail_data_cap) return nil;
    NSMutableData *d = [[NSMutableData alloc] init];
    d->_cap = cap ? cap : 16;
    d->_bytes = (uint8_t *)malloc(d->_cap);
    return d;
}
- (void)appendBytes:(const void *)b length:(NSUInteger)n {
    g_append_bytes_calls++;
    if (_len + n > _cap) {
        while (_len + n > _cap) _cap *= 2;
        _bytes = (uint8_t *)realloc(_bytes, _cap);
    }
    memcpy(_bytes + _len, b, n);
    _len += n;
}
@end

@implementation NSCoder
- (BOOL)allowsKeyedCoding { return _keyed; }
- (void)dealloc { [_dataObj release]; [super dealloc]; }
- (void)encodeInt64:(int64_t)v forKey:(NSString *)k {
    if (strcmp([k UTF8String], "NSIndexPathLength") == 0) _lengthVal = v;
    else _singleVal = v;
}
- (void)encodeObject:(id)o forKey:(NSString *)k {
    (void)k;
    [_dataObj release];
    _dataObj = [o retain];
}
- (void)encodeValueOfObjCType:(const char *)t at:(const void *)p {
    (void)t;
    memcpy(_encBuf + _encLen, p, sizeof(NSUInteger));
    _encLen += sizeof(NSUInteger);
}
- (int64_t)decodeInt64ForKey:(NSString *)k {
    return strcmp([k UTF8String], "NSIndexPathLength") == 0 ? _lengthVal : _singleVal;
}
- (id)decodeObjectOfClass:(Class)cls forKey:(NSString *)k {
    (void)cls; (void)k;
    return _dataObj;
}
- (void)decodeValueOfObjCType:(const char *)t at:(void *)p {
    (void)t;
    if (!_unkeyedHasLen) {
        _unkeyedHasLen = YES;
        *(NSUInteger *)p = _unkeyedLen;
        return;
    }
    if (g_throw_unkeyed_decode) @throw (id)@"DecodeExc";
    if (_unkeyedPos < 8) *(NSUInteger *)p = _unkeyedVals[_unkeyedPos++];
    else *(NSUInteger *)p = 0;
}
@end

#define malloc mock_malloc
#define calloc mock_calloc
#define free mock_free
#include "nsindexpath_body.inc"
#undef malloc
#undef calloc
#undef free

@interface IPSub : NSIndexPath
@end
@implementation IPSub
- (id)initWithIndexes:(const NSUInteger [])indexes length:(NSUInteger)length {
    g_sub_init_calls++;
    return [super initWithIndexes:indexes length:length];
}
- (NSUInteger)indexAtPosition:(NSUInteger)position {
    g_index_at_pos_calls++;
    return [super indexAtPosition:position];
}
@end

@interface IPSpoof : NSIndexPath
@end
@implementation IPSpoof
- (Class)class {
    return [NSIndexPath class];
}
- (NSUInteger)indexAtPosition:(NSUInteger)position {
    g_index_at_pos_calls++;
    return [super indexAtPosition:position];
}
@end

int main(void) {
    /* 1. Empty & boundary indexAtPosition: (no NULL deref / no OOB read). */
    NSIndexPath *empty = [[NSIndexPath alloc] initWithIndexes:NULL length:0];
    check("empty indexAtPosition:0 is NSNotFound", [empty indexAtPosition:0] == NSNotFound);
    check("empty indexAtPosition:5 is NSNotFound", [empty indexAtPosition:5] == NSNotFound);
    NSUInteger vals[3] = { 2, 130, 5 };
    NSIndexPath *p3 = [[NSIndexPath alloc] initWithIndexes:vals length:3];
    check("length-3 indexAtPosition:3 is NSNotFound", [p3 indexAtPosition:3] == NSNotFound);
    check("length-3 indexAtPosition:1 is 130", [p3 indexAtPosition:1] == 130);

    /* 2. NULL, overflow, and OOM guards. */
    check("initWithIndexes:NULL length:3 nil", [[NSIndexPath alloc] initWithIndexes:NULL length:3] == nil);
    check("initWithIndexes overflow nil", [[NSIndexPath alloc] initWithIndexes:vals length:(SIZE_MAX / sizeof(NSUInteger)) + 1] == nil);
    g_fail_malloc = 1;
    check("initWithIndexes malloc fail nil", [[NSIndexPath alloc] initWithIndexes:vals length:2] == nil);
    check("addIndex malloc fail nil", [p3 indexPathByAddingIndex:9] == nil);
    g_fail_malloc = 0;
    [p3 getIndexes:NULL];
    check("getIndexes:NULL safe", YES);

    /* 3. Subclass preservation and designated-initializer dispatch. */
    g_sub_init_calls = 0;
    IPSub *sub = [[IPSub alloc] initWithIndexes:vals length:2];
    NSIndexPath *subAdd = [sub indexPathByAddingIndex:5];
    NSIndexPath *subRem = [sub indexPathByRemovingLastIndex];
    check("addIndex preserves subclass", [subAdd class] == [IPSub class] && [subAdd length] == 3);
    check("removeLastIndex preserves subclass", [subRem class] == [IPSub class] && [subRem length] == 1);
    check("subclass initWithIndexes:length: called for add/remove", g_sub_init_calls == 3);

    /* 4. Fast compare:, isEqual:, hash (0 indexAtPosition: calls on exact NSIndexPath). */
    NSIndexPath *p3b = [[NSIndexPath alloc] initWithIndexes:vals length:3];
    NSUInteger vals2[3] = { 2, 130, 6 };
    NSIndexPath *p3hi = [[NSIndexPath alloc] initWithIndexes:vals2 length:3];
    NSIndexPath *p2 = [[NSIndexPath alloc] initWithIndexes:vals length:2];
    g_ip_index_at_pos_calls = 0;
    g_index_at_pos_calls = 0;
    check("exact isEqual", [p3 isEqual:p3b] && ![p3 isEqual:p3hi] && ![p3 isEqual:p2]);
    check("exact compare", [p3 compare:p3] == NSOrderedSame && [p3 compare:p3b] == NSOrderedSame &&
                           [p3 compare:p3hi] == NSOrderedAscending && [p3 compare:p2] == NSOrderedDescending);
    check("exact hash", [p3 hash] == [p3b hash] && [p3 hash] == (3 + 2 + 5));
    check("exact paths skip indexAtPosition:", g_ip_index_at_pos_calls == 0);
    check("isEqual nil and non-IP", ![p3 isEqual:nil] && ![p3 isEqual:(id)@"x"]);
    check("cross-class isEqual", [subAdd isEqual:p3] && [p3 isEqual:subAdd]);
    check("cross-class compare used subclass", g_index_at_pos_calls > 0);
    [sub release]; [subAdd release]; [subRem release];

    /* 4b. Subclass spoofing -class must still take slow path via object_getClass. */
    IPSpoof *spoof = [[IPSpoof alloc] initWithIndexes:vals length:3];
    g_index_at_pos_calls = 0;
    NSUInteger spoofHash = [spoof hash];
    check("spoofed -class hash calls indexAtPosition:", spoofHash == (3 + 2 + 5) && g_index_at_pos_calls > 0);
    g_index_at_pos_calls = 0;
    check("spoofed -class isEqual calls indexAtPosition:", [spoof isEqual:p3] && g_index_at_pos_calls > 0);
    g_index_at_pos_calls = 0;
    check("isEqual against spoofed -class calls indexAtPosition:", [p3 isEqual:spoof] && g_index_at_pos_calls > 0);
    g_index_at_pos_calls = 0;
    check("spoofed -class compare calls indexAtPosition:", [spoof compare:p3hi] == NSOrderedAscending && g_index_at_pos_calls > 0);
    g_index_at_pos_calls = 0;
    check("compare against spoofed -class calls indexAtPosition:", [p3hi compare:spoof] == NSOrderedDescending && g_index_at_pos_calls > 0);
    [spoof release];

    /* 5. Keyed coding round-trip & batched appendVarint (1 appendBytes: per index). */
    NSUInteger big[3] = { NSUIntegerMax, 0, 128 };
    NSIndexPath *pBig = [[NSIndexPath alloc] initWithIndexes:big length:3];
    NSCoder *enc = [[NSCoder alloc] init];
    enc->_keyed = YES;
    g_append_bytes_calls = 0;
    [pBig encodeWithCoder:enc];
    check("appendVarint batches once per index", g_append_bytes_calls == 3);
    NSIndexPath *dec = [[NSIndexPath alloc] initWithCoder:enc];
    check("keyed round-trip NSUIntegerMax", dec != nil && [pBig isEqual:dec]);
    [dec release];
    /* dataWithCapacity: nil raises cleanly instead of silently writing corrupt archive. */
    g_fail_data_cap = 1;
    int encCaught = 0;
    @try { [pBig encodeWithCoder:enc]; } @catch (id e) { (void)e; encCaught = (e == NSMallocException); }
    g_fail_data_cap = 0;
    check("encodeWithCoder dataWithCapacity nil raises NSMallocException", encCaught);
    /* Keyed length 0 and 1 round-trips. */
    enc->_lengthVal = 0;
    NSIndexPath *dec0 = [[NSIndexPath alloc] initWithCoder:enc];
    check("keyed length 0", dec0 != nil && [dec0 length] == 0);
    [dec0 release];
    enc->_lengthVal = 1; enc->_singleVal = 99;
    NSIndexPath *dec1 = [[NSIndexPath alloc] initWithCoder:enc];
    check("keyed length 1", dec1 != nil && [dec1 length] == 1 && [dec1 indexAtPosition:0] == 99);
    [dec1 release];
    /* Non-NSData spoof rejected. */
    NSCoder *bad = [[NSCoder alloc] init];
    bad->_keyed = YES;
    bad->_lengthVal = 3;
    bad->_dataObj = (id)@"not-data";
    check("keyed non-NSData rejected", [[NSIndexPath alloc] initWithCoder:bad] == nil);
    /* Negative length rejected. */
    bad->_lengthVal = -1;
    check("keyed negative length rejected", [[NSIndexPath alloc] initWithCoder:bad] == nil);
    /* Short varint count rejected. */
    uint8_t shortCnt[2] = { 0x80, 0x01 };
    bad->_lengthVal = 2;
    bad->_dataObj = [NSData dataWithBytes:shortCnt length:2];
    check("keyed short varint count rejected", [[NSIndexPath alloc] initWithCoder:bad] == nil);
    /* Unterminated varint rejected. */
    uint8_t unterm[3] = { 1, 2, 0x80 };
    bad->_lengthVal = 3;
    [bad->_dataObj release];
    bad->_dataObj = [NSData dataWithBytes:unterm length:3];
    check("keyed unterminated varint rejected", [[NSIndexPath alloc] initWithCoder:bad] == nil);
    /* length > dataLength rejected. */
    bad->_lengthVal = 4;
    check("keyed length > dataLength rejected", [[NSIndexPath alloc] initWithCoder:bad] == nil);
    /* Trailing byte rejected. */
    uint8_t trail[3] = { 1, 2, 3 };
    bad->_lengthVal = 2;
    [bad->_dataObj release];
    bad->_dataObj = [NSData dataWithBytes:trail length:3];
    check("keyed trailing byte rejected", [[NSIndexPath alloc] initWithCoder:bad] == nil);
    /* Keyed initWithCoder malloc fail returns nil cleanly. */
    bad->_lengthVal = 2;
    [bad->_dataObj release];
    bad->_dataObj = [NSData dataWithBytes:trail length:2];
    g_fail_malloc = 1;
    check("keyed initWithCoder malloc fail nil", [[NSIndexPath alloc] initWithCoder:bad] == nil);
    g_fail_malloc = 0;
    [bad release];
    [enc->_dataObj release];
    enc->_dataObj = nil;
    [enc release];
    [pBig release];

    /* 6. Unkeyed coding: encode/decode round-trip, overflow, and decode throw cleanup. */
    NSCoder *uk = [[NSCoder alloc] init];
    uk->_keyed = NO;
    [p2 encodeWithCoder:uk];
    NSUInteger encLen = 0;
    memcpy(&encLen, uk->_encBuf, sizeof(NSUInteger));
    uk->_unkeyedLen = encLen;
    memcpy(&uk->_unkeyedVals[0], uk->_encBuf + sizeof(NSUInteger), sizeof(NSUInteger));
    memcpy(&uk->_unkeyedVals[1], uk->_encBuf + 2 * sizeof(NSUInteger), sizeof(NSUInteger));
    NSIndexPath *udec = [[NSIndexPath alloc] initWithCoder:uk];
    check("unkeyed encode/decode round-trip", udec != nil && [udec isEqual:p2]);
    [udec release];
    uk->_unkeyedHasLen = NO;
    g_sub_init_calls = 0;
    uk->_unkeyedPos = 0;
    IPSub *usub = [[IPSub alloc] initWithCoder:uk];
    check("unkeyed subclass calls initWithIndexes:length:", usub != nil && g_sub_init_calls == 1 && [usub isEqual:p2]);
    [usub release];
    uk->_unkeyedHasLen = NO;
    uk->_unkeyedLen = (SIZE_MAX / sizeof(NSUInteger)) + 1;
    check("unkeyed overflow rejected", [[NSIndexPath alloc] initWithCoder:uk] == nil);
    uk->_unkeyedHasLen = NO;
    uk->_unkeyedLen = 2;
    g_throw_unkeyed_decode = 1;
    int caught = 0;
    int m0 = g_live_mallocs;
    @try { [[NSIndexPath alloc] initWithCoder:uk]; } @catch (id e) { (void)e; caught = 1; }
    g_throw_unkeyed_decode = 0;
    check("unkeyed decode throw frees buffer", caught && g_live_mallocs == m0);
    [uk release];

    [empty release]; [p3 release]; [p3b release]; [p3hi release]; [p2 release];
    printf("PASS=%d FAIL=%d live_mallocs=%d\n", g_pass, g_fail, g_live_mallocs);
    return g_fail != 0;
}
