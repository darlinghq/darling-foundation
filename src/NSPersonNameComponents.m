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

#import <Foundation/NSPersonNameComponents.h>
#import <Foundation/NSLegacyIvarAccess.h>
#import <Foundation/NSCoder.h>
#import <Foundation/NSString.h>

// Keyed archives store the components inside a separate holder object under the key
// "NS.nameComponentsPrivate"; the root object itself carries no other keys. The holder writes all seven
// values, with nil encoded as the archive's null reference.
// Evidence: black-box observation on macOS 27 (tier 2), keyed archive dumped with plutil, probe
// vd-upstream/mac-probes/v217-personname.m. Test: nspersonnamecomponents.m (test_quirk_archive_layout).
@interface _NSPersonNameComponentsData : NSObject <NSSecureCoding>
{
    @public
    NSString *_namePrefix;
    NSString *_givenName;
    NSString *_middleName;
    NSString *_familyName;
    NSString *_nameSuffix;
    NSString *_nickname;
    NSPersonNameComponents *_phoneticRepresentation;
}
@end

@implementation _NSPersonNameComponentsData

+ (BOOL)supportsSecureCoding
{
    return YES;
}

- (void)dealloc
{
    [_namePrefix release];
    [_givenName release];
    [_middleName release];
    [_familyName release];
    [_nameSuffix release];
    [_nickname release];
    [_phoneticRepresentation release];
    [super dealloc];
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
    self = [super init];
    if (self != nil)
    {
        _namePrefix = [[coder decodeObjectOfClass:[NSString class] forKey:@"NS.namePrefix"] copy];
        _givenName = [[coder decodeObjectOfClass:[NSString class] forKey:@"NS.givenName"] copy];
        _middleName = [[coder decodeObjectOfClass:[NSString class] forKey:@"NS.middleName"] copy];
        _familyName = [[coder decodeObjectOfClass:[NSString class] forKey:@"NS.familyName"] copy];
        _nameSuffix = [[coder decodeObjectOfClass:[NSString class] forKey:@"NS.nameSuffix"] copy];
        _nickname = [[coder decodeObjectOfClass:[NSString class] forKey:@"NS.nickname"] copy];
        _phoneticRepresentation = [[coder decodeObjectOfClass:[NSPersonNameComponents class] forKey:@"NS.phoneticRepresentation"] copy];
    }
    return self;
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    [coder encodeObject:_familyName forKey:@"NS.familyName"];
    [coder encodeObject:_givenName forKey:@"NS.givenName"];
    [coder encodeObject:_middleName forKey:@"NS.middleName"];
    [coder encodeObject:_namePrefix forKey:@"NS.namePrefix"];
    [coder encodeObject:_nameSuffix forKey:@"NS.nameSuffix"];
    [coder encodeObject:_nickname forKey:@"NS.nickname"];
    [coder encodeObject:_phoneticRepresentation forKey:@"NS.phoneticRepresentation"];
}

@end

@implementation NSPersonNameComponents

NS_EXTRA_SYNTHESIZE_COPY(NSPersonNameComponents, namePrefix, _namePrefix, NSString *, namePrefix, setNamePrefix:)
NS_EXTRA_SYNTHESIZE_COPY(NSPersonNameComponents, givenName, _givenName, NSString *, givenName, setGivenName:)
NS_EXTRA_SYNTHESIZE_COPY(NSPersonNameComponents, middleName, _middleName, NSString *, middleName, setMiddleName:)
NS_EXTRA_SYNTHESIZE_COPY(NSPersonNameComponents, familyName, _familyName, NSString *, familyName, setFamilyName:)
NS_EXTRA_SYNTHESIZE_COPY(NSPersonNameComponents, nameSuffix, _nameSuffix, NSString *, nameSuffix, setNameSuffix:)
NS_EXTRA_SYNTHESIZE_COPY(NSPersonNameComponents, nickname, _nickname, NSString *, nickname, setNickname:)
NS_EXTRA_SYNTHESIZE_COPY(NSPersonNameComponents, phoneticRepresentation, _phoneticRepresentation, NSPersonNameComponents *, phoneticRepresentation, setPhoneticRepresentation:)

+ (BOOL)supportsSecureCoding
{
    return YES;
}

- (void)dealloc
{
    [NS_EXTRA(NSPersonNameComponents, self)->_namePrefix release];
    [NS_EXTRA(NSPersonNameComponents, self)->_givenName release];
    [NS_EXTRA(NSPersonNameComponents, self)->_middleName release];
    [NS_EXTRA(NSPersonNameComponents, self)->_familyName release];
    [NS_EXTRA(NSPersonNameComponents, self)->_nameSuffix release];
    [NS_EXTRA(NSPersonNameComponents, self)->_nickname release];
    [NS_EXTRA(NSPersonNameComponents, self)->_phoneticRepresentation release];
    NS_EXTRA_FREE(NSPersonNameComponents, self);
    [super dealloc];
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
    self = [super init];
    if (self != nil)
    {
        _NSPersonNameComponentsData *data = [coder decodeObjectOfClass:[_NSPersonNameComponentsData class] forKey:@"NS.nameComponentsPrivate"];
        if (data != nil)
        {
            NS_EXTRA(NSPersonNameComponents, self)->_namePrefix = [data->_namePrefix copy];
            NS_EXTRA(NSPersonNameComponents, self)->_givenName = [data->_givenName copy];
            NS_EXTRA(NSPersonNameComponents, self)->_middleName = [data->_middleName copy];
            NS_EXTRA(NSPersonNameComponents, self)->_familyName = [data->_familyName copy];
            NS_EXTRA(NSPersonNameComponents, self)->_nameSuffix = [data->_nameSuffix copy];
            NS_EXTRA(NSPersonNameComponents, self)->_nickname = [data->_nickname copy];
            NS_EXTRA(NSPersonNameComponents, self)->_phoneticRepresentation = [data->_phoneticRepresentation copy];
        }
    }
    return self;
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    _NSPersonNameComponentsData *data = [[_NSPersonNameComponentsData alloc] init];
    data->_namePrefix = [NS_EXTRA(NSPersonNameComponents, self)->_namePrefix retain];
    data->_givenName = [NS_EXTRA(NSPersonNameComponents, self)->_givenName retain];
    data->_middleName = [NS_EXTRA(NSPersonNameComponents, self)->_middleName retain];
    data->_familyName = [NS_EXTRA(NSPersonNameComponents, self)->_familyName retain];
    data->_nameSuffix = [NS_EXTRA(NSPersonNameComponents, self)->_nameSuffix retain];
    data->_nickname = [NS_EXTRA(NSPersonNameComponents, self)->_nickname retain];
    data->_phoneticRepresentation = [NS_EXTRA(NSPersonNameComponents, self)->_phoneticRepresentation retain];
    [coder encodeObject:data forKey:@"NS.nameComponentsPrivate"];
    [data release];
}

