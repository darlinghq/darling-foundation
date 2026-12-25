/*
 This file is part of Darling.

 Copyright (C) 2026 Darling Team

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

// NSPersonNameComponentsFormatter: formatting, annotation and parsing of person names.
// QUIRK: the layout rules are the documented ones (header style comments) plus Western ordering
// (prefix given middle family suffix); names written in CJK scripts are family-first with no delimiter.
// Short uses the nickname, else the given name (for a CJK name without a nickname: the whole name). Abbreviated is the
// initial of the given name followed by the initial of the family name (the middle name is not included).
// Evidence: black-box observation of the formatted strings on macOS 26.7.3 (tier 2) for these layouts; the parsing of
// strings into components is the weakest part and is inference from the header and Apple docs (tier 4); it is
// deliberately more careful than the observed system parser, which keeps prefixes and multi-word family names
// together. Tests: nspersonnamecomponentsformatter.m (test_styles, test_cjk, test_parse).

#import <Foundation/NSPersonNameComponentsFormatter.h>
#import <Foundation/NSLegacyIvarAccess.h>
#include "CFOnce.h"
#import <Foundation/NSAttributedString.h>
#import <Foundation/NSLocale.h>
#import <Foundation/NSCoder.h>
#import <Foundation/NSCharacterSet.h>
#import <Foundation/NSDictionary.h>
#import <Foundation/NSSet.h>
#import <Foundation/NSArray.h>
#if !DARLING_NO_LIBDISPATCH
#import <dispatch/dispatch.h>
#endif

NSString * const NSPersonNameComponentKey = @"NSPersonNameComponentKey";
NSString * const NSPersonNameComponentGivenName = @"givenName";
NSString * const NSPersonNameComponentFamilyName = @"familyName";
NSString * const NSPersonNameComponentMiddleName = @"middleName";
NSString * const NSPersonNameComponentPrefix = @"namePrefix";
NSString * const NSPersonNameComponentSuffix = @"nameSuffix";
NSString * const NSPersonNameComponentNickname = @"nickname";
NSString * const NSPersonNameComponentDelimiter = @"delimiter";

static BOOL isCJK(NSString *s)
{
    for (NSUInteger i = 0; i < [s length]; i++) {
        unichar c = [s characterAtIndex:i];
        if ((c >= 0x3040 && c <= 0x30FF) || (c >= 0x3400 && c <= 0x9FFF) || (c >= 0xAC00 && c <= 0xD7AF) || (c >= 0xF900 && c <= 0xFAFF))
            return YES;
    }
    return NO;
}

static NSString *firstLetter(NSString *s)
{
    if (![s length]) return nil;
    NSRange r = [s rangeOfComposedCharacterSequenceAtIndex:0];
    return [[s substringWithRange:r] uppercaseString];
}

@implementation NSPersonNameComponentsFormatter

NS_EXTRA_SYNTHESIZE_ASSIGN(NSPersonNameComponentsFormatter, style, _style, NSPersonNameComponentsFormatterStyle, style, setStyle:)

+ (NSString *)localizedStringFromPersonNameComponents:(NSPersonNameComponents *)components style:(NSPersonNameComponentsFormatterStyle)style options:(NSPersonNameComponentsFormatterOptions)options
{
    NSPersonNameComponentsFormatter *f = [[[NSPersonNameComponentsFormatter alloc] init] autorelease];
    f.style = style;
    f.phonetic = (options & NSPersonNameComponentsFormatterPhonetic) != 0;
    return [f stringFromPersonNameComponents:components];
}

- (void)dealloc { [NS_EXTRA(NSPersonNameComponentsFormatter, self)->_locale release]; NS_EXTRA_FREE(NSPersonNameComponentsFormatter, self);
 [super dealloc]; }
- (BOOL)isPhonetic { return NS_EXTRA(NSPersonNameComponentsFormatter, self)->_phonetic; }
- (void)setPhonetic:(BOOL)phonetic { NS_EXTRA(NSPersonNameComponentsFormatter, self)->_phonetic = phonetic; }
- (NSLocale *)locale { return NS_EXTRA(NSPersonNameComponentsFormatter, self)->_locale ?: [NSLocale currentLocale]; }
- (void)setLocale:(NSLocale *)locale { if (locale != NS_EXTRA(NSPersonNameComponentsFormatter, self)->_locale) { [NS_EXTRA(NSPersonNameComponentsFormatter, self)->_locale release]; NS_EXTRA(NSPersonNameComponentsFormatter, self)->_locale = [locale copy]; } }

- (id)copyWithZone:(NSZone *)zone
{
    NSPersonNameComponentsFormatter *c = [[[self class] allocWithZone:zone] init];
    NS_EXTRA(NSPersonNameComponentsFormatter, c)->_style = NS_EXTRA(NSPersonNameComponentsFormatter, self)->_style; NS_EXTRA(NSPersonNameComponentsFormatter, c)->_phonetic = NS_EXTRA(NSPersonNameComponentsFormatter, self)->_phonetic; NS_EXTRA(NSPersonNameComponentsFormatter, c)->_locale = [NS_EXTRA(NSPersonNameComponentsFormatter, self)->_locale copy];
    return c;
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    [coder encodeInteger:NS_EXTRA(NSPersonNameComponentsFormatter, self)->_style forKey:@"NS.style"];
    [coder encodeBool:NS_EXTRA(NSPersonNameComponentsFormatter, self)->_phonetic forKey:@"NS.phonetic"];
    [coder encodeObject:NS_EXTRA(NSPersonNameComponentsFormatter, self)->_locale forKey:@"NS.locale"];
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
    if (![coder allowsKeyedCoding]) { [self release]; return nil; }
    if ((self = [super initWithCoder:coder])) {
        NS_EXTRA(NSPersonNameComponentsFormatter, self)->_style = (NSPersonNameComponentsFormatterStyle)[coder decodeIntegerForKey:@"NS.style"];
        NS_EXTRA(NSPersonNameComponentsFormatter, self)->_phonetic = [coder decodeBoolForKey:@"NS.phonetic"];
        NSLocale *loc = [coder decodeObjectOfClass:[NSLocale class] forKey:@"NS.locale"];
        if (loc && ![loc isKindOfClass:[NSLocale class]]) {
            [self release];
            return nil;
        }
        NS_EXTRA(NSPersonNameComponentsFormatter, self)->_locale = [loc copy];
    }
    return self;
}

// Appends (text, component key) pairs for the style; `cjk` gives family-first order without delimiter.
#if __BLOCKS__
- (NSArray *)piecesForComponents:(NSPersonNameComponents *)c
{
    NSMutableArray *p = [NSMutableArray array];
    NSString *given = c.givenName, *family = c.familyName, *middle = c.middleName, *prefix = c.namePrefix, *suffix = c.nameSuffix, *nick = c.nickname;
    void (^add)(NSString *, NSString *) = ^(NSString *text, NSString *key) { if ([text length]) [p addObject:[NSArray arrayWithObjects:(id[]){ text, key } count:2]]; };
    BOOL cjk = isCJK(given) || isCJK(family);
    switch (NS_EXTRA(NSPersonNameComponentsFormatter, self)->_style) {
        case NSPersonNameComponentsFormatterStyleShort:
            if ([nick length]) add(nick, NSPersonNameComponentNickname);
            else if (cjk) { add(family, NSPersonNameComponentFamilyName); add(given, NSPersonNameComponentGivenName); }
            else if ([given length]) add(given, NSPersonNameComponentGivenName);
            else add(family, NSPersonNameComponentFamilyName);
            break;
        case NSPersonNameComponentsFormatterStyleAbbreviated:
            if (cjk) { add(firstLetter(family), NSPersonNameComponentFamilyName); add(firstLetter(given), NSPersonNameComponentGivenName); }
            else { add(firstLetter(given), NSPersonNameComponentGivenName); add(firstLetter(family), NSPersonNameComponentFamilyName); }
            break;
        case NSPersonNameComponentsFormatterStyleLong:
            if (cjk) { add(prefix, NSPersonNameComponentPrefix); add(family, NSPersonNameComponentFamilyName); add(middle, NSPersonNameComponentMiddleName); add(given, NSPersonNameComponentGivenName); add(suffix, NSPersonNameComponentSuffix); }
            else { add(prefix, NSPersonNameComponentPrefix); add(given, NSPersonNameComponentGivenName); add(middle, NSPersonNameComponentMiddleName); add(family, NSPersonNameComponentFamilyName); add(suffix, NSPersonNameComponentSuffix); }
            break;
        default: // Default and Medium
            if (cjk) { add(family, NSPersonNameComponentFamilyName); add(given, NSPersonNameComponentGivenName); }
            else { add(given, NSPersonNameComponentGivenName); add(family, NSPersonNameComponentFamilyName); }
            break;
    }
    return p;
}
#endif /* __BLOCKS__ */

