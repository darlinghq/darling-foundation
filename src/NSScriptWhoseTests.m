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

#import <Foundation/NSScriptWhoseTests.h>
#import <Foundation/NSArray.h>
#import <Foundation/NSAttributedString.h>
#import <Foundation/NSCoder.h>
#import <Foundation/NSData.h>
#import <Foundation/NSDate.h>
#import <Foundation/NSDictionary.h>
#import <Foundation/NSException.h>
#import <Foundation/NSNull.h>
#import <Foundation/NSObjCRuntime.h>
#import <Foundation/NSScriptObjectSpecifiers.h>
#import <Foundation/NSString.h>
#import <Foundation/NSValue.h>

#import "NSScriptSuitesPrivate.h"

// Only keyed archives are supported. GUESS: the keys are Darling's own, as the format macOS writes is not
// documented.
static void requireKeyedCoding(NSCoder *coder)
{
    if (![coder allowsKeyedCoding])
        [NSException raise:NSInvalidArgumentException format:@"Whose tests need a keyed coder"];
}

@implementation NSScriptWhoseTest

- (instancetype)initWithCoder:(NSCoder *)coder
{
    requireKeyedCoding(coder);
    return [self init];
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    requireKeyedCoding(coder);
}

+ (BOOL)supportsSecureCoding
{
    return YES;
}

- (BOOL)_refersTo:(id)target seen:(NSMutableSet *)seen
{
    return self == target;
}

- (BOOL)isTrue
{
    // GUESS: the class is abstract in the documentation; the base returns NO.
    return NO;
}

@end

typedef NS_ENUM(NSUInteger, DarlingLogicalTestOperation) {
    DarlingLogicalTestAnd,
    DarlingLogicalTestOr,
    DarlingLogicalTestNot
};

@implementation NSLogicalTest

- (id)_darlingInitWithOperation:(DarlingLogicalTestOperation)operation subTests:(NSArray *)subTests
{
    if ((self = [super init]))
    {
        _operation = operation;
        _subTests = [subTests copy];
    }
    return self;
}

- (id)initAndTestWithTests:(NSArray *)subTests
{
    return [self _darlingInitWithOperation:DarlingLogicalTestAnd subTests:subTests];
}

- (id)initOrTestWithTests:(NSArray *)subTests
{
    return [self _darlingInitWithOperation:DarlingLogicalTestOr subTests:subTests];
}

- (id)initNotTestWithTest:(NSScriptWhoseTest *)subTest
{
    // GUESS: a nil subtest raises; the public documentation does not say what happens.
    if (subTest == nil)
    {
        [self release];
        [NSException raise:NSInvalidArgumentException format:@"-initNotTestWithTest: requires a test"];
    }
    return [self _darlingInitWithOperation:DarlingLogicalTestNot subTests:[NSArray arrayWithObjects:(id[]){ subTest } count:1]];
}

- (void)dealloc
{
    [_subTests release];
    [super dealloc];
}

// An archive that cannot be restored gives nil: GUESS, as for specifiers. That includes subtests that lead back
// to the test, which would never finish.
- (instancetype)initWithCoder:(NSCoder *)coder
{
    self = [super initWithCoder:coder];
    if (self == nil)
        return nil;
    NSInteger operation = [coder decodeIntegerForKey:@"DSOperation"];
    NSArray *subTests = [coder decodeObjectOfClasses:[NSSet setWithObjects:[NSArray class],
        [NSScriptWhoseTest class], nil] forKey:@"DSSubTests"];
    BOOL valid = [coder containsValueForKey:@"DSOperation"] && operation >= 0
        && operation <= DarlingLogicalTestNot
        && ([subTests isKindOfClass:[NSArray class]] || (subTests == nil && ![coder containsValueForKey:@"DSSubTests"]))
        && (operation != DarlingLogicalTestNot || [subTests count] == 1);
    if (valid)
    {
        for (id test in subTests)
            valid = valid && [test isKindOfClass:[NSScriptWhoseTest class]]
                && ![test _refersTo:self seen:[NSMutableSet set]];
    }
    if (!valid)
    {
        [self release];
        return nil;
    }
    _operation = operation;
    _subTests = [subTests copy];
    return self;
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    [super encodeWithCoder:coder];
    [coder encodeInteger:_operation forKey:@"DSOperation"];
    if (_subTests != nil)
        [coder encodeObject:_subTests forKey:@"DSSubTests"];
}

