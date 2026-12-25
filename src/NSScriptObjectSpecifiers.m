/*
 This file is part of Darling.

 Copyright (C) 2019 Lubos Dolezel

 Darling is free softwareyou can redistribute it and/or modify
 it under the terms of the GNU General Public License as published by
 the Free Software Foundation, either version 3 of the License, or
 (at your option) any later version.

 Darling is distributed in the hope that it will be useful,
 but WITHOUT ANY WARRANTY; without even the implied warranty of
 MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 GNU General Public License for more details.

 You should have received a copy of the GNU General Public License
 along with Darling.  If not, see <http//www.gnu.org/licenses/>.
*/

#import <Foundation/NSScriptObjectSpecifiers.h>
#import <Foundation/NSLegacyIvarAccess.h>
#import <Foundation/NSArray.h>
#import <Foundation/NSCoder.h>
#import <Foundation/NSData.h>
#import <Foundation/NSException.h>
#import <Foundation/NSIndexSet.h>
#import <Foundation/NSNull.h>
#import <Foundation/NSObjCRuntime.h>
#import <Foundation/NSObjectScripting.h>
#import <Foundation/NSScriptClassDescription.h>
#import <Foundation/NSScriptExecutionContext.h>
#import <Foundation/NSScriptKeyValueCoding.h>
#import <Foundation/NSScriptSuiteRegistry.h>
#import <Foundation/NSScriptWhoseTests.h>
#import <Foundation/NSSet.h>
#import <Foundation/NSKeyValueCoding.h>
#import <Foundation/NSString.h>
#import <Foundation/NSValue.h>

#include <stdlib.h>

#import "NSScriptSuitesPrivate.h"

struct _NSScriptObjectSpecifierState {
    NSScriptObjectSpecifier *container; // retained
    NSScriptObjectSpecifier *child;     // not retained: the child retains its container
    NSScriptClassDescription *containerClassDescription;
    NSString *key;
    BOOL containerIsObjectBeingTested;
    BOOL containerIsRangeContainerObject;
    NSInteger errorNumber;
    NSScriptObjectSpecifier *errorSpecifier; // retained container; nil stands for the receiver
    // Neither is retained, and both are set only while a container's own method runs: that container, and the list
    // that takes what the default evaluation answers it, for a caller that works on places.
    id askedContainer;
    NSMutableArray *answers;
    // The subclasses' values are here: their instances must stay the size of the base class.
    NSInteger index;
    id value; // the name or the unique ID
    NSScriptObjectSpecifier *start, *end; // retained: the ends of a range
    NSScriptObjectSpecifier *base; // retained
    NSRelativePosition relativePosition;
    NSScriptWhoseTest *test; // retained
    NSWhoseSubelementIdentifier startSubelement, endSubelement;
    NSInteger startSubelementIndex, endSubelementIndex;
};

// What the subclasses in this file use.
@interface NSScriptObjectSpecifier (NSScriptObjectSpecifierSubclasses)
- (void)_fail:(NSInteger)number;
- (void)_setEvaluationError:(NSInteger)number specifier:(NSScriptObjectSpecifier *)failed;
- (id)_containerFromContext;
- (NSArray *)_elementsInContainer:(id)container;
- (id)_valueInContainer:(id)container found:(BOOL *)found;
- (id)_objectFromAccessorOfContainer:(id)container;
- (BOOL)_asks:(id)container;
- (id)_askContainer:(id)container remembering:(NSMutableArray *)answers;
- (void)_remember:(id)answer from:(id)value indices:(const NSInteger *)indices count:(NSInteger)count
        container:(id)container;
- (NSArray *)_placesNamedByContainer:(id)container inElements:(NSArray *)elements;
- (void)_setValue:(id)value;
- (NSInteger *)_indicesInContainer:(id)container count:(NSInteger *)count;
- (NSUInteger)_getFirst:(NSUInteger *)first last:(NSUInteger *)last
             ofElements:(NSArray *)elements inContainer:(id)container;
- (NSInteger *)_checkedIndicesInElements:(NSArray *)elements ofContainer:(id)container count:(NSInteger *)count;
- (BOOL)_mayNameNothing;
- (NSInteger)_errorForNothing;
- (BOOL)_failsAsWhole;
- (BOOL)_answersList;
- (NSUInteger)_placeOf:(NSScriptObjectSpecifier *)other last:(BOOL)last inElements:(NSArray *)elements
           ofContainer:(id)container;
- (NSInteger *)_indicesOfElementWithCode:(FourCharCode)code otherwiseKey:(NSString *)key
                             inContainer:(id)container count:(NSInteger *)count;
@end

@implementation NSScriptObjectSpecifier

- (instancetype)initWithContainerClassDescription:(NSScriptClassDescription *)classDesc
                               containerSpecifier:(NSScriptObjectSpecifier *)container
                                              key:(NSString *)property
{
    self = [super init];
    if (self == nil)
        return nil;
    // GUESS: a nil class description is accepted, though the documentation says never to pass one.
    _state = calloc(1, sizeof(*_state));
    _state->containerClassDescription = [classDesc retain];
    _state->key = [property copy];
    [self setContainerSpecifier:container];
    return self;
}

- (instancetype)initWithContainerSpecifier:(NSScriptObjectSpecifier *)container key:(NSString *)property
{
    return [self initWithContainerClassDescription:[container keyClassDescription]
                                containerSpecifier:container
                                               key:property];
}

- (instancetype)init
{
    return [self initWithContainerClassDescription:nil containerSpecifier:nil key:nil];
}

- (void)dealloc
{
    if (_state != NULL) {
        [self setContainerSpecifier:nil];
        [_state->errorSpecifier release];
        [_state->start release];
        [_state->end release];
        [_state->base release];
        [_state->test release];
        [_state->containerClassDescription release];
        [_state->key release];
        free(_state);
    }
    [super dealloc];
}

- (NSScriptObjectSpecifier *)childSpecifier
{
    return _state->child;
}

- (void)setChildSpecifier:(NSScriptObjectSpecifier *)child
{
    _state->child = child;
}

- (NSScriptObjectSpecifier *)containerSpecifier
{
    return _state->container;
}

- (void)setContainerSpecifier:(NSScriptObjectSpecifier *)container
{
    [container retain];
    // The old container must not keep pointing at a child that left it.
    if ([_state->container childSpecifier] == self)
        [_state->container setChildSpecifier:nil];
    [_state->container release];
    _state->container = container;
    [container setChildSpecifier:self];
}

- (NSScriptClassDescription *)containerClassDescription
{
    return _state->containerClassDescription;
}

- (void)setContainerClassDescription:(NSScriptClassDescription *)classDesc
{
    [classDesc retain];
    [_state->containerClassDescription release];
    _state->containerClassDescription = classDesc;
}

- (NSString *)key
{
    return _state->key;
}

- (void)setKey:(NSString *)key
{
    NSString *copy = [key copy];
    [_state->key release];
    _state->key = copy;
}

- (NSScriptClassDescription *)keyClassDescription
{
    return [_state->containerClassDescription classDescriptionForKey:_state->key];
}

- (BOOL)containerIsObjectBeingTested
{
    return _state->containerIsObjectBeingTested;
}

- (void)setContainerIsObjectBeingTested:(BOOL)flag
{
    _state->containerIsObjectBeingTested = flag;
}

- (BOOL)containerIsRangeContainerObject
{
    return _state->containerIsRangeContainerObject;
}

- (void)setContainerIsRangeContainerObject:(BOOL)flag
{
    _state->containerIsRangeContainerObject = flag;
}

- (NSInteger)evaluationErrorNumber
{
    return _state->errorNumber;
}

- (NSScriptObjectSpecifier *)evaluationErrorSpecifier
{
    if (_state->errorSpecifier != nil)
        return _state->errorSpecifier;
    return _state->errorNumber != NSNoSpecifierError ? self : nil;
}

- (void)_setEvaluationError:(NSInteger)number specifier:(NSScriptObjectSpecifier *)failed
{
    // The receiver is not retained: it would never be deallocated.
    NSScriptObjectSpecifier *other = failed == self ? nil : [failed retain];
    [_state->errorSpecifier release];
    _state->errorSpecifier = other;
    _state->errorNumber = number;
}

