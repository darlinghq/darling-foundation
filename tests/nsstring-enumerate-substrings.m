// Copyright (C) 2026 Darling Team
//
// Guest test: -[NSString enumerateSubstringsInRange:options:usingBlock:] and -enumerateLinesUsingBlock:. The low byte
// of the options is the enumeration unit, not a set of flags; words used to abort inside the tokenizer, lines never
// matched, Reverse and SubstringNotRequired were ignored and enclosingRange was the substring.
#import <Foundation/Foundation.h>

static int failures;

static void report(const char *name, BOOL ok)
{
    printf("%s: %s\n", ok ? "PASS" : "FAIL", name);
    if (!ok)
        failures++;
}

// One entry per callback: "substring@loc,len/enclosingLoc,enclosingLen"; a nil substring prints as "(nil)".
static NSString *enumerateRange(NSString *string, NSRange range, NSStringEnumerationOptions opts, NSUInteger stopAfter)
{
    NSMutableArray *entries = [NSMutableArray array];
    [string enumerateSubstringsInRange:range options:opts usingBlock:^(NSString *substring, NSRange sub, NSRange enclosing, BOOL *stop) {
        [entries addObject:[NSString stringWithFormat:@"%@@%lu,%lu/%lu,%lu", substring ? substring : @"(nil)",
                            (unsigned long)sub.location, (unsigned long)sub.length,
                            (unsigned long)enclosing.location, (unsigned long)enclosing.length]];
        if (stopAfter != 0 && [entries count] == stopAfter)
            *stop = YES;
    }];
    return [entries componentsJoinedByString:@";"];
}

static void expectEqual(const char *name, NSString *got, NSString *expected)
{
    BOOL ok = [got isEqualToString:expected];
    printf("%s: %s\n", ok ? "PASS" : "FAIL", name);
    if (!ok)
    {
        printf("  got:      %s\n  expected: %s\n", [got UTF8String], [expected UTF8String]);
        failures++;
    }
}

static NSString *wholeString(NSString *string, NSStringEnumerationOptions opts)
{
    return enumerateRange(string, NSMakeRange(0, [string length]), opts, 0);
}

