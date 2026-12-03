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

// NSTermOfAddress.

#import <Foundation/NSTermOfAddress.h>
#import <Foundation/NSMorphology.h>
#import <Foundation/NSCoder.h>
#import <Foundation/NSException.h>
#import <Foundation/NSArray.h>
#import <Foundation/NSSet.h>

#define EQ(a, b) ((a) == (b) || [(a) isEqual:(b)])

typedef NS_ENUM(NSInteger, TermKind) { TermKindNeutral, TermKindFeminine, TermKindMasculine, TermKindCurrentUser, TermKindLocalized };

@implementation NSTermOfAddress

+ (BOOL)supportsSecureCoding { return YES; }

- (instancetype)initWithKind:(TermKind)kind language:(NSString *)language pronouns:(NSArray *)pronouns
{
    if ((self = [super init])) {
        _kind = kind;
        _languageIdentifier = [language copy];
        _pronouns = [pronouns copy];
    }
    return self;
}

+ (instancetype)termOfKind:(TermKind)kind
{
    return [[[self alloc] initWithKind:kind language:nil pronouns:nil] autorelease];
}

+ (instancetype)neutral { return [self termOfKind:TermKindNeutral]; }
+ (instancetype)feminine { return [self termOfKind:TermKindFeminine]; }
+ (instancetype)masculine { return [self termOfKind:TermKindMasculine]; }
+ (instancetype)currentUser { return [self termOfKind:TermKindCurrentUser]; }

+ (instancetype)localizedForLanguageIdentifier:(NSString *)language withPronouns:(NSArray *)pronouns
{
    if (!language || !pronouns) [NSException raise:NSInvalidArgumentException format:@"*** +[NSTermOfAddress localizedForLanguageIdentifier:withPronouns:]: nil argument"];
    return [[[self alloc] initWithKind:TermKindLocalized language:language pronouns:pronouns] autorelease];
}

+ (instancetype)new { [NSException raise:NSInvalidArgumentException format:@"+[NSTermOfAddress new] is unavailable"]; return nil; }
- (instancetype)init { [self release]; [NSException raise:NSInvalidArgumentException format:@"-[NSTermOfAddress init] is unavailable"]; return nil; }
- (void)dealloc { [_languageIdentifier release]; [_pronouns release]; [super dealloc]; }
- (NSString *)languageIdentifier { return _languageIdentifier; }
- (NSArray *)pronouns { return _pronouns; }
- (id)copyWithZone:(NSZone *)zone { return [self retain]; }

- (void)encodeWithCoder:(NSCoder *)coder
{
    [coder encodeInteger:_kind forKey:@"NSTermKind"];
    [coder encodeObject:_languageIdentifier forKey:@"NSLanguageIdentifier"];
    [coder encodeObject:_pronouns forKey:@"NSPronouns"];
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
    if (![coder allowsKeyedCoding]) { [self release]; return nil; }
    TermKind kind = (TermKind)[coder decodeIntegerForKey:@"NSTermKind"];
    NSString *lang = [coder decodeObjectOfClass:[NSString class] forKey:@"NSLanguageIdentifier"];
    NSArray *p = [coder decodeObjectOfClasses:[NSSet setWithObjects:[NSArray class], [NSMorphologyPronoun class], nil] forKey:@"NSPronouns"];
    if (kind < TermKindNeutral || kind > TermKindLocalized) { [self release]; return nil; }
    if (lang && ![lang isKindOfClass:[NSString class]]) { [self release]; return nil; }
    if (p) {
        if (![p isKindOfClass:[NSArray class]]) { [self release]; return nil; }
        for (id elem in p) {
            if (![elem isKindOfClass:[NSMorphologyPronoun class]]) { [self release]; return nil; }
        }
    }
    if (kind == TermKindLocalized && (!lang || !p)) { [self release]; return nil; }
    return [self initWithKind:kind language:lang pronouns:p];
}

- (BOOL)isEqual:(id)other
{
    if (other == self) return YES;
    if (![other isKindOfClass:[NSTermOfAddress class]]) return NO;
    NSTermOfAddress *o = other;
    return _kind == o->_kind && EQ(_languageIdentifier, o->_languageIdentifier) && EQ(_pronouns, o->_pronouns);
}

- (NSUInteger)hash { return (NSUInteger)_kind ^ [_languageIdentifier hash]; }

@end