- (void)setEvaluationErrorNumber:(NSInteger)number
{
    [self _setEvaluationError:number specifier:self];
}

// Over several containers the first failure is the one reported. An override that calls
// setEvaluationErrorNumber: replaces it.
- (void)_fail:(NSInteger)number
{
    if (_state->errorNumber == NSNoSpecifierError)
        [self setEvaluationErrorNumber:number];
}

- (id)objectsByEvaluatingSpecifier
{
    [self setEvaluationErrorNumber:NSNoSpecifierError];

    id containers;
    NSInteger inheritedNumber = NSNoSpecifierError;
    NSScriptObjectSpecifier *inherited = nil;
    NSScriptObjectSpecifier *container = _state->container;
    if (container != nil) {
        containers = [container objectsByEvaluatingSpecifier];
        if (containers == nil) {
            // QUIRK: a container that failed gives the receiver its own error number, not
            // NSContainerSpecifierError, and is named as the specifier that failed. Black-box observation on
            // macOS 10.14.4 and 26.7.3 (invalid index, unknown key and unknown name in the container).
            // Test: testFailedContainer in tests/nsscriptobjectspecifiers.m.
            // GUESS: a container that yields nothing without an error is a container error.
            NSScriptObjectSpecifier *failed = [container evaluationErrorSpecifier];
            NSInteger number = [failed evaluationErrorNumber];
            [self _setEvaluationError:number != NSNoSpecifierError ? number : NSContainerSpecifierError
                            specifier:failed ? failed : container];
            return nil;
        }
        // GUESS: a container that failed for only some of several objects passes its first failure on, and
        // that comes before anything the receiver meets afterwards.
        inheritedNumber = [container evaluationErrorNumber];
        inherited = [container evaluationErrorSpecifier];
    } else {
        containers = [self _containerFromContext];
    }
    id result = [self objectsByEvaluatingWithContainers:containers];
    if (inheritedNumber != NSNoSpecifierError)
        [self _setEvaluationError:inheritedNumber specifier:inherited];
    return result;
}

// What a specifier without a container specifier is evaluated against.
- (id)_containerFromContext
{
    NSScriptExecutionContext *context = [NSScriptExecutionContext sharedScriptExecutionContext];
    if (_state->containerIsObjectBeingTested)
        return [context objectBeingTested];
    if (_state->containerIsRangeContainerObject)
        return [context rangeContainerObject];
    return [context topLevelObject];
}

// The value of the key, or nil with an error if the container does not have the key.
- (id)_valueInContainer:(id)container found:(BOOL *)found
{
    *found = NO;
    if (_state->key != nil) {
        @try {
            id value = [container valueForKey:_state->key];
            *found = YES;
            return value;
        } @catch (NSException *exception) {
            if (![[exception name] isEqualToString:NSUndefinedKeyException])
                @throw;
        }
    }
    [self _fail:NSUnknownKeySpecifierError];
    return nil;
}

// A value that is not an array counts as the only element; nil has none. GUESS for both.
static NSArray *elementsOfValue(id value)
{
    if ([value isKindOfClass:[NSArray class]])
        return value;
    return value != nil ? [NSArray arrayWithObject:value] : [NSArray array];
}

// The elements under the key, or nil with an error if the container does not have the key.
- (NSArray *)_elementsInContainer:(id)container
{
    BOOL found;
    id value = [self _valueInContainer:container found:&found];
    return found ? elementsOfValue(value) : nil;
}

// GUESS: the object itself is looked for, not an equal one; one that is there twice counts at its first place. So one
// named in another container or under another key also matches if it happens to be here (constant strings, small numbers).
static NSUInteger indexOfElement(NSArray *elements, id object)
{
    return object != nil ? [elements indexOfObjectIdenticalTo:object] : NSNotFound;
}

// The place of an object of another container or key among the elements. GUESS: one that is there twice could be
// meant at either place, so it has none.
static NSUInteger onlyPlaceOfElement(NSArray *elements, id object)
{
    NSUInteger index = indexOfElement(elements, object);
    if (index == NSNotFound)
        return NSNotFound;
    NSRange rest = NSMakeRange(index + 1, [elements count] - index - 1);
    return [elements indexOfObjectIdenticalTo:object inRange:rest] == NSNotFound ? index : NSNotFound;
}

// Whether naming no object is an answer rather than an error.
- (BOOL)_mayNameNothing
{
    return NO;
}

// The error for naming no object; see the overrides.
- (NSInteger)_errorForNothing
{
    return NSInvalidIndexSpecifierError;
}

// Over several containers: whether one failure fails them all, rather than leaving NSNull in the answer.
- (BOOL)_failsAsWhole
{
    return NO;
}

// Whether one object is answered in a list too.
- (BOOL)_answersList
{
    return NO;
}

// What the container or the primitive method names among the elements: a count of -1 stands for every one, and 0
// for none, with an error unless nothing is an answer.
- (NSInteger *)_checkedIndicesInElements:(NSArray *)elements ofContainer:(id)container count:(NSInteger *)count
{
    NSInteger *indices = [self _indicesInContainer:container count:count];
    if (*count == 0 && ![self _mayNameNothing])
        [self _fail:[self _errorForNothing]];
    for (NSInteger i = 0; i < *count; i++) {
        if (indices[i] < 0 || (NSUInteger)indices[i] >= [elements count]) {
            [self _fail:NSInternalSpecifierError];
            *count = 0;
        }
    }
    return indices;
}

// Whether evaluation sends the container -scriptingValueForSpecifier:, as its class has its own. Not while the
// receiver is already being evaluated for it, so that the method can fall back on the default evaluation.
// GUESS: it comes before the name and unique ID accessors and -indicesOfObjectsByEvaluatingObjectSpecifier:,
// which only the default evaluation uses.
// https://developer.apple.com/library/archive/releasenotes/Foundation/RN-FoundationOlderNotes/index.html
- (BOOL)_asks:(id)container
{
    return container != _state->askedContainer
        && [container methodForSelector:@selector(scriptingValueForSpecifier:)]
            != [NSObject instanceMethodForSelector:@selector(scriptingValueForSpecifier:)];
}

// What the container's own method gives, or nil if it failed. It reports a failure by setting the receiver's
// error number. GUESS: a raised exception, or an error set only on the current command, is an internal specifier
// error.
- (id)_askContainer:(id)container remembering:(NSMutableArray *)answers
{
    NSInteger earlier = _state->errorNumber;
    NSScriptObjectSpecifier *earlierSpecifier = [[_state->errorSpecifier retain] autorelease];
    [self setEvaluationErrorNumber:NSNoSpecifierError];
    NSScriptCommand *command = [NSScriptCommand currentCommand];
    NSInteger scriptError = [command scriptErrorNumber];
    id previous = _state->askedContainer;
    NSMutableArray *outerAnswers = _state->answers;
    _state->askedContainer = container;
    _state->answers = answers;
    id result = nil;
    @try {
        result = [container scriptingValueForSpecifier:self];
        if ([command scriptErrorNumber] != scriptError)
            [self _fail:NSInternalSpecifierError];
    } @catch (NSException *exception) {
        NSLog(@"-scriptingValueForSpecifier: raised: %@", exception);
        [self _fail:NSInternalSpecifierError];
    } @finally {
        _state->askedContainer = previous;
        _state->answers = outerAnswers;
    }
    if (_state->errorNumber != NSNoSpecifierError)
        result = nil;
    // Over several containers the first failure is the one reported.
    if (earlier != NSNoSpecifierError)
        [self _setEvaluationError:earlier specifier:earlierSpecifier];
    return result;
}

- (id)_objectsWithoutAskingContainer:(id)container
{
    id previous = _state->askedContainer;
    _state->askedContainer = container;
    @try {
        return [self objectsByEvaluatingWithContainers:container];
    } @finally {
        _state->askedContainer = previous;
    }
}