- (NSPersonNameComponents *)effectiveComponents:(NSPersonNameComponents *)c
{
    return NS_EXTRA(NSPersonNameComponentsFormatter, self)->_phonetic ? c.phoneticRepresentation : c;
}

- (NSString *)stringFromPersonNameComponents:(NSPersonNameComponents *)components
{
    NSPersonNameComponents *c = [self effectiveComponents:components];
    if (!c) return @"";
    NSArray *pieces = [self piecesForComponents:c];
    BOOL cjk = isCJK(c.givenName) || isCJK(c.familyName);
    BOOL abbreviated = NS_EXTRA(NSPersonNameComponentsFormatter, self)->_style == NSPersonNameComponentsFormatterStyleAbbreviated;
    NSString *delimiter = (cjk || abbreviated) ? @"" : @" ";
    NSMutableString *out = [NSMutableString string];
    for (NSArray *piece in pieces) {
        if ([out length]) [out appendString:delimiter];
        [out appendString:[piece objectAtIndex:0]];
    }
    return out;
}

- (NSAttributedString *)annotatedStringFromPersonNameComponents:(NSPersonNameComponents *)components
{
    NSPersonNameComponents *c = [self effectiveComponents:components];
    NSMutableAttributedString *out = [[[NSMutableAttributedString alloc] init] autorelease];
    if (!c) return out;
    BOOL cjk = isCJK(c.givenName) || isCJK(c.familyName);
    NSString *delimiter = (cjk || NS_EXTRA(NSPersonNameComponentsFormatter, self)->_style == NSPersonNameComponentsFormatterStyleAbbreviated) ? @"" : @" ";
    for (NSArray *piece in [self piecesForComponents:c]) {
        if ([out length] && [delimiter length])
            [out appendAttributedString:[[[NSAttributedString alloc] initWithString:delimiter attributes:[NSDictionary dictionaryWithObjects:(id[]){ NSPersonNameComponentDelimiter } forKeys:(id[]){ NSPersonNameComponentKey } count:1]] autorelease]];
        [out appendAttributedString:[[[NSAttributedString alloc] initWithString:[piece objectAtIndex:0] attributes:[NSDictionary dictionaryWithObjects:(id[]){ [piece objectAtIndex:1] } forKeys:(id[]){ NSPersonNameComponentKey } count:1]] autorelease]];
    }
    return out;
}

