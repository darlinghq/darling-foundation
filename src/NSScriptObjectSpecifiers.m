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
#import <Foundation/NSArray.h>
#import <Foundation/NSCoder.h>
#import <Foundation/NSData.h>
#import <Foundation/NSException.h>
#import <Foundation/NSInvocation.h>
#import <Foundation/NSMethodSignature.h>
#import <Foundation/NSNull.h>
#import <Foundation/NSScriptClassDescription.h>
#import <Foundation/NSScriptExecutionContext.h>
#import <Foundation/NSScriptKeyValueCoding.h>
#import <Foundation/NSScriptSuiteRegistry.h>
#import <Foundation/NSSet.h>
#import <Foundation/NSKeyValueCoding.h>
#import <Foundation/NSString.h>
#import <Foundation/NSValue.h>

#include <stdlib.h>

#import "NSScriptSuitesPrivate.h"
#import "NSStubSignature.h"

struct _NSScriptObjectSpecifierState {
    NSScriptObjectSpecifier *container; // retained
    NSScriptObjectSpecifier *child;     // not retained: the child retains its container
    NSScriptClassDescription *containerClassDescription;
    NSString *key;
    BOOL containerIsObjectBeingTested;
    BOOL containerIsRangeContainerObject;
    NSInteger errorNumber;
    NSScriptObjectSpecifier *errorSpecifier; // retained container; nil stands for the receiver
    // The subclasses' values are here: their instances must stay the size of the base class.
    NSInteger index;
    id value; // the name or the unique ID
};

// What the subclasses in this file use.
@interface NSScriptObjectSpecifier (NSScriptObjectSpecifierSubclasses)
- (void)_fail:(NSInteger)number;
- (id)_valueInContainer:(id)container found:(BOOL *)found;
- (id)_objectFromAccessorOfContainer:(id)container;
- (void)_setValue:(id)value;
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
            // GUESS: a container that yields nothing, with or without an error of its own, is a container error
            // of the receiver, which names the specifier that failed first.
            NSScriptObjectSpecifier *failed = [container evaluationErrorSpecifier];
            [self _setEvaluationError:NSContainerSpecifierError specifier:failed ? failed : container];
            return nil;
        }
        // GUESS: a container that failed for only some of several objects passes its first failure on, and
        // that comes before anything the receiver meets afterwards.
        inheritedNumber = [container evaluationErrorNumber];
        inherited = [container evaluationErrorSpecifier];
    } else {
        NSScriptExecutionContext *context = [NSScriptExecutionContext sharedScriptExecutionContext];
        if (_state->containerIsObjectBeingTested)
            containers = [context objectBeingTested];
        else if (_state->containerIsRangeContainerObject)
            containers = [context rangeContainerObject];
        else
            containers = [context topLevelObject];
    }
    id result = [self objectsByEvaluatingWithContainers:containers];
    if (inheritedNumber != NSNoSpecifierError)
        [self _setEvaluationError:inheritedNumber specifier:inherited];
    return result;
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
        if ([property isEqual:_state->value]) {
            *count = 1;
            return indexBuffer(i);
        }
    }
    return NULL;
}