// Notes where the default evaluation found an answer: at the indices, or with a negative count everywhere.
- (void)_remember:(id)answer from:(id)value indices:(const NSInteger *)indices count:(NSInteger)count
        container:(id)container
{
    if (_state->answers == nil || answer == nil)
        return;
    NSArray *elements = [NSArray arrayWithArray:elementsOfValue(value)];
    NSUInteger number = count < 0 ? [elements count] : (NSUInteger)count;
    NSMutableArray *places = [NSMutableArray arrayWithCapacity:number];
    for (NSUInteger i = 0; i < number; i++)
        [places addObject:[NSNumber numberWithUnsignedInteger:count < 0 ? i : (NSUInteger)indices[i]]];
    // A copy of the answer too, as the method can change a list it is given.
    [_state->answers addObject:[NSArray arrayWithObjects:answer, container, _state->key, elements, places,
        [NSArray arrayWithArray:elementsOfValue(answer)], nil]];
}

// The places among the elements, read before the call, of what the container's own method names, in its order;
// nil with an error. An answer of the default evaluation keeps the places it came from. Any other is looked for,
// and refused rather than taken for another object.
- (NSArray *)_placesNamedByContainer:(id)container inElements:(NSArray *)elements
{
    // A copy, as the collection given can be the container's own.
    elements = [NSArray arrayWithArray:elements];
    NSMutableArray *answers = [NSMutableArray array];
    id value = [self _askContainer:container remembering:answers];
    if (_state->errorNumber != NSNoSpecifierError)
        return nil;
    // The method may have changed the collection. One that gives other objects on each read, such as wrappers,
    // can only be judged by its count.
    NSArray *now = [self _elementsInContainer:container];
    if (now == nil)
        return nil;
    BOOL stable = sameObjects(now, [self _elementsInContainer:container]);
    for (NSArray *answer in [answers reverseObjectEnumerator]) {
        if ([answer objectAtIndex:0] != value || [answer objectAtIndex:1] != container
            || ![[answer objectAtIndex:2] isEqual:_state->key]
            || !sameObjects([answer objectAtIndex:5], elementsOfValue(value)))
            continue;
        NSArray *then = [answer objectAtIndex:3];
        if (stable ? sameObjects(then, elements) && sameObjects(elements, now)
                   : [then count] == [elements count] && [elements count] == [now count])
            return [answer objectAtIndex:4];
        [self _fail:NSInternalSpecifierError];
        return nil;
    }
    if (!sameObjects(elements, now)) {
        [self _fail:NSInternalSpecifierError];
        return nil;
    }
    NSArray *named = elementsOfValue(value);
    NSMutableArray *places = [NSMutableArray arrayWithCapacity:[named count]];
    for (id object in named) {
        NSUInteger index = onlyPlaceOfElement(elements, object);
        if (index == NSNotFound) {
            [self _fail:NSInvalidIndexSpecifierError];
            return nil;
        }
        [places addObject:[NSNumber numberWithUnsignedInteger:index]];
    }
    // An empty list is an answer where several objects could have been named.
    BOOL several = [value isKindOfClass:[NSArray class]] && ([self isKindOfClass:[NSPropertySpecifier class]]
        || [self isKindOfClass:[NSRangeSpecifier class]] || [self isKindOfClass:[NSWhoseSpecifier class]]);
    if ([places count] == 0 && !several && ![self _mayNameNothing]) {
        [self _fail:NSInvalidIndexSpecifierError];
        return nil;
    }
    return places;
}

// The places of what the receiver names among the elements, which are those under its key in the container.
// Answers how many it names; 0 leaves first and last alone.
- (NSUInteger)_getFirst:(NSUInteger *)first last:(NSUInteger *)last
             ofElements:(NSArray *)elements inContainer:(id)container
{
    [self setEvaluationErrorNumber:NSNoSpecifierError];
    if ([self _asks:container]) {
        NSArray *places = [self _placesNamedByContainer:container inElements:elements];
        if ([places count] != 0) {
            *first = [[places objectAtIndex:0] unsignedIntegerValue];
            *last = [[places lastObject] unsignedIntegerValue];
        }
        return [places count];
    }
    id object = [self _objectFromAccessorOfContainer:container];
    if (object != nil) {
        // An accessor gives no index, so its object has to be looked for.
        NSUInteger index = indexOfElement(elements, object);
        if (index == NSNotFound)
            return 0;
        *first = *last = index;
        return 1;
    }
    NSInteger count;
    NSInteger *indices = [self _checkedIndicesInElements:elements ofContainer:container count:&count];
    if (count < 0) { // every element
        if ([elements count] != 0) {
            *first = 0;
            *last = [elements count] - 1;
        }
        return [elements count];
    }
    if (count == 0)
        return 0;
    *first = indices[0];
    *last = indices[count - 1];
    return count;
}

// Where the first or last of what another specifier names is among the elements under the receiver's key, or
// NSNotFound. One evaluated in this container, under this key, is asked for its indices.
- (NSUInteger)_placeOf:(NSScriptObjectSpecifier *)other last:(BOOL)last inElements:(NSArray *)elements
           ofContainer:(id)container
{
    NSUInteger index = NSNotFound;
    NSScriptObjectSpecifier *outer = [other containerSpecifier];
    BOOL shared = [[other key] isEqual:_state->key]
        && ((outer != nil && outer == _state->container)
            || (outer != nil ? [outer objectsByEvaluatingSpecifier] : [other _containerFromContext]) == container);
    // GUESS: of several objects the first or the last is taken, as asked.
    if (shared) {
        NSUInteger first, final;
        if ([other _getFirst:&first last:&final ofElements:elements inContainer:container] != 0)
            index = last ? final : first;
    } else {
        id objects = [other objectsByEvaluatingSpecifier];
        // Over several containers one that lacks the object leaves NSNull and no error. Such an end is only
        // partly found, and a command must not act on it.
        if ([objects isKindOfClass:[NSArray class]] && [objects containsObject:[NSNull null]])
            [self _fail:NSInvalidIndexSpecifierError];
        else if (![objects isKindOfClass:[NSArray class]])
            index = onlyPlaceOfElement(elements, objects);
        else if ([objects count] != 0)
            index = onlyPlaceOfElement(elements, [objects objectAtIndex:last ? [objects count] - 1 : 0]);
    }
    // GUESS: a failure of the other specifier, also one for only some of several objects, leaves it no place and
    // becomes the receiver's, unless the receiver has one already.
    NSInteger number = [other evaluationErrorNumber];
    if (number == NSNoSpecifierError)
        return index;
    if (_state->errorNumber == NSNoSpecifierError)
        [self _setEvaluationError:number specifier:[other evaluationErrorSpecifier]];
    return NSNotFound;
}

static BOOL addContainers(id value, NSMutableArray *list)
{
    if (value == nil || value == [NSNull null])
        return NO;
    if (![value isKindOfClass:[NSArray class]]) {
        [list addObject:value];
        return YES;
    }
    for (id element in value) {
        if (!addContainers(element, list))
            return NO;
    }
    return YES;
}

- (NSArray *)_containers
{
    id value = _state->container != nil ? [_state->container objectsByEvaluatingSpecifier]
                                        : [self _containerFromContext];
    NSMutableArray *list = [NSMutableArray array];
    if ([_state->container evaluationErrorNumber] != NSNoSpecifierError || !addContainers(value, list))
        return nil;
    return list;
}

- (NSIndexSet *)_placesInElements:(NSArray *)elements ofContainer:(id)container
{
    [self setEvaluationErrorNumber:NSNoSpecifierError];
    if ([self _asks:container]) {
        NSArray *named = [self _placesNamedByContainer:container inElements:elements];
        NSMutableIndexSet *places = named != nil ? [NSMutableIndexSet indexSet] : nil;
        for (NSNumber *place in named)
            [places addIndex:[place unsignedIntegerValue]];
        return places;
    }
    id object = [self _objectFromAccessorOfContainer:container];
    if (object != nil) {
        NSUInteger index = indexOfElement(elements, object);
        if (index != NSNotFound)
            return [NSIndexSet indexSetWithIndex:index];
        [self _fail:NSInvalidIndexSpecifierError];
        return nil;
    }
    NSInteger count;
    NSInteger *indices = [self _checkedIndicesInElements:elements ofContainer:container count:&count];
    if (count < 0) // every element
        return [NSIndexSet indexSetWithIndexesInRange:NSMakeRange(0, [elements count])];
    NSMutableIndexSet *places = [NSMutableIndexSet indexSet];
    for (NSInteger i = 0; i < count; i++)
        [places addIndex:indices[i]];
    return count != 0 || _state->errorNumber == NSNoSpecifierError ? places : nil;
}

