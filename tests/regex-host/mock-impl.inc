/* SPDX-License-Identifier: GPL-3.0-or-later */
/* Host mock implementations for testing real NSRegularExpression.m. */
#import "mock.h"

void *_NSConcreteStackBlock[32];
void *_NSConcreteGlobalBlock[32];
void _Block_object_assign(void *dst, const void *src, const int flags) {
    (void)dst; (void)src; (void)flags;
}
void _Block_object_dispose(const void *obj, const int flags) {
    (void)obj; (void)flags;
}

@implementation NSObject
+ (id)alloc { NSObject *o = class_createInstance(self, 0); o->_rc = 1; return o; }
+ (Class)class { return self; }
- (id)init { return self; }
- (id)retain { _rc++; return self; }
- (oneway void)release { if (--_rc == 0) [self dealloc]; }
- (id)autorelease { return self; }
- (void)dealloc { object_dispose(self); }
- (id)copy { return [(id)self copyWithZone:NULL]; }
- (id)mutableCopy { return self; }
- (void)doesNotRecognizeSelector:(SEL)cmd { (void)cmd; g_dead_msgs++; }
- (NSString *)description { return (NSString *)@"<obj>"; }
@end

static NSString *mk_nsstr_u16(Class cls, const unichar *buf, NSUInteger len) {
    NSString *s = [cls alloc];
    s->_len = len; s->_cap = len + 1;
    s->_chars = calloc(len + 1, sizeof(unichar));
    if (len && buf) memcpy(s->_chars, buf, len * sizeof(unichar));
    return s;
}
static NSString *mk_nsstr_utf8(Class cls, const char *u8, NSUInteger n) {
    unichar *b = calloc(n + 1, sizeof(unichar));
    for (NSUInteger i = 0; i < n; i++) b[i] = (unsigned char)u8[i];
    NSString *s = mk_nsstr_u16(cls, b, n);
    free(b);
    return s;
}

@implementation NSString
+ (id)stringWithCharacters:(const unichar *)chars length:(NSUInteger)len {
    return mk_nsstr_u16([NSString class], chars, len);
}
+ (id)stringWithFormat:(NSString *)fmt, ... { (void)fmt; return (NSString *)@"<fmt>"; }
+ (id)stringWithUTF8String:(const char *)s { return mk_nsstr_utf8([NSString class], s, strlen(s)); }
- (id)copy {
    NSString *c = mk_nsstr_u16([NSString class], _chars, _len);
    if (_isPat) { c->_isPat = 1; g_pattern_live++; }
    return c;
}
- (id)mutableCopy { return mk_nsstr_u16([NSMutableString class], _chars, _len); }
- (void)dealloc {
    if (_isPat) g_pattern_live--;
    free(_chars); [super dealloc];
}
- (NSUInteger)length { return _len; }
- (unichar)characterAtIndex:(NSUInteger)idx {
    if (idx >= _len) [NSException raise:NSRangeException format:@"oob"];
    return _chars[idx];
}
- (void)getCharacters:(unichar *)buf range:(NSRange)r {
    if (r.location > _len || r.length > _len - r.location) [NSException raise:NSRangeException format:@"oob"];
    if (r.length) memcpy(buf, _chars + r.location, r.length * sizeof(unichar));
}
- (NSString *)substringWithRange:(NSRange)r {
    if (r.location > _len || r.length > _len - r.location) [NSException raise:NSRangeException format:@"oob"];
    return mk_nsstr_u16([NSString class], _chars + r.location, r.length);
}
- (BOOL)isEqualToString:(NSString *)o {
    if (!o || _len != [o length]) return NO;
    for (NSUInteger i = 0; i < _len; i++) if (_chars[i] != [o characterAtIndex:i]) return NO;
    return YES;
}
- (BOOL)isEqual:(id)o { return [self isEqualToString:o]; }
- (const char *)UTF8String {
    char *b = calloc(_len + 1, 1);
    for (NSUInteger i = 0; i < _len; i++) b[i] = (char)_chars[i];
    return b;
}
- (NSUInteger)lengthOfBytesUsingEncoding:(NSUInteger)enc { (void)enc; return _len; }
- (NSRange)rangeOfCharacterFromSet:(id)set { return [self rangeOfCharacterFromSet:set options:0 range:NSMakeRange(0, _len)]; }
- (NSRange)rangeOfCharacterFromSet:(id)set options:(NSUInteger)opt range:(NSRange)r {
    (void)opt;
    if (r.location > _len || r.length > _len - r.location) [NSException raise:NSRangeException format:@"oob"];
    NSString *cs = ((NSCharacterSet *)set)->_chars;
    NSUInteger csl = [cs length];
    for (NSUInteger i = r.location; i < r.location + r.length; i++)
        for (NSUInteger j = 0; j < csl; j++)
            if (_chars[i] == [cs characterAtIndex:j]) return NSMakeRange(i, 1);
    return NSMakeRange(NSNotFound, 0);
}
@end