+ (BOOL)supportsSecureCoding
{
    return YES;
}

- (BOOL)_refersTo:(id)target seen:(NSMutableSet *)seen
{
    if (self == target)
        return YES;
    if ([seen containsObject:self])
        return NO;
    [seen addObject:self];
    for (NSScriptWhoseTest *test in _subTests)
    {
        if ([test _refersTo:target seen:seen])
            return YES;
    }
    return NO;
}

// GUESS: an empty or nil AND list is true and an empty or nil OR list is false (the usual identity
// elements); the public documentation does not say.
- (BOOL)isTrue
{
    switch (_operation)
    {
        case DarlingLogicalTestAnd:
            for (NSScriptWhoseTest *test in _subTests)
            {
                if (![test isTrue])
                    return NO;
            }
            return YES;
        case DarlingLogicalTestOr:
            for (NSScriptWhoseTest *test in _subTests)
            {
                if ([test isTrue])
                    return YES;
            }
            return NO;
        case DarlingLogicalTestNot:
            return ![[_subTests firstObject] isTrue];
    }
    return NO;
}

@end

// Cocoa compares attributed strings for scripting by their characters.
static id plainString(id object)
{
    return [object isKindOfClass:[NSAttributedString class]] ? [(NSAttributedString *)object string] : object;
}

// Documented: Cocoa gives NSString and NSAttributedString these methods, and no other class.
// https://developer.apple.com/documentation/objectivec/nsscriptingcomparisonmethods
// QUIRK: strings compare without regard to case (other differences, diacritics among them, matter); nil and
// objects that are no string match nothing, and nothing begins with, ends with or contains an empty string.
// Black-box observation on macOS 10.14.4 and 26.7.3.
// Test: testScriptingStringCase in tests/nsscriptwhosetests.m.
@implementation NSString (NSScriptingComparisonMethods)

// How the receiver orders against the object, in *result; NO for what is no string.
static BOOL order(NSString *string, id object, NSComparisonResult *result)
{
    id other = plainString(object);
    if (![other isKindOfClass:[NSString class]])
        return NO;
    *result = [string caseInsensitiveCompare:other];
    return YES;
}

- (BOOL)scriptingIsEqualTo:(id)object
{
    NSComparisonResult result;
    return order(self, object, &result) && result == NSOrderedSame;
}

- (BOOL)scriptingIsLessThanOrEqualTo:(id)object
{
    NSComparisonResult result;
    return order(self, object, &result) && result != NSOrderedDescending;
}

- (BOOL)scriptingIsLessThan:(id)object
{
    NSComparisonResult result;
    return order(self, object, &result) && result == NSOrderedAscending;
}

- (BOOL)scriptingIsGreaterThanOrEqualTo:(id)object
{
    NSComparisonResult result;
    return order(self, object, &result) && result != NSOrderedAscending;
}

- (BOOL)scriptingIsGreaterThan:(id)object
{
    NSComparisonResult result;
    return order(self, object, &result) && result == NSOrderedDescending;
}

// Whether the object is in the string, at the place the options ask for.
static BOOL finds(NSString *string, id object, NSStringCompareOptions options)
{
    id other = plainString(object);
    return [other isKindOfClass:[NSString class]] && [other length] != 0
        && [string rangeOfString:other options:options | NSCaseInsensitiveSearch].location != NSNotFound;
}

- (BOOL)scriptingBeginsWith:(id)object
{
    return finds(self, object, NSAnchoredSearch);
}

- (BOOL)scriptingEndsWith:(id)object
{
    return finds(self, object, NSAnchoredSearch | NSBackwardsSearch);
}

- (BOOL)scriptingContains:(id)object
{
    return finds(self, object, 0);
}

@end

@implementation NSAttributedString (NSScriptingComparisonMethods)

- (BOOL)scriptingIsEqualTo:(id)object
{
    return [[self string] scriptingIsEqualTo:object];
}

- (BOOL)scriptingIsLessThanOrEqualTo:(id)object
{
    return [[self string] scriptingIsLessThanOrEqualTo:object];
}