- (BOOL)_refersTo:(id)target seen:(NSMutableSet *)seen
{
    if (self == target)
        return YES;
    if ([seen containsObject:self])
        return NO;
    [seen addObject:self];
    return [_state->container _refersTo:target seen:seen] || [_state->start _refersTo:target seen:seen]
        || [_state->end _refersTo:target seen:seen] || [_state->base _refersTo:target seen:seen]
        || [_state->test _refersTo:target seen:seen];
}

// Name and unique ID specifiers ask the container's scripting accessor before anything else.
- (id)_objectFromAccessorOfContainer:(id)container
{
    return nil;
}

- (void)_setValue:(id)value
{
    id copy = [value copy];
    [_state->value release];
    _state->value = copy;
}

// Memory that lasts as long as the autorelease pool, as the primitive method's callers do not free it.
static NSInteger *indexBuffer(NSInteger index)
{
    NSInteger *indices = [[NSMutableData dataWithLength:sizeof(NSInteger)] mutableBytes];
    indices[0] = index;
    return indices;
}

// The first element whose property with the given code has the value.
- (NSInteger *)_indicesOfElementWithCode:(FourCharCode)code otherwiseKey:(NSString *)key
                             inContainer:(id)container count:(NSInteger *)count
{
    *count = 0;
    BOOL found;
    id value = [self _valueInContainer:container found:&found];
    // GUESS: a nil name or unique ID matches nothing.
    if (!found || _state->value == nil)
        return NULL;
    // GUESS: without a declared property of that code the usual key is used.
    NSString *declared = [[self keyClassDescription] keyWithAppleEventCode:code];
    if (declared != nil)
        key = declared;
    NSArray *elements = elementsOfValue(value);
    for (NSUInteger i = 0; i < [elements count]; i++) {
        id property = nil;
        @try {
            property = [[elements objectAtIndex:i] valueForKey:key];
        } @catch (NSException *exception) {
            // GUESS: an element without the key does not match.
            if (![[exception name] isEqualToString:NSUndefinedKeyException])
                @throw;
        }
        // QUIRK: names match without regard to case. Black-box observation on macOS 10.14.4 and 26.7.3.
        // Test: testNothingNamed in tests/nsscriptobjectspecifiers.m.
        BOOL matches = code == 'pnam' && [property isKindOfClass:[NSString class]]
                && [_state->value isKindOfClass:[NSString class]]
            ? [property caseInsensitiveCompare:_state->value] == NSOrderedSame : [property isEqual:_state->value];
        if (matches) {
            *count = 1;
            return indexBuffer(i);
        }
    }
    return NULL;
}

// What the container chooses, or else the primitive method; a count of -1 stands for every element.
- (NSInteger *)_indicesInContainer:(id)container count:(NSInteger *)count
{
    *count = -1;
    // The container may choose the elements itself; a single -1 stands for all of them.
    NSArray *chosen = [container indicesOfObjectsByEvaluatingObjectSpecifier:self];
    if (chosen == nil)
        return [self indicesOfObjectsByEvaluatingWithContainer:container count:count];
    if ([chosen count] == 1 && [[chosen objectAtIndex:0] integerValue] == -1)
        return NULL;
    *count = [chosen count];
    NSInteger *indices = [[NSMutableData dataWithLength:*count * sizeof(NSInteger)] mutableBytes];
    for (NSInteger i = 0; i < *count; i++)
        indices[i] = [[chosen objectAtIndex:i] integerValue];
    return indices;
}

- (id)_objectsInContainer:(id)container
{
    if ([self _asks:container])
        return [self _askContainer:container remembering:nil];
    // The steps go on until the object is found, so an accessor that answers nil does not end them.
    id object = [self _objectFromAccessorOfContainer:container];
    if (object != nil) {
        // Without an override an accessor's object is taken at the first place it is at.
        if (_state->answers != nil) {
            BOOL found;
            id value = [self _valueInContainer:container found:&found];
            NSInteger index = indexOfElement(elementsOfValue(value), object);
            if (found && index != NSNotFound)
                [self _remember:object from:value indices:&index count:1 container:container];
        }
        return object;
    }
    NSInteger count;
    NSInteger *indices = [self _indicesInContainer:container count:&count];

    if (count == 0 && ![self _mayNameNothing]) {
        // Documented for an index out of bounds. The other specifiers give their own number.
        [self _fail:[self _errorForNothing]];
        return nil;
    }

    BOOL found;
    id value = [self _valueInContainer:container found:&found];
    if (!found || count < 0) {
        if (found)
            [self _remember:value from:value indices:NULL count:-1 container:container];
        return value;
    }

    NSArray *elements = elementsOfValue(value);
    NSMutableArray *objects = [NSMutableArray arrayWithCapacity:count];
    for (NSInteger i = 0; i < count; i++) {
        if (indices[i] < 0 || (NSUInteger)indices[i] >= [elements count]) {
            // GUESS: an index outside the collection from an override is an internal error.
            [self _fail:NSInternalSpecifierError];
            return nil;
        }
        [objects addObject:[elements objectAtIndex:indices[i]]];
    }
    id answer = count == 1 && ![self _answersList] ? [objects objectAtIndex:0] : objects;
    [self _remember:answer from:value indices:indices count:count container:container];
    return answer;
}

- (id)_objectsInContainers:(id)containers
{
    // GUESS: NSNull stands for an object that was not found; it gives nothing and no new error.
    if (containers == [NSNull null])
        return nil;
    if (![containers isKindOfClass:[NSArray class]])
        return [self _objectsInContainer:containers];

    NSMutableArray *objects = [NSMutableArray arrayWithCapacity:[containers count]];
    for (id container in containers) {
        id object = [self _objectsInContainers:container];
        [objects addObject:object != nil ? object : [NSNull null]];
    }
    return objects;
}

- (id)objectsByEvaluatingWithContainers:(id)containers
{
    [self setEvaluationErrorNumber:NSNoSpecifierError];
    if (containers == nil) {
        [self setEvaluationErrorNumber:NSNoTopLevelContainersSpecifierError];
        return nil;
    }
    id result = [self _objectsInContainers:containers];
    if ([containers isKindOfClass:[NSArray class]] && _state->errorNumber != NSNoSpecifierError) {
        // QUIRK: over several containers, an element, property, range, relative or "whose" specifier that
        // fails in some or all of them leaves NSNull there and reports no error, while a name or middle
        // specifier that fails in one of them gives nothing and reports the error. Black-box observation on
        // macOS 10.14.4 and 26.7.3. Unique ID and random specifiers are taken to act like these two
        // (inference). Test: testSeveralContainers in tests/nsscriptobjectspecifiers.m.
        if ([self _failsAsWhole])
            return nil;
        [self setEvaluationErrorNumber:NSNoSpecifierError];
    }
    return result;
}

- (NSInteger *)indicesOfObjectsByEvaluatingWithContainer:(id)container count:(NSInteger *)count
{
    *count = -1;
    return NULL;
}

// Only keyed archives are supported. The class description is stored by suite and class name.
// GUESS: the keys are Darling's own, as the format macOS writes is not documented.
static void requireKeyedCoding(NSCoder *coder)
{
    if (![coder allowsKeyedCoding])
        [NSException raise:NSInvalidArgumentException format:@"Object specifiers need a keyed coder"];
}

// NO if the archive has the key but it did not decode to the expected class.
static BOOL decodedAs(NSCoder *coder, NSString *key, id object, Class expected)
{
    return [object isKindOfClass:expected] || (object == nil && ![coder containsValueForKey:key]);
}