@implementation MockConstString
- (id)retain { return self; } - (oneway void)release {} - (id)autorelease { return self; }
- (id)copy {
    return mk_nsstr_utf8([NSString class], c_string, c_len);
}
- (id)mutableCopy { return mk_nsstr_utf8([NSMutableString class], c_string, c_len); }
- (NSUInteger)length { return c_len; }
- (unichar)characterAtIndex:(NSUInteger)idx {
    if (idx >= c_len) [NSException raise:NSRangeException format:@"oob"];
    return (unsigned char)c_string[idx];
}
- (void)getCharacters:(unichar *)buf range:(NSRange)r {
    if (r.location > c_len || r.length > c_len - r.location) [NSException raise:NSRangeException format:@"oob"];
    for (NSUInteger i = 0; i < r.length; i++) buf[i] = (unsigned char)c_string[r.location + i];
}
- (NSString *)substringWithRange:(NSRange)r {
    if (r.location > c_len || r.length > c_len - r.location) [NSException raise:NSRangeException format:@"oob"];
    return mk_nsstr_utf8([NSString class], c_string + r.location, r.length);
}
- (BOOL)isEqualToString:(NSString *)o {
    if (!o || c_len != [o length]) return NO;
    for (NSUInteger i = 0; i < c_len; i++) if ((unsigned char)c_string[i] != [o characterAtIndex:i]) return NO;
    return YES;
}
- (BOOL)isEqual:(id)o { return [self isEqualToString:o]; }
- (const char *)UTF8String { return c_string; }
- (NSUInteger)lengthOfBytesUsingEncoding:(NSUInteger)enc { (void)enc; return c_len; }
@end

@implementation NSMutableString
+ (id)string { return mk_nsstr_u16([NSMutableString class], NULL, 0); }
+ (id)stringWithCapacity:(NSUInteger)cap { (void)cap; return mk_nsstr_u16([NSMutableString class], NULL, 0); }
+ (id)stringWithString:(NSString *)s { return [s mutableCopy]; }
- (void)replaceCharactersInRange:(NSRange)r withString:(NSString *)s {
    if (r.location > _len || r.length > _len - r.location) [NSException raise:NSRangeException format:@"oob"];
    NSUInteger sl = [s length];
    NSUInteger nl = _len - r.length + sl;
    unichar *nb = calloc(nl + 1, sizeof(unichar));
    if (r.location) memcpy(nb, _chars, r.location * sizeof(unichar));
    for (NSUInteger i = 0; i < sl; i++) nb[r.location + i] = [s characterAtIndex:i];
    NSUInteger tail = _len - (r.location + r.length);
    if (tail) memcpy(nb + r.location + sl, _chars + r.location + r.length, tail * sizeof(unichar));
    free(_chars); _chars = nb; _len = nl; _cap = nl + 1;
}
- (void)appendString:(NSString *)s { [self replaceCharactersInRange:NSMakeRange(_len, 0) withString:s]; }
- (void)insertString:(NSString *)s atIndex:(NSUInteger)idx { [self replaceCharactersInRange:NSMakeRange(idx, 0) withString:s]; }
- (void)setString:(NSString *)s { [self replaceCharactersInRange:NSMakeRange(0, _len) withString:s]; }
@end

