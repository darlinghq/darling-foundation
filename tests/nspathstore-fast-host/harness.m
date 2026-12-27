/*
 * Copyright (C) 2026 Cristian Magherusan-Stanciu
 * SPDX-License-Identifier: GPL-3.0-or-later
 */
// Host unit tests for NSPathStore2 lazy _components and NSPathUtilities stack buffers.
#include "mock.h"

struct race_ctx {
    NSPathStore2 *ps;
    NSArray *res;
};

static void *race_worker(void *arg)
{
    struct race_ctx *ctx = (struct race_ctx *)arg;
    ctx->res = [ctx->ps pathComponents];
    return NULL;
}

static void reset_counts(void)
{
    g_malloc_calls = g_free_calls = 0;
    g_marray_allocs = g_array_allocs = g_array_deallocs = 0;
    g_string_allocs = g_format_calls = g_split_calls = 0;
}

static int eq_c(NSString *s, const char *c)
{
    return [s isEqualToString:[NSString stringWithUTF8String:c]];
}

static int arr_eq(NSArray *a, const char **exp, NSUInteger n)
{
    if ([a count] != n) return 0;
    for (NSUInteger i = 0; i < n; i++) {
        if (!eq_c([a objectAtIndex:i], exp[i])) return 0;
    }
    return 1;
}

