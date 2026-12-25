/* SPDX-License-Identifier: GPL-3.0-or-later */
/* Mock Foundation/CoreFoundation implementations for host-testing src/NSJSONSerialization.m. */

static NSNull *g_null = nil;
static NSNumber *g_true = nil, *g_false = nil;
static CFBooleanRef kCFBooleanTrue = NULL, kCFBooleanFalse = NULL;
static const void *cf_ret(CFAllocatorRef a, const void *v) { (void)a; return v ? [(id)v retain] : NULL; }
static void cf_rel(CFAllocatorRef a, const void *v) { (void)a; if (v) [(id)v release]; }
static const CFArrayCallBacks kCFTypeArrayCallBacks = { 0, cf_ret, cf_rel };
static const CFDictionaryKeyCallBacks kCFTypeDictionaryKeyCallBacks = { 0, cf_ret, cf_rel };
static const CFDictionaryValueCallBacks kCFTypeDictionaryValueCallBacks = { 0, cf_ret, cf_rel };

static size_t utf16_to_utf8(const unichar *u, NSUInteger len, char *out) {
    size_t j = 0;
    for (NSUInteger i = 0; i < len; i++) {
        uint32_t c = u[i];
        if (c >= 0xD800 && c <= 0xDBFF && i + 1 < len && u[i + 1] >= 0xDC00 && u[i + 1] <= 0xDFFF) {
            c = 0x10000u + (((c - 0xD800u) << 10) | (u[++i] - 0xDC00u));
        }
        if (c <= 0x7F) { if (out) out[j] = (char)c; j++; }
        else if (c <= 0x7FF) { if (out) { out[j] = (char)(0xC0 | (c >> 6)); out[j+1] = (char)(0x80 | (c & 0x3F)); } j += 2; }
        else if (c <= 0xFFFF) { if (out) { out[j] = (char)(0xE0 | (c >> 12)); out[j+1] = (char)(0x80 | ((c >> 6) & 0x3F)); out[j+2] = (char)(0x80 | (c & 0x3F)); } j += 3; }
        else { if (out) { out[j] = (char)(0xF0 | (c >> 18)); out[j+1] = (char)(0x80 | ((c >> 12) & 0x3F)); out[j+2] = (char)(0x80 | ((c >> 6) & 0x3F)); out[j+3] = (char)(0x80 | (c & 0x3F)); } j += 4; }
    }
    if (out) out[j] = '\0';
    return j;
}

static BOOL utf8_to_utf16(const uint8_t *b, NSUInteger len, unichar **outU, NSUInteger *outLen) {
    unichar *u = (unichar *)raw_malloc((len + 1) * sizeof(unichar));
    NSUInteger j = 0, i = 0;
    while (i < len) {
        uint8_t c = b[i];
        if (c < 0x80) { u[j++] = c; i++; }
        else if ((c & 0xE0) == 0xC0 && i + 1 < len && (b[i+1] & 0xC0) == 0x80) {
            u[j++] = (unichar)(((c & 0x1F) << 6) | (b[i+1] & 0x3F)); i += 2;
        } else if ((c & 0xF0) == 0xE0 && i + 2 < len && (b[i+1] & 0xC0) == 0x80 && (b[i+2] & 0xC0) == 0x80) {
            u[j++] = (unichar)(((c & 0x0F) << 12) | ((b[i+1] & 0x3F) << 6) | (b[i+2] & 0x3F)); i += 3;
        } else if ((c & 0xF8) == 0xF0 && i + 3 < len && (b[i+1] & 0xC0) == 0x80 && (b[i+2] & 0xC0) == 0x80 && (b[i+3] & 0xC0) == 0x80) {
            uint32_t cp = (((uint32_t)(c & 0x07)) << 18) | (((uint32_t)(b[i+1] & 0x3F)) << 12) | (((uint32_t)(b[i+2] & 0x3F)) << 6) | (uint32_t)(b[i+3] & 0x3F);
            cp -= 0x10000u;
            u[j++] = (unichar)(0xD800u + (cp >> 10));
            u[j++] = (unichar)(0xDC00u + (cp & 0x3FFu));
            i += 4;
        } else { raw_free(u); return NO; }
    }
    *outU = u; *outLen = j; return YES;
}

