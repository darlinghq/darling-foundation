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

// NSInflectionRule and NSInflectionRuleExplicit.

#import <Foundation/NSInflectionRule.h>
#include "CFOnce.h"
#import <Foundation/NSMorphology.h>
#import <Foundation/NSBundle.h>
#import <Foundation/NSCoder.h>
#import <Foundation/NSException.h>
#import <Foundation/NSLocale.h>
#import <Foundation/NSArray.h>
#import "NSMorphologyInternal.h"

@interface NSInflectionRule ()
- (instancetype)initInternal;
@end

@implementation NSInflectionRule

+ (BOOL)supportsSecureCoding { return YES; }

+ (NSInflectionRule *)automaticRule
{
    static NSInflectionRule *rule;
    static __CFOnceToken once;
    CF_ONCE_BEGIN(once) rule = [[NSInflectionRule alloc] initInternal]; CF_ONCE_END(once);
    return rule;
}

- (instancetype)initInternal { return [super init]; }
- (id)init { [self release]; [NSException raise:NSInvalidArgumentException format:@"NSInflectionRule is abstract: use +automaticRule"]; return nil; }
- (id)copyWithZone:(NSZone *)zone { return [self retain]; }
- (void)encodeWithCoder:(NSCoder *)coder {}
- (instancetype)initWithCoder:(NSCoder *)coder
{
    if (![coder allowsKeyedCoding]) { [self release]; return nil; }
    return [self initInternal];
}
- (BOOL)isEqual:(id)other { return other == self || ([other class] == [self class] && [self class] == [NSInflectionRule class]); }
- (NSUInteger)hash { return 1; }

+ (BOOL)canInflectLanguage:(NSString *)language { return languageSupportsInflection(language); }

+ (BOOL)canInflectPreferredLocalization
{
    NSString *l = [[[NSBundle mainBundle] preferredLocalizations] firstObject];
    return l ? languageSupportsInflection(l) : NO;
}

@end

@implementation NSInflectionRuleExplicit

+ (BOOL)supportsSecureCoding { return YES; }

- (instancetype)initWithMorphology:(NSMorphology *)morphology
{
    if (!morphology) { [self release]; [NSException raise:NSInvalidArgumentException format:@"*** -[NSInflectionRuleExplicit initWithMorphology:]: nil morphology"]; }
    if ((self = [super initInternal])) _morphology = [morphology copy];
    return self;
}

- (instancetype)initInternal { return [self initWithMorphology:[[[NSMorphology alloc] init] autorelease]]; }
- (void)dealloc { [_morphology release]; [super dealloc]; }
- (NSMorphology *)morphology { return _morphology; }
- (void)encodeWithCoder:(NSCoder *)coder { [coder encodeObject:_morphology forKey:@"NSMorphology"]; }

- (instancetype)initWithCoder:(NSCoder *)coder
{
    if (![coder allowsKeyedCoding]) { [self release]; return nil; }
    NSMorphology *m = [coder decodeObjectOfClass:[NSMorphology class] forKey:@"NSMorphology"];
    if (![m isKindOfClass:[NSMorphology class]]) { [self release]; return nil; }
    return [self initWithMorphology:m];
}

- (BOOL)isEqual:(id)other
{
    return other == self || ([other isKindOfClass:[NSInflectionRuleExplicit class]] && [_morphology isEqual:[(NSInflectionRuleExplicit *)other morphology]]);
}

- (NSUInteger)hash { return [_morphology hash]; }

@end