static NSSet *prefixes(void)
{
    static NSSet *s;
    static __CFOnceToken once;
    CF_ONCE_BEGIN(once) s = [[NSSet alloc] initWithObjects:@"mr", @"mrs", @"ms", @"miss", @"mx", @"dr", @"prof", @"sir", @"dame", @"rev", @"hon", @"capt", @"col", @"gen", @"lt", @"sgt", nil]; CF_ONCE_END(once);
    return s;
}

static NSSet *suffixes(void)
{
    static NSSet *s;
    static __CFOnceToken once;
    CF_ONCE_BEGIN(once) s = [[NSSet alloc] initWithObjects:@"jr", @"sr", @"ii", @"iii", @"iv", @"v", @"phd", @"md", @"esq", @"frs", @"dds", @"cpa", nil]; CF_ONCE_END(once);
    return s;
}

static NSString *stripDots(NSString *t)
{
    return [[t stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@".,"]] lowercaseString];
}

- (NSPersonNameComponents *)personNameComponentsFromString:(NSString *)string
{
    NSString *text = [string stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (![text length]) return nil;
    NSPersonNameComponents *result = [[[NSPersonNameComponents alloc] init] autorelease];

    // A quoted token is the nickname.
    NSRange q1 = [text rangeOfString:@"\""];
    if (q1.location != NSNotFound) {
        NSRange rest = NSMakeRange(NSMaxRange(q1), [text length] - NSMaxRange(q1));
        NSRange q2 = [text rangeOfString:@"\"" options:0 range:rest];
        if (q2.location != NSNotFound) {
            result.nickname = [text substringWithRange:NSMakeRange(NSMaxRange(q1), q2.location - NSMaxRange(q1))];
            text = [[[text substringToIndex:q1.location] stringByAppendingString:[text substringFromIndex:NSMaxRange(q2)]] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
        }
    }

    // CJK names have no delimiters: family name first, one given name.
    if (isCJK(text) && [text rangeOfCharacterFromSet:[NSCharacterSet whitespaceCharacterSet]].location == NSNotFound) {
        if ([text length] == 1) { result.givenName = text; return result; }
        result.familyName = [text substringToIndex:1];
        result.givenName = [text substringFromIndex:1];
        return result;
    }

    NSMutableArray *tokens = [NSMutableArray array];
    for (NSString *t in [text componentsSeparatedByCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]])
        if ([t length]) [tokens addObject:t];
    NSString *familyFirst = nil; // "Family, Given" form: the token before the first comma
    for (NSUInteger i = 0; i + 1 < [tokens count]; i++) {
        if ([[tokens objectAtIndex:i] hasSuffix:@","] && !(i > 0 && [suffixes() containsObject:stripDots([tokens objectAtIndex:i])])) {
            familyFirst = [[tokens objectAtIndex:i] substringToIndex:[[tokens objectAtIndex:i] length] - 1];
            [tokens removeObjectAtIndex:i];
            break;
        }
    }
    while ([tokens count] > 1 && [prefixes() containsObject:stripDots([tokens objectAtIndex:0])]) {
        result.namePrefix = [tokens objectAtIndex:0];
        [tokens removeObjectAtIndex:0];
    }
    NSMutableArray *suf = [NSMutableArray array];
    while ([tokens count] > 1 && [suffixes() containsObject:stripDots([tokens lastObject])]) {
        [suf insertObject:[[tokens lastObject] stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@","]] atIndex:0];
        [tokens removeLastObject];
    }
    if ([suf count]) result.nameSuffix = [suf componentsJoinedByString:@" "];
    for (NSUInteger i = 0; i < [tokens count]; i++)
        [tokens setObject:[[tokens objectAtIndex:i] stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@","]] atIndexedSubscript:i];

    if (familyFirst) {
        result.familyName = familyFirst;
        if ([tokens count]) result.givenName = [tokens objectAtIndex:0];
        if ([tokens count] > 1) result.middleName = [[tokens subarrayWithRange:NSMakeRange(1, [tokens count] - 1)] componentsJoinedByString:@" "];
    } else if ([tokens count] == 1) {
        result.givenName = [tokens objectAtIndex:0];
    } else if ([tokens count] >= 2) {
        result.givenName = [tokens objectAtIndex:0];
        result.familyName = [tokens lastObject];
        if ([tokens count] > 2) result.middleName = [[tokens subarrayWithRange:NSMakeRange(1, [tokens count] - 2)] componentsJoinedByString:@" "];
    }
    return result;
}

- (NSString *)stringForObjectValue:(id)obj
{
    return [obj isKindOfClass:[NSPersonNameComponents class]] ? [self stringFromPersonNameComponents:obj] : nil;
}

- (BOOL)getObjectValue:(id *)obj forString:(NSString *)string errorDescription:(NSString **)error
{
    NSPersonNameComponents *c = [self personNameComponentsFromString:string];
    if (!c) {
        if (error) *error = @"The string contains no name.";
        return NO;
    }
    if (obj) *obj = c;
    return YES;
}

@end
