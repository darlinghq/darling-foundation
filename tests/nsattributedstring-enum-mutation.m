// Copyright (C) 2026 Darling Team
//
// An enumeration of a mutable attributed string goes on after the block has changed the text of the range it was
// given: with the text following that range, adjusted for the change in length, as documented for
// -enumerateAttribute:inRange:options:usingBlock: and -enumerateAttributesInRange:options:usingBlock:.
// No ARC; the enumeration cases need blocks.
#import <Foundation/Foundation.h>
#include <stdio.h>

static int failures = 0;

static void expect(const char *name, BOOL ok)
{
    printf("%s: %s\n", ok ? "PASS" : "FAIL", name);
    if (!ok) {
        failures++;
    }
}

#if __BLOCKS__
static NSString *const Tag = @"Tag";

// "aaabbbccc", each run of three tagged with its own letter; `tags` may repeat one.
static NSMutableAttributedString *runs(const char *tags)
{
    NSMutableAttributedString *text = [[[NSMutableAttributedString alloc] initWithString:@"aaabbbccc"] autorelease];
    for (NSUInteger i = 0; i < 3; i++) {
        [text addAttribute:Tag value:[NSString stringWithFormat:@"%c", tags[i]] range:NSMakeRange(i * 3, 3)];
    }
    return text;
}

typedef void (^Edit)(NSMutableAttributedString *text, NSRange range);

// The ranges the block is given, as "location,length;", while it edits each one.
static NSString *visit(NSMutableAttributedString *text, NSRange range, NSAttributedStringEnumerationOptions options,
                       BOOL oneAttribute, Edit edit)
{
    NSMutableString *seen = [NSMutableString string];
    __block int calls = 0;
    void (^step)(NSRange, BOOL *) = ^(NSRange run, BOOL *stop) {
        [seen appendFormat:@"%lu,%lu;", (unsigned long)run.location, (unsigned long)run.length];
        edit(text, run);
        if (++calls == 10) {
            *stop = YES;
        }
    };
    @try {
        if (oneAttribute) {
            [text enumerateAttribute:Tag inRange:range options:options
                          usingBlock:^(id value, NSRange run, BOOL *stop) { step(run, stop); }];
        } else {
            [text enumerateAttributesInRange:range options:options
                                  usingBlock:^(NSDictionary *attrs, NSRange run, BOOL *stop) { step(run, stop); }];
        }
    } @catch (NSException *exception) {
        [seen appendFormat:@"raised %@", [exception name]];
    }
    return seen;
}

static void check(const char *what, BOOL oneAttribute)
{
    Edit delete = ^(NSMutableAttributedString *text, NSRange range) { [text deleteCharactersInRange:range]; };
    Edit grow = ^(NSMutableAttributedString *text, NSRange range) {
        NSRange last = NSMakeRange(NSMaxRange(range) - 1, 1);
        [text replaceCharactersInRange:last
                            withString:[[[text string] substringWithRange:last] stringByAppendingString:@"+"]];
    };
    Edit deleteB = ^(NSMutableAttributedString *text, NSRange range) {
        if ([[[text string] substringWithRange:range] isEqualToString:@"bbb"]) {
            [text deleteCharactersInRange:range];
        }
    };
    char name[128];
#define EXPECT_RUNS(label, result, wanted, mutated, left) \
    do { \
        NSString *got = (result); \
        snprintf(name, sizeof(name), "%s, %s", what, label); \
        expect(name, [got isEqualToString:wanted] && [[mutated string] isEqualToString:left]); \
    } while (0)

    NSMutableAttributedString *text = runs("abc");
    EXPECT_RUNS("deleting every range", visit(text, NSMakeRange(0, 9), 0, oneAttribute, delete),
                @"0,3;0,3;0,3;", text, @"");

    text = runs("abc");
    EXPECT_RUNS("deleting every range, effective ranges",
                visit(text, NSMakeRange(0, 9), NSAttributedStringEnumerationLongestEffectiveRangeNotRequired,
                      oneAttribute, delete),
                @"0,3;0,3;0,3;", text, @"");

    text = runs("abc");
    EXPECT_RUNS("deleting inside a subrange", visit(text, NSMakeRange(3, 3), 0, oneAttribute, delete),
                @"3,3;", text, @"aaaccc");

    text = runs("aba");
    EXPECT_RUNS("equal neighbours of a deleted range stay apart",
                visit(text, NSMakeRange(0, 9), 0, oneAttribute, deleteB), @"0,3;3,3;3,3;", text, @"aaaccc");

    text = runs("aba");
    EXPECT_RUNS("equal neighbours stay apart in reverse",
                visit(text, NSMakeRange(0, 9), NSAttributedStringEnumerationReverse, oneAttribute, deleteB),
                @"6,3;3,3;0,3;", text, @"aaaccc");

    text = runs("abc");
    EXPECT_RUNS("inserting after every range",
                visit(text, NSMakeRange(0, 9), 0, oneAttribute, grow), @"0,3;4,3;8,3;", text, @"aaa+bbb+ccc+");

    text = runs("abc");
    EXPECT_RUNS("deleting every range in reverse",
                visit(text, NSMakeRange(0, 9), NSAttributedStringEnumerationReverse, oneAttribute, delete),
                @"6,3;3,3;0,3;", text, @"");
#undef EXPECT_RUNS
}

#endif /* __BLOCKS__ */

int main(void)
{
    setvbuf(stdout, NULL, _IONBF, 0);
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
#if __BLOCKS__
    check("enumerateAttribute:", YES);
    check("enumerateAttributesInRange:", NO);
#endif
    [pool drain];
    printf("%s\n", failures ? "FAILED" : "ALL PASSED");
    return failures != 0;
}
