/*
 This file is part of Darling.

 Copyright (C) 2019 Lubos Dolezel

 Darling is free software: you can redistribute it and/or modify
 it under the terms of the GNU General Public License as published by
 the Free Software Foundation, either version 3 of the License, or
 (at your option) any later version.

 Darling is distributed in the hope that it will be useful,
 but WITHOUT ANY WARRANTY; without even the implied warranty of
 MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 GNU General Public License for more details.

 You should have received a copy of the GNU General Public License
 along with Darling.  If not, see <http://www.gnu.org/licenses/>.
*/

#import <Foundation/NSLinguisticTagger.h>
#import <Foundation/NSMethodSignature.h>
#import <Foundation/NSInvocation.h>
#import <Foundation/NSRange.h>
#import <Foundation/NSArray.h>
#import <Foundation/NSCharacterSet.h>
#import <Foundation/NSException.h>
#import <Foundation/NSNull.h>
#import <Foundation/NSString.h>
#import <CoreFoundation/CFStringTokenizer.h>

NSString *const NSLinguisticTagSchemeTokenType = @"TokenType";
NSString *const NSLinguisticTagSchemeLexicalClass = @"LexicalClass";
NSString *const NSLinguisticTagSchemeNameType = @"NameType";
NSString *const NSLinguisticTagSchemeNameTypeOrLexicalClass = @"NameTypeOrLexicalClass";
NSString *const NSLinguisticTagSchemeLemma = @"Lemma";
NSString *const NSLinguisticTagSchemeLanguage = @"Language";
NSString *const NSLinguisticTagSchemeScript = @"Script";
NSString *const NSLinguisticTagWord = @"Word";
NSString *const NSLinguisticTagPunctuation = @"Punctuation";
NSString *const NSLinguisticTagWhitespace = @"Whitespace";
NSString *const NSLinguisticTagOther = @"Other";
NSString *const NSLinguisticTagNoun = @"Noun";
NSString *const NSLinguisticTagVerb = @"Verb";
NSString *const NSLinguisticTagAdjective = @"Adjective";
NSString *const NSLinguisticTagAdverb = @"Adverb";
NSString *const NSLinguisticTagPronoun = @"Pronoun";
NSString *const NSLinguisticTagDeterminer = @"Determiner";
NSString *const NSLinguisticTagParticle = @"Particle";
NSString *const NSLinguisticTagPreposition = @"Preposition";
NSString *const NSLinguisticTagNumber = @"Number";
NSString *const NSLinguisticTagConjunction = @"Conjunction";
NSString *const NSLinguisticTagInterjection = @"Interjection";
NSString *const NSLinguisticTagClassifier = @"Classifier";
NSString *const NSLinguisticTagIdiom = @"Idiom";
NSString *const NSLinguisticTagOtherWord = @"OtherWord";
NSString *const NSLinguisticTagSentenceTerminator = @"SentenceTerminator";
NSString *const NSLinguisticTagOpenQuote = @"OpenQuote";
NSString *const NSLinguisticTagCloseQuote = @"CloseQuote";
NSString *const NSLinguisticTagOpenParenthesis = @"OpenParenthesis";
NSString *const NSLinguisticTagCloseParenthesis = @"CloseParenthesis";
NSString *const NSLinguisticTagWordJoiner = @"WordJoiner";
NSString *const NSLinguisticTagDash = @"Dash";
NSString *const NSLinguisticTagOtherPunctuation = @"Punctuation";
NSString *const NSLinguisticTagParagraphBreak = @"ParagraphBreak";
NSString *const NSLinguisticTagOtherWhitespace = @"Whitespace";
NSString *const NSLinguisticTagPersonalName = @"PersonalName";
NSString *const NSLinguisticTagPlaceName = @"PlaceName";
NSString *const NSLinguisticTagOrganizationName = @"OrganizationName";

// Darling has no language model, so this tagger answers only what the text itself decides. Documented behaviour, as on macOS: the units
// word, sentence, paragraph and document; the omit options; the token type of a word, punctuation or whitespace token; the lexical
// class of a punctuation or whitespace token; a number for a token of digits. GUESS (not confirmed on a Mac, which has a statistical
// model): a word that is not a number is an OtherWord and has no lemma and no name type; the language tag is the dominant language of the
// requested range from CFStringTokenizer; a word-unit enumeration yields each punctuation or symbol character as a token and a run of
// whitespace as one token; sentence and paragraph ranges are the ones CFStringTokenizer gives, and have no token type or lexical class.

typedef NS_ENUM(NSInteger, DTokenKind) { DTokenWord, DTokenPunctuation, DTokenWhitespace, DTokenOther };