// NO if the specifier under the key cannot be used. The archive can name the owner, still being decoded, as
// its own container or further out, which would never finish evaluating.
static BOOL decodeSpecifier(NSCoder *coder, NSString *key, NSScriptObjectSpecifier *owner,
                            NSScriptObjectSpecifier **specifier)
{
    *specifier = [coder decodeObjectOfClass:[NSScriptObjectSpecifier class] forKey:key];
    return decodedAs(coder, key, *specifier, [NSScriptObjectSpecifier class])
        && ![*specifier _refersTo:owner seen:[NSMutableSet set]];
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
    requireKeyedCoding(coder);
    self = [self init];
    if (self == nil)
        return nil;

    NSScriptObjectSpecifier *container;
    BOOL valid = decodeSpecifier(coder, @"DSContainer", self, &container);
    id key = [coder decodeObjectOfClass:[NSString class] forKey:@"DSKey"];
    id suite = [coder decodeObjectOfClass:[NSString class] forKey:@"DSClassSuite"];
    id name = [coder decodeObjectOfClass:[NSString class] forKey:@"DSClassName"];
    NSScriptClassDescription *description = nil;
    valid = valid && decodedAs(coder, @"DSKey", key, [NSString class])
        && decodedAs(coder, @"DSClassSuite", suite, [NSString class])
        && decodedAs(coder, @"DSClassName", name, [NSString class]);
    if (valid && (suite != nil || name != nil)) {
        description = [[[NSScriptSuiteRegistry sharedScriptSuiteRegistry] classDescriptionsInSuite:suite]
            objectForKey:name];
        valid = description != nil;
    }
    // GUESS: an archive that cannot be restored gives nil, not a specifier for something else.
    if (!valid) {
        [self release];
        return nil;
    }

    [self setContainerSpecifier:container];
    [self setKey:key];
    [self setContainerClassDescription:description];
    _state->containerIsObjectBeingTested = [coder decodeBoolForKey:@"DSObjectBeingTested"];
    _state->containerIsRangeContainerObject = [coder decodeBoolForKey:@"DSRangeContainer"];
    return self;
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    requireKeyedCoding(coder);
    if (_state->container != nil)
        [coder encodeObject:_state->container forKey:@"DSContainer"];
    if (_state->key != nil)
        [coder encodeObject:_state->key forKey:@"DSKey"];
    if (_state->containerClassDescription != nil) {
        [coder encodeObject:[_state->containerClassDescription suiteName] forKey:@"DSClassSuite"];
        [coder encodeObject:[_state->containerClassDescription className] forKey:@"DSClassName"];
    }
    [coder encodeBool:_state->containerIsObjectBeingTested forKey:@"DSObjectBeingTested"];
    [coder encodeBool:_state->containerIsRangeContainerObject forKey:@"DSRangeContainer"];
}

+ (BOOL)supportsSecureCoding
{
	return YES;
}

@end

@implementation NSObject (NSScriptObjectSpecifiers)

// Scriptable classes override these two.
- (NSScriptObjectSpecifier *)objectSpecifier
{
    return nil;
}

- (NSArray *)indicesOfObjectsByEvaluatingObjectSpecifier:(NSScriptObjectSpecifier *)specifier
{
    return nil;
}

@end

// NO unless there is a key and a value to look for and the container has the accessor.
static BOOL hasAccessor(id container, NSString *format, NSString *key, id value)
{
    return [key length] != 0 && value != nil && DarlingScriptingSelector(container, format, key) != NULL;
}

@implementation NSIndexSpecifier

- (instancetype)initWithContainerClassDescription:(NSScriptClassDescription *)classDesc
                               containerSpecifier:(NSScriptObjectSpecifier *)container
                                              key:(NSString *)property
                                            index:(NSInteger)index
{
    self = [super initWithContainerClassDescription:classDesc containerSpecifier:container key:property];
    if (self != nil)
        _state->index = index;
    return self;
}

- (NSInteger)index
{
    return _state->index;
}

- (void)setIndex:(NSInteger)index
{
    _state->index = index;
}

- (NSInteger *)indicesOfObjectsByEvaluatingWithContainer:(id)container count:(NSInteger *)count
{
    *count = 0;
    NSArray *elements = [self _elementsInContainer:container];
    if (elements == nil)
        return NULL;
    NSInteger size = [elements count];
    // A negative index counts back from the end.
    NSInteger index = _state->index < 0 ? _state->index + size : _state->index;
    if (index < 0 || index >= size)
        return NULL;
    *count = 1;
    return indexBuffer(index);
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
    self = [super initWithCoder:coder];
    if (self != nil)
        _state->index = [coder decodeIntegerForKey:@"DSIndex"];
    return self;
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    [super encodeWithCoder:coder];
    [coder encodeInteger:_state->index forKey:@"DSIndex"];
}

+ (BOOL)supportsSecureCoding
{
    return YES;
}

@end


@implementation NSMiddleSpecifier

- (NSInteger *)indicesOfObjectsByEvaluatingWithContainer:(id)container count:(NSInteger *)count
{
    *count = 0;
    NSUInteger size = [[self _elementsInContainer:container] count];
    if (size == 0)
        return NULL;
    *count = 1;
    // Of the two middle elements of an even number, the first.
    return indexBuffer((size - 1) / 2);
}

// QUIRK: an empty collection has no middle and no random element, and macOS reports -1730, which is outside the
// specifier error constants. Black-box observation on macOS 10.14.4 and 26.7.3.
// Test: testNothingNamed in tests/nsscriptobjectspecifiers.m.
- (NSInteger)_errorForNothing
{
    return -1730;
}

- (BOOL)_failsAsWhole
{
    return YES;
}

@end

@implementation NSNameSpecifier

- (instancetype)initWithContainerClassDescription:(NSScriptClassDescription *)classDesc
                               containerSpecifier:(NSScriptObjectSpecifier *)container
                                              key:(NSString *)property
                                             name:(NSString *)name
{
    self = [super initWithContainerClassDescription:classDesc containerSpecifier:container key:property];
    if (self != nil)
        [self _setValue:name];
    return self;
}

- (NSString *)name
{
    return _state->value;
}

- (void)setName:(NSString *)name
{
    [self _setValue:name];
}

// QUIRK: a name or unique ID that matches nothing is an internal specifier error, not an invalid index.
// Black-box observation on macOS 10.14.4 and 26.7.3.
// Test: testNothingNamed in tests/nsscriptobjectspecifiers.m.
- (NSInteger)_errorForNothing
{
    return NSInternalSpecifierError;
}

- (BOOL)_failsAsWhole
{
    return YES;
}

- (id)_objectFromAccessorOfContainer:(id)container
{
    if (!hasAccessor(container, @"valueIn%@WithName:", _state->key, _state->value))
        return nil;
    return [container valueWithName:_state->value inPropertyWithKey:_state->key];
}

- (NSInteger *)indicesOfObjectsByEvaluatingWithContainer:(id)container count:(NSInteger *)count
{
    return [self _indicesOfElementWithCode:'pnam' otherwiseKey:@"name" inContainer:container count:count];
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
    self = [super initWithCoder:coder];
    if (self == nil)
        return nil;
    id name = [coder decodeObjectOfClass:[NSString class] forKey:@"DSName"];
    if (!decodedAs(coder, @"DSName", name, [NSString class])) {
        [self release];
        return nil;
    }
    [self _setValue:name];
    return self;
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    [super encodeWithCoder:coder];
    if (_state->value != nil)
        [coder encodeObject:_state->value forKey:@"DSName"];
}

+ (BOOL)supportsSecureCoding
{
    return YES;
}

@end

@implementation NSPositionalSpecifier

- (instancetype)initWithPosition:(NSInsertionPosition)position objectSpecifier:(NSScriptObjectSpecifier *)specifier
{
    self = [super init];
    if (self != nil) {
        NS_EXTRA(NSPositionalSpecifier, self)->_position = position;
        NS_EXTRA(NSPositionalSpecifier, self)->_objectSpecifier = [specifier retain];
    }
    return self;
}

- (void)dealloc
{
    [NS_EXTRA(NSPositionalSpecifier, self)->_objectSpecifier release];
    [NS_EXTRA(NSPositionalSpecifier, self)->_insertionClassDescription release];
    [NS_EXTRA(NSPositionalSpecifier, self)->_insertionContainer release];
    [NS_EXTRA(NSPositionalSpecifier, self)->_insertionKey release];
    NS_EXTRA_FREE(NSPositionalSpecifier, self);
    [super dealloc];
}

