// Copyright (C) 2026 Lubos Dolezel
#import <Foundation/Foundation.h>
#include <assert.h>
#include <stdio.h>

static NSTextCheckingResult *firstMatch(NSString *pattern, NSString *input)
{
    NSRegularExpression *expression = [NSRegularExpression
        regularExpressionWithPattern:pattern options:0 error:NULL];
    assert(expression != nil);
    NSTextCheckingResult *result = [expression firstMatchInString:input
        options:0 range:NSMakeRange(0, input.length)];
    assert(result != nil);
    return result;
}

int main(void)
{
    @autoreleasepool
    {
        NSRange absent = NSMakeRange(NSNotFound, 0);
        NSTextCheckingResult *simple = firstMatch(@"(?<token>abc)", @"😀abc");
        assert(NSEqualRanges([simple rangeWithName:@"token"], NSMakeRange(2, 3)));
        assert(NSEqualRanges([simple rangeWithName:@"Token"], absent));
        assert(NSEqualRanges([simple rangeWithName:@""], absent));
        assert(NSEqualRanges([simple rangeWithName:@"tökén"], absent));
        unichar nameWithNull[] = {'t', 'o', 'k', 'e', 'n', 0, 'x'};
        NSString *embeddedNull = [NSString stringWithCharacters:nameWithNull length:7];
        assert(NSEqualRanges([simple rangeWithName:embeddedNull], absent));

        NSTextCheckingResult *spell = [NSTextCheckingResult spellCheckingResultWithRange:NSMakeRange(4, 3)];
        assert(NSEqualRanges([spell rangeWithName:@"token"], absent));

        NSTextCheckingResult *extended = firstMatch(@"(a)(b)(?<optional>c)?(?<empty>)", @"ab");
        assert(NSEqualRanges([extended rangeWithName:@"optional"], absent));
        assert(NSEqualRanges([extended rangeWithName:@"empty"], NSMakeRange(2, 0)));

        NSTextCheckingResult *complex = firstMatch(@"(a)(b)(c)(d)(e)(f)(g)(?<last>h)", @"abcdefgh");
        assert(NSEqualRanges([complex rangeWithName:@"last"], [complex rangeAtIndex:8]));
        NSTextCheckingResult *adjusted = [complex resultByAdjustingRangesWithOffset:10];
        assert(NSEqualRanges([adjusted rangeWithName:@"last"], NSMakeRange(17, 1)));
    }
    puts("Named capture ranges passed");
    return 0;
}
