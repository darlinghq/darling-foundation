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

// NSMorphology: grammatical properties, copying, secure coding, custom pronouns and the user morphology.
// QUIRK: there is no per-user grammar setting in Darling, so +[NSMorphology userMorphology] is unspecified.
// Evidence tier: inference. Test: nsmorphology.m (test_user_morphology_unspecified).

#import <Foundation/NSMorphology.h>
#import <Foundation/NSCoder.h>
#import <Foundation/NSException.h>
#import <Foundation/NSDictionary.h>
#import <Foundation/NSKeyValueCoding.h>
#import <Foundation/NSSet.h>
#import <Foundation/NSLocale.h>
#import <Foundation/FoundationErrors.h>
#import "NSMorphologyInternal.h"

@implementation NSMorphology

@synthesize grammaticalGender = _grammaticalGender, partOfSpeech = _partOfSpeech, number = _number,
    grammaticalCase = _grammaticalCase, determination = _determination, grammaticalPerson = _grammaticalPerson,
    pronounType = _pronounType, definiteness = _definiteness;

+ (BOOL)supportsSecureCoding { return YES; }

- (id)copyWithZone:(NSZone *)zone
{
    NSMorphology *m = [[[self class] allocWithZone:zone] init];
    m->_grammaticalGender = _grammaticalGender;
    m->_partOfSpeech = _partOfSpeech;
    m->_number = _number;
    m->_grammaticalCase = _grammaticalCase;
    m->_determination = _determination;
    m->_grammaticalPerson = _grammaticalPerson;
    m->_pronounType = _pronounType;
    m->_definiteness = _definiteness;
    if (_customPronouns) m->_customPronouns = [[NSMutableDictionary alloc] initWithDictionary:_customPronouns copyItems:YES];
    return m;
}

- (void)dealloc
{
    [_customPronouns release];
    [super dealloc];
}

static NSArray *morphologyKeys(void)
{
    return [NSArray arrayWithObjects:(id[]){ @"NSGrammaticalGender", @"NSGrammaticalPartOfSpeech", @"NSGrammaticalNumber", @"NSGrammaticalCase", @"NSGrammaticalDetermination", @"NSGrammaticalPerson", @"NSGrammaticalPronounType", @"NSGrammaticalDefiniteness" } count:8];
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    NSArray *k = morphologyKeys();
    NSInteger v[] = {_grammaticalGender, _partOfSpeech, _number, _grammaticalCase, _determination, _grammaticalPerson, _pronounType, _definiteness};
    for (NSUInteger i = 0; i < 8; i++) [coder encodeInteger:v[i] forKey:[k objectAtIndex:i]];
    if ([_customPronouns count]) [coder encodeObject:_customPronouns forKey:@"NSCustomPronouns"];
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
    if (![coder allowsKeyedCoding]) { [self release]; return nil; }
    if ((self = [super init])) {
        NSArray *k = morphologyKeys();
        _grammaticalGender = (NSGrammaticalGender)[coder decodeIntegerForKey:[k objectAtIndex:0]];
        _partOfSpeech = (NSGrammaticalPartOfSpeech)[coder decodeIntegerForKey:[k objectAtIndex:1]];
        _number = (NSGrammaticalNumber)[coder decodeIntegerForKey:[k objectAtIndex:2]];
        _grammaticalCase = (NSGrammaticalCase)[coder decodeIntegerForKey:[k objectAtIndex:3]];
        _determination = (NSGrammaticalDetermination)[coder decodeIntegerForKey:[k objectAtIndex:4]];
        _grammaticalPerson = (NSGrammaticalPerson)[coder decodeIntegerForKey:[k objectAtIndex:5]];
        _pronounType = (NSGrammaticalPronounType)[coder decodeIntegerForKey:[k objectAtIndex:6]];
        _definiteness = (NSGrammaticalDefiniteness)[coder decodeIntegerForKey:[k objectAtIndex:7]];
        Class customPronounClass = NSClassFromString(@"NSMorphologyCustomPronoun");
        NSSet *allowed = customPronounClass
            ? [NSSet setWithObjects:[NSDictionary class], [NSString class], customPronounClass, nil]
            : [NSSet setWithObjects:[NSDictionary class], [NSString class], nil];
        NSDictionary *c = [coder decodeObjectOfClasses:allowed forKey:@"NSCustomPronouns"];
        if ([c isKindOfClass:[NSDictionary class]]) {
            NSMutableDictionary *valid = [NSMutableDictionary dictionaryWithCapacity:[c count]];
            for (id key in c) {
                id val = [c objectForKey:key];
                if ([key isKindOfClass:[NSString class]] && customPronounClass && [val isKindOfClass:customPronounClass]) {
                    [valid setObject:val forKeyedSubscript:key];
                } else {
                    [self release];
                    return nil;
                }
            }
            if ([valid count]) _customPronouns = [[NSMutableDictionary alloc] initWithDictionary:valid];
        } else if (c != nil) {
            [self release];
            return nil;
        }
    }
    return self;
}

