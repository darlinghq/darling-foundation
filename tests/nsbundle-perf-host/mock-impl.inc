/* SPDX-License-Identifier: GPL-3.0-or-later */
/* Mock Foundation/CoreFoundation implementations for host-testing src/NSBundle.m. */

static NSUInteger mock_hash_cstr(const char *s) {
    NSUInteger h = 5381;
    for (; s && *s; s++) h = ((h << 5) + h) + (unsigned char)*s;
    return h;
}

static NSString *mock_str(const char *s) {
    return s ? [NSString stringWithUTF8String:s] : nil;
}

@implementation NSObject
+ (id)alloc { return [self allocWithZone:NULL]; }
+ (id)allocWithZone:(NSZone *)z {
    (void)z; NSObject *o = (NSObject *)class_createInstance(self, 0);
    o->_rc = 1; return o;
}
+ (Class)class { return self; }
- (id)init { return self; }
- (id)retain { _rc++; return self; }
- (oneway void)release { if (--_rc <= 0) [self dealloc]; }
- (id)autorelease {
    _autoreleaseCount++;
    if (_isCFError) g_cferror_autoreleased++;
    return self;
}
- (void)dealloc {
    if (_isCFURL) g_cfurl_live--;
    if (_isCFError) g_cferror_live--;
    object_dispose(self);
}
- (BOOL)isEqual:(id)other { return self == other; }
- (NSUInteger)hash { return (NSUInteger)(uintptr_t)self; }
- (id)self { return self; }
- (id)copy { return [self retain]; }
- (id)description { return mock_str("obj"); }
@end

@implementation NSObject (MockUnrec)
- (void)doesNotRecognizeSelector:(SEL)cmd { (void)cmd; g_dead_messages++; }
@end

@implementation NSException
+ (void)raise:(NSString *)name format:(NSString *)format, ... {
    NSException *e = [[NSException alloc] init];
    e->_name = name;
    @throw e;
}
- (NSString *)name { return _name; }
@end

@implementation NSString
+ (NSString *)stringWithUTF8String:(const char *)s {
    if (!s) return nil;
    NSString *o = [[NSString alloc] init];
    size_t n = strlen(s);
    o->_utf8 = (char *)malloc(n + 1);
    memcpy(o->_utf8, s, n + 1);
    return [o autorelease];
}
- (void)dealloc { free(_utf8); [super dealloc]; }
- (const char *)UTF8String { return _utf8 ? _utf8 : ""; }
- (const char *)fileSystemRepresentation { return _utf8 ? _utf8 : ""; }
- (NSUInteger)length { return _utf8 ? strlen(_utf8) : 0; }
- (NSUInteger)hash { return mock_hash_cstr(_utf8); }
- (BOOL)isEqual:(id)other {
    if (self == other) return YES;
    if (!other) return NO;
    return strcmp([self UTF8String], [(NSString *)other UTF8String]) == 0;
}
- (BOOL)isEqualToString:(NSString *)other { return [self isEqual:other]; }
- (NSComparisonResult)compare:(NSString *)other {
    return (NSComparisonResult)strcmp([self UTF8String], other ? [other UTF8String] : "");
}
- (NSComparisonResult)caseInsensitiveCompare:(NSString *)other { return [self compare:other]; }
- (NSString *)stringByAppendingPathComponent:(NSString *)comp { (void)comp; return mock_str([self UTF8String]); }
- (NSString *)stringByResolvingSymlinksInPath {
    g_symlink_resolves++;
    return self;
}
- (NSString *)stringByDeletingLastPathComponent {
    const char *s = [self UTF8String];
    size_t n = strlen(s);
    while (n > 1 && s[n - 1] == '/') n--;
    const char *slash = NULL;
    for (size_t i = 0; i < n; i++) if (s[i] == '/') slash = s + i;
    if (!slash) return mock_str("");
    if (slash == s) return mock_str("/");
    size_t len = (size_t)(slash - s);
    char *buf = (char *)malloc(len + 1);
    memcpy(buf, s, len); buf[len] = '\0';
    NSString *r = mock_str(buf); free(buf); return r;
}
- (NSString *)lastPathComponent {
    const char *s = [self UTF8String];
    size_t n = strlen(s);
    while (n > 1 && s[n - 1] == '/') n--;
    const char *slash = NULL;
    for (size_t i = 0; i < n; i++) if (s[i] == '/') slash = s + i;
    if (!slash) return mock_str(s);
    size_t start = (size_t)(slash - s) + 1;
    size_t len = n - start;
    char *buf = (char *)malloc(len + 1);
    memcpy(buf, s + start, len); buf[len] = '\0';
    NSString *r = mock_str(buf); free(buf); return r;
}
- (NSString *)pathExtension {
    NSString *last = [self lastPathComponent];
    const char *s = [last UTF8String];
    const char *dot = strrchr(s, '.');
    return dot ? mock_str(dot + 1) : mock_str("");
}
- (NSString *)stringByAppendingFormat:(NSString *)fmt, ... { (void)fmt; return self; }
@end

