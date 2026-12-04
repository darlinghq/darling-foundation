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

// NSMorphologyPronoun and NSMorphologyCustomPronoun.
// QUIRK: the set of required forms per language is not documented; all five forms are required.
// Evidence tier: inference. Test: nsmorphologypronoun.m (test_custom_pronoun_required_keys).

#import <Foundation/NSMorphology.h>
#import <Foundation/NSCoder.h>
#import <Foundation/NSException.h>
#import <Foundation/NSDictionary.h>
#import <Foundation/NSArray.h>
#import "NSMorphologyInternal.h"

#define EQ(a, b) ((a) == (b) || [(a) isEqual:(b)])

@implementation NSMorphologyPronoun

+ (BOOL)supportsSecureCoding { return YES; }

- (instancetype)initWithPronoun:(NSString *)pronoun morphology:(NSMorphology *)morphology dependentMorphology:(NSMorphology *)dependentMorphology
{
    if (!pronoun || !morphology) {
        [self release];
        [NSException raise:NSInvalidArgumentException format:@"*** -[NSMorphologyPronoun initWithPronoun:morphology:dependentMorphology:]: nil pronoun or morphology"];
    }
    if ((self = [super init])) {
        _pronoun = [pronoun copy];
        _morphology = [morphology copy];
        _dependentMorphology = [dependentMorphology copy];
    }
    return self;
}

- (void)dealloc
{
    [_pronoun release]; [_morphology release]; [_dependentMorphology release];
    [super dealloc];
}

- (NSString *)pronoun { return [[_pronoun copy] autorelease]; }
- (NSMorphology *)morphology { return _morphology; }
- (NSMorphology *)dependentMorphology { return _dependentMorphology; }

- (id)copyWithZone:(NSZone *)zone { return [self retain]; }

- (void)encodeWithCoder:(NSCoder *)coder
{
    [coder encodeObject:_pronoun forKey:@"NSPronoun"];
    [coder encodeObject:_morphology forKey:@"NSMorphology"];
    [coder encodeObject:_dependentMorphology forKey:@"NSDependentMorphology"];
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
    if (![coder allowsKeyedCoding]) { [self release]; return nil; }
    NSString *p = [coder decodeObjectOfClass:[NSString class] forKey:@"NSPronoun"];
    NSMorphology *m = [coder decodeObjectOfClass:[NSMorphology class] forKey:@"NSMorphology"];
    NSMorphology *d = [coder decodeObjectOfClass:[NSMorphology class] forKey:@"NSDependentMorphology"];
    if (![p isKindOfClass:[NSString class]] || ![m isKindOfClass:[NSMorphology class]] || (d && ![d isKindOfClass:[NSMorphology class]])) {
        [self release];
        return nil;
    }
    return [self initWithPronoun:p morphology:m dependentMorphology:d];
}

- (BOOL)isEqual:(id)other
{
    if (other == self) return YES;
    if (![other isKindOfClass:[NSMorphologyPronoun class]]) return NO;
    NSMorphologyPronoun *o = other;
    return [_pronoun isEqual:o->_pronoun] && [_morphology isEqual:o->_morphology]
        && (_dependentMorphology == o->_dependentMorphology || [_dependentMorphology isEqual:o->_dependentMorphology]);
}

- (NSUInteger)hash { return [_pronoun hash] ^ [_morphology hash]; }

@end

@implementation NSMorphologyCustomPronoun

@dynamic subjectForm, objectForm, possessiveForm, possessiveAdjectiveForm, reflexiveForm;

+ (BOOL)supportsSecureCoding { return YES; }

+ (BOOL)isSupportedForLanguage:(NSString *)language { return languageSupportsInflection(language); }

// QUIRK: the set of required forms per language is not documented; all five forms are required.
// Evidence tier: inference. Test: nsmorphologypronoun.m (test_custom_pronoun_required_keys).
+ (NSArray *)requiredKeysForLanguage:(NSString *)language
{
    if (![self isSupportedForLanguage:language]) return [NSArray array];
    return [NSArray arrayWithObjects:(id[]){ @"subjectForm", @"objectForm", @"possessiveForm", @"possessiveAdjectiveForm", @"reflexiveForm" } count:5];
}

#define ACCESSORS(name, setter) \
- (NSString *)name { return _##name; } \
- (void)setter:(NSString *)v { if (v != _##name) { [_##name release]; _##name = [v copy]; } }
ACCESSORS(subjectForm, setSubjectForm)
ACCESSORS(objectForm, setObjectForm)
ACCESSORS(possessiveForm, setPossessiveForm)
ACCESSORS(possessiveAdjectiveForm, setPossessiveAdjectiveForm)
ACCESSORS(reflexiveForm, setReflexiveForm)

- (void)dealloc
{
    [_subjectForm release]; [_objectForm release]; [_possessiveForm release]; [_possessiveAdjectiveForm release]; [_reflexiveForm release];
    [super dealloc];
}

- (id)copyWithZone:(NSZone *)zone
{
    NSMorphologyCustomPronoun *c = [[[self class] allocWithZone:zone] init];
    c.subjectForm = _subjectForm; c.objectForm = _objectForm; c.possessiveForm = _possessiveForm;
    c.possessiveAdjectiveForm = _possessiveAdjectiveForm; c.reflexiveForm = _reflexiveForm;
    return c;
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    [coder encodeObject:_subjectForm forKey:@"subjectForm"];
    [coder encodeObject:_objectForm forKey:@"objectForm"];
    [coder encodeObject:_possessiveForm forKey:@"possessiveForm"];
    [coder encodeObject:_possessiveAdjectiveForm forKey:@"possessiveAdjectiveForm"];
    [coder encodeObject:_reflexiveForm forKey:@"reflexiveForm"];
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
    if (![coder allowsKeyedCoding]) { [self release]; return nil; }
    if ((self = [super init])) {
        NSString *s = [coder decodeObjectOfClass:[NSString class] forKey:@"subjectForm"];
        NSString *o = [coder decodeObjectOfClass:[NSString class] forKey:@"objectForm"];
        NSString *p = [coder decodeObjectOfClass:[NSString class] forKey:@"possessiveForm"];
        NSString *pa = [coder decodeObjectOfClass:[NSString class] forKey:@"possessiveAdjectiveForm"];
        NSString *r = [coder decodeObjectOfClass:[NSString class] forKey:@"reflexiveForm"];
        if ((s && ![s isKindOfClass:[NSString class]]) || (o && ![o isKindOfClass:[NSString class]])
            || (p && ![p isKindOfClass:[NSString class]]) || (pa && ![pa isKindOfClass:[NSString class]])
            || (r && ![r isKindOfClass:[NSString class]])) {
            [self release];
            return nil;
        }
        self.subjectForm = s;
        self.objectForm = o;
        self.possessiveForm = p;
        self.possessiveAdjectiveForm = pa;
        self.reflexiveForm = r;
    }
    return self;
}

- (BOOL)isEqual:(id)other
{
    if (other == self) return YES;
    if (![other isKindOfClass:[NSMorphologyCustomPronoun class]]) return NO;
    NSMorphologyCustomPronoun *o = other;
    return EQ(_subjectForm, o->_subjectForm) && EQ(_objectForm, o->_objectForm) && EQ(_possessiveForm, o->_possessiveForm)
        && EQ(_possessiveAdjectiveForm, o->_possessiveAdjectiveForm) && EQ(_reflexiveForm, o->_reflexiveForm);
}

- (NSUInteger)hash { return [_subjectForm hash] ^ [_objectForm hash]; }

@end