- (BOOL)scriptingIsLessThan:(id)object
{
    return [[self string] scriptingIsLessThan:object];
}

- (BOOL)scriptingIsGreaterThanOrEqualTo:(id)object
{
    return [[self string] scriptingIsGreaterThanOrEqualTo:object];
}

- (BOOL)scriptingIsGreaterThan:(id)object
{
    return [[self string] scriptingIsGreaterThan:object];
}

- (BOOL)scriptingBeginsWith:(id)object
{
    return [[self string] scriptingBeginsWith:object];
}

- (BOOL)scriptingEndsWith:(id)object
{
    return [[self string] scriptingEndsWith:object];
}

- (BOOL)scriptingContains:(id)object
{
    return [[self string] scriptingContains:object];
}

@end

// Whether a list begins with, ends with or contains another, or a single element, which is a GUESS. GUESS: an
// empty list is nowhere.
static BOOL contains(id value, id other, NSTestComparisonOperation operation)
{
    if (![value isKindOfClass:[NSArray class]])
        return NO;
    other = plainString(other);
    NSArray *part = [other isKindOfClass:[NSArray class]] ? other : [NSArray arrayWithObject:other];
    NSUInteger size = [value count], length = [part count];
    if (length == 0 || length > size)
        return NO;
    NSUInteger from = operation == NSEndsWithComparison ? size - length : 0;
    NSUInteger to = operation == NSBeginsWithComparison ? 0 : size - length;
    for (NSUInteger at = from; at <= to; at++)
    {
        if ([[value subarrayWithRange:NSMakeRange(at, length)] isEqualToArray:part])
            return YES;
    }
    return NO;
}

@implementation NSSpecifierTest

- (id)initWithObjectSpecifier:(NSScriptObjectSpecifier *)obj1
           comparisonOperator:(NSTestComparisonOperation)compOp
                   testObject:(id)obj2
{
    if ((self = [super init]))
    {
        _object1 = [obj1 retain];
        _comparisonOperator = compOp;
        _object2 = [obj2 retain];
    }
    return self;
}

- (void)dealloc
{
    [_object1 release];
    [_object2 release];
    [super dealloc];
}

// A test object of a class not listed here cannot be decoded with secure coding.
- (instancetype)initWithCoder:(NSCoder *)coder
{
    self = [super initWithCoder:coder];
    if (self == nil)
        return nil;
    NSInteger operation = [coder decodeIntegerForKey:@"DSOperator"];
    NSScriptObjectSpecifier *specifier = [coder decodeObjectOfClass:[NSScriptObjectSpecifier class]
                                                             forKey:@"DSSpecifier"];
    NSSet *classes = [NSSet setWithObjects:[NSString class], [NSNumber class], [NSDate class], [NSData class],
        [NSArray class], [NSDictionary class], [NSNull class], [NSScriptObjectSpecifier class], nil];
    id testObject = [coder decodeObjectOfClasses:classes forKey:@"DSTestObject"];
    if (![coder containsValueForKey:@"DSOperator"] || operation < 0 || operation > NSContainsComparison
        || !([specifier isKindOfClass:[NSScriptObjectSpecifier class]]
             || (specifier == nil && ![coder containsValueForKey:@"DSSpecifier"]))
        || (testObject == nil && [coder containsValueForKey:@"DSTestObject"])
        || [specifier _refersTo:self seen:[NSMutableSet set]]
        || ([testObject isKindOfClass:[NSScriptObjectSpecifier class]]
            && [testObject _refersTo:self seen:[NSMutableSet set]]))
    {
        [self release];
        return nil;
    }
    _comparisonOperator = operation;
    _object1 = [specifier retain];
    _object2 = [testObject retain];
    return self;
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    [super encodeWithCoder:coder];
    [coder encodeInteger:_comparisonOperator forKey:@"DSOperator"];
    if (_object1 != nil)
        [coder encodeObject:_object1 forKey:@"DSSpecifier"];
    if (_object2 != nil)
        [coder encodeObject:_object2 forKey:@"DSTestObject"];
}

+ (BOOL)supportsSecureCoding
{
    return YES;
}

