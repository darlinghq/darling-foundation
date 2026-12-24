// SPDX-License-Identifier: GPL-3.0-or-later
struct __CFURL {
    Class isa;
    int rc;
    NSString *str;
    CFURLRef base;
    int isFile;
    int isRef;
    void *reserved;
};

static int g_cfurl_create_calls = 0;
static int g_cfurl_empty_creates = 0;
static int g_cfurl_live = 0;
static int g_compose_calls = 0;
static int g_fail_copy_fs_path = 0;
static int g_fail_copy_abs_url = 0;
static int g_fail_get_string = 0;
static int g_fail_fs_rep = 0;

static struct __CFURL *g_cfurl_reg[128];
static int g_cfurl_reg_count = 0;

static void reg_cfurl(struct __CFURL *u) {
    if (g_cfurl_reg_count >= 128) mock_die("cfurl reg overflow");
    g_cfurl_reg[g_cfurl_reg_count++] = u;
}
static int is_cfurl(const void *p) {
    for (int i = 0; i < g_cfurl_reg_count; i++) {
        if (g_cfurl_reg[i] == p) return 1;
    }
    return 0;
}
static int unreg_cfurl(const void *p) {
    for (int i = 0; i < g_cfurl_reg_count; i++) {
        if (g_cfurl_reg[i] == p) { g_cfurl_reg[i] = g_cfurl_reg[--g_cfurl_reg_count]; return 1; }
    }
    return 0;
}

static void reset_counters(void) {
    g_cfurl_create_calls = 0;
    g_cfurl_empty_creates = 0;
    g_compose_calls = 0;
    g_subclass_deallocs = 0;
}

static CFURLRef make_cfurl(NSString *s, CFURLRef base, int isFile) {
    struct __CFURL *u = (struct __CFURL *)calloc(1, sizeof(*u));
    u->isa = [NSURL class];
    u->rc = 1;
    u->str = [s copy];
    u->base = base ? (CFURLRef)CFRetain(base) : NULL;
    u->isFile = isFile;
    g_cfurl_create_calls++;
    g_cfurl_live++;
    reg_cfurl(u);
    return u;
}

CFAllocatorRef CFGetAllocator(CFTypeRef cf) { (void)cf; return kCFAllocatorDefault; }
CFTypeID CFURLGetTypeID(void) { return 42; }

CFTypeRef CFRetain(CFTypeRef cf) {
    if (!cf) mock_die("CFRetain(NULL)");
    if (is_cfurl(cf)) { ((struct __CFURL *)cf)->rc++; return cf; }
    return [(id)cf retain];
}

void CFRelease(CFTypeRef cf) {
    if (!cf) mock_die("CFRelease(NULL)");
    if (is_cfurl(cf)) {
        struct __CFURL *u = (struct __CFURL *)cf;
        if (--u->rc <= 0) {
            unreg_cfurl(u);
            g_cfurl_live--;
            [u->str release];
            if (u->base) CFRelease(u->base);
            free(u);
        }
        return;
    }
    [(id)cf release];
}

Boolean CFEqual(CFTypeRef a, CFTypeRef b) {
    if (!is_cfurl(a) || !is_cfurl(b)) mock_die("CFEqual non-CFURL");
    struct __CFURL *ua = (struct __CFURL *)a, *ub = (struct __CFURL *)b;
    if (![ua->str isEqualToString:ub->str]) return false;
    if (ua->base == ub->base) return true;
    if (!ua->base || !ub->base) return false;
    return CFEqual(ua->base, ub->base);
}

NSUInteger CFHash(CFTypeRef cf) {
    if (!is_cfurl(cf)) mock_die("CFHash non-CFURL");
    return [((struct __CFURL *)cf)->str hash];
}

CFURLRef CFURLCreateWithString(CFAllocatorRef alloc, CFStringRef str, CFURLRef baseURL) {
    (void)alloc;
    if (!str) return NULL;
    const char *cs = [(id)str UTF8String];
    if (cs[0] == '\0' && !baseURL) g_cfurl_empty_creates++;
    if (baseURL && !is_cfurl(baseURL)) mock_die("baseURL not CFURL");
    return make_cfurl((NSString *)str, baseURL, strncmp(cs, "file:", 5) == 0);
}