static void CFRelease(const void *p) { if (p) [(id)p release]; }
static CFMutableArrayRef CFArrayCreateMutable(CFAllocatorRef a, CFIndex c, const CFArrayCallBacks *cb) {
    (void)a; (void)c; (void)cb; return [[NSMutableArray alloc] init];
}
static id CFArrayCreate(CFAllocatorRef a, const void **vals, CFIndex cnt, const CFArrayCallBacks *cb) {
    (void)a; (void)cb; return [NSArray arrayWithObjects:(const id *)vals count:(NSUInteger)cnt];
}
static void CFArrayAppendValue(CFMutableArrayRef arr, const void *v) { [arr addObject:(id)v]; }
static void CFArrayInsertValueAtIndex(CFMutableArrayRef arr, CFIndex idx, const void *v) { (void)idx; [arr addObject:(id)v]; }
static CFMutableDictionaryRef CFDictionaryCreateMutable(CFAllocatorRef a, CFIndex c, const CFDictionaryKeyCallBacks *k, const CFDictionaryValueCallBacks *v) {
    (void)a; (void)c; (void)k; (void)v; return [[NSMutableDictionary alloc] init];
}
static id CFDictionaryCreate(CFAllocatorRef a, const void **ks, const void **vs, CFIndex cnt, const CFDictionaryKeyCallBacks *k, const CFDictionaryValueCallBacks *v) {
    (void)a; (void)k; (void)v; return [NSDictionary dictionaryWithObjects:(const id *)vs forKeys:(const id *)ks count:(NSUInteger)cnt];
}
static void CFDictionarySetValue(CFMutableDictionaryRef d, const void *k, const void *v) { [d setObject:(id)v forKey:(id)k]; }

