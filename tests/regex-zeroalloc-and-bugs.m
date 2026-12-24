// SPDX-License-Identifier: GPL-3.0-or-later
// Darling guest regression test for NSRegularExpression bugs and zero-alloc paths.
#import <Foundation/Foundation.h>
#include <stdio.h>
#include <string.h>

static int failures;
#define CHECK(cond) do { if (!(cond)) { printf("FAIL line %d: %s\n", __LINE__, #cond); failures++; } } while (0)

int main(void)
{
    @autoreleasepool
    {
        // escapedPatternForString: all 15 metacharacters, no-meta, empty, nil, IgnoreMetacharacters.
        NSString *meta = @"$^*()+[]{}\\|./?";
        NSString *escaped = [NSRegularExpression escapedPatternForString:meta];
        CHECK([escaped isEqualToString:@"\\$\\^\\*\\(\\)\\+\\[\\]\\{\\}\\\\\\|\\.\\/\\?"]);
        CHECK([[NSRegularExpression escapedPatternForString:@"plain"] isEqualToString:@"plain"]);
        CHECK([[NSRegularExpression escapedPatternForString:@""] isEqualToString:@""]);
        CHECK([NSRegularExpression escapedPatternForString:nil] == nil);

        NSError *err = nil;
        NSRegularExpression *lit = [NSRegularExpression regularExpressionWithPattern:@"a?b+c"
            options:NSRegularExpressionIgnoreMetacharacters error:&err];
        CHECK(lit != nil && err == nil);
        CHECK([lit numberOfMatchesInString:@"axb a?b+c a?bc" options:0 range:NSMakeRange(0, 14)] == 1);
        NSRegularExpression *copied = [lit copy];
        CHECK(copied == lit);
        [copied release];

        err = nil;
        NSRegularExpression *litFlags = [NSRegularExpression regularExpressionWithPattern:@"a b # c"
            options:(NSRegularExpressionIgnoreMetacharacters | NSRegularExpressionAllowCommentsAndWhitespace) error:&err];
        CHECK(litFlags != nil && err == nil);
        CHECK([litFlags numberOfMatchesInString:@"ab a b # c" options:0 range:NSMakeRange(0, 10)] == 1);

        // replacementStringForResult: offset, $0x, unmatched optional group, matched empty capture, multi-digit, escapes.
        NSRegularExpression *opt = [NSRegularExpression regularExpressionWithPattern:@"(a)(b)?" options:0 error:NULL];
        NSTextCheckingResult *m = [opt firstMatchInString:@"xxayy" options:0 range:NSMakeRange(0, 5)];
        CHECK(m != nil);
        CHECK([[opt replacementStringForResult:m inString:@"xxayy" offset:0 template:@"$0x-$1-$2-end"]
               isEqualToString:@"ax-a--end"]);
        NSTextCheckingResult *mOff = [opt firstMatchInString:@"ayy" options:0 range:NSMakeRange(0, 3)];
        CHECK([[opt replacementStringForResult:mOff inString:@"ZZayy" offset:2 template:@"$0-$1"]
               isEqualToString:@"a-a"]);
        CHECK([[opt replacementStringForResult:m inString:@"ayy" offset:-2 template:@"$0-$1"]
               isEqualToString:@"a-a"]);
        NSRegularExpression *emptyCap = [NSRegularExpression regularExpressionWithPattern:@"(a)()" options:0 error:NULL];
        NSTextCheckingResult *mEmpty = [emptyCap firstMatchInString:@"ZZayy" options:0 range:NSMakeRange(0, 5)];
        CHECK([[emptyCap replacementStringForResult:mEmpty inString:@"ZZayy" offset:0 template:@"<$1|$2|$00|$01>"]
               isEqualToString:@"<a||a|a>"]);
        CHECK([[opt replacementStringForResult:mOff inString:@"ayy" offset:0 template:@"\\\\$1|\\$1|\\\\\\$1|$|\\"]
               isEqualToString:@"\\a|$1|\\$1|$|\\"]);
        CHECK([[opt replacementStringForResult:mOff inString:@"ayy" offset:0 template:@"$10"]
               isEqualToString:@"a0"]);

        // >16 capture groups (avoids VLA stack overflow and tests multi-digit $10).
        NSMutableString *pat20 = [NSMutableString string];
        NSMutableString *txt20 = [NSMutableString string];
        for (int i = 0; i < 20; i++) {
            [pat20 appendString:@"([a-z])"];
            [txt20 appendFormat:@"%c", 'a' + i];
        }
        NSRegularExpression *re20 = [NSRegularExpression regularExpressionWithPattern:pat20 options:0 error:NULL];
        CHECK(re20 != nil && [re20 numberOfCaptureGroups] == 20);
        NSTextCheckingResult *m20 = [re20 firstMatchInString:txt20 options:0 range:NSMakeRange(0, [txt20 length])];
        CHECK(m20 != nil);
        CHECK([[re20 replacementStringForResult:m20 inString:txt20 offset:0 template:@"$10-$20-$2"]
               isEqualToString:@"j-t-b"]);

        // Zero-length match replacements (^, $, lookahead) and nil template exception.
        NSRegularExpression *startRe = [NSRegularExpression regularExpressionWithPattern:@"^" options:0 error:NULL];
        CHECK([[startRe stringByReplacingMatchesInString:@"abc" options:0 range:NSMakeRange(0, 3) withTemplate:@">"]
               isEqualToString:@">abc"]);
        NSMutableString *mut = [NSMutableString stringWithString:@"abc"];
        NSUInteger n = [startRe replaceMatchesInString:mut options:0 range:NSMakeRange(0, 3) withTemplate:@">"];
        CHECK(n == 1 && [mut isEqualToString:@">abc"]);

        NSRegularExpression *endRe = [NSRegularExpression regularExpressionWithPattern:@"$" options:0 error:NULL];
        CHECK([[endRe stringByReplacingMatchesInString:@"abc" options:0 range:NSMakeRange(0, 3) withTemplate:@"!"]
               isEqualToString:@"abc!"]);

        NSRegularExpression *laRe = [NSRegularExpression regularExpressionWithPattern:@"(?=b)" options:0 error:NULL];
        CHECK([[laRe stringByReplacingMatchesInString:@"abcb" options:0 range:NSMakeRange(0, 4) withTemplate:@"_"]
               isEqualToString:@"a_bc_b"]);

        BOOL threw = NO;
        @try {
            (void)[startRe stringByReplacingMatchesInString:@"abc" options:0 range:NSMakeRange(0, 3) withTemplate:nil];
        } @catch (NSException *e) {
            threw = [e.name isEqualToString:NSInvalidArgumentException];
        }
        CHECK(threw);

        // Zero matches leaves mutable string unchanged.
        NSMutableString *mutNo = [NSMutableString stringWithString:@"xyz"];
        CHECK([opt replaceMatchesInString:mutNo options:0 range:NSMakeRange(0, 3) withTemplate:@"Q"] == 0);
        CHECK([mutNo isEqualToString:@"xyz"]);
    }
    if (failures != 0) {
        printf("%d failures\n", failures);
        return 1;
    }
    printf("PASS: NSRegularExpression regressions\n");
    return 0;
}