CFURLRef CFURLCreateWithFileSystemPath(CFAllocatorRef alloc, CFStringRef path, CFIndex style, Boolean isDir) {
    (void)alloc; (void)style; (void)isDir;
    if (!path) return NULL;
    NSString *s = [NSString stringWithFormat:@"file://%@", (id)path];
    return make_cfurl(s, NULL, 1);
}

CFURLRef CFURLCreateWithFileSystemPathRelativeToBase(CFAllocatorRef alloc, CFStringRef path, CFIndex style, Boolean isDir, CFURLRef baseURL) {
    (void)alloc; (void)style; (void)isDir;
    if (!path) return NULL;
    return make_cfurl((NSString *)path, baseURL, 1);
}

CFURLRef CFURLCreateFromFileSystemRepresentationRelativeToBase(CFAllocatorRef alloc, const UInt8 *buf, CFIndex len, Boolean isDir, CFURLRef baseURL) {
    (void)alloc; (void)isDir;
    if (!buf) mock_die("fsRep NULL buf");
    char *tmp = (char *)malloc((size_t)len + 1);
    memcpy(tmp, buf, (size_t)len); tmp[len] = '\0';
    NSString *s = [NSString stringWithUTF8String:tmp];
    free(tmp);
    return make_cfurl(s, baseURL, 1);
}

CFURLRef CFURLCreateWithBytes(CFAllocatorRef alloc, const UInt8 *bytes, CFIndex len, CFStringEncoding enc, CFURLRef baseURL) {
    (void)alloc; (void)enc;
    if (!bytes) return NULL;
    char *tmp = (char *)malloc((size_t)len + 1);
    memcpy(tmp, bytes, (size_t)len); tmp[len] = '\0';
    NSString *s = [NSString stringWithUTF8String:tmp];
    free(tmp);
    return make_cfurl(s, baseURL, 0);
}

CFURLRef CFURLCreateAbsoluteURLWithBytes(CFAllocatorRef alloc, const UInt8 *bytes, CFIndex len, CFStringEncoding enc, CFURLRef baseURL, Boolean compat) {
    (void)compat;
    return CFURLCreateWithBytes(alloc, bytes, len, enc, baseURL);
}

CFURLRef CFURLCopyAbsoluteURL(CFURLRef url) {
    if (!is_cfurl(url)) mock_die("CFURLCopyAbsoluteURL non-CFURL");
    if (g_fail_copy_abs_url) return NULL;
    return (CFURLRef)CFRetain(url);
}

CFStringRef CFURLCopyFileSystemPath(CFURLRef url, CFIndex style) {
    (void)style;
    if (!is_cfurl(url)) mock_die("CFURLCopyFileSystemPath non-CFURL");
    if (g_fail_copy_fs_path) return NULL;
    const char *s = [url->str UTF8String];
    if (strncmp(s, "file://", 7) == 0) s += 7;
    return (CFStringRef)[[NSString alloc] initWithUTF8String:s];
}

CFStringRef CFURLGetString(CFURLRef url) {
    if (!is_cfurl(url)) mock_die("CFURLGetString non-CFURL");
    if (g_fail_get_string) return NULL;
    return (CFStringRef)url->str;
}

CFURLRef CFURLGetBaseURL(CFURLRef url) {
    if (!is_cfurl(url)) mock_die("CFURLGetBaseURL non-CFURL");
    return url->base;
}
Boolean _CFURLIsFileURL(CFURLRef url) {
    if (!is_cfurl(url)) mock_die("_CFURLIsFileURL non-CFURL");
    return (Boolean)url->isFile;
}
Boolean CFURLHasDirectoryPath(CFURLRef url) {
    if (!is_cfurl(url)) mock_die("CFURLHasDirectoryPath non-CFURL");
    return false;
}
CFStringRef CFURLCopyFragment(CFURLRef url, CFStringRef leave) { (void)url; (void)leave; return NULL; }
CFStringRef CFURLCopyQueryString(CFURLRef url, CFStringRef leave) { (void)url; (void)leave; return NULL; }
CFStringRef CFURLCopyParameterString(CFURLRef url, CFStringRef leave) { (void)url; (void)leave; return NULL; }
CFStringRef CFURLCopyPassword(CFURLRef url) { (void)url; return NULL; }
CFStringRef CFURLCopyUserName(CFURLRef url) { (void)url; return NULL; }
CFStringRef CFURLCopyHostName(CFURLRef url) { (void)url; return NULL; }
CFStringRef CFURLCopyScheme(CFURLRef url) { (void)url; return NULL; }
CFStringRef CFURLCopyPath(CFURLRef url) {
    if (!is_cfurl(url)) mock_die("CFURLCopyPath non-CFURL");
    return (CFStringRef)[url->str copy];
}
CFStringRef CFURLCopyNetLocation(CFURLRef url) { (void)url; return NULL; }
CFStringRef CFURLCopyResourceSpecifier(CFURLRef url) { (void)url; return NULL; }
SInt32 CFURLGetPortNumber(CFURLRef url) { (void)url; return -1; }
Boolean CFURLCanBeDecomposed(CFURLRef url) { (void)url; return true; }
CFDataRef CFURLCreateData(CFAllocatorRef alloc, CFURLRef url, CFStringEncoding enc, Boolean esc) {
    (void)alloc; (void)enc; (void)esc;
    if (!is_cfurl(url)) mock_die("CFURLCreateData non-CFURL");
    return (CFDataRef)[[NSData dataWithBytes:[url->str UTF8String] length:[url->str length]] retain];
}