@implementation MockConstString
- (id)retain { return self; }
- (oneway void)release {}
- (id)autorelease { return self; }
- (const char *)UTF8String { return c_string ? c_string : ""; }
- (const char *)fileSystemRepresentation { return c_string ? c_string : ""; }
- (NSUInteger)length { return c_len; }
- (NSUInteger)hash { return mock_hash_cstr(c_string); }
- (BOOL)isEqual:(id)other {
    if (self == other) return YES;
    if (!other) return NO;
    return strcmp([self UTF8String], [(NSString *)other UTF8String]) == 0;
}
- (BOOL)isEqualToString:(NSString *)other { return [self isEqual:other]; }
- (NSComparisonResult)compare:(NSString *)other {
    return (NSComparisonResult)strcmp([self UTF8String], other ? [other UTF8String] : "");
}
- (NSComparisonResult)caseInsensitiveCompare:(NSString *)other { return [self compare:other]; }
- (NSString *)stringByAppendingPathComponent:(NSString *)comp { (void)comp; return mock_str([self UTF8String]); }
- (NSString *)stringByResolvingSymlinksInPath { return [mock_str([self UTF8String]) stringByResolvingSymlinksInPath]; }
- (NSString *)stringByDeletingLastPathComponent { return [mock_str([self UTF8String]) stringByDeletingLastPathComponent]; }
- (NSString *)lastPathComponent { return [mock_str([self UTF8String]) lastPathComponent]; }
- (NSString *)pathExtension { return [mock_str([self UTF8String]) pathExtension]; }
@end

@implementation NSURL
- (id)initFileURLWithPath:(NSString *)path isDirectory:(BOOL)isDir {
    (void)isDir; self = [super init];
    if (self) _path = [path retain];
    return self;
}
- (void)dealloc { [_path release]; [super dealloc]; }
- (BOOL)isFileURL { return !_nonFile; }
- (NSString *)path { return _path; }
- (NSURL *)URLByDeletingLastPathComponent { return [[[NSURL alloc] initFileURLWithPath:[_path stringByDeletingLastPathComponent] isDirectory:YES] autorelease]; }
- (NSURL *)URLByAppendingPathComponent:(NSString *)c isDirectory:(BOOL)isDir { (void)c; (void)isDir; return self; }
@end

@implementation NSArray
- (void)dealloc { for (NSUInteger i = 0; i < _count; i++) [_items[i] release]; free(_items); [super dealloc]; }
- (NSUInteger)count { return _count; }
- (id)objectAtIndex:(NSUInteger)i { return _items[i]; }
- (NSUInteger)countByEnumeratingWithState:(NSFastEnumerationState *)state objects:(id __unsafe_unretained [])buf count:(NSUInteger)len {
    (void)buf; (void)len;
    if (state->state >= _count) return 0;
    state->extra[0] = _count; state->state = _count; state->itemsPtr = _items; state->mutationsPtr = &state->extra[0];
    return _count;
}
@end

@implementation NSMutableArray
+ (NSMutableArray *)array { return [NSMutableArray arrayWithCapacity:0]; }
+ (NSMutableArray *)arrayWithCapacity:(NSUInteger)cap {
    NSMutableArray *a = [[NSMutableArray alloc] init];
    a->_cap = cap ? cap : 4;
    a->_items = (id *)calloc(a->_cap, sizeof(id));
    return [a autorelease];
}
- (void)addObject:(id)o {
    if (!o) return;
    if (_count >= _cap) { _cap = _cap ? _cap * 2 : 4; _items = (id *)realloc(_items, _cap * sizeof(id)); }
    _items[_count++] = [o retain];
}
@end