- (NSInsertionPosition)position
{
    return NS_EXTRA(NSPositionalSpecifier, self)->_position;
}

- (NSScriptObjectSpecifier *)objectSpecifier
{
    return NS_EXTRA(NSPositionalSpecifier, self)->_objectSpecifier;
}

- (void)setInsertionClassDescription:(NSScriptClassDescription *)classDescription
{
    [classDescription retain];
    [NS_EXTRA(NSPositionalSpecifier, self)->_insertionClassDescription release];
    NS_EXTRA(NSPositionalSpecifier, self)->_insertionClassDescription = classDescription;
}

- (void)_insertInto:(id)container key:(NSString *)key index:(NSInteger)index
{
    // Autoreleased: a caller can still hold what an earlier evaluation found.
    [NS_EXTRA(NSPositionalSpecifier, self)->_insertionContainer autorelease];
    NS_EXTRA(NSPositionalSpecifier, self)->_insertionContainer = [container retain];
    [NS_EXTRA(NSPositionalSpecifier, self)->_insertionKey autorelease];
    NS_EXTRA(NSPositionalSpecifier, self)->_insertionKey = [key copy];
    NS_EXTRA(NSPositionalSpecifier, self)->_insertionIndex = index;
}

// A failed evaluation leaves no container. GUESS for every case that fails here; only another call of this
// method tries again.
- (void)evaluate
{
    NS_EXTRA(NSPositionalSpecifier, self)->_evaluated = YES;
    NS_EXTRA(NSPositionalSpecifier, self)->_insertionReplaces = NO;
    [self _insertInto:nil key:nil index:0];

    NSScriptObjectSpecifier *specifier = NS_EXTRA(NSPositionalSpecifier, self)->_objectSpecifier;
    [specifier setEvaluationErrorNumber:NSNoSpecifierError];
    NSScriptObjectSpecifier *outer = [specifier containerSpecifier];
    id container = outer != nil ? [outer objectsByEvaluatingSpecifier] : [specifier _containerFromContext];
    // An insertion point is in one container.
    if (container == nil) {
        // The errors -objectsByEvaluatingSpecifier gives the specifier.
        NSScriptObjectSpecifier *failed = [outer evaluationErrorSpecifier];
        if (outer != nil)
            [specifier _setEvaluationError:NSContainerSpecifierError specifier:failed ? failed : outer];
        else
            [specifier setEvaluationErrorNumber:NSNoTopLevelContainersSpecifierError];
        return;
    }
    if ([container isKindOfClass:[NSArray class]])
        return;
    BOOL found;

    if (NS_EXTRA(NSPositionalSpecifier, self)->_position == NSPositionBeginning || NS_EXTRA(NSPositionalSpecifier, self)->_position == NSPositionEnd) {
        // A container's own method speaks of the collection, also when it answers one object of it: what it names
        // has to be there, or this is not its beginning or end.
        id value;
        if ([specifier _asks:container] && [specifier isKindOfClass:[NSPropertySpecifier class]]
            && [(value = [specifier _valueInContainer:container found:&found]) isKindOfClass:[NSArray class]]) {
            NSArray *elements = [NSArray arrayWithArray:value];
            if ([specifier _placesNamedByContainer:container inElements:elements] != nil)
                [self _insertInto:container key:[specifier key]
                            index:NS_EXTRA(NSPositionalSpecifier, self)->_position == NSPositionEnd ? [elements count] : 0];
            return;
        }
        id named = [specifier objectsByEvaluatingWithContainers:container];
        if (named == nil)
            return;
        BOOL several = [named isKindOfClass:[NSArray class]];
        NSString *key;
        NSArray *elements;
        // GUESS: a property specifier with several values names the collection itself; any other single
        // object is the container, and the class to insert says which of its collections is meant.
        if (several && [specifier isKindOfClass:[NSPropertySpecifier class]]) {
            key = [specifier key];
            elements = elementsOfValue([specifier _valueInContainer:container found:&found]);
        } else if (!several && (key = [[NSScriptClassDescription classDescriptionForClass:[named class]]
                                  _toManyKeyForClass:NS_EXTRA(NSPositionalSpecifier, self)->_insertionClassDescription]) != nil) {
            container = named;
            // GUESS: an object without the key its class description declares is a failure like the others.
            @try {
                elements = elementsOfValue([container valueForKey:key]);
            } @catch (NSException *exception) {
                if (![[exception name] isEqualToString:NSUndefinedKeyException])
                    @throw;
                return;
            }
        } else {
            return;
        }
        [self _insertInto:container key:key index:NS_EXTRA(NSPositionalSpecifier, self)->_position == NSPositionEnd ? [elements count] : 0];
        return;
    }

    if (NS_EXTRA(NSPositionalSpecifier, self)->_position != NSPositionBefore && NS_EXTRA(NSPositionalSpecifier, self)->_position != NSPositionAfter && NS_EXTRA(NSPositionalSpecifier, self)->_position != NSPositionReplace)
        return;
    NSArray *elements = elementsOfValue([specifier _valueInContainer:container found:&found]);
    if (!found)
        return;
    NSUInteger first, last;
    NSUInteger number = [specifier _getFirst:&first last:&last ofElements:elements inContainer:container];
    // QUIRK: before "every" element of an empty collection is the start of that collection. Black-box
    // observation on macOS 10.14.4 and 26.7.3. Test: testBeforeNothing in tests/nsscriptpositionalspecifier.m.
    if (number == 0 && NS_EXTRA(NSPositionalSpecifier, self)->_position == NSPositionBefore && [elements count] == 0
        && [specifier isKindOfClass:[NSPropertySpecifier class]] && [specifier evaluationErrorNumber] == 0) {
        [self _insertInto:container key:[specifier key] index:0];
        return;
    }
    // One index cannot stand for replacing several objects.
    if (number == 0 || (NS_EXTRA(NSPositionalSpecifier, self)->_position == NSPositionReplace && number != 1))
        return;
    NS_EXTRA(NSPositionalSpecifier, self)->_insertionReplaces = NS_EXTRA(NSPositionalSpecifier, self)->_position == NSPositionReplace;
    [self _insertInto:container key:[specifier key] index:NS_EXTRA(NSPositionalSpecifier, self)->_position == NSPositionAfter ? last + 1 : first];
}

// The accessors keep what the first evaluation found.
- (void)_evaluateOnce
{
    if (!NS_EXTRA(NSPositionalSpecifier, self)->_evaluated)
        [self evaluate];
}

- (id)insertionContainer
{
    [self _evaluateOnce];
    return NS_EXTRA(NSPositionalSpecifier, self)->_insertionContainer;
}

- (NSString *)insertionKey
{
    [self _evaluateOnce];
    return NS_EXTRA(NSPositionalSpecifier, self)->_insertionKey;
}

- (NSInteger)insertionIndex
{
    [self _evaluateOnce];
    // GUESS: -1 when there is no insertion point.
    return NS_EXTRA(NSPositionalSpecifier, self)->_insertionContainer != nil ? NS_EXTRA(NSPositionalSpecifier, self)->_insertionIndex : -1;
}

- (BOOL)insertionReplaces
{
    [self _evaluateOnce];
    return NS_EXTRA(NSPositionalSpecifier, self)->_insertionReplaces;
}

@end

@implementation NSPropertySpecifier
@end

@implementation NSRandomSpecifier

- (NSInteger *)indicesOfObjectsByEvaluatingWithContainer:(id)container count:(NSInteger *)count
{
    *count = 0;
    NSUInteger size = [[self _elementsInContainer:container] count];
    if (size == 0)
        return NULL;
    *count = 1;
    // Takes no seed, so the choice cannot be repeated.
    return indexBuffer(arc4random_uniform((uint32_t)size));
}

// As for the middle specifier.
- (NSInteger)_errorForNothing
{
    return -1730;
}

- (BOOL)_failsAsWhole
{
    return YES;
}

@end

@implementation NSRangeSpecifier