static DTokenKind tokenKind(NSString *token) {
    if ([token length] == 0)
        return DTokenOther;
    unichar c = [token characterAtIndex:0];
    if ([[NSCharacterSet whitespaceAndNewlineCharacterSet] characterIsMember:c])
        return DTokenWhitespace;
    if ([[NSCharacterSet punctuationCharacterSet] characterIsMember:c])
        return DTokenPunctuation;
    if ([[NSCharacterSet symbolCharacterSet] characterIsMember:c])
        return DTokenOther;
    return DTokenWord;
}

static NSString *lexicalClassTag(NSString *token) {
    switch (tokenKind(token)) {
    case DTokenWhitespace: {
        NSRange lineBreak = [token rangeOfCharacterFromSet:[NSCharacterSet newlineCharacterSet]];
        return lineBreak.location != NSNotFound ? NSLinguisticTagParagraphBreak : NSLinguisticTagOtherWhitespace;
    }
    case DTokenPunctuation: {
        unichar c = [token characterAtIndex:0];
        if (c == '.' || c == '!' || c == '?' || c == 0x2026)
            return NSLinguisticTagSentenceTerminator;
        if (c == '(' || c == '[' || c == '{')
            return NSLinguisticTagOpenParenthesis;
        if (c == ')' || c == ']' || c == '}')
            return NSLinguisticTagCloseParenthesis;
        if (c == '"' || c == 0x201C || c == 0x2018 || c == 0x00AB)
            return NSLinguisticTagOpenQuote;
        if (c == 0x201D || c == 0x2019 || c == 0x00BB)
            return NSLinguisticTagCloseQuote;
        if (c == '-' || c == 0x2010 || c == 0x2013 || c == 0x2014)
            return NSLinguisticTagDash;
        return NSLinguisticTagOtherPunctuation;
    }
    case DTokenOther:
        return NSLinguisticTagOther;
    case DTokenWord:
        break;
    }
    NSRange nonDigit = [token rangeOfCharacterFromSet:[[NSCharacterSet decimalDigitCharacterSet] invertedSet]];
    return nonDigit.location == NSNotFound ? NSLinguisticTagNumber : NSLinguisticTagOtherWord;
}

static NSString *tokenTypeTag(NSString *token) {
    switch (tokenKind(token)) {
    case DTokenWord: return NSLinguisticTagWord;
    case DTokenPunctuation: return NSLinguisticTagPunctuation;
    case DTokenWhitespace: return NSLinguisticTagWhitespace;
    default: return NSLinguisticTagOther;
    }
}

static void checkRange(NSString *string, NSRange range) {
    if (range.location > [string length] || NSMaxRange(range) > [string length])
        [NSException raise:NSRangeException format:@"{%lu, %lu} does not fit into a string of %lu characters", (unsigned long)range.location,
                     (unsigned long)range.length, (unsigned long)[string length]];
}

// Split text that holds no word (punctuation, symbols, whitespace) into tokens: a whitespace run, or one composed character.
static void splitGap(NSString *string, NSRange gap, NSMutableArray *tokens) {
    NSCharacterSet *white = [NSCharacterSet whitespaceAndNewlineCharacterSet];
    NSUInteger i = gap.location, end = NSMaxRange(gap);
    while (i < end) {
        NSUInteger start = i;
        if ([white characterIsMember:[string characterAtIndex:i]]) {
            while (i < end && [white characterIsMember:[string characterAtIndex:i]])
                i++;
        } else {
            i = NSMaxRange([string rangeOfComposedCharacterSequenceAtIndex:i]);
            if (i > end)
                i = end;
        }
        [tokens addObject:[NSValue valueWithRange:NSMakeRange(start, i - start)]];
    }
}