@implementation NSDictionary
+ (NSDictionary *)dictionaryWithObject:(id)v forKey:(id)k {
    NSMutableDictionary *d = [[NSMutableDictionary new] autorelease];
    [d setObject:v forKey:k]; return d;
}
- (void)dealloc {
    for (NSUInteger i = 0; i < _count; i++) { [_keys[i] release]; [_vals[i] release]; }
    free(_keys); free(_vals); [super dealloc];
}
- (NSUInteger)count { return _count; }
- (id)objectForKey:(id)k {
    if (!k) return nil;
    for (NSUInteger i = 0; i < _count; i++) {
        if (_keys[i] == k || [_keys[i] isEqual:k]) return _vals[i];
    }
    return nil;
}
- (NSArray *)allKeys {
    NSMutableArray *a = [NSMutableArray arrayWithCapacity:_count];
    for (NSUInteger i = 0; i < _count; i++) [a addObject:_keys[i]];
    return a;
}
- (NSArray *)allValues {
    NSMutableArray *a = [NSMutableArray arrayWithCapacity:_count];
    for (NSUInteger i = 0; i < _count; i++) [a addObject:_vals[i]];
    return a;
}
@end

@implementation NSMutableDictionary
+ (id)new { return [[NSMutableDictionary alloc] init]; }
- (void)setObject:(id)v forKey:(id)k {
    if (!k || !v) return;
    for (NSUInteger i = 0; i < _count; i++) {
        if (_keys[i] == k || [_keys[i] isEqual:k]) { [v retain]; [_vals[i] release]; _vals[i] = v; return; }
    }
    if (_count >= _cap) {
        _cap = _cap ? _cap * 2 : 8;
        _keys = (id *)realloc(_keys, _cap * sizeof(id));
        _vals = (id *)realloc(_vals, _cap * sizeof(id));
    }
    _keys[_count] = [k retain]; _vals[_count] = [v retain]; _count++;
}
- (void)setObject:(id)v forKeyedSubscript:(id)k { [self setObject:v forKey:k]; }
- (void)removeObjectForKey:(id)k {
    if (!k) return;
    for (NSUInteger i = 0; i < _count; i++) {
        if (_keys[i] == k || [_keys[i] isEqual:k]) {
            [_keys[i] release]; [_vals[i] release];
            _count--; _keys[i] = _keys[_count]; _vals[i] = _vals[_count]; return;
        }
    }
}
@end

@implementation NSError
@end

@implementation NSFileManager
+ (NSFileManager *)defaultManager { static NSFileManager *m; if (!m) m = [[NSFileManager alloc] init]; return m; }
- (NSString *)stringWithFileSystemRepresentation:(const char *)s length:(NSUInteger)len { (void)len; return mock_str(s); }
- (NSArray *)contentsOfDirectoryAtPath:(NSString *)p error:(NSError **)e { (void)p; (void)e; return nil; }
@end

@implementation NSNotificationCenter
+ (NSNotificationCenter *)defaultCenter { static NSNotificationCenter *c; if (!c) c = [[NSNotificationCenter alloc] init]; return c; }
- (void)postNotificationName:(NSString *)name object:(id)obj userInfo:(NSDictionary *)info {
    (void)name; (void)obj;
    g_notifs_posted++;
    NSArray *classes = [info objectForKey:@"NSLoadedClasses"];
    g_last_loaded_classes = classes ? (long)[classes count] : -1;
}
@end

static NSURL *make_cfurl(NSString *p) {
    if (!p) return NULL;
    NSURL *u = [[NSURL alloc] initFileURLWithPath:p isDirectory:YES];
    u->_isCFURL = 1;
    g_cfurl_live++;
    return u;
}

@implementation MockCFBundleObj
- (void)dealloc { [_path release]; [_execPath release]; [_id release]; [_principalName release]; [_devRegion release]; [super dealloc]; }
@end