- (instancetype)initWithContainerClassDescription:(NSScriptClassDescription *)classDesc
                               containerSpecifier:(NSScriptObjectSpecifier *)container
                                              key:(NSString *)property
                                   startSpecifier:(NSScriptObjectSpecifier *)startSpec
                                     endSpecifier:(NSScriptObjectSpecifier *)endSpec
{
    self = [super initWithContainerClassDescription:classDesc containerSpecifier:container key:property];
    if (self != nil) {
        [self setStartSpecifier:startSpec];
        [self setEndSpecifier:endSpec];
    }
    return self;
}

- (NSScriptObjectSpecifier *)startSpecifier
{
    return _state->start;
}

- (void)setStartSpecifier:(NSScriptObjectSpecifier *)start
{
    [start retain];
    [_state->start release];
    _state->start = start;
}

- (NSScriptObjectSpecifier *)endSpecifier
{
    return _state->end;
}

- (void)setEndSpecifier:(NSScriptObjectSpecifier *)end
{
    [end retain];
    [_state->end release];
    _state->end = end;
}

- (NSInteger *)indicesOfObjectsByEvaluatingWithContainer:(id)container count:(NSInteger *)count
{
    *count = 0;
    NSArray *elements = [self _elementsInContainer:container];
    if (elements == nil)
        return NULL;
    // QUIRK: a range without one of its ends is an internal error. Black-box observation on macOS 10.14.4 and
    // 26.7.3. Test: testNothingNamed in tests/nsscriptobjectspecifiers.m.
    if (_state->start == nil || _state->end == nil) {
        [self _fail:NSInternalSpecifierError];
        return NULL;
    }

    // The ends are evaluated against the same container as the range: their containerIsRangeContainerObject
    // asks the context for it. A range inside a range puts the outer one back.
    NSScriptExecutionContext *context = [NSScriptExecutionContext sharedScriptExecutionContext];
    id previous = [[context rangeContainerObject] retain];
    NSUInteger first = NSNotFound, last = NSNotFound;
    [context setRangeContainerObject:container];
    @try {
        // GUESS: a range with an end that is missing, or not among the elements, matches nothing.
        first = [self _placeOf:_state->start last:NO inElements:elements ofContainer:container];
        last = [self _placeOf:_state->end last:YES inElements:elements ofContainer:container];
    } @finally {
        [context setRangeContainerObject:previous];
        [previous release];
    }
    if (first == NSNotFound || last == NSNotFound)
        return NULL;

    // GUESS: ends given in reverse order delimit the same run, in the order of the collection.
    NSUInteger from = MIN(first, last);
    *count = MAX(first, last) - from + 1;
    NSInteger *indices = [[NSMutableData dataWithLength:*count * sizeof(NSInteger)] mutableBytes];
    for (NSInteger i = 0; i < *count; i++)
        indices[i] = from + i;
    return indices;
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
    self = [super initWithCoder:coder];
    if (self == nil)
        return nil;
    NSScriptObjectSpecifier *start, *end;
    if (!decodeSpecifier(coder, @"DSStart", self, &start) || !decodeSpecifier(coder, @"DSEnd", self, &end)) {
        [self release];
        return nil;
    }
    [self setStartSpecifier:start];
    [self setEndSpecifier:end];
    return self;
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    [super encodeWithCoder:coder];
    if (_state->start != nil)
        [coder encodeObject:_state->start forKey:@"DSStart"];
    if (_state->end != nil)
        [coder encodeObject:_state->end forKey:@"DSEnd"];
}

+ (BOOL)supportsSecureCoding
{
    return YES;
}

@end

@implementation NSRelativeSpecifier

- (instancetype)initWithContainerClassDescription:(NSScriptClassDescription *)classDesc
                               containerSpecifier:(NSScriptObjectSpecifier *)container
                                              key:(NSString *)property
                                 relativePosition:(NSRelativePosition)relPos
                                    baseSpecifier:(NSScriptObjectSpecifier *)baseSpecifier
{
    self = [super initWithContainerClassDescription:classDesc containerSpecifier:container key:property];
    if (self != nil) {
        [self setRelativePosition:relPos];
        [self setBaseSpecifier:baseSpecifier];
    }
    return self;
}

- (NSRelativePosition)relativePosition
{
    return _state->relativePosition;
}

- (void)setRelativePosition:(NSRelativePosition)position
{
    _state->relativePosition = position;
}

- (NSScriptObjectSpecifier *)baseSpecifier
{
    return _state->base;
}

- (void)setBaseSpecifier:(NSScriptObjectSpecifier *)base
{
    [base retain];
    [_state->base release];
    _state->base = base;
}

- (NSInteger *)indicesOfObjectsByEvaluatingWithContainer:(id)container count:(NSInteger *)count
{
    *count = 0;
    NSArray *elements = [self _elementsInContainer:container];
    if (elements == nil)
        return NULL;
    BOOL before = _state->relativePosition == NSRelativeBefore;
    if (!before && _state->relativePosition != NSRelativeAfter) {
        [self _fail:NSInternalSpecifierError];
        return NULL;
    }
    // QUIRK: a relative specifier without a base is an internal error. Black-box observation on macOS 10.14.4
    // and 26.7.3. Test: testRelative in tests/nsscriptobjectspecifiers.m.
    if (_state->base == nil) {
        [self _fail:NSInternalSpecifierError];
        return NULL;
    }
    // GUESS: a base that is not among the elements under this key has no neighbour here; a
    // container can decide otherwise in indicesOfObjectsByEvaluatingObjectSpecifier:.
    NSUInteger index = [self _placeOf:_state->base last:!before inElements:elements ofContainer:container];
    if (index == NSNotFound || (before ? index == 0 : index == [elements count] - 1))
        return NULL;
    *count = 1;
    return indexBuffer(before ? index - 1 : index + 1);
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
    self = [super initWithCoder:coder];
    if (self == nil)
        return nil;
    NSScriptObjectSpecifier *base;
    NSInteger position = [coder decodeIntegerForKey:@"DSPosition"];
    if (!decodeSpecifier(coder, @"DSBase", self, &base) || ![coder containsValueForKey:@"DSPosition"]
        || (position != NSRelativeAfter && position != NSRelativeBefore)) {
        [self release];
        return nil;
    }
    [self setBaseSpecifier:base];
    [self setRelativePosition:position];
    return self;
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    [super encodeWithCoder:coder];
    if (_state->base != nil)
        [coder encodeObject:_state->base forKey:@"DSBase"];
    [coder encodeInteger:_state->relativePosition forKey:@"DSPosition"];
}

+ (BOOL)supportsSecureCoding
{
    return YES;
}

@end

@implementation NSUniqueIDSpecifier

- (instancetype)initWithContainerClassDescription:(NSScriptClassDescription *)classDesc
                               containerSpecifier:(NSScriptObjectSpecifier *)container
                                              key:(NSString *)property
                                             uniqueID:(id)uniqueID
{
    self = [super initWithContainerClassDescription:classDesc containerSpecifier:container key:property];
    if (self != nil)
        [self _setValue:uniqueID];
    return self;
}

- (id)uniqueID
{
    return _state->value;
}

- (void)setUniqueID:(id)uniqueID
{
    [self _setValue:uniqueID];
}

// QUIRK: a name or unique ID that matches nothing is an internal specifier error, not an invalid index.
// Black-box observation on macOS 10.14.4 and 26.7.3.
// Test: testNothingNamed in tests/nsscriptobjectspecifiers.m.
- (NSInteger)_errorForNothing
{
    return NSInternalSpecifierError;
}

- (BOOL)_failsAsWhole
{
    return YES;
}

- (id)_objectFromAccessorOfContainer:(id)container
{
    if (!hasAccessor(container, @"valueIn%@WithUniqueID:", _state->key, _state->value))
        return nil;
    return [container valueWithUniqueID:_state->value inPropertyWithKey:_state->key];
}