int main(void)
{
    g_home_dir = [NSString stringWithUTF8String:"/Users/test"];

    // 1. NSPathStore2 construction: zero NSMutableArray/NSArray/malloc (<= 256)
    unichar emptyBuf[1] = { 0 };
    reset_counts();
    NSPathStore2 *psEmpty = [NSPathStore2 pathStoreWithCharacters:emptyBuf length:0];
    check("pathStore len=0 empty + zero allocs", [psEmpty length] == 0 && eq_c(psEmpty, "") &&
        g_marray_allocs == 0 && g_array_allocs == 0 && g_malloc_calls == 0);

    NSString *s_norm = [NSString stringWithUTF8String:"/a//b/c/"];
    unichar u_norm[16];
    [s_norm getCharacters:u_norm range:NSMakeRange(0, [s_norm length])];
    reset_counts();
    NSPathStore2 *ps = [NSPathStore2 pathStoreWithCharacters:u_norm length:[s_norm length]];
    int ps_ma = g_marray_allocs, ps_ar = g_array_allocs, ps_st = g_string_allocs, ps_ml = g_malloc_calls;
    check("pathStore normalizes with zero allocs", eq_c(ps, "/a/b/c") &&
        ps_ma == 0 && ps_ar == 0 && ps_st == 0 && ps_ml == 0);

    id compsIn[3] = { @"/", @"usr", @"bin" };
    NSArray *inArr = [[NSArray alloc] initWithObjects:compsIn count:3];
    reset_counts();
    NSPathStore2 *ps2 = [NSPathStore2 pathWithComponents:inArr];
    int p2_ma = g_marray_allocs, p2_ar = g_array_allocs, p2_st = g_string_allocs, p2_ml = g_malloc_calls;
    check("pathWithComponents zero eager _components", eq_c(ps2, "/usr/bin") &&
        p2_ma == 0 && p2_ar == 0 && p2_st == 0 && p2_ml == 0);

    // 2. Hot NSPathStore2 methods stay lazy (no _components, zero malloc <= 256)
    reset_counts();
    NSString *lpc = [ps lastPathComponent];
    NSString *del = [ps stringByDeletingLastPathComponent];
    NSString *app = [ps stringByAppendingPathComponent:@"d//e/"];
    NSString *ext = [ps stringByAppendingPathExtension:@"txt"];
    check("NSPathStore2 ops exact", eq_c(lpc, "c") && eq_c(del, "/a/b") && eq_c(app, "/a/b/c/d/e") && eq_c(ext, "/a/b/c.txt"));
    check("NSPathStore2 ops zero _components/malloc",
        g_marray_allocs == 0 && g_array_allocs == 0 && g_malloc_calls == 0 && ps->_components == nil);

    NSPathStore2 *psRoot = [NSPathStore2 pathStoreWithCharacters:(unichar[]){ '/' } length:1];
    check("NSPathStore2 root delete/last", eq_c([psRoot lastPathComponent], "/") && eq_c([psRoot stringByDeletingLastPathComponent], "/"));

    // 3. isEqualToString: zero malloc <= 256, nil safe (including empty receiver)
    NSString *plain = [NSString stringWithUTF8String:"/a/b/c"];
    reset_counts();
    BOOL eq_ps = [ps isEqualToString:ps2];
    BOOL eq_str = [ps isEqualToString:plain];
    BOOL eq_nil = [ps isEqualToString:nil];
    BOOL eq_empty_nil = [psEmpty isEqualToString:nil];
    check("NSPathStore2 isEqualToString exact + zero malloc",
        !eq_ps && eq_str && !eq_nil && !eq_empty_nil && g_malloc_calls == 0);

    // Edge inputs: single, /single, ~foo/bar, nil append throws
    unichar ua[] = { 'a' }, ura[] = { '/', 'a' }, ut[] = { '~', 'f', 'o', 'o', '/', 'b', 'a', 'r' };
    NSPathStore2 *psA = [NSPathStore2 pathStoreWithCharacters:ua length:1];
    NSPathStore2 *psRA = [NSPathStore2 pathStoreWithCharacters:ura length:2];
    NSPathStore2 *psT = [NSPathStore2 pathStoreWithCharacters:ut length:8];
    check("NSPathStore2 edge delete/last/tilde",
        eq_c([psA lastPathComponent], "a") && eq_c([psA stringByDeletingLastPathComponent], "") &&
        eq_c([psRA lastPathComponent], "a") && eq_c([psRA stringByDeletingLastPathComponent], "/") &&
        eq_c(psT, "~foo/bar") && eq_c([psT lastPathComponent], "bar") &&
        eq_c([psT stringByDeletingLastPathComponent], "~foo"));
    g_exceptions_raised = 0; g_throw_on_raise = 1;
    int caught = 0;
    @try { (void)[ps stringByAppendingPathComponent:nil]; } @catch (id e) { (void)e; caught = 1; }
    g_throw_on_raise = 0;
    check("NSPathStore2 append nil raises", caught && g_exceptions_raised == 1);

    // 4. Lazy pathComponents (incl. >128 components exercising _growPathComponentBuf) + CAS + dealloc
    reset_counts();
    NSArray *pc = [ps pathComponents];
    const char *exp_pc[4] = { "/", "a", "b", "c" };
    check("pathComponents lazy builds exact array", arr_eq(pc, exp_pc, 4) && g_array_allocs == 1);

    char manyBuf[320];
    NSUInteger mp = 0;
    for (int i = 0; i < 140; i++) { manyBuf[mp++] = '/'; manyBuf[mp++] = 'a'; }
    manyBuf[mp] = '\0';
    unichar manyU[320];
    for (NSUInteger i = 0; i <= mp; i++) manyU[i] = (unsigned char)manyBuf[i];
    reset_counts();
    NSPathStore2 *psMany = [NSPathStore2 pathStoreWithCharacters:manyU length:mp];
    NSArray *manyPC = [psMany pathComponents];
    int many_ok = ([manyPC count] == 141 && eq_c([manyPC objectAtIndex:0], "/") && eq_c([manyPC objectAtIndex:140], "a"));
    for (NSUInteger i = 1; i < 140 && many_ok; i++) if (!eq_c([manyPC objectAtIndex:i], "a")) many_ok = 0;
    check("pathComponents >128 exercises grow and realloc", many_ok && g_malloc_calls > 0 && g_malloc_calls == g_free_calls);

    NSPathStore2 *raced = [NSPathStore2 pathStoreWithCharacters:u_norm length:[s_norm length]];
    g_array_allocs = g_array_deallocs = 0;
    pthread_barrier_init(&g_race_barrier, NULL, 2);
    g_race_enable = 1;
    struct race_ctx c1 = { raced, nil }, c2 = { raced, nil };
    pthread_t t1, t2;
    pthread_create(&t1, NULL, race_worker, &c1);
    pthread_create(&t2, NULL, race_worker, &c2);
    pthread_join(t1, NULL);
    pthread_join(t2, NULL);
    g_race_enable = 0;
    pthread_barrier_destroy(&g_race_barrier);
    check("pathComponents CAS loser released", c1.res == c2.res && g_array_allocs == 2 && g_array_deallocs == 1);
    [raced release];
    check("dealloc releases winning _components", g_array_deallocs == 2);

    // 5. NSPathUtilities stringByAppendingPathComponent: 18 edge cases, zero format/malloc
    const struct { const char *a, *b, *exp; } app_cases[] = {
        { "", "", "" }, { "", "a", "a" }, { "", "/", "/" }, { "", "///", "/" },
        { "", "/a/", "/a" }, { "", "///b//", "/b" }, { "/", "", "/" }, { "/", "/", "/" },
        { "/", "a", "/a" }, { "/", "/a/", "/a" }, { "///", "", "/" }, { "/a", "b", "/a/b" },
        { "/a/", "b/", "/a/b" }, { "/a//", "//b//", "/a/b" }, { "a/", "", "a" },
        { "a", "b/c/", "a/b/c" }, { "a", "b//c/", "a/b//c" }, { "/a/b", NULL, "/a/b" },
    };
    int app_ok = 1;
    reset_counts();
    for (size_t i = 0; i < sizeof(app_cases) / sizeof(app_cases[0]); i++) {
        NSString *a = [NSString stringWithUTF8String:app_cases[i].a];
        NSString *b = app_cases[i].b ? [NSString stringWithUTF8String:app_cases[i].b] : nil;
        NSString *r = [a stringByAppendingPathComponent:b];
        if (!eq_c(r, app_cases[i].exp)) app_ok = 0;
    }
    check("NSPathUtils appendComponent 18 cases exact", app_ok);
    check("NSPathUtils appendComponent zero format/malloc", g_format_calls == 0 && g_malloc_calls == 0);

    // 6. Other NSPathUtilities methods <= 256 zero malloc + exact results
    NSString *full = [NSString stringWithUTF8String:"/tmp/dir/file.tar.gz"];
    reset_counts();
    NSArray *upc = [full pathComponents];
    NSString *udel = [full stringByDeletingLastPathComponent];
    NSString *uext = [full pathExtension];
    NSString *udelext = [full stringByDeletingPathExtension];
    NSString *uappext = [full stringByAppendingPathExtension:@"bak"];
    NSString *utld = [[NSString stringWithUTF8String:"/Users/test/docs/a.txt"] stringByAbbreviatingWithTildeInPath];
    NSString *utld_exact = [g_home_dir stringByAbbreviatingWithTildeInPath];
    NSString *utld_empty = [[NSString stringWithUTF8String:""] stringByAbbreviatingWithTildeInPath];
    NSString *utld_other = [[NSString stringWithUTF8String:"/var/log"] stringByAbbreviatingWithTildeInPath];
    NSString *utld_longer = [[NSString stringWithUTF8String:"/Users/testing/a.txt"] stringByAbbreviatingWithTildeInPath];
    const char *exp_upc[4] = { "/", "tmp", "dir", "file.tar.gz" };
    check("NSPathUtils methods exact",
        arr_eq(upc, exp_upc, 4) && eq_c(udel, "/tmp/dir") && eq_c(uext, "gz") &&
        eq_c(udelext, "/tmp/dir/file.tar") && eq_c(uappext, "/tmp/dir/file.tar.gz.bak") &&
        eq_c(utld, "~/docs/a.txt") && eq_c(utld_exact, "~") && eq_c(utld_empty, "") &&
        eq_c(utld_other, "/var/log") && eq_c(utld_longer, "/Users/testing/a.txt"));
    check("NSPathUtils zero malloc/split <=256", g_malloc_calls == 0 && g_split_calls == 0);

    // 7. 256/257 boundary and > 256 heap fallback with exact content + balanced malloc/free
    char longbuf[320];
    memset(longbuf, 'x', 300);
    longbuf[0] = '/'; longbuf[150] = '/'; longbuf[296] = '.';
    longbuf[297] = 't'; longbuf[298] = 'x'; longbuf[299] = 't'; longbuf[300] = '\0';
    NSString *longStr = [NSString stringWithUTF8String:longbuf];
    unichar longU[301];
    for (int i = 0; i <= 300; i++) longU[i] = (unsigned char)longbuf[i];
    reset_counts();
    NSPathStore2 *psLong = [NSPathStore2 pathStoreWithCharacters:longU length:300];
    NSString *psLongExt = [psLong stringByAppendingPathExtension:@"bak"];
    NSString *psLongApp = [psLong stringByAppendingPathComponent:@"end"];
    BOOL psLongEq = [psLong isEqualToString:longStr];
    NSString *le = [longStr pathExtension];
    NSString *ld = [longStr stringByDeletingLastPathComponent];
    NSString *lde = [longStr stringByDeletingPathExtension];
    NSString *lae = [longStr stringByAppendingPathExtension:@"bak"];
    NSString *lt = [longStr stringByAbbreviatingWithTildeInPath];
    NSArray *lp = [longStr pathComponents];
    char expectDel[151]; memcpy(expectDel, longbuf, 150); expectDel[150] = '\0';
    char expectApp[305]; memcpy(expectApp, longbuf, 300); strcpy(expectApp + 300, "/end");
    char expectDe[297]; memcpy(expectDe, longbuf, 296); expectDe[296] = '\0';
    char expectAe[305]; memcpy(expectAe, longbuf, 300); strcpy(expectAe + 300, ".bak");
    check(">256 char heap fallback exact and balanced",
        psLongEq && eq_c(psLongExt, expectAe) && eq_c(psLongApp, expectApp) &&
        eq_c(le, "txt") && eq_c(ld, expectDel) && eq_c(lde, expectDe) && eq_c(lae, expectAe) &&
        eq_c(lt, longbuf) && [lp count] == 3 && eq_c([lp objectAtIndex:0], "/") &&
        g_malloc_calls > 0 && g_malloc_calls == g_free_calls);

    return g_failures ? 1 : 0;
}