- (BOOL)_refersTo:(id)target seen:(NSMutableSet *)seen
{
    if (self == target)
        return YES;
    if ([seen containsObject:self])
        return NO;
    [seen addObject:self];
    return [_object1 _refersTo:target seen:seen]
        || ([_object2 isKindOfClass:[NSScriptObjectSpecifier class]] && [_object2 _refersTo:target seen:seen]);
}

- (BOOL)isTrue
{
    // GUESS: a test whose specifier, or specifier test object, evaluates to nothing is false, so a NOT of it is
    // true. The test object is not evaluated after the specifier has given nothing.
    id value = [_object1 objectsByEvaluatingSpecifier];
    if (value == nil)
        return NO;
    id other = _object2;
    if ([other isKindOfClass:[NSScriptObjectSpecifier class]])
        other = [other objectsByEvaluatingSpecifier];
    // GUESS: nothing compares with nil.
    if (other == nil)
        return NO;

    // Documented order: the value's scripting method, else the test object's inverse, else NSComparisonMethods.
    // GUESS: what compare: raises for two values that cannot be ordered passes through and ends the evaluation.
    switch (_comparisonOperator)
    {
        case NSEqualToComparison:
            if ([value respondsToSelector:@selector(scriptingIsEqualTo:)])
                return [value scriptingIsEqualTo:other];
            if ([other respondsToSelector:@selector(scriptingIsEqualTo:)])
                return [other scriptingIsEqualTo:value];
            return [value isEqualTo:other];
        // GUESS: the message goes to the specified object, as the isLessThan: page says; read literally, the pages of
        // the constants compare the other way round, the test object against it. GUESS: the inverse of "less than" is
        // "greater than", as the description of the informal protocol has it, though the pages of all four ordering
        // methods of NSComparisonMethods name the other inverse.
        case NSLessThanOrEqualToComparison:
            if ([value respondsToSelector:@selector(scriptingIsLessThanOrEqualTo:)])
                return [value scriptingIsLessThanOrEqualTo:other];
            if ([other respondsToSelector:@selector(scriptingIsGreaterThanOrEqualTo:)])
                return [other scriptingIsGreaterThanOrEqualTo:value];
            return [value isLessThanOrEqualTo:other];
        case NSLessThanComparison:
            if ([value respondsToSelector:@selector(scriptingIsLessThan:)])
                return [value scriptingIsLessThan:other];
            if ([other respondsToSelector:@selector(scriptingIsGreaterThan:)])
                return [other scriptingIsGreaterThan:value];
            return [value isLessThan:other];
        case NSGreaterThanOrEqualToComparison:
            if ([value respondsToSelector:@selector(scriptingIsGreaterThanOrEqualTo:)])
                return [value scriptingIsGreaterThanOrEqualTo:other];
            if ([other respondsToSelector:@selector(scriptingIsLessThanOrEqualTo:)])
                return [other scriptingIsLessThanOrEqualTo:value];
            return [value isGreaterThanOrEqualTo:other];
        case NSGreaterThanComparison:
            if ([value respondsToSelector:@selector(scriptingIsGreaterThan:)])
                return [value scriptingIsGreaterThan:other];
            if ([other respondsToSelector:@selector(scriptingIsLessThan:)])
                return [other scriptingIsLessThan:value];
            return [value isGreaterThan:other];
        // These three have no inverse and no counterpart in NSComparisonMethods.
        case NSBeginsWithComparison:
            if ([value respondsToSelector:@selector(scriptingBeginsWith:)])
                return [value scriptingBeginsWith:other];
            return contains(value, other, _comparisonOperator);
        case NSEndsWithComparison:
            if ([value respondsToSelector:@selector(scriptingEndsWith:)])
                return [value scriptingEndsWith:other];
            return contains(value, other, _comparisonOperator);
        case NSContainsComparison:
            if ([value respondsToSelector:@selector(scriptingContains:)])
                return [value scriptingContains:other];
            return contains(value, other, _comparisonOperator);
    }
    // GUESS: a number that is no comparison operator raises.
    [NSException raise:NSInternalInconsistencyException format:@"Unknown comparison operator %lu",
        (unsigned long)_comparisonOperator];
    return NO;
}

@end