- (NSInteger *)indicesOfObjectsByEvaluatingWithContainer:(id)container count:(NSInteger *)count
{
    return [self _indicesOfElementWithCode:'ID  ' otherwiseKey:@"uniqueID" inContainer:container count:count];
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
    self = [super initWithCoder:coder];
    if (self == nil)
        return nil;
    NSSet *classes = [NSSet setWithObjects:[NSString class], [NSNumber class], nil];
    id uniqueID = [coder decodeObjectOfClasses:classes forKey:@"DSUniqueID"];
    if (!decodedAs(coder, @"DSUniqueID", uniqueID, [NSString class])
        && ![uniqueID isKindOfClass:[NSNumber class]]) {
        [self release];
        return nil;
    }
    [self _setValue:uniqueID];
    return self;
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    [super encodeWithCoder:coder];
    if (_state->value != nil)
        [coder encodeObject:_state->value forKey:@"DSUniqueID"];
}

+ (BOOL)supportsSecureCoding
{
    return YES;
}

@end

// The place among the objects that pass the test that a sub-element identifier names, or -1 if there is none.
static NSInteger subelementPlace(NSWhoseSubelementIdentifier identifier, NSInteger index, NSInteger size)
{
    switch (identifier) {
        case NSIndexSubelement:
            // GUESS: a negative index counts back from the last one that passes.
            if (index < 0)
                index += size;
            return index >= 0 && index < size ? index : -1;
        case NSMiddleSubelement:
            // GUESS: as NSMiddleSpecifier picks.
            return (size - 1) / 2;
        case NSRandomSubelement:
            return arc4random_uniform((uint32_t)size);
        default:
            return -1;
    }
}

@implementation NSWhoseSpecifier

- (instancetype)initWithContainerClassDescription:(NSScriptClassDescription *)classDesc
                               containerSpecifier:(NSScriptObjectSpecifier *)container
                                              key:(NSString *)property
{
    self = [super initWithContainerClassDescription:classDesc containerSpecifier:container key:property];
    if (self != nil) {
        // GUESS: until told otherwise, every object that passes.
        _state->startSubelement = NSEverySubelement;
        _state->endSubelement = NSNoSubelement;
    }
    return self;
}

- (instancetype)initWithContainerClassDescription:(NSScriptClassDescription *)classDesc
                               containerSpecifier:(NSScriptObjectSpecifier *)container
                                              key:(NSString *)property
                                             test:(NSScriptWhoseTest *)test
{
    self = [self initWithContainerClassDescription:classDesc containerSpecifier:container key:property];
    if (self != nil)
        [self setTest:test];
    return self;
}

- (NSScriptWhoseTest *)test
{
    return _state->test;
}

- (void)setTest:(NSScriptWhoseTest *)test
{
    [test retain];
    [_state->test release];
    _state->test = test;
}

- (NSWhoseSubelementIdentifier)startSubelementIdentifier
{
    return _state->startSubelement;
}

- (void)setStartSubelementIdentifier:(NSWhoseSubelementIdentifier)identifier
{
    _state->startSubelement = identifier;
}

- (NSInteger)startSubelementIndex
{
    return _state->startSubelementIndex;
}

- (void)setStartSubelementIndex:(NSInteger)index
{
    _state->startSubelementIndex = index;
}

- (NSWhoseSubelementIdentifier)endSubelementIdentifier
{
    return _state->endSubelement;
}

- (void)setEndSubelementIdentifier:(NSWhoseSubelementIdentifier)identifier
{
    _state->endSubelement = identifier;
}

- (NSInteger)endSubelementIndex
{
    return _state->endSubelementIndex;
}

- (void)setEndSubelementIndex:(NSInteger)index
{
    _state->endSubelementIndex = index;
}

// QUIRK: "every" object that passes comes as a list, also a single one. Black-box observation on macOS 10.14.4
// and 26.7.3. Test: testWhoseForms in tests/nsscriptobjectspecifiers.m.
- (BOOL)_answersList
{
    return _state->startSubelement == NSEverySubelement;
}

// TN2106 has an "every" that names nothing give an empty list, not an error, filtered or not. GUESS: the page of
// -objectsByEvaluatingWithContainers: gives nil for no match.
// https://developer.apple.com/library/archive/technotes/tn2002/tn2106.html
- (BOOL)_mayNameNothing
{
    return _state->startSubelement == NSEverySubelement && _state->endSubelement <= NSNoSubelement;
}

- (NSInteger *)indicesOfObjectsByEvaluatingWithContainer:(id)container count:(NSInteger *)count
{
    *count = 0;
    NSWhoseSubelementIdentifier start = _state->startSubelement, end = _state->endSubelement;
    // GUESS: "no sub-element" is documented for the end only; as a start, like an unknown number, it is an error.
    if (start >= NSNoSubelement || end > NSNoSubelement) {
        [self _fail:NSInternalSpecifierError];
        return NULL;
    }
    NSArray *elements = [self _elementsInContainer:container];
    if (elements == nil)
        return NULL;

    NSUInteger size = [elements count];
    NSInteger *indices = [[NSMutableData dataWithLength:size * sizeof(NSInteger)] mutableBytes];
    NSInteger passed = 0;
    // The test's specifiers ask the context for the object being tested; a test inside a test, or one that raises,
    // puts the earlier object back. GUESS: a nil test passes nothing, and errors inside a test stay there.
    NSScriptExecutionContext *context = [NSScriptExecutionContext sharedScriptExecutionContext];
    id previous = [[context objectBeingTested] retain];
    @try {
        for (NSUInteger i = 0; i < size; i++) {
            [context setObjectBeingTested:[elements objectAtIndex:i]];
            if ([_state->test isTrue])
                indices[passed++] = i;
        }
    } @finally {
        [context setObjectBeingTested:previous];
        [previous release];
    }
    if (passed == 0)
        return NULL;

    // The sub-elements delimit a run of the objects that pass. With "every" as the start the end does not
    // matter. GUESS that reversed places delimit the same run.
    // QUIRK: with another start and no end sub-element only the start is meant, although Apple's page says of a
    // missing end that all elements are considered. Black-box observation on macOS 10.14.4 and 26.7.3 (first,
    // last and middle as the start). Test: testWhoseForms in tests/nsscriptobjectspecifiers.m.
    NSInteger first = 0, last = passed - 1;
    if (start != NSEverySubelement) {
        first = subelementPlace(start, _state->startSubelementIndex, passed);
        if (end == NSNoSubelement)
            last = first;
        else if (end != NSEverySubelement)
            last = subelementPlace(end, _state->endSubelementIndex, passed);
        if (first < 0 || last < 0)
            return NULL;
    }
    *count = MAX(first, last) - MIN(first, last) + 1;
    return indices + MIN(first, last);
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
    self = [super initWithCoder:coder];
    if (self == nil)
        return nil;
    NSScriptWhoseTest *test = [coder decodeObjectOfClass:[NSScriptWhoseTest class] forKey:@"DSTest"];
    NSInteger start = [coder decodeIntegerForKey:@"DSStartSubelement"];
    NSInteger end = [coder decodeIntegerForKey:@"DSEndSubelement"];
    if (!decodedAs(coder, @"DSTest", test, [NSScriptWhoseTest class]) || [test _refersTo:self seen:[NSMutableSet set]]
        || ![coder containsValueForKey:@"DSStartSubelement"] || start < 0 || start > NSNoSubelement
        || ![coder containsValueForKey:@"DSEndSubelement"] || end < 0 || end > NSNoSubelement) {
        [self release];
        return nil;
    }
    [self setTest:test];
    _state->startSubelement = start;
    _state->endSubelement = end;
    _state->startSubelementIndex = [coder decodeIntegerForKey:@"DSStartSubelementIndex"];
    _state->endSubelementIndex = [coder decodeIntegerForKey:@"DSEndSubelementIndex"];
    return self;
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    [super encodeWithCoder:coder];
    if (_state->test != nil)
        [coder encodeObject:_state->test forKey:@"DSTest"];
    [coder encodeInteger:_state->startSubelement forKey:@"DSStartSubelement"];
    [coder encodeInteger:_state->endSubelement forKey:@"DSEndSubelement"];
    [coder encodeInteger:_state->startSubelementIndex forKey:@"DSStartSubelementIndex"];
    [coder encodeInteger:_state->endSubelementIndex forKey:@"DSEndSubelementIndex"];
}

+ (BOOL)supportsSecureCoding
{
    return YES;
}

@end