@implementation NSCharacterSet
+ (id)characterSetWithCharactersInString:(NSString *)s {
    NSCharacterSet *cs = [NSCharacterSet alloc]; cs->_chars = [s retain]; return cs;
}
@end
@implementation NSArray
+ (id)array { return [NSMutableArray alloc]; }
- (NSUInteger)count { return _count; }
- (id)objectAtIndex:(NSUInteger)i { return _items[i]; }
- (NSUInteger)countByEnumeratingWithState:(NSFastEnumerationState *)st objects:(id *)buf count:(NSUInteger)len {
    (void)buf; (void)len;
    if (st->state != 0) return 0;
    st->state = 1;
    st->itemsPtr = _items;
    st->mutationsPtr = (unsigned long *)self;
    return _count;
}
- (void)dealloc { free(_items); [super dealloc]; }
@end
@implementation NSMutableArray
- (void)addObject:(id)obj {
    if (_count == _cap) { _cap = _cap ? _cap * 2 : 8; _items = realloc(_items, _cap * sizeof(id)); }
    _items[_count++] = [obj retain];
}
@end
@implementation NSDictionary
+ (id)dictionaryWithObjects:(const id *)objs forKeys:(const id *)keys count:(NSUInteger)c {
    (void)objs; (void)keys; (void)c; return [NSDictionary alloc];
}
@end
@implementation NSNumber
+ (id)numberWithInt:(int)v { NSNumber *n = [NSNumber alloc]; n->_i = v; return n; }
@end
@implementation NSError
+ (id)errorWithDomain:(NSString *)d code:(NSInteger)c userInfo:(id)u {
    (void)u; NSError *e = [NSError alloc]; e->_domain = d; e->_code = c; return e;
}
+ (id)_outOfMemoryError { return [self errorWithDomain:(NSString *)@"OOM" code:1 userInfo:nil]; }
@end
@implementation NSCoder
- (BOOL)allowsKeyedCoding { return NO; }
- (id)decodeObjectOfClass:(Class)c forKey:(NSString *)k { (void)c; (void)k; return nil; }
- (int64_t)decodeInt64ForKey:(NSString *)k { (void)k; return 0; }
- (void)encodeObject:(id)o forKey:(NSString *)k { (void)o; (void)k; }
- (void)encodeInt64:(int64_t)i forKey:(NSString *)k { (void)i; (void)k; }
@end
@implementation NSException
+ (void)raise:(NSString *)name format:(NSString *)fmt, ... {
    (void)fmt; NSException *e = [NSException alloc]; e->_name = name; @throw e;
}
- (NSString *)name { return _name; }
@end
@implementation NSTextCheckingResult
+ (id)regularExpressionCheckingResultWithRanges:(NSRange *)r count:(NSUInteger)c regularExpression:(id)re {
    (void)re;
    NSTextCheckingResult *res = [NSTextCheckingResult alloc];
    res->_count = c; res->_ranges = calloc(c, sizeof(NSRange));
    if (c) memcpy(res->_ranges, r, c * sizeof(NSRange));
    return res;
}
- (NSRange)range { return _count ? _ranges[0] : NSMakeRange(NSNotFound, 0); }
- (NSUInteger)numberOfRanges { return _count; }
- (NSRange)rangeAtIndex:(NSUInteger)i { return i < _count ? _ranges[i] : NSMakeRange(NSNotFound, 0); }
- (void)dealloc { free(_ranges); [super dealloc]; }
@end
