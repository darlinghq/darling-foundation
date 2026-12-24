// SPDX-License-Identifier: GPL-3.0-or-later
#include "mock_objc.inc"
#define malloc mock_malloc
#define free mock_free
#include "dcf_body.inc"
#undef malloc
#undef free

@interface NilInitDCF : NSDateComponentsFormatter
@end
@implementation NilInitDCF
- (id)init { [self release]; return nil; }
@end

static int g_pass = 0, g_fail = 0;
static void check(int cond, const char *name) {
    if (cond) g_pass++;
    else { g_fail++; fprintf(stderr, "FAIL: %s\n", name); }
}

int main(void) {
    NSDateComponentsFormatter *fmt = [[NSDateComponentsFormatter alloc] init];
    NSDate *d0 = [NSDate date];
    NSDate *d1 = [d0 dateByAddingTimeInterval:3903.0];

    /* 1. Positional clock skips uameasfmt_open and ulistfmt_open */
    g_diff_d = 0; g_diff_h = 1; g_diff_m = 5; g_diff_s = 3;
    g_uameasfmt_opens = g_ulistfmt_opens = 0;
    NSString *s = [fmt stringFromDate:d0 toDate:d1];
    check(s != nil && [s isEqualToString:@"1:5:3"] && g_uameasfmt_opens == 0 && g_ulistfmt_opens == 0,
          "positional clock skips uameasfmt_open and ulistfmt_open");

    /* 2. Positional with day uses stack buffer in NSDCFJoinUnits (0 mallocs, no componentsJoinedByString) */
    g_diff_d = 1; g_diff_h = 1; g_diff_m = 2; g_diff_s = 3;
    g_uameasfmt_opens = g_ulistfmt_opens = g_malloc_calls = g_joined_called = 0;
    g_malloc_live = 0;
    NSString *sd = [fmt stringFromDate:d0 toDate:d1];
    check(sd != nil && [sd isEqualToString:@"1d 1:2:3"] && g_uameasfmt_opens == 1 && g_ulistfmt_opens == 1 &&
          g_malloc_calls == 0 && g_joined_called == 0 && g_malloc_live == 0,
          "positional with day joins via stack buffer with 0 mallocs");

    /* 3. Long joined output (>256 chars) falls back to heap and frees cleanly */
    char expectedLong[280];
    memset(expectedLong, 'x', 270);
    strcpy(expectedLong + 270, " 1:2:3");
    g_long_measure = 1;
    g_malloc_calls = g_malloc_live = 0;
    NSString *sl = [fmt stringFromDate:d0 toDate:d1];
    g_long_measure = 0;
    check(sl != nil && strcmp([sl UTF8String], expectedLong) == 0 && g_malloc_calls > 0 && g_malloc_live == 0,
          "long joined output falls back to heap and frees cleanly");

    /* 3b. OOM on NSDCFStringFromICU (1st malloc) and NSDCFJoinUnits (2nd malloc) return nil cleanly */
    g_long_measure = 1; g_fail_malloc_at = 1; g_malloc_calls = g_malloc_live = 0;
    check([fmt stringFromDate:d0 toDate:d1] == nil && g_malloc_calls == 1 && g_malloc_live == 0,
          "NSDCFStringFromICU OOM returns nil");
    g_fail_malloc_at = 2; g_malloc_calls = g_malloc_live = 0;
    check([fmt stringFromDate:d0 toDate:d1] == nil && g_malloc_calls >= 2 && g_malloc_live == 0,
          "NSDCFJoinUnits OOM returns nil");
    g_long_measure = 0; g_fail_malloc_at = 0;

    /* 4. stringFromDateComponents:nil returns nil */
    check([fmt stringFromDateComponents:nil] == nil, "stringFromDateComponents:nil returns nil");

    /* 5. _stringFromDate:toDate:units:0 returns nil without writing shown[-1] */
    check([fmt _stringFromDate:d0 toDate:d1 units:0 calendar:[NSCalendar autoupdatingCurrentCalendar]] == nil,
          "units:0 returns nil safely");

    /* 6. nil locale falls back to en_US_POSIX without strlcpy(NULL) */
    g_diff_d = 0; g_nil_locale = 1;
    g_last_ures_loc[0] = g_last_unum_loc[0] = '\0';
    NSString *snl = [fmt stringFromDate:d0 toDate:d1];
    g_nil_locale = 0;
    check(snl != nil && [snl isEqualToString:@"1:2:3"] &&
          strcmp(g_last_ures_loc, "en_US_POSIX") == 0 && strcmp(g_last_unum_loc, "en_US_POSIX") == 0,
          "nil locale falls back to en_US_POSIX");

    /* 7. uloc_getParent self-loop and unterminated warning return nil cleanly */
    g_parent_loop = 1; g_parent_calls = 0;
    check([fmt stringFromDate:d0 toDate:d1] == nil, "uloc_getParent self-loop returns nil without hanging");
    g_parent_loop = 0;
    g_parent_unterminated = 1; g_parent_calls = 0;
    check([fmt stringFromDate:d0 toDate:d1] == nil, "uloc_getParent unterminated warning returns nil");
    g_parent_unterminated = 0;
    g_fail_ures_open = 1;
    check([fmt stringFromDate:d0 toDate:d1] == nil, "ures_open failure returns nil");
    g_fail_ures_open = 0;

    /* 8. copyWithZone: handles init returning nil */
    NilInitDCF *sub = (NilInitDCF *)class_createInstance([NilInitDCF class], 0);
    if (sub) ((NSObject *)sub)->_rc = 1;
    check(sub != nil && [sub copyWithZone:NULL] == nil, "copyWithZone: handles nil init");
    if (sub) [sub release];

    /* 9. NSDCFStringFromICU overflow realloc, INT32_MAX/<=0 overflow, and negative-length guards */
    g_overflow_once = 1; g_overflow_len = 150;
    g_malloc_calls = g_malloc_live = 0;
    NSString *sov = [fmt stringFromDate:d0 toDate:d1];
    check(sov != nil && [sov isEqualToString:@"1:2:3"] && g_malloc_calls > 0 && g_malloc_live == 0,
          "ICU buffer overflow allocates and frees cleanly");
    g_overflow_once = 1; g_overflow_len = INT32_MAX;
    g_malloc_calls = g_malloc_live = 0;
    check([fmt stringFromDate:d0 toDate:d1] == nil && g_malloc_calls == 0, "ICU INT32_MAX overflow returns nil");
    g_overflow_once = 1; g_overflow_len = 0;
    g_malloc_calls = g_malloc_live = 0;
    check([fmt stringFromDate:d0 toDate:d1] == nil && g_malloc_calls == 0, "ICU zero-length overflow returns nil");
    g_neg_len = 1;
    check([fmt stringFromDate:d0 toDate:d1] == nil, "ICU negative length returns nil");
    g_neg_len = 0;

    [fmt release];
    mock_drain_pool();
    printf("PASS=%d FAIL=%d malloc_live=%d\n", g_pass, g_fail, g_malloc_live);
    return g_fail ? 1 : 0;
}