CFURLRef CFURLCreateCopyAppendingPathComponent(CFAllocatorRef alloc, CFURLRef url, CFStringRef comp, Boolean isDir) {
    (void)alloc; (void)isDir;
    if (!is_cfurl(url)) mock_die("CFURLCreateCopyAppendingPathComponent non-CFURL");
    return make_cfurl(cstr_append_comp([url->str UTF8String], [(id)comp UTF8String]), NULL, url->isFile);
}
CFURLRef CFURLCreateCopyDeletingLastPathComponent(CFAllocatorRef alloc, CFURLRef url) {
    (void)alloc;
    if (!is_cfurl(url)) mock_die("CFURLCreateCopyDeletingLastPathComponent non-CFURL");
    const char *s = [url->str UTF8String], *slash = strrchr(s, '/');
    size_t n = slash ? (size_t)(slash - s) : 0;
    char *tmp = (char *)malloc(n + 1);
    if (n) memcpy(tmp, s, n); tmp[n] = '\0';
    NSString *res = [NSString stringWithUTF8String:tmp]; free(tmp);
    return make_cfurl(res, NULL, url->isFile);
}
CFURLRef CFURLCreateCopyAppendingPathExtension(CFAllocatorRef alloc, CFURLRef url, CFStringRef ext) {
    (void)alloc;
    if (!is_cfurl(url)) mock_die("CFURLCreateCopyAppendingPathExtension non-CFURL");
    if (!ext) mock_die("CFURLCreateCopyAppendingPathExtension NULL ext");
    return make_cfurl([NSString stringWithFormat:@"%@.%@", url->str, (id)ext], NULL, url->isFile);
}
CFURLRef CFURLCreateCopyDeletingPathExtension(CFAllocatorRef alloc, CFURLRef url) {
    (void)alloc;
    if (!is_cfurl(url)) mock_die("CFURLCreateCopyDeletingPathExtension non-CFURL");
    const char *s = [url->str UTF8String], *dot = strrchr(s, '.');
    size_t n = dot ? (size_t)(dot - s) : strlen(s);
    char *tmp = (char *)malloc(n + 1);
    memcpy(tmp, s, n); tmp[n] = '\0';
    NSString *res = [NSString stringWithUTF8String:tmp]; free(tmp);
    return make_cfurl(res, NULL, url->isFile);
}
Boolean CFURLGetFileSystemRepresentation(CFURLRef url, Boolean resolve, UInt8 *buf, CFIndex maxLen) {
    (void)resolve; (void)buf; (void)maxLen;
    if (!is_cfurl(url)) mock_die("CFURLGetFileSystemRepresentation non-CFURL");
    return g_fail_fs_rep ? false : true;
}
CFIndex CFStringGetMaximumSizeOfFileSystemRepresentation(CFStringRef str) {
    if (!str) mock_die("CFStringGetMaximumSizeOfFileSystemRepresentation(NULL)");
    return 1024;
}

