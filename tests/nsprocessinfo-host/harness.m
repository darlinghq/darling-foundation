// SPDX-License-Identifier: GPL-3.0-or-later
#include "mock_objc.inc"
#include "nsprocessinfo_body.inc"

static int g_pass = 0;
static int g_fail = 0;

static void check(int cond, const char *name) {
    if (cond) g_pass++;
    else { g_fail++; fprintf(stderr, "FAIL: %s\n", name); }
}

int main(void) {
    static char arg0[] = "/usr/bin/mytool";
    static char arg1[] = "bad\xff" "arg";
    static char *argv_list[] = { arg0, arg1, NULL };
    g_mock_argv = argv_list;

    static char env0[] = "FOO=bar";
    static char env1[] = "NOEQUALS";
    static char env2[] = "BAD\xff" "=val";
    static char env3[] = "OK=bad\xff";
    static char env4[] = "KEY=value";
    static char env5[] = "=emptykey";
    static char env6[] = "EMPTYVAL=";
    static char env7[] = "DUP=1";
    static char env8[] = "DUP=2";
    static char *env_list[] = { env0, env1, env2, env3, env4, env5, env6, env7, env8, NULL };
    g_mock_env = env_list;

    NSProcessInfo *pi = [NSProcessInfo processInfo];

    /* 1. environment: NULL guard, invalid UTF-8 skip, 0 strndup, immutable */
    g_env_null_outer = 1;
    NSDictionary *emptyEnv = [pi environment];
    check(emptyEnv != nil && [emptyEnv count] == 0, "environment handles NULL _NSGetEnviron");
    g_env_null_outer = 0;
    g_strndup_calls = 0;
    NSDictionary *env = [pi environment];
    check([env count] == 5 && [[env objectForKey:@"FOO"] isEqualToString:@"bar"] &&
          [[env objectForKey:@"KEY"] isEqualToString:@"value"] &&
          [[env objectForKey:@""] isEqualToString:@"emptykey"] &&
          [[env objectForKey:@"EMPTYVAL"] isEqualToString:@""] &&
          [[env objectForKey:@"DUP"] isEqualToString:@"2"],
          "environment keeps valid/empty/duplicate entries and skips missing '=' / invalid UTF-8");
    check(g_strndup_calls == 0, "environment performs 0 strndup calls");
    check([env class] == [NSDictionary class], "environment returns immutable NSDictionary");

    /* 2. arguments: cached once, Latin-1 fallback for non-UTF8, 0 copies on repeat */
    NSArray *a1 = [pi arguments];
    check([a1 count] == 2 && [[a1 objectAtIndex:0] isEqualToString:@"/usr/bin/mytool"] &&
          [[a1 objectAtIndex:1] length] == 7,
          "arguments includes valid UTF-8 and non-UTF8 Latin-1 fallback");
    int copyBefore = g_array_copies;
    int argvBefore = g_argv_calls;
    NSArray *a2 = [pi arguments];
    check(a1 == a2 && g_array_copies == copyBefore && g_argv_calls == argvBefore,
          "arguments cached with 0 array copies and 0 _NSGetArgv calls on repeat");

    /* 3. processName / setProcessName: cached, respects setter, 0 leaks, nil resets */
    mock_drain_pool();
    int liveBefore = g_live_strings;
    NSString *p1 = [pi processName];
    check([p1 isEqualToString:@"mytool"], "processName defaults to arg0 lastPathComponent");
    NSString *p2 = [pi processName];
    mock_drain_pool();
    check([p2 isEqualToString:@"mytool"] && g_live_strings == liveBefore + 1,
          "repeated processName does not leak old name");

    NSMutableString *mn = [[NSMutableString alloc] initWithUTF8String:"custom"];
    [pi setProcessName:mn];
    [mn setString:@"mutated"];
    [mn release];
    check([[pi processName] isEqualToString:@"custom"], "processName respects setProcessName copy");
    [pi setProcessName:@"custom"];
    mock_drain_pool();
    check(g_live_strings == liveBefore + 1, "setProcessName same-content skip leaves 0 leaked strings");
    [pi setProcessName:nil];
    check([[pi processName] isEqualToString:@"mytool"], "setProcessName:nil recomputes default");
    mock_drain_pool();
    check(g_live_strings == liveBefore + 1, "setProcessName cycle leaves 0 leaked strings");

    /* 4. hostName: explicit NUL termination & cached once */
    g_full_hostname = 1;
    NSString *h1 = [pi hostName];
    int hostBefore = g_gethostname_calls;
    NSString *h2 = [pi hostName];
    check([h1 length] == MAXHOSTNAMELEN - 1 && h1 == h2 && g_gethostname_calls == hostBefore,
          "hostName NUL-terminates full buffer and caches once");

    /* 5. operatingSystem: case-insensitive Darwin & cached once */
    g_mock_sysname = "Darwin";
    NSUInteger os1 = [pi operatingSystem];
    int unameBefore = g_uname_calls;
    NSUInteger os2 = [pi operatingSystem];
    check(os1 == NSMACHOperatingSystem && os2 == NSMACHOperatingSystem && g_uname_calls == unameBefore,
          "operatingSystem matches 'Darwin' case-insensitively and caches once");

    /* 6. globallyUniqueString: NULL CF guards */
    g_fail_uuid = 1;
    check([pi globallyUniqueString] == nil, "globallyUniqueString guards CFUUIDCreate NULL");
    g_fail_uuid = 0;
    g_fail_uuid_str = 1;
    check([pi globallyUniqueString] == nil && g_cf_live == 0,
          "globallyUniqueString guards CFUUIDCreateString NULL and releases uuid");
    g_fail_uuid_str = 0;
    NSString *gus = [pi globallyUniqueString];
    check(gus != nil && g_cf_live == 0, "globallyUniqueString happy path releases CF objects");

    /* 7. processorCount / activeProcessorCount: <= 0 guard & processorCount cached */
    g_bad_ncpu = 1;
    check([pi processorCount] == 1, "processorCount guards negative sysctl value");
    int ncpuBefore = g_sysctl_ncpu_calls;
    check([pi processorCount] == 1 && g_sysctl_ncpu_calls == ncpuBefore, "processorCount caches once");
    g_bad_availcpu = 1;
    check([pi activeProcessorCount] == 1, "activeProcessorCount guards 0 sysctl value");
    g_bad_availcpu = 0;
    check([pi activeProcessorCount] == 4, "activeProcessorCount stays live");

    /* 8. systemUptime: caches mach_timebase_info once */
    (void)[pi systemUptime];
    int tbBefore = g_timebase_calls;
    (void)[pi systemUptime];
    check(g_timebase_calls == tbBefore, "systemUptime caches mach_timebase_info once");

    mock_drain_pool();
    check(g_cf_live == 0, "no leaked CF objects");
    printf("PASS=%d FAIL=%d cf_live=%d strndup=%d\n", g_pass, g_fail, g_cf_live, g_strndup_calls);
    return g_fail ? 1 : 0;
}