static MockCFBundleObj *g_main_cfbundle = NULL;
static inline CFBundleRef CFBundleGetMainBundle(void) {
    if (!g_main_cfbundle) {
        g_main_cfbundle = [[MockCFBundleObj alloc] init];
        g_main_cfbundle->_path = [mock_str("/App/Main.app") retain];
        g_main_cfbundle->_execPath = [mock_str("/App/Main.app/Contents/MacOS/Main") retain];
        g_main_cfbundle->_id = [mock_str("com.test.main") retain];
        g_main_cfbundle->_loaded = 1;
        g_main_cfbundle->_pkgType = 'APPL';
    }
    return g_main_cfbundle;
}
static inline CFBundleRef CFBundleCreate(void *alloc, CFURLRef url) {
    (void)alloc;
    g_cfbundle_creates++;
    if (g_return_null_bundle || !url) return NULL;
    MockCFBundleObj *b = [[MockCFBundleObj alloc] init];
    NSString *p = g_mock_canonical_path ? mock_str(g_mock_canonical_path) : [(NSURL *)url path];
    b->_path = [p retain];
    b->_execPath = g_mock_exec_path ? [mock_str(g_mock_exec_path) retain] : nil;
    b->_id = g_mock_bundle_id ? [mock_str(g_mock_bundle_id) retain] : nil;
    b->_failLoad = (int)g_fail_load;
    b->_failPreflight = (int)g_fail_preflight;
    b->_nullURLs = (int)g_return_null_urls;
    b->_pkgType = g_package_type;
    b->_principalName = g_mock_principal_name ? [mock_str(g_mock_principal_name) retain] : nil;
    return b;
}
static inline CFBundleRef CFBundleGetBundleWithIdentifier(CFStringRef ident) { (void)ident; return NULL; }
static inline CFURLRef CFBundleCopyBundleURL(CFBundleRef b) { return (!b || b->_nullURLs) ? NULL : make_cfurl(b->_path); }
static inline CFURLRef CFBundleCopyExecutableURL(CFBundleRef b) { return (!b || b->_nullURLs) ? NULL : make_cfurl(b->_execPath); }
static inline CFURLRef CFBundleCopyAuxiliaryExecutableURL(CFBundleRef b, CFStringRef n) { (void)n; return CFBundleCopyExecutableURL(b); }
static inline CFURLRef CFBundleCopyPrivateFrameworksURL(CFBundleRef b) { return CFBundleCopyExecutableURL(b); }
static inline CFURLRef CFBundleCopySharedFrameworksURL(CFBundleRef b) { return CFBundleCopyExecutableURL(b); }
static inline CFURLRef CFBundleCopySharedSupportURL(CFBundleRef b) { return CFBundleCopyExecutableURL(b); }
static inline CFURLRef CFBundleCopyBuiltInPlugInsURL(CFBundleRef b) { return CFBundleCopyExecutableURL(b); }
static inline CFURLRef CFBundleCopyResourcesDirectoryURL(CFBundleRef b) { return CFBundleCopyBundleURL(b); }
static inline CFURLRef CFBundleCopyResourceURL(CFBundleRef b, CFStringRef n, CFStringRef e, CFStringRef s) { (void)b;(void)n;(void)e;(void)s; return NULL; }
static inline CFURLRef CFBundleCopyResourceURLForLocalization(CFBundleRef b, CFStringRef n, CFStringRef e, CFStringRef s, CFStringRef l) { (void)b;(void)n;(void)e;(void)s;(void)l; return NULL; }
static inline CFArrayRef CFBundleCopyResourceURLsOfTypeForLocalization(CFBundleRef b, CFStringRef e, CFStringRef s, CFStringRef l) { (void)b;(void)e;(void)s;(void)l; return NULL; }
static inline CFDictionaryRef CFBundleGetInfoDictionary(CFBundleRef b) {
    if (!b) return NULL;
    NSMutableDictionary *d = [[NSMutableDictionary new] autorelease];
    if (b->_id) [d setObject:b->_id forKey:@"CFBundleIdentifier"];
    if (b->_principalName) [d setObject:b->_principalName forKey:@"NSPrincipalClass"];
    return d;
}
static inline CFDictionaryRef CFBundleGetLocalInfoDictionary(CFBundleRef b) { return CFBundleGetInfoDictionary(b); }
static inline CFStringRef CFBundleCopyLocalizedString(CFBundleRef b, CFStringRef k, CFStringRef v, CFStringRef t) { (void)b;(void)v;(void)t; return k; }
static inline CFDictionaryRef CFBundleCopyLocalizedStringTableForLocalization(CFBundleRef b, CFStringRef t, CFStringRef l) { (void)b;(void)t;(void)l; return NULL; }
static inline CFTypeRef CFBundleGetValueForInfoDictionaryKey(CFBundleRef b, CFStringRef k) { return [((NSDictionary *)CFBundleGetInfoDictionary(b)) objectForKey:(id)k]; }
static inline Boolean CFBundlePreflightExecutable(CFBundleRef b, CFErrorRef *err) {
    if (b && !b->_failPreflight) return true;
    if (err) { NSError *e = [[NSError alloc] init]; e->_isCFError = 1; g_cferror_live++; *err = (CFErrorRef)e; }
    return false;
}
static inline Boolean CFBundleIsExecutableLoaded(CFBundleRef b) { return b && b->_loaded; }
static inline Boolean CFBundleLoadExecutableAndReturnError(CFBundleRef b, CFErrorRef *err) {
    if (b && !b->_failLoad) { b->_loaded = 1; return true; }
    if (err) { NSError *e = [[NSError alloc] init]; e->_isCFError = 1; g_cferror_live++; *err = (CFErrorRef)e; }
    return false;
}
static inline void CFBundleGetPackageInfo(CFBundleRef b, UInt32 *type, UInt32 *creator) {
    if (type) *type = b ? b->_pkgType : 0;
    if (creator) *creator = 0;
}
static inline CFArrayRef CFBundleCopyBundleLocalizations(CFBundleRef b) { (void)b; return NULL; }
static inline CFArrayRef CFBundleCopyPreferredLocalizationsFromArray(CFArrayRef a) { (void)a; return NULL; }
static inline CFStringRef CFBundleGetDevelopmentRegion(CFBundleRef b) {
    (void)b;
    if (!g_mock_dev_region) return NULL;
    if (!g_dev_region_obj) {
        NSString *s = [[NSString alloc] init];
        s->_utf8 = strdup(g_mock_dev_region);
        s->_isDevRegion = 1;
        g_dev_region_obj = s;
        g_dev_region_rc_start = s->_rc;
    }
    return (CFStringRef)g_dev_region_obj;
}
static inline CFArrayRef CFBundleCopyExecutableArchitectures(CFBundleRef b) { (void)b; return NULL; }
static inline CFMutableDictionaryRef CFDictionaryCreateMutable(void *alloc, long cap, const void *kcb, const void *vcb) {
    (void)alloc; (void)cap; (void)kcb; (void)vcb;
    return (CFMutableDictionaryRef)[[NSMutableDictionary alloc] init];
}
static inline const void *CFDictionaryGetValue(CFDictionaryRef d, const void *k) { return [(NSDictionary *)d objectForKey:(id)k]; }
static inline void CFDictionarySetValue(CFMutableDictionaryRef d, const void *k, const void *v) { [(NSMutableDictionary *)d setObject:(id)v forKey:(id)k]; }
static inline const char *class_getImageName(Class cls) { return cls ? g_custom_image : NULL; }
static inline const char **objc_copyImageNames(unsigned int *count) { *count = 0; return NULL; }
static inline const char **objc_copyClassNamesForImage(const char *image, unsigned int *count) {
    (void)image;
    if (g_return_null_class_names) { *count = 0; return NULL; }
    *count = (unsigned int)g_class_names_count;
    const char **arr = (const char **)malloc(sizeof(char *) * (*count + 1));
    for (unsigned int i = 0; i < *count; i++) arr[i] = g_mock_first_class_name ? g_mock_first_class_name : "TestCls";
    return arr;
}
static inline void *dlopen(const char *path, int mode) {
    (void)mode; g_last_dlopen_path = path; return g_dlopen_returns_handle ? (void *)1 : NULL;
}
static inline int dlclose(void *h) { (void)h; return 0; }
static inline Class NSClassFromString(NSString *name) { return name ? objc_lookUpClass([name UTF8String]) : Nil; }