@implementation NSObject
+ (id)alloc { return [self allocWithZone:NULL]; }
+ (id)allocWithZone:(NSZone *)z {
    (void)z; NSObject *o = (NSObject *)class_createInstance(self, 0);
    o->_rc = 1; o->_tracked = 1; g_live_objs++; return o;
}
+ (Class)class { return self; }
- (id)init { return self; }
- (id)retain { _rc++; return self; }
- (oneway void)release { if (--_rc <= 0) [self dealloc]; }
- (id)autorelease { return self; }
- (void)dealloc { if (_tracked) g_live_objs--; object_dispose(self); }
- (id)copy { return [self copyWithZone:NULL]; }
- (id)copyWithZone:(NSZone *)z { (void)z; return [self retain]; }
- (BOOL)isEqual:(id)other { return self == other; }
- (BOOL)respondsToSelector:(SEL)sel { return class_respondsToSelector(object_getClass(self), sel); }
- (BOOL)isKindOfClass:(Class)cls { return object_getClass(self) == cls; }
- (BOOL)isNSString__ { return NO; }
- (BOOL)isNSNumber__ { return NO; }
- (BOOL)isNSArray__ { return NO; }
- (BOOL)isNSDictionary__ { return NO; }
@end
@implementation NSObject (MockUnrec)
- (void)doesNotRecognizeSelector:(SEL)cmd { (void)cmd; g_dead_messages++; }
@end
@implementation NSNull
+ (NSNull *)null { if (!g_null) g_null = [[NSNull alloc] init]; return g_null; }
- (id)retain { return self; }
- (oneway void)release {}
@end
@implementation NSException
+ (void)raise:(id)name format:(id)fmt, ... { (void)name; (void)fmt; g_exception_raises++; @throw name; }
@end
@implementation NSError
+ (NSError *)errorWithDomain:(id)d code:(NSInteger)c userInfo:(id)u {
    NSError *e = [[NSError alloc] init]; e->_domain = d; e->_code = c; e->_info = [u retain]; return e;
}
- (void)dealloc { [_info release]; [super dealloc]; }
- (id)domain { return _domain; }
- (NSInteger)code { return _code; }
@end
@implementation NSData
+ (NSData *)data { return [[[NSData alloc] init] autorelease]; }
+ (NSData *)dataWithBytes:(const void *)b length:(NSUInteger)l { return [[[NSData alloc] initWithBytes:b length:l] autorelease]; }
- (id)initWithBytes:(const void *)b length:(NSUInteger)l {
    self = [super init]; _len = l; _owns = YES;
    _bytes = (uint8_t *)raw_malloc(l ? l : 1); if (l) memcpy(_bytes, b, l); return self;
}
- (id)initWithBytesNoCopy:(void *)b length:(NSUInteger)l freeWhenDone:(BOOL)fwd {
    self = [super init]; _bytes = (uint8_t *)b; _len = l; _owns = fwd; _noCopy = fwd; return self;
}
- (void)dealloc { if (_owns && _bytes) { if (_noCopy) track_free(_bytes); else raw_free(_bytes); } [super dealloc]; }
- (const void *)bytes { return _bytes; }
- (NSUInteger)length { return _len; }
- (void)getBytes:(void *)buf length:(NSUInteger)l { if (l) memcpy(buf, _bytes, l < _len ? l : _len); }
@end
@implementation NSMutableData
- (void)appendBytes:(const void *)b length:(NSUInteger)l {
    if (!l) return;
    if (_len + l > _cap) {
        NSUInteger nc = _cap ? _cap * 2 : 256; while (nc < _len + l) nc *= 2;
        _bytes = (uint8_t *)realloc(_bytes, nc); _cap = nc; _owns = YES;
    }
    memcpy(_bytes + _len, b, l); _len += l;
}
@end
@implementation NSString
- (BOOL)isNSString__ { return YES; }
- (BOOL)isKindOfClass:(Class)cls { return cls == [NSString class] || cls == [MockHeapString class] || cls == [NSMutableString class]; }
- (NSUInteger)length { return 0; }
- (unichar)characterAtIndex:(NSUInteger)i { (void)i; return 0; }
- (void)getCharacters:(unichar *)buf range:(NSRange)r { (void)buf; (void)r; }
- (const char *)UTF8String { return ""; }
- (NSUInteger)lengthOfBytesUsingEncoding:(NSStringEncoding)enc { (void)enc; return strlen([self UTF8String]); }
- (NSData *)dataUsingEncoding:(NSStringEncoding)enc { (void)enc; const char *s = [self UTF8String]; return [NSData dataWithBytes:s length:strlen(s)]; }
- (NSString *)substringWithRange:(NSRange)r {
    unichar *u = (unichar *)raw_malloc((r.length ? r.length : 1) * sizeof(unichar));
    [self getCharacters:u range:r];
    return [[MockHeapString withUnichars:u length:r.length freeBuf:YES] autorelease];
}
- (BOOL)isEqualToString:(NSString *)o { return [self isEqual:o]; }
- (id)initWithData:(NSData *)d encoding:(NSStringEncoding)enc { return [self initWithBytes:[d bytes] length:[d length] encoding:enc]; }
- (id)initWithBytes:(const void *)b length:(NSUInteger)l encoding:(NSStringEncoding)enc {
    [self release];
    if (enc == NSUTF16LittleEndianStringEncoding) {
        NSUInteger n = l / 2; unichar *u = (unichar *)raw_malloc((n + 1) * sizeof(unichar));
        const uint8_t *p = (const uint8_t *)b;
        for (NSUInteger i = 0; i < n; i++) u[i] = (unichar)(p[2*i] | (p[2*i+1] << 8));
        return [MockHeapString withUnichars:u length:n freeBuf:YES];
    }
    if (enc == NSUTF16BigEndianStringEncoding) {
        NSUInteger n = l / 2; unichar *u = (unichar *)raw_malloc((n + 1) * sizeof(unichar));
        const uint8_t *p = (const uint8_t *)b;
        for (NSUInteger i = 0; i < n; i++) u[i] = (unichar)((p[2*i] << 8) | p[2*i+1]);
        return [MockHeapString withUnichars:u length:n freeBuf:YES];
    }
    unichar *u = NULL; NSUInteger n = 0;
    if (!utf8_to_utf16((const uint8_t *)b, l, &u, &n)) return nil;
    return [MockHeapString withUnichars:u length:n freeBuf:YES];
}
- (id)initWithCharacters:(const unichar *)c length:(NSUInteger)l {
    [self release];
    unichar *u = (unichar *)raw_malloc((l ? l : 1) * sizeof(unichar));
    if (l) memcpy(u, c, l * sizeof(unichar));
    return [MockHeapString withUnichars:u length:l freeBuf:YES];
}
- (id)initWithCharactersNoCopy:(unichar *)c length:(NSUInteger)l freeWhenDone:(BOOL)fwd {
    [self release];
    MockHeapString *s = [MockHeapString withUnichars:c length:l freeBuf:fwd];
    s->_trackFree = fwd;
    return s;
}
+ (NSString *)stringWithCharacters:(const unichar *)c length:(NSUInteger)l {
    return [[[NSString alloc] initWithCharacters:c length:l] autorelease];
}
+ (NSString *)stringWithFormat:(id)fmt, ... {
    g_format_calls++;
    va_list ap; va_start(ap, fmt);
    const char *f = [(NSString *)fmt UTF8String];
    char tmp[512]; size_t j = 0;
    for (size_t i = 0; f[i] && j + 16 < sizeof(tmp); i++) {
        if (f[i] == '%' && f[i+1] == '@') {
            const char *s = [(NSString *)va_arg(ap, id) UTF8String];
            size_t sn = strlen(s); if (j + sn < sizeof(tmp)) { memcpy(tmp + j, s, sn); j += sn; }
            i++;
        } else if (f[i] == '%' && f[i+1] == '0' && f[i+2] == '4' && f[i+3] == 'x') {
            j += (size_t)snprintf(tmp + j, sizeof(tmp) - j, "%04x", va_arg(ap, unsigned)); i += 3;
        } else tmp[j++] = f[i];
    }
    tmp[j] = '\0'; va_end(ap);
    unichar *u = NULL; NSUInteger n = 0; utf8_to_utf16((const uint8_t *)tmp, j, &u, &n);
    return [[MockHeapString withUnichars:u length:n freeBuf:YES] autorelease];
}
@end
@implementation MockConstString
- (id)retain { return self; } - (oneway void)release {} - (id)autorelease { return self; } - (id)copy { return self; }
- (BOOL)isNSString__ { return YES; } - (BOOL)isNSNumber__ { return NO; } - (BOOL)isNSArray__ { return NO; } - (BOOL)isNSDictionary__ { return NO; }
- (BOOL)isKindOfClass:(Class)cls { return cls == [NSString class]; }
- (BOOL)respondsToSelector:(SEL)sel { return class_respondsToSelector(object_getClass(self), sel); }
- (NSUInteger)length { return c_len; }
- (unichar)characterAtIndex:(NSUInteger)i { return (unsigned char)c_string[i]; }
- (void)getCharacters:(unichar *)buf range:(NSRange)r { for (NSUInteger i = 0; i < r.length; i++) buf[i] = (unsigned char)c_string[r.location + i]; }
- (const char *)UTF8String { return c_string ? c_string : ""; }
- (NSUInteger)lengthOfBytesUsingEncoding:(NSStringEncoding)enc { (void)enc; return c_len; }
- (NSData *)dataUsingEncoding:(NSStringEncoding)enc { (void)enc; return [NSData dataWithBytes:c_string length:c_len]; }
- (NSString *)substringWithRange:(NSRange)r {
    unichar *u = (unichar *)raw_malloc((r.length ? r.length : 1) * sizeof(unichar));
    [self getCharacters:u range:r]; return [[MockHeapString withUnichars:u length:r.length freeBuf:YES] autorelease];
}
- (BOOL)isEqualToString:(NSString *)o { return [self isEqual:o]; }
- (BOOL)isEqual:(id)o {
    if (self == o) return YES;
    if (!o || ![(NSObject *)o isNSString__]) return NO;
    NSString *os = (NSString *)o;
    if ([os length] != c_len) return NO;
    for (NSUInteger i = 0; i < c_len; i++) if ((unichar)(unsigned char)c_string[i] != [os characterAtIndex:i]) return NO;
    return YES;
}
@end
@implementation MockHeapString
+ (MockHeapString *)withUnichars:(const unichar *)c length:(NSUInteger)l freeBuf:(BOOL)fb {
    g_string_allocs++;
    MockHeapString *s = [MockHeapString alloc];
    s->_len = l;
    if (fb) s->_u = (unichar *)c;
    else { s->_u = (unichar *)raw_malloc((l ? l : 1) * sizeof(unichar)); if (l) memcpy(s->_u, c, l * sizeof(unichar)); }
    if (g_track_dict_keys) { s->_countedKey = YES; g_dict_key_live++; }
    return s;
}
- (void)dealloc { if (_countedKey) g_dict_key_live--; if (_u) { if (_trackFree) track_free(_u); else raw_free(_u); } if (_utf8) raw_free(_utf8); [super dealloc]; }
- (NSUInteger)length { return _len; }
- (unichar)characterAtIndex:(NSUInteger)i { return _u[i]; }
- (void)getCharacters:(unichar *)buf range:(NSRange)r { if (r.length) memcpy(buf, _u + r.location, r.length * sizeof(unichar)); }
- (const char *)UTF8String {
    if (!_utf8) { _utf8 = (char *)raw_malloc(_len * 4 + 1); utf16_to_utf8(_u, _len, _utf8); }
    return _utf8;
}
- (BOOL)isEqual:(id)o {
    if (self == o) return YES;
    if (!o || ![(NSObject *)o isNSString__]) return NO;
    NSString *os = (NSString *)o;
    if ([os length] != _len) return NO;
    for (NSUInteger i = 0; i < _len; i++) if (_u[i] != [os characterAtIndex:i]) return NO;
    return YES;
}
@end
@implementation NSMutableString
+ (NSMutableString *)stringWithCapacity:(NSUInteger)cap {
    NSMutableString *s = [[NSMutableString alloc] init]; s->_cap = cap ? cap : 16;
    s->_u = (unichar *)raw_malloc(s->_cap * sizeof(unichar)); return s;
}
- (void)dealloc { if (_u) raw_free(_u); [super dealloc]; }
- (NSUInteger)length { return _len; }
- (unichar)characterAtIndex:(NSUInteger)i { return _u[i]; }
- (void)getCharacters:(unichar *)buf range:(NSRange)r { if (r.length) memcpy(buf, _u + r.location, r.length * sizeof(unichar)); }
- (void)appendCharacters:(const unichar *)c length:(NSUInteger)l {
    if (!l) return;
    if (_len + l > _cap) { NSUInteger nc = _cap ? _cap * 2 : 16; while (nc < _len + l) nc *= 2; _u = (unichar *)realloc(_u, nc * sizeof(unichar)); _cap = nc; }
    memcpy(_u + _len, c, l * sizeof(unichar)); _len += l;
}
- (void)appendString:(NSString *)s {
    NSUInteger n = [s length]; unichar *tmp = (unichar *)raw_malloc((n ? n : 1) * sizeof(unichar));
    [s getCharacters:tmp range:NSMakeRange(0, n)]; [self appendCharacters:tmp length:n]; raw_free(tmp);
}
- (const char *)UTF8String { char *b = (char *)raw_malloc(_len * 4 + 1); utf16_to_utf8(_u, _len, b); return b; }
@end
static void CFStringAppendCharacters(CFMutableStringRef s, const unichar *c, CFIndex l) { [s appendCharacters:c length:(NSUInteger)l]; }
@implementation NSNumber
+ (NSNumber *)numberWithBool:(BOOL)b {
    if (!g_true) { g_true = [[NSNumber alloc] init]; g_true->_kind = 3; g_true->_b = YES; kCFBooleanTrue = g_true; }
    if (!g_false) { g_false = [[NSNumber alloc] init]; g_false->_kind = 3; g_false->_b = NO; kCFBooleanFalse = g_false; }
    return b ? g_true : g_false;
}
- (BOOL)isNSNumber__ { return YES; }
- (BOOL)isKindOfClass:(Class)cls { return cls == [NSNumber class]; }
- (id)retain { return _kind == 3 ? self : [super retain]; }
- (oneway void)release { if (_kind != 3) [super release]; }
- (id)initWithLongLong:(long long)v { self = [super init]; _kind = 1; _ll = v; return self; }
- (id)initWithUnsignedLongLong:(unsigned long long)v { self = [super init]; _kind = 2; _ull = v; return self; }
- (id)initWithDouble:(double)v { self = [super init]; _kind = 5; _d = v; return self; }
- (long long)longLongValue { return _kind == 2 ? (long long)_ull : _ll; }
- (unsigned long long)unsignedLongLongValue { return _kind == 1 ? (unsigned long long)_ll : _ull; }
- (double)doubleValue { return _kind == 5 ? _d : (_kind == 2 ? (double)_ull : (double)_ll); }
- (BOOL)boolValue { return _b; }
- (NSString *)stringValue {
    char buf[64];
    if (_kind == 1) snprintf(buf, sizeof(buf), "%lld", _ll);
    else if (_kind == 5) snprintf(buf, sizeof(buf), "%.17g", _d);
    else snprintf(buf, sizeof(buf), "%llu", _ull);
    unichar *u = NULL; NSUInteger n = 0; utf8_to_utf16((const uint8_t *)buf, strlen(buf), &u, &n);
    return [[MockHeapString withUnichars:u length:n freeBuf:YES] autorelease];
}
@end
@implementation NSDecimalNumber
- (id)initWithMantissa:(unsigned long long)m exponent:(short)e isNegative:(BOOL)n {
    self = [super init]; _kind = 4; _m = m; _e = e; _neg = n; return self;
}
- (double)doubleValue {
    double v = (double)_m; int e = _e;
    while (e > 0) { v *= 10.0; e--; }
    while (e < 0) { v /= 10.0; e++; }
    return _neg ? -v : v;
}
- (NSString *)stringValue {
    char buf[64]; snprintf(buf, sizeof(buf), "%.17g", [self doubleValue]);
    unichar *u = NULL; NSUInteger n = 0; utf8_to_utf16((const uint8_t *)buf, strlen(buf), &u, &n);
    return [[MockHeapString withUnichars:u length:n freeBuf:YES] autorelease];
}
@end
@implementation NSArray
- (BOOL)isNSArray__ { g_is_array_calls++; return YES; }
- (BOOL)isKindOfClass:(Class)cls { return cls == [NSArray class]; }
+ (NSArray *)arrayWithObjects:(const id *)objs count:(NSUInteger)cnt {
    NSArray *a = [[NSArray alloc] init]; a->_count = cnt; a->_cap = cnt;
    a->_items = (id *)raw_calloc(cnt ? cnt : 1, sizeof(id));
    for (NSUInteger i = 0; i < cnt; i++) a->_items[i] = [objs[i] retain];
    return [a autorelease];
}
- (void)dealloc { for (NSUInteger i = 0; i < _count; i++) [_items[i] release]; raw_free(_items); [super dealloc]; }
- (NSUInteger)count { return _count; }
- (id)objectAtIndex:(NSUInteger)i { return _items[i]; }
- (NSUInteger)countByEnumeratingWithState:(NSFastEnumerationState *)st objects:(id *)buf count:(NSUInteger)len {
    (void)buf; (void)len; if (st->state) return 0; st->state = 1; st->itemsPtr = _items; st->mutationsPtr = &st->extra[0]; return _count;
}
@end
@implementation NSMutableArray
- (void)addObject:(id)o {
    if (_count >= _cap) { _cap = _cap ? _cap * 2 : 8; _items = (id *)realloc(_items, _cap * sizeof(id)); }
    _items[_count++] = [o retain];
}
@end
@implementation NSDictionary
- (BOOL)isNSDictionary__ { return YES; }
- (BOOL)isKindOfClass:(Class)cls { return cls == [NSDictionary class]; }
+ (NSDictionary *)dictionaryWithObjects:(const id *)vs forKeys:(const id *)ks count:(NSUInteger)cnt {
    NSDictionary *d = [[NSDictionary alloc] init]; d->_count = cnt; d->_cap = cnt;
    d->_keys = (id *)raw_calloc(cnt ? cnt : 1, sizeof(id)); d->_vals = (id *)raw_calloc(cnt ? cnt : 1, sizeof(id));
    for (NSUInteger i = 0; i < cnt; i++) { d->_keys[i] = [ks[i] retain]; d->_vals[i] = [vs[i] retain]; }
    return [d autorelease];
}
- (void)dealloc { for (NSUInteger i = 0; i < _count; i++) { [_keys[i] release]; [_vals[i] release]; } raw_free(_keys); raw_free(_vals); [super dealloc]; }
- (NSUInteger)count { return _count; }
- (id)objectForKey:(id)k { for (NSUInteger i = 0; i < _count; i++) if ([_keys[i] isEqual:k]) return _vals[i]; return nil; }
- (NSUInteger)countByEnumeratingWithState:(NSFastEnumerationState *)st objects:(id *)buf count:(NSUInteger)len {
    (void)buf; (void)len; if (st->state) return 0; st->state = 1; st->itemsPtr = _keys; st->mutationsPtr = &st->extra[0]; return _count;
}
@end
@implementation NSMutableDictionary
- (void)setObject:(id)v forKey:(id)k {
    for (NSUInteger i = 0; i < _count; i++) if ([_keys[i] isEqual:k]) { [v retain]; [_vals[i] release]; _vals[i] = v; return; }
    if (_count >= _cap) { _cap = _cap ? _cap * 2 : 8; _keys = (id *)realloc(_keys, _cap * sizeof(id)); _vals = (id *)realloc(_vals, _cap * sizeof(id)); }
    _keys[_count] = [k retain]; _vals[_count] = [v retain]; _count++;
}
@end
@implementation NSStream
- (NSInteger)streamStatus { return _status; }
- (NSError *)streamError { return _err; }
- (void)open { _status = NSStreamStatusOpen; }
@end
@implementation NSInputStream
- (id)initWithData:(NSData *)d { self = [super init]; _data = [d retain]; return self; }
- (void)dealloc { [_data release]; [super dealloc]; }
- (BOOL)hasBytesAvailable { return g_in_stream_fail || _pos < [_data length]; }
- (BOOL)getBuffer:(uint8_t **)buf length:(NSUInteger *)len { (void)buf; (void)len; return NO; }
- (NSInteger)read:(uint8_t *)buf maxLength:(NSUInteger)max {
    if (g_in_stream_fail) { _status = NSStreamStatusError; _err = [[NSError errorWithDomain:NSCocoaErrorDomain code:1 userInfo:nil] retain]; return -1; }
    NSUInteger rem = [_data length] - _pos; NSUInteger n = rem < max ? rem : max;
    if (n) { memcpy(buf, (const uint8_t *)[_data bytes] + _pos, n); _pos += n; }
    return (NSInteger)n;
}
@end
@implementation NSOutputStream
- (id)initToMemory { self = [super init]; _out = [[NSMutableData alloc] init]; return self; }
- (void)dealloc { [_out release]; [super dealloc]; }
- (BOOL)hasSpaceAvailable { return YES; }
- (NSInteger)write:(const uint8_t *)buf maxLength:(NSUInteger)max {
    g_out_stream_writes++;
    if ((long)max > g_max_stream_write_len) g_max_stream_write_len = (long)max;
    if (g_stream_write_fail) { _status = NSStreamStatusError; _err = [[NSError errorWithDomain:NSCocoaErrorDomain code:2 userInfo:nil] retain]; return -1; }
    NSUInteger n = (g_partial_write_cap > 0 && max > (NSUInteger)g_partial_write_cap) ? (NSUInteger)g_partial_write_cap : max;
    [_out appendBytes:buf length:n]; return (NSInteger)n;
}
- (id)propertyForKey:(id)k { (void)k; return _out; }
@end
