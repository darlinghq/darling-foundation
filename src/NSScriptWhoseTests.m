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
#import <Foundation/NSException.h>
#import <Foundation/NSObjCRuntime.h>
#import <Foundation/NSScriptObjectSpecifiers.h>
#import <Foundation/NSString.h>

// The informal protocol NSScriptingComparisonMethods, which objects may implement.
@interface NSObject (DarlingScriptingComparisonsSent)
- (BOOL)scriptingIsEqualTo:(id)object;
- (BOOL)scriptingIsLessThanOrEqualTo:(id)object;
- (BOOL)scriptingIsLessThan:(id)object;
- (BOOL)scriptingIsGreaterThanOrEqualTo:(id)object;
- (BOOL)scriptingIsGreaterThan:(id)object;
- (BOOL)scriptingBeginsWith:(id)object;
- (BOOL)scriptingEndsWith:(id)object;
- (BOOL)scriptingContains:(id)object;
@end

@implementation NSScriptWhoseTest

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

// Whether a string or list begins with, ends with or contains another. A list also begins with, ends with and
// contains a single element of it, which is a GUESS. GUESS: case matters, and an empty string or list is nowhere.
static BOOL contains(id value, id other, NSTestComparisonOperation operation)
{
    value = plainString(value);
    other = plainString(other);
    if ([value isKindOfClass:[NSString class]])
    {
        if (![other isKindOfClass:[NSString class]] || [other length] == 0)
            return NO;
        if (operation == NSBeginsWithComparison)
            return [value hasPrefix:other];
        if (operation == NSEndsWithComparison)
            return [value hasSuffix:other];
        return [value rangeOfString:other].location != NSNotFound;
    }
    if (![value isKindOfClass:[NSArray class]])
        return NO;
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

    // GUESS: Cocoa gives NSString and NSAttributedString scripting comparison methods; Darling has none, so strings
    // are equal and ordered as NSComparisonMethods has it, and case matters for =, <, <=, > and >=. GUESS: what
    // compare: raises for two values that cannot be ordered passes through and ends the evaluation.
    switch (_comparisonOperator)
    {
        case NSEqualToComparison:
            if ([value respondsToSelector:@selector(scriptingIsEqualTo:)])
                return [value scriptingIsEqualTo:other];
            if ([other respondsToSelector:@selector(scriptingIsEqualTo:)])
                return [other scriptingIsEqualTo:value];
            return [plainString(value) isEqualTo:plainString(other)];
        // GUESS: the message goes to the specified object, as the isLessThan: page says; read literally, the pages of
        // the constants compare the other way round, the test object against it. GUESS: the inverse of "less than" is
        // "greater than", as the description of the informal protocol has it, though the pages of all four ordering
        // methods of NSComparisonMethods name the other inverse.
        case NSLessThanOrEqualToComparison:
            if ([value respondsToSelector:@selector(scriptingIsLessThanOrEqualTo:)])
                return [value scriptingIsLessThanOrEqualTo:other];
            if ([other respondsToSelector:@selector(scriptingIsGreaterThanOrEqualTo:)])
                return [other scriptingIsGreaterThanOrEqualTo:value];
            return [plainString(value) isLessThanOrEqualTo:plainString(other)];
        case NSLessThanComparison:
            if ([value respondsToSelector:@selector(scriptingIsLessThan:)])
                return [value scriptingIsLessThan:other];
            if ([other respondsToSelector:@selector(scriptingIsGreaterThan:)])
                return [other scriptingIsGreaterThan:value];
            return [plainString(value) isLessThan:plainString(other)];
        case NSGreaterThanOrEqualToComparison:
            if ([value respondsToSelector:@selector(scriptingIsGreaterThanOrEqualTo:)])
                return [value scriptingIsGreaterThanOrEqualTo:other];
            if ([other respondsToSelector:@selector(scriptingIsLessThanOrEqualTo:)])
                return [other scriptingIsLessThanOrEqualTo:value];
            return [plainString(value) isGreaterThanOrEqualTo:plainString(other)];
        case NSGreaterThanComparison:
            if ([value respondsToSelector:@selector(scriptingIsGreaterThan:)])
                return [value scriptingIsGreaterThan:other];
            if ([other respondsToSelector:@selector(scriptingIsLessThan:)])
                return [other scriptingIsLessThan:value];
            return [plainString(value) isGreaterThan:plainString(other)];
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