static NSArray *tokenRanges(NSString *string, NSRange range, NSLinguisticTaggerUnit unit) {
    NSMutableArray *tokens = [NSMutableArray array];
    if (range.length == 0)
        return tokens;
    if (unit == NSLinguisticTaggerUnitDocument) {
        [tokens addObject:[NSValue valueWithRange:range]];
        return tokens;
    }
    CFOptionFlags flag = unit == NSLinguisticTaggerUnitWord ? kCFStringTokenizerUnitWord
                         : unit == NSLinguisticTaggerUnitSentence ? kCFStringTokenizerUnitSentence : kCFStringTokenizerUnitParagraph;
    CFStringTokenizerRef tokenizer = CFStringTokenizerCreate(kCFAllocatorDefault, (CFStringRef)string, CFRangeMake(range.location, range.length),
                                                             flag, NULL);
    if (tokenizer == NULL)
        return tokens;
    NSUInteger covered = range.location;
    while (CFStringTokenizerAdvanceToNextToken(tokenizer) != kCFStringTokenizerTokenNone) {
        CFRange cf = CFStringTokenizerGetCurrentTokenRange(tokenizer);
        NSRange r = NSMakeRange(cf.location, cf.length);
        if (r.location < covered || r.length == 0)
            continue;
        if (unit == NSLinguisticTaggerUnitWord && r.location > covered)
            splitGap(string, NSMakeRange(covered, r.location - covered), tokens);
        [tokens addObject:[NSValue valueWithRange:r]];
        covered = NSMaxRange(r);
    }
    CFRelease(tokenizer);
    if (unit == NSLinguisticTaggerUnitWord && covered < NSMaxRange(range))
        splitGap(string, NSMakeRange(covered, NSMaxRange(range) - covered), tokens);
    return tokens;
}

static NSString *dominantLanguageOf(NSString *string, NSRange range) {
    if (range.length == 0)
        return nil;
    CFStringRef language = CFStringTokenizerCopyBestStringLanguage((CFStringRef)string, CFRangeMake(range.location, range.length));
    return [(NSString *)language autorelease];
}

static NSArray *schemesForUnit(NSLinguisticTaggerUnit unit) {
    if (unit == NSLinguisticTaggerUnitWord)
        return [NSArray arrayWithObjects:NSLinguisticTagSchemeTokenType, NSLinguisticTagSchemeLexicalClass,
                                         NSLinguisticTagSchemeNameTypeOrLexicalClass, NSLinguisticTagSchemeLanguage, nil];
    return [NSArray arrayWithObject:NSLinguisticTagSchemeLanguage];
}

static NSString *tagForToken(NSString *scheme, NSString *string, NSRange token, NSLinguisticTaggerUnit unit, NSString *language) {
    if ([scheme isEqualToString:NSLinguisticTagSchemeLanguage])
        return language;
    if (unit != NSLinguisticTaggerUnitWord)
        return nil;
    NSString *text = [string substringWithRange:token];
    if ([scheme isEqualToString:NSLinguisticTagSchemeTokenType])
        return tokenTypeTag(text);
    if ([scheme isEqualToString:NSLinguisticTagSchemeLexicalClass] || [scheme isEqualToString:NSLinguisticTagSchemeNameTypeOrLexicalClass])
        return lexicalClassTag(text);
    return nil;  // Lemma, NameType and Script: no model to answer them
}

#if __BLOCKS__
static BOOL omitted(NSString *string, NSRange token, NSLinguisticTaggerUnit unit, NSLinguisticTaggerOptions options) {
    if (unit != NSLinguisticTaggerUnitWord)
        return NO;
    switch (tokenKind([string substringWithRange:token])) {
    case DTokenWord: return (options & NSLinguisticTaggerOmitWords) != 0;
    case DTokenPunctuation: return (options & NSLinguisticTaggerOmitPunctuation) != 0;
    case DTokenWhitespace: return (options & NSLinguisticTaggerOmitWhitespace) != 0;
    default: return (options & NSLinguisticTaggerOmitOther) != 0;
    }
}

static void enumerate(NSString *string, NSRange range, NSLinguisticTaggerUnit unit, NSString *scheme, NSLinguisticTaggerOptions options,
                      void (^block)(NSString *, NSRange, BOOL *)) {
    if (string == nil || block == nil)
        return;
    checkRange(string, range);
    NSString *language = [scheme isEqualToString:NSLinguisticTagSchemeLanguage] ? dominantLanguageOf(string, range) : nil;
    BOOL stop = NO;
    for (NSValue *value in tokenRanges(string, range, unit)) {
        NSRange token = [value rangeValue];
        if (omitted(string, token, unit, options))
            continue;
        block(tagForToken(scheme, string, token, unit, language), token, &stop);
        if (stop)
            break;
    }
}
#endif /* __BLOCKS__ */

static NSString *tagAt(NSString *string, NSUInteger index, NSLinguisticTaggerUnit unit, NSString *scheme, NSRangePointer tokenRange) {
    if (index >= [string length])
        [NSException raise:NSRangeException format:@"There is no character %lu in a string of %lu characters", (unsigned long)index, (unsigned long)[string length]];
    NSRange whole = NSMakeRange(0, [string length]);
    __block NSString *found = nil;
    __block NSRange foundRange = NSMakeRange(NSNotFound, 0);
    NSString *language = [scheme isEqualToString:NSLinguisticTagSchemeLanguage] ? dominantLanguageOf(string, whole) : nil;
    for (NSValue *value in tokenRanges(string, whole, unit)) {
        NSRange token = [value rangeValue];
        if (index >= token.location && index < NSMaxRange(token)) {
            foundRange = token;
            found = tagForToken(scheme, string, token, unit, language);
            break;
        }
    }
    if (tokenRange)
        *tokenRange = foundRange;
    return found;
}