- (BOOL)isEqual:(id)other
{
    if (other == self) return YES;
    if (![other isKindOfClass:[NSMorphology class]]) return NO;
    NSMorphology *o = other;
    return _grammaticalGender == o->_grammaticalGender && _partOfSpeech == o->_partOfSpeech && _number == o->_number
        && _grammaticalCase == o->_grammaticalCase && _determination == o->_determination
        && _grammaticalPerson == o->_grammaticalPerson && _pronounType == o->_pronounType && _definiteness == o->_definiteness
        && ([_customPronouns count] == [o->_customPronouns count]) && (![_customPronouns count] || [_customPronouns isEqual:o->_customPronouns]);
}

- (NSUInteger)hash
{
    return _grammaticalGender | (_partOfSpeech << 3) | (_number << 8) | (_grammaticalCase << 12) | (_determination << 17)
        | (_grammaticalPerson << 19) | (_pronounType << 22) | ((NSUInteger)_definiteness << 25);
}

- (NSString *)description
{
    return [NSString stringWithFormat:@"<morphology: gender=%ld partOfSpeech=%ld number=%ld case=%ld determination=%ld person=%ld pronounType=%ld definiteness=%ld>",
            (long)_grammaticalGender, (long)_partOfSpeech, (long)_number, (long)_grammaticalCase, (long)_determination,
            (long)_grammaticalPerson, (long)_pronounType, (long)_definiteness];
}

- (NSMorphologyCustomPronoun *)customPronounForLanguage:(NSString *)language
{
    return [_customPronouns objectForKey:baseLanguage(language)];
}

- (BOOL)setCustomPronoun:(NSMorphologyCustomPronoun *)features forLanguage:(NSString *)language error:(NSError **)error
{
    Class customPronounClass = NSClassFromString(@"NSMorphologyCustomPronoun");
    if (!customPronounClass || ![customPronounClass isSupportedForLanguage:language]) {
        if (error) *error = [NSError errorWithDomain:NSCocoaErrorDomain code:NSFeatureUnsupportedError userInfo:[NSDictionary dictionaryWithObjects:(id[]){ [NSString stringWithFormat:@"Custom pronouns are not supported for language %@.", language] } forKeys:(id[]){ NSLocalizedDescriptionKey } count:1]];
        return NO;
    }
    if (features) {
        // QUIRK: every required form must be present; the error code is inferred. Evidence tier: inference.
        // Test: nsmorphologypronoun.m (test_custom_pronoun_required_keys).
        for (NSString *key in [customPronounClass requiredKeysForLanguage:language]) {
            if (![[features valueForKey:key] length]) {
                if (error) *error = [NSError errorWithDomain:NSCocoaErrorDomain code:NSFormattingError userInfo:[NSDictionary dictionaryWithObjects:(id[]){ [NSString stringWithFormat:@"The custom pronoun is missing the required form %@.", key] } forKeys:(id[]){ NSLocalizedDescriptionKey } count:1]];
                return NO;
            }
        }
    }
    NSString *l = baseLanguage(language);
    if (features) {
        if (!_customPronouns) _customPronouns = [[NSMutableDictionary alloc] init];
        [_customPronouns setObject:[[features copy] autorelease] forKeyedSubscript:l];
    } else {
        [_customPronouns removeObjectForKey:l];
    }
    return YES;
}

- (BOOL)isUnspecified
{
    // Observed on macOS 26.7.3: only the gender, part of speech, number and custom pronouns make a morphology
    // specified; case, determination, person, pronoun type and definiteness alone do not.
    return !_grammaticalGender && !_partOfSpeech && !_number && ![_customPronouns count];
}

+ (NSMorphology *)userMorphology
{
    return [[[NSMorphology alloc] init] autorelease];
}

@end
