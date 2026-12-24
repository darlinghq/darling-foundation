// SPDX-License-Identifier: GPL-3.0-or-later
#include "mock_objc.inc"
#include "mock_cf.inc"
#include "nsurl_body.inc"

static int g_pass = 0;
static int g_fail = 0;

static void check(int cond, const char *name) {
    if (cond) g_pass++;
    else { g_fail++; fprintf(stderr, "FAIL: %s\n", name); }
}

@interface SubURL : NSURL
@end
@implementation SubURL
- (void)dealloc { g_subclass_deallocs++; [super dealloc]; }
@end

int main(void) {
    /* 1. Placeholder eliminates throwaway CFURLCreateWithString("") */
    reset_counters();
    NSURL *u1 = [NSURL fileURLWithPath:@"/tmp/foo.txt" isDirectory:NO];
    NSURL *u2 = [NSURL URLWithString:@"https://example.com/a/b"];
    NSURL *u3 = [[NSURL alloc] init];
    NSURL *u4 = [NSURL URLWithDataRepresentation:[NSData dataWithBytes:"https://x.org/p" length:15] relativeToURL:nil];
    check(u1 != nil && u2 != nil && u3 == nil && u4 != nil, "basic NSURL factory methods work");
    check(g_cfurl_empty_creates == 0, "0 throwaway CFURLCreateWithString(\"\") creates");
    check(g_cfurl_create_calls == 3, "exactly 3 real CFURL creates (file, string, data)");

    /* 2. Placeholder retain/release/dealloc are safe no-ops */
    NSURL *ph = [NSURL alloc];
    [ph retain];
    [ph release];
    [ph release];
    check([ph _tryRetain] == YES && [ph _isDeallocating] == NO, "placeholder tryRetain/isDeallocating safe");

    /* 3. Duplicate shadowing methods removed & subclass _cfurl used */
    SubURL *sub = [[SubURL alloc] initWithString:@"https://example.com/dir/file.txt"];
    check(sub != nil && [sub isKindOfClass:[SubURL class]], "SubURL created");
    check([[[sub URLByAppendingPathComponent:@"child"] absoluteString] isEqualToString:@"https://example.com/dir/file.txt/child"],
          "subclass URLByAppendingPathComponent uses _cfurl");
    check([[[sub URLByDeletingLastPathComponent] absoluteString] isEqualToString:@"https://example.com/dir"],
          "subclass URLByDeletingLastPathComponent uses _cfurl");
    check([[[sub URLByAppendingPathExtension:@"bak"] absoluteString] isEqualToString:@"https://example.com/dir/file.txt.bak"],
          "subclass URLByAppendingPathExtension uses _cfurl");
    check([[[sub URLByDeletingPathExtension] absoluteString] isEqualToString:@"https://example.com/dir/file"],
          "subclass URLByDeletingPathExtension uses _cfurl");

    int raised = 0;
    @try { (void)[sub URLByAppendingPathExtension:nil]; }
    @catch (NSException *e) { raised = [[e name] isEqualToString:NSInvalidArgumentException]; }
    check(raised, "URLByAppendingPathExtension:nil raises NSInvalidArgumentException");

    /* 4. Uninitialized subclass (_cfurl == NULL) guards */
    SubURL *badSub = [SubURL alloc];
    check([badSub path] == nil && [badSub absoluteString] == nil, "NULL _cfurl path/absoluteString return nil");
    check([badSub URLByAppendingPathComponent:@"x"] == nil && [badSub URLByDeletingLastPathComponent] == nil &&
          [badSub URLByAppendingPathExtension:@"x"] == nil && [badSub URLByDeletingPathExtension] == nil,
          "NULL _cfurl path utilities return nil");
    check([badSub _clientsCreatingIfNecessary:YES] == NULL, "NULL _cfurl _clientsCreatingIfNecessary returns NULL");
    [badSub _freeClients];
    check([badSub standardizedURL] == badSub, "NULL _cfurl standardizedURL returns self");
    check([badSub isEqual:badSub] == YES && [badSub isEqual:sub] == NO, "NULL _cfurl isEqual safe");
    SubURL *badSub2 = [SubURL alloc];
    check([badSub isEqual:badSub2] == NO, "two distinct NULL _cfurl subclasses are not equal");
    [badSub2 release];
    check([badSub hash] == (NSUInteger)(uintptr_t)badSub, "NULL _cfurl hash falls back safely");
    [badSub release];
    [sub release];
    mock_drain_pool();
    check(g_subclass_deallocs == 3, "all three SubURL instances deallocated cleanly");

    /* 5. standardizedURL single-pass correctness, fast path, and OOM */
    NSURL *clean = [NSURL URLWithString:@"https://example.com/a/b/c"];
    reset_counters();
    NSURL *cleanStd = [clean standardizedURL];
    check(cleanStd == clean && g_compose_calls == 0, "standardizedURL fast path skips compose when no . or ..");

    NSURL *s1 = [NSURL URLWithString:@"https://example.com/a/./../b"];
    check([[[s1 standardizedURL] absoluteString] isEqualToString:@"https://example.com/b"],
          "standardizedURL /a/./../b -> /b (not /a)");
    NSURL *s2 = [NSURL URLWithString:@"https://example.com/../a"];
    check([[[s2 standardizedURL] absoluteString] isEqualToString:@"https://example.com/a"],
          "standardizedURL /../a -> /a");
    NSURL *s3 = [NSURL URLWithString:@"https://example.com/a/./b/../c"];
    check([[[s3 standardizedURL] absoluteString] isEqualToString:@"https://example.com/a/c"],
          "standardizedURL /a/./b/../c -> /a/c");
    NSURL *s4 = [NSURL URLWithString:@"../a"];
    check([[[s4 standardizedURL] absoluteString] isEqualToString:@"../a"],
          "standardizedURL relative ../a preserved");
    NSURL *s5 = [NSURL URLWithString:@"a/../../b"];
    check([[[s5 standardizedURL] absoluteString] isEqualToString:@"../b"],
          "standardizedURL relative a/../../b -> ../b");
    NSURL *s6 = [NSURL URLWithString:@"../../a"];
    check([[[s6 standardizedURL] absoluteString] isEqualToString:@"../../a"],
          "standardizedURL relative ../../a preserved");
    NSURL *s7 = [NSURL URLWithString:@"https://example.com/.."];
    check([[[s7 standardizedURL] absoluteString] isEqualToString:@"https://example.com/"],
          "standardizedURL https://example.com/.. keeps root slash");
    NSURL *s8 = [NSURL URLWithString:@"https://example.com/a/.."];
    check([[[s8 standardizedURL] absoluteString] isEqualToString:@"https://example.com/"],
          "standardizedURL https://example.com/a/.. keeps root slash");
    NSURL *s9 = [NSURL URLWithString:@"file:///.."];
    check([[[s9 standardizedURL] absoluteString] isEqualToString:@"file:///"],
          "standardizedURL file:///.. keeps root slash");
    NSURL *s10 = [NSURL URLWithString:@"."];
    check([[[s10 standardizedURL] absoluteString] isEqualToString:@""],
          "standardizedURL relative . -> empty");
    NSURL *s11 = [NSURL URLWithString:@"a/.."];
    check([[[s11 standardizedURL] absoluteString] isEqualToString:@""],
          "standardizedURL relative a/.. -> empty");
    NSURL *s12 = [NSURL URLWithString:@"../a" relativeToURL:[NSURL URLWithString:@"https://example.com/x/y/"]];
    NSURL *s12std = [s12 standardizedURL];
    check([[s12std relativeString] isEqualToString:@"../a"] && [s12std baseURL] != nil,
          "standardizedURL relative ../a with baseURL preserved");

    g_fail_marray_init = 1;
    check([s1 standardizedURL] == s1, "standardizedURL returns self on NSMutableArray OOM");

    /* 6. Non-keyed encodeWithCoder: / initWithCoder: round-trip for relative URL */
    coder_reset();
    NSURL *base = [NSURL URLWithString:@"https://example.com/base/"];
    NSURL *rel = [NSURL URLWithString:@"sub/doc.txt" relativeToURL:base];
    NSCoder *coder = [[[NSCoder alloc] init] autorelease];
    [rel encodeWithCoder:coder];
    NSURL *dec = [[NSURL alloc] initWithCoder:coder];
    check(dec != nil && [[dec relativeString] isEqualToString:@"sub/doc.txt"] && [dec baseURL] != nil,
          "non-keyed encode/decode preserves relativeString when baseURL != nil");
    [dec release];
    coder_reset();

    /* 7. isEqual: rejects non-NSURL without crashing CFEqual */
    check([clean isEqual:@"https://example.com/a/b/c"] == NO, "isEqual returns NO for non-NSURL string");
    check([clean isEqual:nil] == NO && [clean isEqual:clean] == YES, "isEqual handles nil and self");

    /* 8. initFileURLWithFileSystemRepresentation:NULL raises */
    raised = 0;
    @try { (void)[[NSURL alloc] initFileURLWithFileSystemRepresentation:NULL isDirectory:NO relativeToURL:nil]; }
    @catch (NSException *e) { raised = [[e name] isEqualToString:NSInvalidArgumentException]; }
    check(raised, "initFileURLWithFileSystemRepresentation:NULL raises");

    /* 9. initWithString:nil raises without leaking subclass */
    g_subclass_deallocs = 0;
    raised = 0;
    @try { (void)[[SubURL alloc] initWithString:nil]; }
    @catch (NSException *e) { raised = [[e name] isEqualToString:NSInvalidArgumentException]; }
    check(raised && g_subclass_deallocs == 1, "initWithString:nil raises and releases subclass");

    /* 10. initWithScheme:host:path: handles nil host and non-absolute path */
    g_subclass_deallocs = 0;
    raised = 0;
    @try { (void)[[SubURL alloc] initWithScheme:@"https" host:@"example.com" path:@"relative"]; }
    @catch (NSException *e) { raised = [[e name] isEqualToString:NSInvalidArgumentException]; }
    check(raised && g_subclass_deallocs == 1, "initWithScheme relative path raises and releases subclass");

    NSURL *noHost = [[NSURL alloc] initWithScheme:@"file" host:nil path:@"/tmp/x"];
    check(noHost != nil && [[noHost absoluteString] isEqualToString:@"file:///tmp/x"],
          "initWithScheme nil host produces file:///tmp/x");
    [noHost release];

    /* 11. fileSystemRepresentation guards NULL CFURLCopyFileSystemPath */
    g_fail_fs_rep = 1;
    g_fail_copy_fs_path = 1;
    raised = 0;
    @try { (void)[u1 fileSystemRepresentation]; }
    @catch (NSException *e) { raised = [[e name] isEqualToString:NSInvalidArgumentException]; }
    check(raised, "fileSystemRepresentation raises cleanly on NULL CFURLCopyFileSystemPath");
    g_fail_fs_rep = 0;
    g_fail_copy_fs_path = 0;

    /* 12. path / absoluteString NULL CF guards & URLByStandardizingPath */
    g_fail_copy_abs_url = 1;
    check([u1 path] == nil && [u1 absoluteString] == nil, "path/absoluteString guard NULL CFURLCopyAbsoluteURL");
    check([u1 URLByStandardizingPath] == u1 && [u1 URLByResolvingSymlinksInPath] == u1,
          "URLByStandardizingPath/ResolvingSymlinks guard nil path");
    g_fail_copy_abs_url = 0;
    g_fail_get_string = 1;
    check([u1 absoluteString] == nil, "absoluteString guards NULL CFURLGetString");
    g_fail_get_string = 0;

    mock_drain_pool();
    check(g_cfurl_live == 0, "no leaked CFURL instances");
    printf("PASS=%d FAIL=%d cfurl_live=%d empty_creates=%d\n",
           g_pass, g_fail, g_cfurl_live, g_cfurl_empty_creates);
    return g_fail ? 1 : 0;
}