@implementation NSLinguisticTagger

+ (NSArray *)availableTagSchemesForUnit:(NSLinguisticTaggerUnit)unit language:(NSString *)language {
    return schemesForUnit(unit);
}

+ (NSArray *)availableTagSchemesForLanguage:(NSString *)language {
    return schemesForUnit(NSLinguisticTaggerUnitWord);
}

+ (NSString *)dominantLanguageForString:(NSString *)string {
    return dominantLanguageOf(string, NSMakeRange(0, [string length]));
}

- (id)initWithTagSchemes:(NSArray *)tagSchemes options:(NSUInteger)opts {
    if ((self = [super init])) {
        _tagSchemes = [tagSchemes copy];
        _options = opts;
    }
    return self;
}

- (void)dealloc {
    [_tagSchemes release];
    [_string release];
    [_orthography release];
    [super dealloc];
}

- (NSArray *)tagSchemes {
    return _tagSchemes;
}

- (void)setString:(NSString *)string {
    if (_string != string) {
        [_string release];
        _string = [string retain];
    }
}

- (NSString *)string {
    return _string;
}

- (NSString *)dominantLanguage {
    return dominantLanguageOf(_string, NSMakeRange(0, [_string length]));
}

// One orthography for the whole string: Darling has no per-range language model to apply it to.
- (void)setOrthography:(NSOrthography *)orthography range:(NSRange)range {
    if (_orthography != orthography) {
        [_orthography release];
        _orthography = [orthography retain];
    }
}

- (NSOrthography *)orthographyAtIndex:(NSUInteger)charIndex effectiveRange:(NSRangePointer)effectiveRange {
    if (effectiveRange)
        *effectiveRange = NSMakeRange(0, [_string length]);
    return _orthography;
}

- (void)stringEditedInRange:(NSRange)newRange changeInLength:(NSInteger)delta {
}

- (NSRange)tokenRangeAtIndex:(NSUInteger)charIndex unit:(NSLinguisticTaggerUnit)unit {
    NSRange token;
    tagAt(_string, charIndex, unit, NSLinguisticTagSchemeTokenType, &token);
    return token;
}

- (NSRange)sentenceRangeForRange:(NSRange)range {
    NSUInteger index = range.location < [_string length] ? range.location : [_string length] - 1;
    return [self tokenRangeAtIndex:index unit:NSLinguisticTaggerUnitSentence];
}

#if __BLOCKS__
- (void)enumerateTagsInRange:(NSRange)range unit:(NSLinguisticTaggerUnit)unit scheme:(NSString *)scheme
                     options:(NSLinguisticTaggerOptions)options usingBlock:(void (^)(NSString *, NSRange, BOOL *))block {
    enumerate(_string, range, unit, scheme, options, block);
}
#endif /* __BLOCKS__ */

#if __BLOCKS__
- (void)enumerateTagsInRange:(NSRange)range scheme:(NSString *)tagScheme options:(NSLinguisticTaggerOptions)opts
                  usingBlock:(void (^)(NSString *, NSRange, NSRange, BOOL *))block {
    [self enumerateTagsInRange:range unit:NSLinguisticTaggerUnitWord scheme:tagScheme options:opts
                    usingBlock:^(NSString *tag, NSRange token, BOOL *stop) {
        block(tag, token, [self sentenceRangeForRange:token], stop);
    }];
}
#endif /* __BLOCKS__ */

- (NSString *)tagAtIndex:(NSUInteger)charIndex unit:(NSLinguisticTaggerUnit)unit scheme:(NSString *)scheme tokenRange:(NSRangePointer)tokenRange {
    return tagAt(_string, charIndex, unit, scheme, tokenRange);
}

- (NSString *)tagAtIndex:(NSUInteger)charIndex scheme:(NSString *)tagScheme tokenRange:(NSRangePointer)tokenRange sentenceRange:(NSRangePointer)sentenceRange {
    NSString *tag = tagAt(_string, charIndex, NSLinguisticTaggerUnitWord, tagScheme, tokenRange);
    if (sentenceRange)
        *sentenceRange = [self sentenceRangeForRange:NSMakeRange(charIndex, 0)];
    return tag;
}