static NSMutableArray *split_slash(const char *s) {
    NSMutableArray *arr = [[NSMutableArray alloc] initWithCapacity:8];
    const char *p = s;
    for (;;) {
        const char *q = strchr(p, '/');
        size_t n = q ? (size_t)(q - p) : strlen(p);
        char *tmp = (char *)malloc(n + 1);
        if (n) memcpy(tmp, p, n); tmp[n] = '\0';
        NSString *seg = [[NSString alloc] initWithUTF8String:tmp];
        free(tmp);
        [arr addObject:seg];
        [seg release];
        if (!q) break;
        p = q + 1;
    }
    return arr;
}

Boolean _CFURLCopyComponents(CFURLRef url, int decomp, CFURLComponentsRFC1808 *comps) {
    (void)decomp;
    if (!is_cfurl(url)) mock_die("_CFURLCopyComponents non-CFURL");
    memset(comps, 0, sizeof(*comps));
    const char *s = [url->str UTF8String];
    const char *ss = strstr(s, "://");
    const char *path = s;
    if (ss) {
        size_t sl = (size_t)(ss - s);
        char *tmp = (char *)malloc(sl + 1); memcpy(tmp, s, sl); tmp[sl] = '\0';
        comps->scheme = (CFStringRef)[[NSString alloc] initWithUTF8String:tmp]; free(tmp);
        const char *hp = ss + 3, *slash = strchr(hp, '/');
        size_t hl = slash ? (size_t)(slash - hp) : strlen(hp);
        tmp = (char *)malloc(hl + 1); memcpy(tmp, hp, hl); tmp[hl] = '\0';
        comps->host = (CFStringRef)[[NSString alloc] initWithUTF8String:tmp]; free(tmp);
        path = slash ? slash : "";
    }
    comps->baseURL = url->base ? (CFURLRef)CFRetain(url->base) : NULL;
    comps->pathComponents = (CFArrayRef)split_slash(path);
    return true;
}

CFURLRef _CFURLCreateFromComponents(CFAllocatorRef alloc, int decomp, const CFURLComponentsRFC1808 *comps) {
    (void)alloc; (void)decomp;
    g_compose_calls++;
    NSArray *pc = (NSArray *)comps->pathComponents;
    NSString *path = pc ? [pc componentsJoinedByString:@"/"] : @"";
    /* Mirror CFURL.c:3633 leading-'/' rule when scheme/host present. */
    const char *prefixSlash = "";
    if (comps->scheme && (!pc || [pc count] == 0 || [[pc objectAtIndex:0] length] != 0)) {
        prefixSlash = "/";
    }
    NSString *full = comps->scheme ? [NSString stringWithFormat:@"%@://%@%s%@", (id)comps->scheme, comps->host ? (id)comps->host : @"", prefixSlash, path] : path;
    return make_cfurl(full, comps->baseURL, comps->scheme && [(id)comps->scheme isEqualToString:@"file"]);
}

CFArrayRef CFArrayCreateMutableCopy(CFAllocatorRef alloc, CFIndex cap, CFArrayRef array) {
    (void)alloc; (void)cap;
    NSArray *src = (NSArray *)array;
    NSMutableArray *dst = [[NSMutableArray alloc] initWithCapacity:[src count]];
    for (NSUInteger i = 0; i < [src count]; i++) [dst addObject:[src objectAtIndex:i]];
    return (CFArrayRef)dst;
}
CFDictionaryRef CFDictionaryCreateMutable(CFAllocatorRef alloc, CFIndex cap, const void *kcb, const void *vcb) {
    (void)alloc; (void)cap; (void)kcb; (void)vcb; return NULL;
}
void *__CFURLReservedPtr(CFURLRef url) { return is_cfurl(url) ? url->reserved : NULL; }
void __CFURLSetReservedPtr(CFURLRef url, void *ptr) { if (!is_cfurl(url)) mock_die("SetReserved non-CFURL"); url->reserved = ptr; }
CFNumberRef CFNumberCreate(CFAllocatorRef alloc, int type, const void *valPtr) {
    (void)alloc; (void)type; (void)valPtr; return (CFNumberRef)[[NSNumber numberWithBool:YES] retain];
}
Boolean _CFIsDeallocating(CFURLRef url) { (void)url; return false; }
CFTypeRef _CFTryRetain(CFURLRef url) { return CFRetain(url); }
NSUInteger CFGetRetainCount(CFTypeRef cf) { return is_cfurl(cf) ? (NSUInteger)((struct __CFURL *)cf)->rc : [(id)cf retainCount]; }