- (id)_objectsInContainer:(id)container
{
    NSInteger count = -1;
    NSInteger *indices = NULL;
    // The steps go on until the object is found, so an accessor that answers nil does not end them.
    id object = [self _objectFromAccessorOfContainer:container];
    if (object != nil)
        return object;
    // The container may choose the elements itself; a single -1 stands for all of them.
    NSArray *chosen = [container indicesOfObjectsByEvaluatingObjectSpecifier:self];
    if (chosen == nil) {
        indices = [self indicesOfObjectsByEvaluatingWithContainer:container count:&count];
    } else if ([chosen count] != 1 || [[chosen objectAtIndex:0] integerValue] != -1) {
        count = [chosen count];
        indices = [[NSMutableData dataWithLength:count * sizeof(NSInteger)] mutableBytes];
        for (NSInteger i = 0; i < count; i++)
            indices[i] = [[chosen objectAtIndex:i] integerValue];
    }

    if (count == 0) {
        // Documented for an index out of bounds. GUESS for any other way of matching nothing.
        [self _fail:NSInvalidIndexSpecifierError];
        return nil;
    }

    BOOL found;
    id value = [self _valueInContainer:container found:&found];
    if (!found || count < 0)
        return value;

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
    return count == 1 ? [objects objectAtIndex:0] : objects;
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
    return [self _objectsInContainers:containers];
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

- (instancetype)initWithCoder:(NSCoder *)coder
{
    requireKeyedCoding(coder);
    self = [self init];
    if (self == nil)
        return nil;

    id container = [coder decodeObjectOfClass:[NSScriptObjectSpecifier class] forKey:@"DSContainer"];
    id key = [coder decodeObjectOfClass:[NSString class] forKey:@"DSKey"];
    id suite = [coder decodeObjectOfClass:[NSString class] forKey:@"DSClassSuite"];
    id name = [coder decodeObjectOfClass:[NSString class] forKey:@"DSClassName"];
    NSScriptClassDescription *description = nil;
    BOOL valid = decodedAs(coder, @"DSContainer", container, [NSScriptObjectSpecifier class])
        && decodedAs(coder, @"DSKey", key, [NSString class])
        && decodedAs(coder, @"DSClassSuite", suite, [NSString class])
        && decodedAs(coder, @"DSClassName", name, [NSString class]);
    if (valid && (suite != nil || name != nil)) {
        description = [[[NSScriptSuiteRegistry sharedScriptSuiteRegistry] classDescriptionsInSuite:suite]
            objectForKey:name];
        valid = description != nil;
    }
    // The archive can name the receiver, still being decoded, as its own container or further out.
    for (NSScriptObjectSpecifier *other = valid ? container : nil; valid && other != nil; other = [other containerSpecifier])
        valid = other != self;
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

// For the subclasses whose reference form is not implemented yet: without this they would inherit the base
// class's "every element", a wrong answer.
static NSInteger *unimplementedForm(NSScriptObjectSpecifier *specifier, NSInteger *count)
{
    NSLog(@"%@ cannot be evaluated yet", [specifier class]);
    [specifier _fail:NSInternalSpecifierError];
    *count = 0;
    return NULL;
}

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
    BOOL found;
    id value = [self _valueInContainer:container found:&found];
    if (!found)
        return NULL;
    NSInteger size = [elementsOfValue(value) count];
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

- (NSMethodSignature *)methodSignatureForSelector:(SEL)aSelector {
    return _NSStubSignature([super methodSignatureForSelector:aSelector], aSelector);
}

- (void)forwardInvocation:(NSInvocation *)anInvocation {
    NSLog(@"Stub called: %@ in %@", NSStringFromSelector([anInvocation selector]), [self class]);
}

- (NSInteger *)indicesOfObjectsByEvaluatingWithContainer:(id)container count:(NSInteger *)count {
    return unimplementedForm(self, count);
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

- (NSMethodSignature *)methodSignatureForSelector:(SEL)aSelector {
    return _NSStubSignature([super methodSignatureForSelector:aSelector], aSelector);
}

- (void)forwardInvocation:(NSInvocation *)anInvocation {
    NSLog(@"Stub called: %@ in %@", NSStringFromSelector([anInvocation selector]), [self class]);
}

// NSObject's objectSpecifier would otherwise answer in place of the stub.
- (NSScriptObjectSpecifier *)objectSpecifier {
    NSLog(@"Stub called: objectSpecifier in %@", [self class]);
    return nil;
}

@end

@implementation NSPropertySpecifier
@end

@implementation NSRandomSpecifier

- (NSMethodSignature *)methodSignatureForSelector:(SEL)aSelector {
    return _NSStubSignature([super methodSignatureForSelector:aSelector], aSelector);
}

- (void)forwardInvocation:(NSInvocation *)anInvocation {
    NSLog(@"Stub called: %@ in %@", NSStringFromSelector([anInvocation selector]), [self class]);
}

- (NSInteger *)indicesOfObjectsByEvaluatingWithContainer:(id)container count:(NSInteger *)count {
    return unimplementedForm(self, count);
}

@end

@implementation NSRangeSpecifier

- (NSMethodSignature *)methodSignatureForSelector:(SEL)aSelector {
    return _NSStubSignature([super methodSignatureForSelector:aSelector], aSelector);
}

- (void)forwardInvocation:(NSInvocation *)anInvocation {
    NSLog(@"Stub called: %@ in %@", NSStringFromSelector([anInvocation selector]), [self class]);
}

- (NSInteger *)indicesOfObjectsByEvaluatingWithContainer:(id)container count:(NSInteger *)count {
    return unimplementedForm(self, count);
}

@end

@implementation NSRelativeSpecifier

- (NSMethodSignature *)methodSignatureForSelector:(SEL)aSelector {
    return _NSStubSignature([super methodSignatureForSelector:aSelector], aSelector);
}

- (void)forwardInvocation:(NSInvocation *)anInvocation {
    NSLog(@"Stub called: %@ in %@", NSStringFromSelector([anInvocation selector]), [self class]);
}

- (NSInteger *)indicesOfObjectsByEvaluatingWithContainer:(id)container count:(NSInteger *)count {
    return unimplementedForm(self, count);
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

@implementation NSWhoseSpecifier

- (NSMethodSignature *)methodSignatureForSelector:(SEL)aSelector {
    return _NSStubSignature([super methodSignatureForSelector:aSelector], aSelector);
}

- (void)forwardInvocation:(NSInvocation *)anInvocation {
    NSLog(@"Stub called: %@ in %@", NSStringFromSelector([anInvocation selector]), [self class]);
}

- (NSInteger *)indicesOfObjectsByEvaluatingWithContainer:(id)container count:(NSInteger *)count {
    return unimplementedForm(self, count);
}

@end