#if __BLOCKS__
- (NSArray *)tagsInRange:(NSRange)range unit:(NSLinguisticTaggerUnit)unit scheme:(NSString *)scheme options:(NSLinguisticTaggerOptions)options
             tokenRanges:(NSArray **)tokenRangesOut {
    NSMutableArray *tags = [NSMutableArray array], *ranges = [NSMutableArray array];
    enumerate(_string, range, unit, scheme, options, ^(NSString *tag, NSRange token, BOOL *stop) {
        [tags addObject:tag ? tag : (NSString *)[NSNull null]];
        [ranges addObject:[NSValue valueWithRange:token]];
    });
    if (tokenRangesOut)
        *tokenRangesOut = ranges;
    return tags;
}
#endif /* __BLOCKS__ */

- (NSArray *)tagsInRange:(NSRange)range scheme:(NSString *)tagScheme options:(NSLinguisticTaggerOptions)opts tokenRanges:(NSArray **)tokenRangesOut {
    return [self tagsInRange:range unit:NSLinguisticTaggerUnitWord scheme:tagScheme options:opts tokenRanges:tokenRangesOut];
}

// GUESS: without a model there is one candidate, with the score 1.
- (NSArray *)possibleTagsAtIndex:(NSUInteger)charIndex scheme:(NSString *)tagScheme tokenRange:(NSRangePointer)tokenRange
                   sentenceRange:(NSRangePointer)sentenceRange scores:(NSArray **)scores {
    NSString *tag = [self tagAtIndex:charIndex scheme:tagScheme tokenRange:tokenRange sentenceRange:sentenceRange];
    if (scores)
        *scores = tag ? [NSArray arrayWithObject:[NSNumber numberWithDouble:1.0]] : [NSArray array];
    return tag ? [NSArray arrayWithObject:tag] : [NSArray array];
}

+ (NSString *)tagForString:(NSString *)string atIndex:(NSUInteger)charIndex unit:(NSLinguisticTaggerUnit)unit scheme:(NSString *)scheme
               orthography:(NSOrthography *)orthography tokenRange:(NSRangePointer)tokenRange {
    return tagAt(string, charIndex, unit, scheme, tokenRange);
}

+ (NSArray *)tagsForString:(NSString *)string range:(NSRange)range unit:(NSLinguisticTaggerUnit)unit scheme:(NSString *)scheme
                   options:(NSLinguisticTaggerOptions)options orthography:(NSOrthography *)orthography tokenRanges:(NSArray **)tokenRangesOut {
    NSLinguisticTagger *tagger = [[[NSLinguisticTagger alloc] initWithTagSchemes:[NSArray arrayWithObject:scheme] options:options] autorelease];
    [tagger setString:string];
    return [tagger tagsInRange:range unit:unit scheme:scheme options:options tokenRanges:tokenRangesOut];
}

#if __BLOCKS__
+ (void)enumerateTagsForString:(NSString *)string range:(NSRange)range unit:(NSLinguisticTaggerUnit)unit scheme:(NSString *)scheme
                       options:(NSLinguisticTaggerOptions)options orthography:(NSOrthography *)orthography
                    usingBlock:(void (^)(NSString *, NSRange, BOOL *))block {
    enumerate(string, range, unit, scheme, options, block);
}
#endif /* __BLOCKS__ */

@end

@implementation NSString (NSLinguisticAnalysis)

- (NSArray *)linguisticTagsInRange:(NSRange)range scheme:(NSString *)tagScheme options:(NSLinguisticTaggerOptions)opts
                       orthography:(NSOrthography *)orthography tokenRanges:(NSArray **)tokenRanges {
    return [NSLinguisticTagger tagsForString:self range:range unit:NSLinguisticTaggerUnitWord scheme:tagScheme options:opts
                                 orthography:orthography tokenRanges:tokenRanges];
}

#if __BLOCKS__
- (void)enumerateLinguisticTagsInRange:(NSRange)range scheme:(NSString *)tagScheme options:(NSLinguisticTaggerOptions)opts
                           orthography:(NSOrthography *)orthography
                            usingBlock:(void (^)(NSString *, NSRange, NSRange, BOOL *))block {
    NSLinguisticTagger *tagger = [[[NSLinguisticTagger alloc] initWithTagSchemes:[NSArray arrayWithObject:tagScheme] options:opts] autorelease];
    [tagger setString:self];
    [tagger enumerateTagsInRange:range scheme:tagScheme options:opts usingBlock:block];
}
#endif /* __BLOCKS__ */

@end