int main(void)
{
    @autoreleasepool {
        NSString *words = @"one two  three";
        expectEqual("words and their enclosing ranges", wholeString(words, NSStringEnumerationByWords),
              @"one@0,3/0,4;two@4,3/4,5;three@9,5/9,5");
        expectEqual("words skip punctuation and spaces, keep digits", wholeString(@"Hello, world! 42", NSStringEnumerationByWords),
              @"Hello@0,5/0,7;world@7,5/7,7;42@14,2/14,2");
        expectEqual("words, reverse", wholeString(words, NSStringEnumerationByWords | NSStringEnumerationReverse),
              @"three@9,5/9,5;two@4,3/4,5;one@0,3/0,4");
        expectEqual("words, localized", wholeString(words, NSStringEnumerationByWords | NSStringEnumerationLocalized),
              @"one@0,3/0,4;two@4,3/4,5;three@9,5/9,5");
        expectEqual("words in a sub-range", enumerateRange(@"one two three", NSMakeRange(4, 3), NSStringEnumerationByWords, 0),
              @"two@4,3/4,3");

        expectEqual("sentences", wholeString(@"Hi. Bye! Ok?", NSStringEnumerationBySentences),
              @"Hi. @0,4/0,4;Bye! @4,5/4,5;Ok?@9,3/9,3");

        NSString *mixed = @"a\nb\r\nc";
        expectEqual("lines with enclosing ranges including \\r\\n", wholeString(mixed, NSStringEnumerationByLines),
              @"a@0,1/0,2;b@2,1/2,3;c@5,1/5,1");
        expectEqual("paragraphs with enclosing ranges including \\r\\n", wholeString(mixed, NSStringEnumerationByParagraphs),
              @"a@0,1/0,2;b@2,1/2,3;c@5,1/5,1");
        expectEqual("lines, reverse", wholeString(mixed, NSStringEnumerationByLines | NSStringEnumerationReverse),
              @"c@5,1/5,1;b@2,1/2,3;a@0,1/0,2");
        expectEqual("a trailing terminator adds no empty line", wholeString(@"a\n", NSStringEnumerationByLines), @"a@0,1/0,2");
        expectEqual("an empty line is reported", wholeString(@"a\n\nb", NSStringEnumerationByLines),
              @"a@0,1/0,2;@2,0/2,1;b@3,1/3,1");
        NSString *separator = [NSString stringWithFormat:@"a%Cb", (unichar)0x2028];
        expectEqual("U+2028 ends a line", wholeString(separator, NSStringEnumerationByLines), @"a@0,1/0,2;b@2,1/2,1");
        expectEqual("U+2028 does not end a paragraph", wholeString(separator, NSStringEnumerationByParagraphs),
              [NSString stringWithFormat:@"a%Cb@0,3/0,3", (unichar)0x2028]);
        expectEqual("lines in a sub-range", enumerateRange(mixed, NSMakeRange(2, 3), NSStringEnumerationByLines, 0), @"b@2,1/2,3");

        NSString *composed = [NSString stringWithFormat:@"e%Cx%C%C", (unichar)0x0301, (unichar)0xD83D, (unichar)0xDE00];
        expectEqual("composed character sequences", wholeString(composed, NSStringEnumerationByComposedCharacterSequences),
              [NSString stringWithFormat:@"e%C@0,2/0,2;x@2,1/2,1;%C%C@3,2/3,2", (unichar)0x0301, (unichar)0xD83D, (unichar)0xDE00]);
        expectEqual("composed character sequences, reverse",
              wholeString(composed, NSStringEnumerationByComposedCharacterSequences | NSStringEnumerationReverse),
              [NSString stringWithFormat:@"%C%C@3,2/3,2;x@2,1/2,1;e%C@0,2/0,2", (unichar)0xD83D, (unichar)0xDE00, (unichar)0x0301]);
        expectEqual("caret positions", enumerateRange(composed, NSMakeRange(0, [composed length]), (NSStringEnumerationOptions)5, 0),
              wholeString(composed, NSStringEnumerationByComposedCharacterSequences));
        expectEqual("deletion clusters", enumerateRange(composed, NSMakeRange(0, [composed length]), (NSStringEnumerationOptions)6, 0),
              wholeString(composed, NSStringEnumerationByComposedCharacterSequences));

        expectEqual("SubstringNotRequired passes nil", wholeString(mixed, NSStringEnumerationByLines | NSStringEnumerationSubstringNotRequired),
              @"(nil)@0,1/0,2;(nil)@2,1/2,3;(nil)@5,1/5,1");
        expectEqual("SubstringNotRequired with words", wholeString(words, NSStringEnumerationByWords | NSStringEnumerationSubstringNotRequired),
              @"(nil)@0,3/0,4;(nil)@4,3/4,5;(nil)@9,5/9,5");

        expectEqual("stop after 2 lines", enumerateRange(@"a\nb\nc\nd", NSMakeRange(0, 7), NSStringEnumerationByLines, 2),
              @"a@0,1/0,2;b@2,1/2,2");
        expectEqual("stop after 2 words", enumerateRange(words, NSMakeRange(0, [words length]), NSStringEnumerationByWords, 2),
              @"one@0,3/0,4;two@4,3/4,5");
        expectEqual("stop after 2 composed sequences, reverse",
              enumerateRange(@"abc", NSMakeRange(0, 3), NSStringEnumerationByComposedCharacterSequences | NSStringEnumerationReverse, 2),
              @"c@2,1/2,1;b@1,1/1,1");

        expectEqual("empty string, lines", wholeString(@"", NSStringEnumerationByLines), @"");
        expectEqual("empty string, words", wholeString(@"", NSStringEnumerationByWords), @"");
        expectEqual("empty string, sentences", wholeString(@"", NSStringEnumerationBySentences), @"");
        expectEqual("empty string, composed", wholeString(@"", NSStringEnumerationByComposedCharacterSequences), @"");

        // Expectations below marked P42 are the answers of a macOS 26.1 probe: enclosing ranges of words tile the
        // enumerated range, so the first word's enclosing range starts at the range start.
        expectEqual("P42 words, leading spaces", wholeString(@"  hi there", NSStringEnumerationByWords),
                    @"hi@2,2/0,5;there@5,5/5,5");
        expectEqual("P42 words, leading punctuation", wholeString(@"(one) two.", NSStringEnumerationByWords),
                    @"one@1,3/0,6;two@6,3/6,4");
        expectEqual("P42 words, comma", wholeString(@"one, two", NSStringEnumerationByWords),
                    @"one@0,3/0,5;two@5,3/5,3");
        expectEqual("P42 words, range starts in a space",
                    enumerateRange(@"one two three", NSMakeRange(3, 6), NSStringEnumerationByWords, 0),
                    @"two@4,3/3,5;t@8,1/8,1");
        expectEqual("P42 words, range cuts words", enumerateRange(@"one two three", NSMakeRange(5, 5), NSStringEnumerationByWords, 0),
                    @"wo@5,2/5,3;th@8,2/8,2");
        expectEqual("P42 words, range cuts words, reverse",
                    enumerateRange(@"one two three", NSMakeRange(5, 5), NSStringEnumerationByWords | NSStringEnumerationReverse, 0),
                    @"th@8,2/8,2;wo@5,2/5,3");
        expectEqual("P42 words, reverse keeps the ranges", wholeString(@"one two three", NSStringEnumerationByWords | NSStringEnumerationReverse),
                    @"three@8,5/8,5;two@4,3/4,4;one@0,3/0,4");
        expectEqual("P42 sentences, leading spaces", wholeString(@"  Hi. Bye", NSStringEnumerationBySentences),
                    @"  Hi. @0,6/0,6;Bye@6,3/6,3");
        NSString *terminated = @"a\nb\r\nc\n";
        expectEqual("P42 lines with a trailing terminator", wholeString(terminated, NSStringEnumerationByLines),
                    @"a@0,1/0,2;b@2,1/2,3;c@5,1/5,2");
        expectEqual("P42 paragraphs with a trailing terminator", wholeString(terminated, NSStringEnumerationByParagraphs),
                    @"a@0,1/0,2;b@2,1/2,3;c@5,1/5,2");
        expectEqual("P42 lines, range starts inside a CRLF", enumerateRange(terminated, NSMakeRange(4, 3), NSStringEnumerationByLines, 0),
                    @"@4,0/4,1;c@5,1/5,2");
        // Not from the probe (P42 ran lines only): Darling's expectation, mirroring the lines case above.
        expectEqual("paragraphs, range starts inside a CRLF", enumerateRange(terminated, NSMakeRange(4, 3), NSStringEnumerationByParagraphs, 0),
                    @"@4,0/4,1;c@5,1/5,2");
        expectEqual("P42 SubstringNotRequired with words", wholeString(@"one two three", NSStringEnumerationByWords | NSStringEnumerationSubstringNotRequired),
                    @"(nil)@0,3/0,4;(nil)@4,3/4,4;(nil)@8,5/8,5");

        __block NSMutableArray *lines = [NSMutableArray array];
        [@"x\ny\r\nz" enumerateLinesUsingBlock:^(NSString *line, BOOL *stop) {
            [lines addObject:line];
        }];
        expectEqual("enumerateLinesUsingBlock:", [lines componentsJoinedByString:@"|"], @"x|y|z");
        [lines removeAllObjects];
        [@"x\ny\r\nz" enumerateLinesUsingBlock:^(NSString *line, BOOL *stop) {
            [lines addObject:line];
            *stop = YES;
        }];
        expectEqual("enumerateLinesUsingBlock: stops", [lines componentsJoinedByString:@"|"], @"x");

        BOOL raised = NO;
        @try {
            [@"abc" enumerateSubstringsInRange:NSMakeRange(0, 3) options:(NSStringEnumerationOptions)7
                                    usingBlock:^(NSString *substring, NSRange sub, NSRange enclosing, BOOL *stop) {}];
        } @catch (NSException *e) {
            raised = [[e name] isEqualToString:NSInvalidArgumentException];
        }
        report("an unknown unit raises NSInvalidArgumentException", raised);

        raised = NO;
        @try {
            [@"one two three" enumerateSubstringsInRange:NSMakeRange(10, 10) options:NSStringEnumerationByWords
                                    usingBlock:^(NSString *substring, NSRange sub, NSRange enclosing, BOOL *stop) {}];
        } @catch (NSException *e) {
            raised = [[e name] isEqualToString:NSRangeException];
        }
        report("an out of range range raises NSRangeException", raised);
    }
    printf("%s\n", failures == 0 ? "ALL PASS" : "FAILURES");
    return failures == 0 ? 0 : 1;
}
