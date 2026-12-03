// Copyright (C) 2026 Lubos Dolezel
//
// Guest test: NSLinguisticTagger over plain text. DEVONthink and other applications tag text with it; the class used to log
// "STUB" and answer nil for everything, so an application got no tokens at all. Documented, and checked here: the units word,
// sentence, paragraph and document; the omit options; the token type (word, punctuation, whitespace) of word tokens; the lexical
// class of punctuation and whitespace tokens and of a number; the exception for a range outside the string. GUESS (marked in
// NSLinguisticTagger.m, not confirmed on a Mac): a word that is not a number is OtherWord, tokens of a word-unit enumeration are
// single punctuation characters and whitespace runs, and the language is the dominant language from CFStringTokenizer, which is nil in Darling today.
// Build: clang -fobjc-arc -framework Foundation linguistic-tagger.m
#import <Foundation/Foundation.h>
#include <stdio.h>

static int failures;
#define CHECK(c) do { if (!(c)) { fprintf(stderr, "FAIL line %d: %s\n", __LINE__, #c); failures++; } } while (0)

static NSLinguisticTagger *tagger(NSString *text) {
    NSLinguisticTagger *t = [[NSLinguisticTagger alloc] initWithTagSchemes:@[ NSLinguisticTagSchemeTokenType, NSLinguisticTagSchemeLexicalClass ] options:0];
    [t setString:text];
    return t;
}