- (id)copyWithZone:(NSZone *)zone
{
    NSPersonNameComponents *copy = [[[self class] allocWithZone:zone] init];
    NS_EXTRA(NSPersonNameComponents, copy)->_namePrefix = [NS_EXTRA(NSPersonNameComponents, self)->_namePrefix copy];
    NS_EXTRA(NSPersonNameComponents, copy)->_givenName = [NS_EXTRA(NSPersonNameComponents, self)->_givenName copy];
    NS_EXTRA(NSPersonNameComponents, copy)->_middleName = [NS_EXTRA(NSPersonNameComponents, self)->_middleName copy];
    NS_EXTRA(NSPersonNameComponents, copy)->_familyName = [NS_EXTRA(NSPersonNameComponents, self)->_familyName copy];
    NS_EXTRA(NSPersonNameComponents, copy)->_nameSuffix = [NS_EXTRA(NSPersonNameComponents, self)->_nameSuffix copy];
    NS_EXTRA(NSPersonNameComponents, copy)->_nickname = [NS_EXTRA(NSPersonNameComponents, self)->_nickname copy];
    NS_EXTRA(NSPersonNameComponents, copy)->_phoneticRepresentation = [NS_EXTRA(NSPersonNameComponents, self)->_phoneticRepresentation copy];
    return copy;
}

static BOOL equalOrBothNil(id a, id b)
{
    return a == b || [a isEqual:b];
}

- (BOOL)isEqual:(id)other
{
    if (self == other)
    {
        return YES;
    }
    if (![other isKindOfClass:[NSPersonNameComponents class]])
    {
        return NO;
    }
    NSPersonNameComponents *components = other;
    return equalOrBothNil(NS_EXTRA(NSPersonNameComponents, self)->_namePrefix, NS_EXTRA(NSPersonNameComponents, components)->_namePrefix)
        && equalOrBothNil(NS_EXTRA(NSPersonNameComponents, self)->_givenName, NS_EXTRA(NSPersonNameComponents, components)->_givenName)
        && equalOrBothNil(NS_EXTRA(NSPersonNameComponents, self)->_middleName, NS_EXTRA(NSPersonNameComponents, components)->_middleName)
        && equalOrBothNil(NS_EXTRA(NSPersonNameComponents, self)->_familyName, NS_EXTRA(NSPersonNameComponents, components)->_familyName)
        && equalOrBothNil(NS_EXTRA(NSPersonNameComponents, self)->_nameSuffix, NS_EXTRA(NSPersonNameComponents, components)->_nameSuffix)
        && equalOrBothNil(NS_EXTRA(NSPersonNameComponents, self)->_nickname, NS_EXTRA(NSPersonNameComponents, components)->_nickname)
        && equalOrBothNil(NS_EXTRA(NSPersonNameComponents, self)->_phoneticRepresentation, NS_EXTRA(NSPersonNameComponents, components)->_phoneticRepresentation);
}

- (NSUInteger)hash
{
    return [NS_EXTRA(NSPersonNameComponents, self)->_givenName hash] ^ ([NS_EXTRA(NSPersonNameComponents, self)->_familyName hash] << 1) ^ ([NS_EXTRA(NSPersonNameComponents, self)->_middleName hash] << 2) ^ ([NS_EXTRA(NSPersonNameComponents, self)->_nickname hash] << 3);
}

// QUIRK: the description lists the seven values in this order and format, with no comma before the phonetic
// representation. Evidence: black-box observation on macOS 27 (tier 2), probe
// vd-upstream/mac-probes/v217-personname.m. Test: nspersonnamecomponents.m (test_quirk_description_format).
- (NSString *)description
{
    return [NSString stringWithFormat:@"<%@: %p> {givenName = %@, familyName = %@, middleName = %@, namePrefix = %@, nameSuffix = %@, nickname = %@ phoneticRepresentation = %@ }",
        [self class], self, NS_EXTRA(NSPersonNameComponents, self)->_givenName, NS_EXTRA(NSPersonNameComponents, self)->_familyName, NS_EXTRA(NSPersonNameComponents, self)->_middleName, NS_EXTRA(NSPersonNameComponents, self)->_namePrefix, NS_EXTRA(NSPersonNameComponents, self)->_nameSuffix, NS_EXTRA(NSPersonNameComponents, self)->_nickname, NS_EXTRA(NSPersonNameComponents, self)->_phoneticRepresentation];
}

@end
