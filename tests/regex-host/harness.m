/* SPDX-License-Identifier: GPL-3.0-or-later */
/* Host unit test harness compiling real NSRegularExpression.m against real system ICU. */
#import "mock.h"
#import "mock-impl.inc"

/* Intercept malloc/free and ICU entry points only inside NSRegularExpression.m. */
#define malloc(n) test_malloc(n)
#define free(p) test_free(p)
#undef uregex_open
#undef uregex_clone
#undef uregex_close
#undef uregex_groupCount
#define uregex_open test_uregex_open
#define uregex_clone test_uregex_clone
#define uregex_close test_uregex_close
#define uregex_groupCount test_uregex_groupCount
#import "nsregex_body.inc"
#undef malloc
#undef free
#undef uregex_open
#undef uregex_clone
#undef uregex_close
#undef uregex_groupCount

static int g_pass = 0, g_fail = 0;
#define CHECK(c) do { if (c) g_pass++; else { printf("FAIL line %d: %s\n", __LINE__, #c); g_fail++; } } while (0)

static BOOL throws_exc(NSString *expected, void (^work)(void)) {
    @try { work(); }
    @catch (NSException *e) { return [[e name] isEqualToString:expected]; }
    return NO;
}

int main(void) {
    memcpy(_NSConcreteStackBlock, [NSObject class], sizeof(void *) * 10);

    /* 1. escapedPatternForString: all 15 metacharacters, no-meta, empty, nil, zero-malloc short path */
    g_mallocs = 0; g_live_mallocs = 0; g_hide_fast_chars = 1;
    NSString *meta = (NSString *)@"$^*()+[]{}\\|./?";
    NSString *esc = [NSRegularExpression escapedPatternForString:meta];
    CHECK([esc isEqualToString:(NSString *)@"\\$\\^\\*\\(\\)\\+\\[\\]\\{\\}\\\\\\|\\.\\/\\?"]);
    CHECK([[NSRegularExpression escapedPatternForString:(NSString *)@"plain"] isEqualToString:(NSString *)@"plain"]);
    CHECK([[NSRegularExpression escapedPatternForString:(NSString *)@""] isEqualToString:(NSString *)@""]);
    CHECK([NSRegularExpression escapedPatternForString:nil] == nil);
    CHECK(g_mallocs == 0);
    g_hide_fast_chars = 0;

    /* Fast path CFStringGetCharactersPtr != NULL on NSString */
    NSString *fastMeta = [NSString stringWithUTF8String:"a?b"];
    CHECK([[NSRegularExpression escapedPatternForString:fastMeta] isEqualToString:(NSString *)@"a\\?b"]);
    [fastMeta release];

    /* 2. initWithPattern: IgnoreMetacharacters (+AllowCommentsAndWhitespace), empty pattern, copyWithZone:, dealloc _pattern leak */
    NSError *err = nil;
    NSString *litPat = [NSString stringWithUTF8String:"a?b+c"];
    litPat->_isPat = 1; g_pattern_live++;
    NSRegularExpression *lit = [NSRegularExpression regularExpressionWithPattern:litPat
        options:NSRegularExpressionIgnoreMetacharacters error:&err];
    [litPat release];
    CHECK(lit != nil && err == nil);
    CHECK([lit numberOfMatchesInString:(NSString *)@"axb a?b+c a?bc" options:0 range:NSMakeRange(0, 14)] == 1);
    err = nil;
    NSRegularExpression *litFlags = [NSRegularExpression regularExpressionWithPattern:(NSString *)@"a b # c"
        options:(NSRegularExpressionIgnoreMetacharacters | NSRegularExpressionAllowCommentsAndWhitespace) error:&err];
    CHECK(litFlags != nil && err == nil);
    CHECK([litFlags numberOfMatchesInString:(NSString *)@"ab a b # c" options:0 range:NSMakeRange(0, 10)] == 1);
    CHECK([litFlags firstMatchInString:(NSString *)@"a b # c" options:0 range:NSMakeRange(0, 7)].range.location == 0);
    [litFlags release];
    NSRegularExpression *copied = [lit copy];
    CHECK(copied == lit);
    [copied release];
    err = nil;
    NSRegularExpression *emptyRe = [NSRegularExpression regularExpressionWithPattern:(NSString *)@"" options:0 error:&err];
    CHECK(emptyRe == nil && err != nil && err->_code == U_ILLEGAL_ARGUMENT_ERROR);
    CHECK(g_mallocs == 0);

    /* Invalid pattern error path cleans up cleanly */
    err = nil;
    NSRegularExpression *bad = [NSRegularExpression regularExpressionWithPattern:(NSString *)@"(unclosed" options:0 error:&err];
    CHECK(bad == nil && err != nil);
    CHECK(throws_exc(NSInvalidArgumentException, ^{
        (void)[NSRegularExpression regularExpressionWithPattern:nil options:0 error:NULL];
    }));

    /* 3. Zero-malloc short text matching with non-contiguous stack buffer */
    NSRegularExpression *opt = [NSRegularExpression regularExpressionWithPattern:(NSString *)@"(a)(b)?" options:0 error:NULL];
    g_mallocs = 0; g_hide_fast_chars = 1;
    NSTextCheckingResult *m = [opt firstMatchInString:(NSString *)@"xxayy" options:0 range:NSMakeRange(0, 5)];
    CHECK(m != nil && [m range].location == 2 && [m range].length == 1);
    CHECK(g_mallocs == 0);
    g_hide_fast_chars = 0;

    /* 4. replacementStringForResult: offset, $0x, unmatched optional group, matched empty capture, multi-digit, escapes */
    g_mallocs = 0;
    CHECK([[opt replacementStringForResult:m inString:(NSString *)@"xxayy" offset:0 template:(NSString *)@"$0x-$1-$2-end"]
           isEqualToString:(NSString *)@"ax-a--end"]);
    NSTextCheckingResult *mOff = [opt firstMatchInString:(NSString *)@"ayy" options:0 range:NSMakeRange(0, 3)];
    CHECK([[opt replacementStringForResult:mOff inString:(NSString *)@"ZZayy" offset:2 template:(NSString *)@"$0-$1"]
           isEqualToString:(NSString *)@"a-a"]);
    CHECK([[opt replacementStringForResult:mOff inString:(NSString *)@"ayy" offset:0 template:(NSString *)@"\\\\$1|\\$1|\\\\\\$1|$|\\"]
           isEqualToString:(NSString *)@"\\a|$1|\\$1|$|\\"]);
    CHECK([[opt replacementStringForResult:mOff inString:(NSString *)@"ayy" offset:0 template:(NSString *)@"$10"]
           isEqualToString:(NSString *)@"a0"]);
    CHECK(throws_exc(NSRangeException, ^{
        (void)[opt replacementStringForResult:mOff inString:(NSString *)@"ayy" offset:10 template:(NSString *)@"$0"];
    }));
    CHECK(g_mallocs == 0);

    /* 5. >16 capture groups (heap fallback freed cleanly) & multi-digit $10/$20 */
    NSMutableString *pat20 = [NSMutableString string];
    NSMutableString *txt20 = [NSMutableString string];
    for (int i = 0; i < 20; i++) {
        char ch = (char)('a' + i);
        [pat20 appendString:(NSString *)@"([a-z])"];
        NSString *one = [NSString stringWithCharacters:&(unichar){(unichar)ch} length:1];
        [txt20 appendString:one];
    }
    NSRegularExpression *re20 = [NSRegularExpression regularExpressionWithPattern:pat20 options:0 error:NULL];
    CHECK(re20 != nil && [re20 numberOfCaptureGroups] == 20);
    NSTextCheckingResult *m20 = [re20 firstMatchInString:txt20 options:0 range:NSMakeRange(0, [txt20 length])];
    CHECK(m20 != nil);
    CHECK([[re20 replacementStringForResult:m20 inString:txt20 offset:0 template:(NSString *)@"$10-$20-$2"]
           isEqualToString:(NSString *)@"j-t-b"]);

    /* 6. Zero-length replacements (^, $, lookahead), ReportCompletion, nil template, 0-match fast path */
    NSRegularExpression *startRe = [NSRegularExpression regularExpressionWithPattern:(NSString *)@"^" options:0 error:NULL];
    CHECK([[startRe stringByReplacingMatchesInString:(NSString *)@"abc" options:0 range:NSMakeRange(0, 3) withTemplate:(NSString *)@">"]
           isEqualToString:(NSString *)@">abc"]);
    NSMutableString *mut = [NSMutableString stringWithString:(NSString *)@"abc"];
    CHECK([startRe replaceMatchesInString:mut options:0 range:NSMakeRange(0, 3) withTemplate:(NSString *)@">"] == 1);
    CHECK([mut isEqualToString:(NSString *)@">abc"]);
    NSRegularExpression *endRe = [NSRegularExpression regularExpressionWithPattern:(NSString *)@"$" options:0 error:NULL];
    CHECK([[endRe stringByReplacingMatchesInString:(NSString *)@"abc" options:0 range:NSMakeRange(0, 3) withTemplate:(NSString *)@"!"]
           isEqualToString:(NSString *)@"abc!"]);
    NSRegularExpression *laRe = [NSRegularExpression regularExpressionWithPattern:(NSString *)@"(?=b)" options:0 error:NULL];
    CHECK([[laRe stringByReplacingMatchesInString:(NSString *)@"abcb" options:0 range:NSMakeRange(0, 4) withTemplate:(NSString *)@"_"]
           isEqualToString:(NSString *)@"a_bc_b"]);
    CHECK([[laRe stringByReplacingMatchesInString:(NSString *)@"abcb" options:NSMatchingReportCompletion range:NSMakeRange(0, 4) withTemplate:(NSString *)@"_"]
           isEqualToString:(NSString *)@"a_bc_b"]);
    CHECK(throws_exc(NSInvalidArgumentException, ^{
        (void)[startRe stringByReplacingMatchesInString:(NSString *)@"abc" options:0 range:NSMakeRange(0, 3) withTemplate:nil];
    }));
    NSMutableString *mutNo = [NSMutableString stringWithString:(NSString *)@"xyz"];
    CHECK([opt replaceMatchesInString:mutNo options:0 range:NSMakeRange(0, 3) withTemplate:(NSString *)@"Q"] == 0);
    CHECK([mutNo isEqualToString:(NSString *)@"xyz"]);

    /* 7. uregex_groupCount failure does not cause UINTPTR_MAX VLA crash */
    g_fail_group_count = 1;
    CHECK([opt numberOfCaptureGroups] == 0);
    CHECK([opt numberOfMatchesInString:(NSString *)@"abc" options:0 range:NSMakeRange(0, 3)] == 0);
    g_fail_group_count = 0;

    /* 8. Progress callback actually fires (non-matching scan) and stops early + exception unwind */
    #include "harness-extra.inc"

    /* Release patterns explicitly to verify dealloc releases _pattern and _internal */
    [lit release]; [opt release]; [re20 release]; [startRe release]; [endRe release]; [laRe release];
    CHECK(g_pattern_live == 0);
    CHECK(g_uregex_live == 0);
    CHECK(g_live_mallocs == 0);
    CHECK(g_dead_msgs == 0);

    printf("PASS=%d FAIL=%d live_mallocs=%ld uregex_live=%ld pattern_live=%ld dead_msgs=%ld\n",
           g_pass, g_fail, g_live_mallocs, g_uregex_live, g_pattern_live, g_dead_msgs);
    return g_fail ? 1 : 0;
}