int main(void) {
    @autoreleasepool {
        NSString *text = @"Hello, world. It's 42!\nBye";
        NSLinguisticTagger *t = tagger(text);
        CHECK([[t string] isEqualToString:text]);
        CHECK([[t tagSchemes] count] == 2);

        // word-unit tokens and their token types
        NSArray *ranges = nil;
        NSArray *types = [t tagsInRange:NSMakeRange(0, [text length]) unit:NSLinguisticTaggerUnitWord scheme:NSLinguisticTagSchemeTokenType
                                options:0 tokenRanges:&ranges];
        CHECK([types count] == [ranges count] && [types count] > 8);
        NSMutableArray *words = [NSMutableArray array];
        for (NSUInteger i = 0; i < [types count]; i++) {
            NSString *token = [text substringWithRange:[ranges[i] rangeValue]];
            if ([types[i] isEqual:NSLinguisticTagWord])
                [words addObject:token];
        }
        CHECK(([words isEqualToArray:@[ @"Hello", @"world", @"It's", @"42", @"Bye" ]]));
        CHECK([types containsObject:NSLinguisticTagPunctuation]);
        CHECK([types containsObject:NSLinguisticTagWhitespace]);

        // the tokens tile the range: no gaps, no overlap
        NSUInteger next = 0;
        for (NSValue *v in ranges) {
            CHECK([v rangeValue].location == next);
            next = NSMaxRange([v rangeValue]);
        }
        CHECK(next == [text length]);

        // omit options
        types = [t tagsInRange:NSMakeRange(0, [text length]) unit:NSLinguisticTaggerUnitWord scheme:NSLinguisticTagSchemeTokenType
                       options:NSLinguisticTaggerOmitPunctuation | NSLinguisticTaggerOmitWhitespace | NSLinguisticTaggerOmitOther tokenRanges:&ranges];
        CHECK([types count] == 5);
        for (id type in types)
            CHECK([type isEqual:NSLinguisticTagWord]);
        types = [t tagsInRange:NSMakeRange(0, [text length]) unit:NSLinguisticTaggerUnitWord scheme:NSLinguisticTagSchemeTokenType
                       options:NSLinguisticTaggerOmitWords tokenRanges:nil];
        CHECK(![types containsObject:NSLinguisticTagWord]);

        // lexical classes
        NSMutableDictionary *classes = [NSMutableDictionary dictionary];
        [t enumerateTagsInRange:NSMakeRange(0, [text length]) unit:NSLinguisticTaggerUnitWord scheme:NSLinguisticTagSchemeLexicalClass options:0
                     usingBlock:^(NSString *tag, NSRange token, BOOL *stop) {
            classes[[text substringWithRange:token]] = tag;
        }];
        CHECK([classes[@"."] isEqual:NSLinguisticTagSentenceTerminator]);
        CHECK([classes[@"!"] isEqual:NSLinguisticTagSentenceTerminator]);
        CHECK([classes[@"42"] isEqual:NSLinguisticTagNumber]);
        CHECK([classes[@"\n"] isEqual:NSLinguisticTagParagraphBreak]);
        CHECK([classes[@" "] isEqual:NSLinguisticTagOtherWhitespace]);
        CHECK(classes[@"Hello"] != nil);

        // a single tag and its token range
        NSRange token;
        NSString *tag = [t tagAtIndex:1 unit:NSLinguisticTaggerUnitWord scheme:NSLinguisticTagSchemeTokenType tokenRange:&token];
        CHECK([tag isEqual:NSLinguisticTagWord] && NSEqualRanges(token, NSMakeRange(0, 5)));
        CHECK(NSEqualRanges([t tokenRangeAtIndex:8 unit:NSLinguisticTaggerUnitWord], NSMakeRange(7, 5)));

        // sentence, paragraph and document units
        ranges = nil;
        [t tagsInRange:NSMakeRange(0, [text length]) unit:NSLinguisticTaggerUnitSentence scheme:NSLinguisticTagSchemeTokenType options:0 tokenRanges:&ranges];
        CHECK([ranges count] >= 2);
        ranges = nil;
        [t tagsInRange:NSMakeRange(0, [text length]) unit:NSLinguisticTaggerUnitParagraph scheme:NSLinguisticTagSchemeTokenType options:0 tokenRanges:&ranges];
        CHECK([ranges count] == 2);
        ranges = nil;
        [t tagsInRange:NSMakeRange(0, [text length]) unit:NSLinguisticTaggerUnitDocument scheme:NSLinguisticTagSchemeTokenType options:0 tokenRanges:&ranges];
        CHECK([ranges count] == 1 && NSEqualRanges([ranges[0] rangeValue], NSMakeRange(0, [text length])));
        CHECK(NSEqualRanges([t sentenceRangeForRange:NSMakeRange(14, 1)], [t tokenRangeAtIndex:14 unit:NSLinguisticTaggerUnitSentence]));

        // the language: Darling recognises no language yet (NLLanguageRecognizer and CFStringTokenizer answer nothing), so the tagger answers
        // nil too; on a Mac it answers "en". Either is accepted, but the three ways of asking must agree with one another.
        NSString *english = @"The quick brown fox jumps over the lazy dog while the sun is shining in the sky.";
        NSString *byClass = [NSLinguisticTagger dominantLanguageForString:english];
        NSLinguisticTagger *l = tagger(english);
        NSString *byInstance = [l dominantLanguage];
        NSString *byTag = [l tagAtIndex:4 unit:NSLinguisticTaggerUnitWord scheme:NSLinguisticTagSchemeLanguage tokenRange:nil];
        CHECK(byClass == nil || [byClass isEqualToString:@"en"]);
        CHECK((byClass == nil) == (byInstance == nil) && (byClass == nil) == (byTag == nil));
        CHECK(byClass == nil || ([byClass isEqualToString:byInstance] && [byClass isEqualToString:byTag]));

        // class methods and the NSString category give the same answers
        NSArray *viaClass = [NSLinguisticTagger tagsForString:text range:NSMakeRange(0, [text length]) unit:NSLinguisticTaggerUnitWord
                                                       scheme:NSLinguisticTagSchemeTokenType options:0 orthography:nil tokenRanges:nil];
        CHECK([viaClass count] > 8);
        __block int visited = 0;
        [text enumerateLinguisticTagsInRange:NSMakeRange(0, [text length]) scheme:NSLinguisticTagSchemeTokenType options:NSLinguisticTaggerOmitPunctuation | NSLinguisticTaggerOmitWhitespace | NSLinguisticTaggerOmitOther
                                 orthography:nil usingBlock:^(NSString *tg, NSRange tr, NSRange sr, BOOL *stop) {
            visited++;
            CHECK(sr.length >= tr.length);
        }];
        CHECK(visited == 5);

        // the block can stop the enumeration
        __block int seen = 0;
        [t enumerateTagsInRange:NSMakeRange(0, [text length]) unit:NSLinguisticTaggerUnitWord scheme:NSLinguisticTagSchemeTokenType options:0
                     usingBlock:^(NSString *tg, NSRange tr, BOOL *stop) { seen++; *stop = YES; }];
        CHECK(seen == 1);

        // schemes that need a language model answer nil; an empty range and an empty string give no tokens
        CHECK([t tagAtIndex:1 unit:NSLinguisticTaggerUnitWord scheme:NSLinguisticTagSchemeLemma tokenRange:nil] == nil);
        CHECK([[t tagsInRange:NSMakeRange(3, 0) unit:NSLinguisticTaggerUnitWord scheme:NSLinguisticTagSchemeTokenType options:0 tokenRanges:nil] count] == 0);
        CHECK([[tagger(@"") tagsInRange:NSMakeRange(0, 0) unit:NSLinguisticTaggerUnitWord scheme:NSLinguisticTagSchemeTokenType options:0 tokenRanges:nil] count] == 0);
        CHECK([[NSLinguisticTagger availableTagSchemesForUnit:NSLinguisticTaggerUnitWord language:@"en"] containsObject:NSLinguisticTagSchemeLexicalClass]);

        // a range outside the string raises
        BOOL raised = NO;
        @try {
            [t tagsInRange:NSMakeRange(0, [text length] + 5) unit:NSLinguisticTaggerUnitWord scheme:NSLinguisticTagSchemeTokenType options:0 tokenRanges:nil];
        } @catch (NSException *e) {
            raised = [[e name] isEqualToString:NSRangeException];
        }
        CHECK(raised);
    }
    if (failures) return 1;
    printf("PASS\n");
    return 0;
}
