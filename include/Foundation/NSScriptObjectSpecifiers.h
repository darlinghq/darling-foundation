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

#import <Foundation/NSObject.h>
#import <Foundation/NSLegacyIvarLayout.h>

@class NSArray, NSScriptClassDescription, NSScriptWhoseTest, NSString;

CF_ENUM(NSInteger) {
    NSNoSpecifierError = 0,
    NSNoTopLevelContainersSpecifierError,
    NSContainerSpecifierError,
    NSUnknownKeySpecifierError,
    NSInvalidIndexSpecifierError,
    NSInternalSpecifierError,
    NSOperationNotSupportedForKeySpecifierError
};

// The numbers follow the declaration in Apple's archived class reference.
typedef NS_ENUM(NSUInteger, NSRelativePosition) {
    NSRelativeAfter = 0,
    NSRelativeBefore
};

// The order, and so the numbers, follow the declaration in Apple's archived class reference.
typedef NS_ENUM(NSUInteger, NSInsertionPosition) {
    NSPositionAfter,
    NSPositionBefore,
    NSPositionBeginning,
    NSPositionEnd,
    NSPositionReplace
};

// The numbers follow the declaration in Apple's archived class reference.
typedef NS_ENUM(NSUInteger, NSWhoseSubelementIdentifier) {
    NSIndexSubelement = 0,
    NSEverySubelement,
    NSMiddleSubelement,
    NSRandomSubelement,
    NSNoSubelement
};

@interface NSScriptObjectSpecifier : NSObject <NSSecureCoding>
{
    struct _NSScriptObjectSpecifierState *_state;
}

- (instancetype)initWithContainerClassDescription:(NSScriptClassDescription *)classDesc
                               containerSpecifier:(NSScriptObjectSpecifier *)container
                                              key:(NSString *)property;
- (instancetype)initWithContainerSpecifier:(NSScriptObjectSpecifier *)container key:(NSString *)property;

- (id)objectsByEvaluatingWithContainers:(id)containers;
- (NSInteger *)indicesOfObjectsByEvaluatingWithContainer:(id)container count:(NSInteger *)count;

@property (assign) NSScriptObjectSpecifier *childSpecifier;
@property (retain) NSScriptObjectSpecifier *containerSpecifier;
@property (retain) NSScriptClassDescription *containerClassDescription;
@property (copy) NSString *key;
@property (retain, readonly) NSScriptClassDescription *keyClassDescription;
@property BOOL containerIsObjectBeingTested;
@property BOOL containerIsRangeContainerObject;
@property (retain, readonly) id objectsByEvaluatingSpecifier;
@property NSInteger evaluationErrorNumber;
@property (retain, readonly) NSScriptObjectSpecifier *evaluationErrorSpecifier;

@end

@interface NSObject (NSScriptObjectSpecifiers)
- (NSScriptObjectSpecifier *)objectSpecifier;
- (NSArray *)indicesOfObjectsByEvaluatingObjectSpecifier:(NSScriptObjectSpecifier *)specifier;
@end

@interface NSIndexSpecifier : NSScriptObjectSpecifier

- (instancetype)initWithContainerClassDescription:(NSScriptClassDescription *)classDesc
                               containerSpecifier:(NSScriptObjectSpecifier *)container
                                              key:(NSString *)property
                                            index:(NSInteger)index;

@property NSInteger index;

@end

@interface NSMiddleSpecifier : NSScriptObjectSpecifier
@end

@interface NSNameSpecifier : NSScriptObjectSpecifier

- (instancetype)initWithContainerClassDescription:(NSScriptClassDescription *)classDesc
                               containerSpecifier:(NSScriptObjectSpecifier *)container
                                              key:(NSString *)property
                                             name:(NSString *)name;

@property (copy) NSString *name;

@end

@interface NSPositionalSpecifier : NSObject
{
    NS_EXTRA_IVARS_BEGIN(NSPositionalSpecifier)
    NSInsertionPosition _position;
    NSScriptObjectSpecifier *_objectSpecifier;
    NSScriptClassDescription *_insertionClassDescription;
    id _insertionContainer;
    NSString *_insertionKey;
    NSInteger _insertionIndex;
    BOOL _insertionReplaces;
    BOOL _evaluated;
    NS_EXTRA_IVARS_END(NSPositionalSpecifier)
    NS_LEGACY_IVAR_PAD(_NSPositionalSpecifierReserved, 16)
}

- (instancetype)initWithPosition:(NSInsertionPosition)position objectSpecifier:(NSScriptObjectSpecifier *)specifier;

- (void)evaluate;
- (void)setInsertionClassDescription:(NSScriptClassDescription *)classDescription;

@property (readonly) NSInsertionPosition position;
@property (retain, readonly) NSScriptObjectSpecifier *objectSpecifier;
@property (retain, readonly) id insertionContainer;
@property (copy, readonly) NSString *insertionKey;
@property (readonly) NSInteger insertionIndex;
@property (readonly) BOOL insertionReplaces;

@end

@interface NSPropertySpecifier : NSScriptObjectSpecifier
@end

@interface NSRandomSpecifier : NSScriptObjectSpecifier
@end

@interface NSRangeSpecifier : NSScriptObjectSpecifier

- (instancetype)initWithContainerClassDescription:(NSScriptClassDescription *)classDesc
                               containerSpecifier:(NSScriptObjectSpecifier *)container
                                              key:(NSString *)property
                                   startSpecifier:(NSScriptObjectSpecifier *)startSpec
                                     endSpecifier:(NSScriptObjectSpecifier *)endSpec;

@property (retain) NSScriptObjectSpecifier *startSpecifier;
@property (retain) NSScriptObjectSpecifier *endSpecifier;

@end

@interface NSRelativeSpecifier : NSScriptObjectSpecifier

- (instancetype)initWithContainerClassDescription:(NSScriptClassDescription *)classDesc
                               containerSpecifier:(NSScriptObjectSpecifier *)container
                                              key:(NSString *)property
                                 relativePosition:(NSRelativePosition)relPos
                                    baseSpecifier:(NSScriptObjectSpecifier *)baseSpecifier;

@property NSRelativePosition relativePosition;
@property (retain) NSScriptObjectSpecifier *baseSpecifier;

@end

@interface NSUniqueIDSpecifier : NSScriptObjectSpecifier

- (instancetype)initWithContainerClassDescription:(NSScriptClassDescription *)classDesc
                               containerSpecifier:(NSScriptObjectSpecifier *)container
                                              key:(NSString *)property
                                             uniqueID:(id)uniqueID;

@property (copy) id uniqueID;

@end

@interface NSWhoseSpecifier : NSScriptObjectSpecifier

- (instancetype)initWithContainerClassDescription:(NSScriptClassDescription *)classDesc
                               containerSpecifier:(NSScriptObjectSpecifier *)container
                                              key:(NSString *)property
                                             test:(NSScriptWhoseTest *)test;

@property (retain) NSScriptWhoseTest *test;
@property NSWhoseSubelementIdentifier startSubelementIdentifier;
@property NSInteger startSubelementIndex;
@property NSWhoseSubelementIdentifier endSubelementIdentifier;
@property NSInteger endSubelementIndex;

@end
