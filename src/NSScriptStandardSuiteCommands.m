/*
 This file is part of Darling.

 Copyright (C) 2025 Darling Developers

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

#import <Foundation/NSScriptStandardSuiteCommands.h>
#import <Foundation/NSArray.h>
#import <Foundation/NSAutoreleasePool.h>
#import <Foundation/NSDictionary.h>
#import <Foundation/NSScriptCommandDescription.h>
#import <Foundation/NSException.h>
#import <Foundation/NSIndexSet.h>
#import <Foundation/NSKeyValueCoding.h>
#import <Foundation/NSNull.h>
#import <Foundation/NSScriptClassDescription.h>
#import <Foundation/NSScriptKeyValueCoding.h>
#import <Foundation/NSScriptSuiteRegistry.h>
#import <Foundation/NSScriptExecutionContext.h>
#import <Foundation/NSScriptCoercionHandler.h>
#import <Foundation/NSScriptObjectSpecifiers.h>
#import <Foundation/NSString.h>
#import <Foundation/NSValue.h>

#import <objc/message.h>

#import "NSScriptSuitesPrivate.h"

// The specifier's container names the receivers, and the specifier stays what names the objects or the property
// in them. It is not changed and keeps its container. This departs from the page of -[NSCloneCommand keySpecifier],
// where the container of that specifier is nil: evaluating it by itself or in the evaluated receivers finds the
// right objects either way, and the caller's specifier is left as it was. GUESS: a specifier without a container
// leaves no receivers specifier.
// https://developer.apple.com/documentation/foundation/nsdeletecommand/setreceiversspecifier(_:)
#define SPLITS_RECEIVERS_SPECIFIER \
    - (void)setReceiversSpecifier:(NSScriptObjectSpecifier *)specifier \
    { \
        [self _setKeySpecifier:specifier]; \
        [super setReceiversSpecifier:[specifier containerSpecifier]]; \
    } \
    - (NSScriptObjectSpecifier *)keySpecifier \
    { \
        return [self _keySpecifier]; \
    }

// One container and collection a command works on.
@interface DarlingScriptPlace : NSObject
{
@public
    id container;
    NSString *key;
    NSArray *elements; // as they were before the command changed anything
    BOOL stable;       // see placeOf()
    NSMutableIndexSet *indices;
}
@end

@implementation DarlingScriptPlace
- (void)dealloc
{
    [container release];
    [key release];
    [elements release];
    [indices release];
    [super dealloc];
}
@end

enum {
    DarlingScriptRemove,
    DarlingScriptInsert,
    DarlingScriptReplace,
    DarlingScriptSet
};

// What a step did to its collection. Only DarlingScriptDone is success.
enum {
    DarlingScriptDone,
    DarlingScriptUnchanged,
    DarlingScriptChangedOtherwise
};

// Reads a key, a collection as a copy. NO if the getter raised.
static BOOL readKey(id container, NSString *key, id *value)
{
    @try {
        id held = [container valueForKey:key];
        *value = [held isKindOfClass:[NSArray class]] ? [NSArray arrayWithArray:held] : held;
    } @catch (NSException *exception) {
        return NO;
    }
    return YES;
}

static BOOL sameObjects(NSArray *a, NSArray *b)
{
    if ([a count] != [b count])
        return NO;
    for (NSUInteger i = 0; i < [a count]; i++) {
        if ([a objectAtIndex:i] != [b objectAtIndex:i])
            return NO;
    }
    return YES;
}

// The position of the longer array whose object, left out, gives the shorter one: the hint if it is such a
// position, which matters where one object comes several times in a row. NSNotFound if there is none.
static NSUInteger stepPosition(NSArray *shorter, NSArray *longer, NSUInteger hint)
{
    NSUInteger count = [shorter count], first = 0;
    if ([longer count] != count + 1)
        return NSNotFound;
    while (first < count && [shorter objectAtIndex:first] == [longer objectAtIndex:first])
        first++;
    for (NSUInteger i = first; i < count; i++) {
        if ([shorter objectAtIndex:i] != [longer objectAtIndex:i + 1])
            return NSNotFound;
    }
    NSUInteger i = hint;
    while (i < first && [longer objectAtIndex:i] == [longer objectAtIndex:first])
        i++;
    return hint <= first && i == first ? hint : first;
}

static NSUInteger occurrences(NSArray *list, id object)
{
    NSUInteger count = 0;
    for (id element in list)
        count += element == object ? 1 : 0;
    return count;
}

// The collection of a place as a copy. NO, with nil, if it cannot be read or is no array.
static BOOL readList(DarlingScriptPlace *place, id *list)
{
    if (readKey(place->container, place->key, list) && [*list isKindOfClass:[NSArray class]])
        return YES;
    *list = nil;
    return NO;
}

// A collection to work on, or with nil elements the key of a property. It is read a second time, once and before
// anything changes, to see whether it gives the same objects each time. Where it does not, as with wrappers made
// on each read, identity says nothing: changes are made by index and judged by the count alone. Nothing is
// moved and no element replaced there.
static DarlingScriptPlace *placeOf(id container, NSString *key, NSArray *elements)
{
    DarlingScriptPlace *place = [[[DarlingScriptPlace alloc] init] autorelease];
    place->container = [container retain];
    place->key = [key copy];
    place->elements = [elements retain];
    id again = nil;
    place->stable = elements != nil && readList(place, &again) && sameObjects(elements, again);
    return place;
}

// One change to a collection.
@interface DarlingScriptChange : NSObject
{
@public
    int kind;
    DarlingScriptPlace *place;
    NSUInteger index;
    BOOL happened; // the object itself left the collection or got into it
    BOOL restores; // an insertion that takes a removal back, tried even if the collection cannot be read
    id value; // the object removed or inserted
    id previous; // the original a copy goes after, or the element a replacement takes the place of
}
@end

@implementation DarlingScriptChange
- (void)dealloc
{
    [place release];
    [value release];
    [previous release];
    [super dealloc];
}
@end

static DarlingScriptChange *change(int kind, DarlingScriptPlace *place, NSUInteger index, id value)
{
    DarlingScriptChange *result = [[[DarlingScriptChange alloc] init] autorelease];
    result->kind = kind;
    result->place = [place retain];
    result->index = index;
    result->value = [value retain];
    return result;
}

// The one way a collection is changed, through the scripting key-value coding methods, so that accessors run and
// observers are told: reads it, checks what the change expects, calls the accessor, reads it again and compares.
// *failure is set if the command must fail: the change did not do what was asked, raised, or got the command an
// error number, which an accessor may do instead of the change or after it.
static int attemptChange(NSScriptCommand *command, DarlingScriptChange *one, NSString **failure)
{
    id before = nil, after = nil;
    *failure = @"The collection could not be read.";
    if (!(one->kind == DarlingScriptSet ? readKey(one->place->container, one->place->key, &before)
                                        : readList(one->place, &before)) && !one->restores)
        return DarlingScriptUnchanged;
    *failure = @"The collection changed while the command ran.";
    // A copy goes right after its original.
    if (one->kind == DarlingScriptInsert && one->previous != nil && one->place->stable
        && !(one->index > 0 && one->index <= [before count]
             && [before objectAtIndex:one->index - 1] == one->previous))
        return DarlingScriptUnchanged;
    if (one->kind == DarlingScriptInsert && before != nil && one->index > [before count])
        return DarlingScriptUnchanged;
    if (one->kind == DarlingScriptRemove && (one->index >= [before count]
                                             || (one->place->stable && [before objectAtIndex:one->index] != one->value)))
        return DarlingScriptUnchanged;
    if (one->kind == DarlingScriptReplace) {
        if (!one->place->stable) {
            *failure = @"An element cannot be replaced where each read gives other objects.";
            return DarlingScriptUnchanged;
        }
        if (one->index >= [before count] || [before objectAtIndex:one->index] != one->previous)
            return DarlingScriptUnchanged;
    }
    *failure = nil;
    NSInteger number = [command scriptErrorNumber];
    @try {
        if (one->kind == DarlingScriptSet) {
            [one->place->container setValue:one->value forKey:one->place->key];
        } else if (one->kind == DarlingScriptReplace) {
            [one->place->container replaceValueAtIndex:one->index inPropertyWithKey:one->place->key
                                               withValue:one->value];
        } else if (one->kind == DarlingScriptInsert) {
            [one->place->container insertValue:one->value atIndex:one->index inPropertyWithKey:one->place->key];
        } else {
            [one->place->container removeValueAtIndex:one->index fromPropertyWithKey:one->place->key];
        }
    } @catch (NSException *exception) {
        *failure = [exception reason] != nil ? [exception reason] : [exception name];
    }
    if (*failure == nil && [command scriptErrorNumber] != number)
        *failure = @"A change was refused.";
    if (!(one->kind == DarlingScriptSet ? readKey(one->place->container, one->place->key, &after)
                                        : readList(one->place, &after))) {
        *failure = @"The collection could not be read after a change.";
        one->happened = one->kind == DarlingScriptRemove;
        return DarlingScriptChangedOtherwise;
    }
    // Whether the object itself left the collection or got into it, whatever else happened.
    if (one->kind == DarlingScriptRemove) {
        one->happened = occurrences(after, one->value) < occurrences(before, one->value);
    } else if (one->kind == DarlingScriptInsert) {
        one->happened = occurrences(after, one->value) > occurrences(before, one->value);
        if (one->happened) {
            NSUInteger landed = stepPosition(before, after, one->index);
            one->index = landed != NSNotFound ? landed : [after indexOfObjectIdenticalTo:one->value];
        }
    }
    BOOL done;
    BOOL same = one->kind == DarlingScriptSet ? before == after || [before isEqual:after]
                                               : sameObjects(before, after);
    if (one->kind == DarlingScriptSet) {
        // A setter may store something else than it was given; storing nothing new is what tells.
        done = !same || one->value == after || [one->value isEqual:after];
    } else if (one->kind == DarlingScriptReplace) {
        done = one->value == one->previous ? same
            : [after count] == [before count]
                && occurrences(after, one->value) == occurrences(before, one->value) + 1
                && occurrences(after, one->previous) + 1 == occurrences(before, one->previous);
    } else if (one->kind == DarlingScriptInsert) {
        // A sorted collection may choose the place.
        done = [after count] == [before count] + 1
            && (!one->place->stable || occurrences(after, one->value) == occurrences(before, one->value) + 1);
    } else {
        done = one->place->stable ? stepPosition(after, before, one->index) == one->index
                           : [after count] + 1 == [before count];
    }
    if (done)
        return DarlingScriptDone;
    if (*failure == nil)
        *failure = same ? @"A change was ignored." : @"A change did something else than asked.";
    return same ? DarlingScriptUnchanged : DarlingScriptChangedOtherwise;
}

// The same with its own autorelease pool, as each attempt copies the collection.
static int performChange(NSScriptCommand *command, DarlingScriptChange *one, NSString **failure)
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    int result = attemptChange(command, one, failure);
    [*failure retain];
    [pool drain];
    [*failure autorelease];
    return result;
}

// Records the failure of a command that may have changed something, and adds to the message what it leaves.
static void failLeaving(NSScriptCommand *command, NSString *reason, NSString *leaving)
{
    [command _fail:NSInternalScriptError reason:reason];
    NSString *message = [command scriptErrorString];
    [command setScriptErrorString:message != nil ? [NSString stringWithFormat:@"%@ %@", message, leaving] : leaving];
}

// Makes the changes in order and stops at the first that fails. GUESS: those made before it stay made, as taking
// them back can fail too; the message says how many.
static BOOL applyChanges(NSScriptCommand *command, NSArray *changes)
{
    if ([command scriptErrorNumber] != NSNoScriptError)
        return NO;
    NSUInteger made = 0;
    for (DarlingScriptChange *one in changes) {
        NSString *failure = nil;
        int result = performChange(command, one, &failure);
        made += result == DarlingScriptDone ? 1 : 0;
        if (failure != nil) {
            NSString *other = result == DarlingScriptChangedOtherwise
                ? @"; the last step changed the collection in another way" : @"";
            failLeaving(command, failure, [NSString stringWithFormat:@"%lu of %lu changes were made and stay made%@.",
                                              (unsigned long)made, (unsigned long)[changes count], other]);
            return NO;
        }
    }
    return YES;
}

// The elements under a key that the command may change, or nil with the command failed.
static NSArray *changeableElements(NSScriptCommand *command, id container, NSString *key)
{
    id value = nil;
    @try {
        value = [container valueForKey:key];
    } @catch (NSException *exception) {
        BOOL unknown = [[exception name] isEqualToString:NSUndefinedKeyException];
        [command _fail:unknown ? NSUnknownKeyScriptError : NSInternalScriptError
                reason:unknown ? @"The container does not have the key." : @"The collection could not be read."];
        return nil;
    }
    // GUESS: only an ordered collection can be changed by these commands; a to-one property is left alone.
    if (![value isKindOfClass:[NSArray class]]
        || [[NSScriptClassDescription classDescriptionForClass:[container class]] isReadOnlyKey:key]) {
        [command _fail:NSOperationNotSupportedForKeyScriptError reason:@"The property cannot be changed."];
        return nil;
    }
    return [NSArray arrayWithArray:value];
}

// The containers a command works in: the evaluated receivers when it has a receivers specifier, so that each is
// evaluated once, else those of the key specifier. Each comes once. nil with the command failed.
static NSArray *containersOf(NSScriptCommand *command)
{
    NSScriptObjectSpecifier *specifier = [command _keySpecifier];
    NSArray *containers;
    if ([command receiversSpecifier] != nil) {
        id receivers = [command evaluatedReceivers];
        containers = receivers != nil ? _NSScriptFlatList(receivers) : nil;
    } else {
        containers = [specifier _containers];
    }
    if (specifier == nil || containers == nil) {
        [command _fail:NSKeySpecifierEvaluationScriptError reason:@"The objects could not be found."];
        return nil;
    }
    NSMutableArray *result = [NSMutableArray array];
    for (id container in containers) {
        if ([result indexOfObjectIdenticalTo:container] == NSNotFound)
            [result addObject:container];
    }
    return result;
}

// What the key specifier names in one container; nil with the command failed. Nothing is changed.
static DarlingScriptPlace *placeIn(NSScriptCommand *command, id container)
{
    NSScriptObjectSpecifier *specifier = [command _keySpecifier];
    NSArray *elements = changeableElements(command, container, [specifier key]);
    if (elements == nil)
        return nil;
    NSIndexSet *indices = [specifier _placesInElements:elements ofContainer:container];
    if (indices == nil) {
        [command _fail:NSKeySpecifierEvaluationScriptError reason:@"The objects could not be found."];
        return nil;
    }
    DarlingScriptPlace *place = placeOf(container, [specifier key], elements);
    place->indices = [[NSMutableIndexSet alloc] initWithIndexSet:indices];
    return place;
}

// One place for each container; nil with the command failed.
static NSArray *places(NSScriptCommand *command)
{
    NSArray *containers = containersOf(command);
    if (containers == nil)
        return nil;
    NSMutableArray *result = [NSMutableArray array];
    for (id container in containers) {
        DarlingScriptPlace *place = placeIn(command, container);
        if (place == nil)
            return nil;
        [result addObject:place];
    }
    return result;
}

// The removals of what the places name, from the last index down so that those left stay right.
static void addRemovals(NSArray *sources, NSMutableArray *changes)
{
    for (DarlingScriptPlace *place in sources) {
        for (NSUInteger i = [place->indices lastIndex]; i != NSNotFound; i = [place->indices indexLessThanIndex:i])
            [changes addObject:change(DarlingScriptRemove, place, i,
                                      [place->elements objectAtIndex:i])];
    }
}

// Keywords of the core events, which tell the arguments of a command apart whatever names its description gives
// them. GUESS: that the commands find their arguments by these; the values are in the archived Apple Event
// Manager reference.
enum {
    DarlingInsertHereKeyword = 'insh',
    DarlingPropertiesKeyword = 'prdt',
    DarlingDataKeyword = 'data',
    DarlingObjectClassKeyword = 'kocl'
};

@interface NSScriptCommand (DarlingStandardCommands)
- (id)_argumentWithCode:(FourCharCode)code;
- (BOOL)_hasReceiversSpecifier;
@end

@implementation NSScriptCommand (DarlingStandardCommands)
- (id)_argumentWithCode:(FourCharCode)code
{
    NSDictionary *arguments = [self evaluatedArguments];
    for (NSString *name in arguments) {
        if ([[self commandDescription] appleEventCodeForArgumentWithName:name] == code)
            return [arguments objectForKey:name];
    }
    return nil;
}

// For the commands that have nothing to do without receivers.
- (BOOL)_hasReceiversSpecifier
{
    if ([self receiversSpecifier] != nil)
        return YES;
    [self _fail:NSReceiverEvaluationScriptError reason:@"The command has no receivers."];
    return NO;
}
@end

// Where a location argument points; nil with the command failed.
static DarlingScriptPlace *destination(NSScriptCommand *command, id location,
                                       NSScriptClassDescription *inserted, NSUInteger *index, BOOL *replaces)
{
    if (![location isKindOfClass:[NSPositionalSpecifier class]]) {
        [command _fail:NSArgumentsWrongScriptError reason:@"The location is not an insertion location."];
        return nil;
    }
    [location setInsertionClassDescription:inserted];
    [location evaluate];
    id container = [location insertionContainer];
    NSString *key = [location insertionKey];
    if (container == nil) {
        [command _fail:NSArgumentEvaluationScriptError reason:@"The location could not be found."];
        return nil;
    }
    NSArray *elements = changeableElements(command, container, key);
    if (elements == nil)
        return nil;
    DarlingScriptPlace *place = placeOf(container, key, elements);
    *index = [location insertionIndex];
    *replaces = [location insertionReplaces];
    if (*index > [place->elements count] || (*replaces && *index == [place->elements count])) {
        [command _fail:NSArgumentEvaluationScriptError reason:@"The location is out of range."];
        return nil;
    }
    return place;
}

// Whether the objects are of the class a collection declares, as far as both are described. Nothing is coerced.
static BOOL accepts(NSScriptCommand *command, DarlingScriptPlace *place, NSArray *objects)
{
    NSScriptClassDescription *wanted = [[NSScriptClassDescription classDescriptionForClass:
        [place->container class]] classDescriptionForKey:place->key];
    for (id object in objects) {
        NSScriptClassDescription *description = [NSScriptClassDescription classDescriptionForClass:[object class]];
        if (wanted != nil && description != nil && ![[description _superclassChain] containsObject:wanted]) {
            [command _fail:NSArgumentsWrongScriptError reason:@"The collection does not take these objects."];
            return NO;
        }
    }
    return YES;
}

// The objects the places name, in order.
static NSArray *namedObjects(NSArray *sources)
{
    NSMutableArray *objects = [NSMutableArray array];
    for (DarlingScriptPlace *place in sources)
        [objects addObjectsFromArray:[place->elements objectsAtIndexes:place->indices]];
    return objects;
}

// The properties argument with any Apple event codes replaced by the keys of the class; nil if it is no
// dictionary or has a key that names no writable property of the class (GUESS: an object whose class is not
// described has none). An empty dictionary stands for no argument.
static NSDictionary *resolvedProperties(id properties, NSScriptClassDescription *description)
{
    if (properties == nil)
        return [NSDictionary dictionary];
    if (![properties isKindOfClass:[NSDictionary class]])
        return nil;
    NSMutableDictionary *resolved = [NSMutableDictionary dictionary];
    for (id key in properties) {
        id name = [key isKindOfClass:[NSNumber class]]
            ? [description keyWithAppleEventCode:[key unsignedIntValue]] : key;
        if (![name isKindOfClass:[NSString class]] || ![description hasWritablePropertyForKey:name])
            return nil;
        [resolved setObject:[properties objectForKey:key] forKey:name];
    }
    return resolved;
}

// Sets the properties of a new object with its own -setScriptingProperties:, which Foundation here does not give
// every object. Without it, properties that were asked for are a failure rather than left out.
static BOOL setProperties(NSScriptCommand *command, id object, NSDictionary *properties)
{
    if ([properties count] == 0)
        return YES;
    SEL setter = NSSelectorFromString(@"setScriptingProperties:");
    if (![object respondsToSelector:setter]) {
        [command _fail:NSOperationNotSupportedForKeyScriptError reason:@"The properties cannot be set."];
        return NO;
    }
    [object performSelector:setter withObject:properties];
    return [command scriptErrorNumber] == NSNoScriptError;
}

// Copies for a collection of a container: by its -copyScriptingValue:forKey:withProperties: if it has one,
// else by -copyWithZone:. The properties are resolved for the class of each object before any is copied. nil with
// the command failed.
static NSArray *copiesOf(NSScriptCommand *command, NSArray *objects, id container, NSString *key, id argument)
{
    if ([objects count] == 0)
        return objects;
    NSMutableArray *properties = [NSMutableArray array];
    for (id object in objects) {
        NSDictionary *resolved =
            resolvedProperties(argument, [NSScriptClassDescription classDescriptionForClass:[object class]]);
        if (resolved == nil) {
            [command _fail:NSArgumentsWrongScriptError reason:@"The properties are not those of the objects."];
            return nil;
        }
        [properties addObject:resolved];
    }
    SEL hook = NSSelectorFromString(@"copyScriptingValue:forKey:withProperties:");
    if ([container respondsToSelector:hook]) {
        // It takes one dictionary for all.
        for (NSDictionary *other in properties) {
            if (![other isEqual:[properties objectAtIndex:0]]) {
                [command _fail:NSArgumentsWrongScriptError reason:@"The properties differ between the classes."];
                return nil;
            }
        }
        id result = [((id (*)(id, SEL, id, id, id))objc_msgSend)(container, hook, objects, key,
                                                                [properties objectAtIndex:0]) autorelease];
        if (![result isKindOfClass:[NSArray class]] || [result count] != [objects count]) {
            [command _fail:NSInternalScriptError reason:@"The container did not copy the objects."];
            return nil;
        }
        return result;
    }
    NSMutableArray *result = [NSMutableArray array];
    for (id object in objects) {
        id copy = [object respondsToSelector:@selector(copyWithZone:)]
            ? [[object copyWithZone:NULL] autorelease] : nil;
        if (copy == nil) {
            [command _fail:NSInternalScriptError reason:@"An object cannot be copied."];
            return nil;
        }
        if (!setProperties(command, copy, [properties objectAtIndex:[result count]]))
            return nil;
        [result addObject:copy];
    }
    return result;
}

// The class an argument stands for: a class description, a class code or a class name. GUESS for all three.
static NSScriptClassDescription *describedClass(id value)
{
    if ([value isKindOfClass:[NSScriptClassDescription class]])
        return value;
    if ([value isKindOfClass:[NSNumber class]])
        return [[NSScriptSuiteRegistry sharedScriptSuiteRegistry]
            classDescriptionWithAppleEventCode:[value unsignedIntValue]];
    Class named = [value isKindOfClass:[NSString class]] ? NSClassFromString(value) : Nil;
    return named != Nil ? [NSScriptClassDescription classDescriptionForClass:named] : nil;
}

// One object by itself, several as their array.
static id oneOrSeveral(NSArray *objects)
{
    return [objects count] == 1 ? [objects objectAtIndex:0] : objects;
}

@implementation NSCreateCommand

- (NSScriptClassDescription *)createClassDescription
{
    return describedClass([self _argumentWithCode:DarlingObjectClassKeyword]);
}

- (NSDictionary *)resolvedKeyDictionary
{
    if ([self evaluatedArguments] == nil)
        return nil;
    return resolvedProperties([self _argumentWithCode:DarlingPropertiesKeyword], [self createClassDescription]);
}

// Where to insert without a location: at the end of the only collection of the receiver, or of the top level
// object, that takes the class, if its description does not require a location. nil with the command failed.
- (DarlingScriptPlace *)_defaultPlaceForClass:(NSScriptClassDescription *)description
{
    id container = [self receiversSpecifier] != nil ? [self evaluatedReceivers]
        : [[NSScriptExecutionContext sharedScriptExecutionContext] topLevelObject];
    if (container == nil || [container isKindOfClass:[NSArray class]]) {
        [self _fail:NSReceiverEvaluationScriptError reason:@"There is not one container for the new object."];
        return nil;
    }
    NSScriptClassDescription *containerDescription =
        [NSScriptClassDescription classDescriptionForClass:[container class]];
    NSString *key = [containerDescription _toManyKeyForClass:description];
    if (key == nil || [containerDescription isLocationRequiredToCreateForKey:key]) {
        [self _fail:NSRequiredArgumentsMissingScriptError reason:@"A location is required."];
        return nil;
    }
    NSArray *elements = changeableElements(self, container, key);
    return elements != nil ? placeOf(container, key, elements) : nil;
}

// Documented: the container's -newScriptingObjectOfClass:forValueForKey:withContentsValue:properties: makes the
// object; Foundation here has no such method on NSObject, so without one the object is made with alloc and init,
// or from the contents by the coercion handler, and then given the properties.
// https://developer.apple.com/documentation/foundation/nscreatecommand
- (id)_newObjectOfClass:(Class)objectClass for:(DarlingScriptPlace *)place properties:(NSDictionary *)properties
{
    id contents = [self _argumentWithCode:DarlingDataKeyword];
    SEL hook = NSSelectorFromString(@"newScriptingObjectOfClass:forValueForKey:withContentsValue:properties:");
    id object;
    if ([place->container respondsToSelector:hook]) {
        object = [((id (*)(id, SEL, Class, id, id, id))objc_msgSend)(place->container, hook, objectClass,
                                                                     place->key, contents, properties) autorelease];
    } else {
        object = contents != nil
            ? [[NSScriptCoercionHandler sharedCoercionHandler] coerceValue:contents toClass:objectClass]
            : [[[objectClass allocWithZone:NULL] init] autorelease];
        if (object != nil && !setProperties(self, object, properties))
            return nil;
    }
    if (object == nil)
        [self _fail:NSInternalScriptError reason:@"The object could not be made."];
    return object;
}

// Makes an object, or takes the several that -newScriptingObjectOfClass:... gives, and inserts at the location.
// Everything is checked before the first change, and the first change that fails ends the command.
- (id)performDefaultImplementation
{
    if ([self evaluatedArguments] == nil)
        return nil;
    NSScriptClassDescription *description = [self createClassDescription];
    NSString *className = [description implementationClassName];
    Class objectClass = className != nil ? NSClassFromString(className) : Nil;
    NSDictionary *properties = [self resolvedKeyDictionary];
    if (objectClass == Nil || properties == nil) {
        [self _fail:NSArgumentsWrongScriptError reason:@"The class or the properties are unknown."];
        return nil;
    }
    NSUInteger index = 0;
    BOOL replaces = NO;
    DarlingScriptPlace *target;
    id location = [self _argumentWithCode:DarlingInsertHereKeyword];
    if (location != nil) {
        target = destination(self, location, description, &index, &replaces);
    } else {
        target = [self _defaultPlaceForClass:description];
        index = target != nil ? [target->elements count] : 0;
    }
    if (target == nil)
        return nil;
    id made = [self _newObjectOfClass:objectClass for:target properties:properties];
    if (made == nil)
        return nil;
    NSArray *objects = [made isKindOfClass:[NSArray class]] && ![made isKindOfClass:objectClass]
        ? made : [NSArray arrayWithObject:made];
    if ([objects count] == 0) {
        [self _fail:NSInternalScriptError reason:@"No object was made."];
        return nil;
    }
    if (!accepts(self, target, objects))
        return nil;
    NSMutableArray *changes = [NSMutableArray array];
    for (NSUInteger i = 0; i < [objects count]; i++)
        [changes addObject:change(DarlingScriptInsert, target, index + i,
                                  [objects objectAtIndex:i])];
    if (replaces)
        [changes addObject:change(DarlingScriptRemove, target, index + [objects count],
                                  [target->elements objectAtIndex:index])];
    return applyChanges(self, changes) ? oneOrSeveral(objects) : nil;
}

@end

@implementation NSCloneCommand

SPLITS_RECEIVERS_SPECIFIER

// Inserts copies of the objects at the location, or each right after its original without one. All copies are
// made before anything is inserted, and the first change that fails ends the command.
// https://developer.apple.com/documentation/foundation/nsclonecommand
- (id)performDefaultImplementation
{
    if ([self evaluatedArguments] == nil)
        return nil;
    NSArray *sources = places(self);
    if (sources == nil)
        return nil;
    NSArray *objects = namedObjects(sources);
    if ([objects count] == 0)
        return objects;
    NSScriptClassDescription *description =
        [NSScriptClassDescription classDescriptionForClass:[[objects objectAtIndex:0] class]];
    id properties = [self _argumentWithCode:DarlingPropertiesKeyword];

    NSMutableArray *changes = [NSMutableArray array];
    NSMutableArray *result = [NSMutableArray array];
    id location = [self _argumentWithCode:DarlingInsertHereKeyword];
    if (location != nil) {
        NSUInteger index;
        BOOL replaces;
        DarlingScriptPlace *target = destination(self, location, description, &index, &replaces);
        if (target == nil || !accepts(self, target, objects))
            return nil;
        NSArray *copies = copiesOf(self, objects, target->container, target->key, properties);
        if (copies == nil)
            return nil;
        for (NSUInteger i = 0; i < [copies count]; i++)
            [changes addObject:change(DarlingScriptInsert, target, index + i,
                                      [copies objectAtIndex:i])];
        if (replaces)
            [changes addObject:change(DarlingScriptRemove, target, index + [copies count],
                                      [target->elements objectAtIndex:index])];
        [result addObjectsFromArray:copies];
    } else {
        for (DarlingScriptPlace *place in sources) {
            NSArray *copies = copiesOf(self, [place->elements objectsAtIndexes:place->indices], place->container,
                                       place->key, properties);
            if (copies == nil)
                return nil;
            // From the last original back, so that the indices of those left stay right.
            NSUInteger j = [copies count];
            for (NSUInteger i = [place->indices lastIndex]; i != NSNotFound;
                 i = [place->indices indexLessThanIndex:i]) {
                DarlingScriptChange *one = change(DarlingScriptInsert, place, i + 1,
                                                  [copies objectAtIndex:--j]);
                one->previous = [[place->elements objectAtIndex:i] retain];
                [changes addObject:one];
            }
            [result addObjectsFromArray:copies];
        }
    }
    return applyChanges(self, changes) ? oneOrSeveral(result) : nil;
}

@end

@implementation NSDeleteCommand

SPLITS_RECEIVERS_SPECIFIER

// Removes the objects from their containers. Everything is found before anything is removed, and the first
// removal that fails ends the command.
// https://developer.apple.com/documentation/foundation/nsdeletecommand
- (id)performDefaultImplementation
{
    NSArray *sources = places(self);
    if (sources != nil) {
        NSMutableArray *changes = [NSMutableArray array];
        addRemovals(sources, changes);
        applyChanges(self, changes);
    }
    return nil;
}

@end

enum {
    DarlingNotHeld,
    DarlingHeld,
    DarlingCannotTell // a getter raised, or there was more to look through than the bound
};

// Whether the target is one of the objects or is held by one, through the to-many keys their class descriptions
// list, ordered or not.
static int holds(NSArray *objects, id target)
{
    NSMutableArray *found = [NSMutableArray arrayWithArray:objects];
    for (NSUInteger i = 0; i < [found count]; i++) {
        id object = [found objectAtIndex:i];
        if (object == target)
            return DarlingHeld;
        for (NSString *key in
             [[NSScriptClassDescription classDescriptionForClass:[object class]] toManyRelationshipKeys]) {
            id held = nil;
            if (!readKey(object, key, &held))
                return DarlingCannotTell;
            if (![held isKindOfClass:[NSArray class]] && ![held isKindOfClass:[NSSet class]])
                continue;
            for (id element in held) {
                if ([found indexOfObjectIdenticalTo:element] != NSNotFound)
                    continue;
                if ([found count] >= 10000)
                    return DarlingCannotTell;
                [found addObject:element];
            }
        }
    }
    return DarlingNotHeld;
}

// Takes back the steps of a failed move, last first, going on after one that fails.
static void takeBack(NSScriptCommand *command, NSArray *journal)
{
    for (NSUInteger i = [journal count]; i-- > 0;) {
        NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
        DarlingScriptChange *one = [journal objectAtIndex:i];
        BOOL removed = one->kind == DarlingScriptRemove;
        id now = nil;
        BOOL readable = readList(one->place, &now);
        // Only what is missing is put back.
        if (!removed || !readable
            || occurrences(now, one->value) < occurrences(one->place->elements, one->value)) {
            DarlingScriptChange *back = change(removed ? DarlingScriptInsert : DarlingScriptRemove, one->place,
                removed && readable ? MIN(one->index, [now count]) : one->index, one->value);
            back->restores = removed;
            NSString *failure = nil;
            performChange(command, back, &failure);
            // The object stays out, so those removed before it from further on come back one place earlier.
            for (NSUInteger j = 0; removed && failure != nil && !back->happened && j < i; j++) {
                DarlingScriptChange *earlier = [journal objectAtIndex:j];
                if (earlier->kind == DarlingScriptRemove && earlier->place->container == one->place->container
                    && [earlier->place->key isEqualToString:one->place->key] && earlier->index > one->index)
                    earlier->index--;
            }
        }
        [pool drain];
    }
}

// An object for a message: its name, or else where it is.
static NSString *label(id object, NSString *key, NSUInteger index)
{
    id name = nil;
    readKey(object, @"name", &name);
    return [name isKindOfClass:[NSString class]] ? name
        : [NSString stringWithFormat:@"%@ %lu", key, (unsigned long)index];
}

// Adds what one list holds more often than the other.
static void addUnmatched(NSArray *list, NSArray *other, NSString *word, NSString *key, NSMutableArray *parts)
{
    for (NSUInteger i = 0; i < [list count]; i++) {
        id object = [list objectAtIndex:i];
        if ([list indexOfObjectIdenticalTo:object] == i && occurrences(list, object) > occurrences(other, object))
            [parts addObject:[NSString stringWithFormat:@"%@ %@", word, label(object, key, i)]];
    }
}

// What the message of a failed move says: how the collections differ from what they were before the command.
static NSString *differences(NSArray *places)
{
    NSMutableArray *parts = [NSMutableArray array];
    for (DarlingScriptPlace *place in places) {
        id now = nil;
        if (!readList(place, &now)) {
            [parts addObject:[NSString stringWithFormat:@"%@ cannot be read", place->key]];
        } else if (!sameObjects(place->elements, now)) {
            NSUInteger found = [parts count];
            addUnmatched(place->elements, now, @"missing", place->key, parts);
            addUnmatched(now, place->elements, @"extra", place->key, parts);
            if ([parts count] == found)
                [parts addObject:[NSString stringWithFormat:@"%@ is in another order", place->key]];
        }
    }
    return [parts count] == 0 ? @"The objects were put back."
        : [NSString stringWithFormat:@"Could not be put back: %@.", [parts componentsJoinedByString:@", "]];
}

@implementation NSMoveCommand

SPLITS_RECEIVERS_SPECIFIER

// Takes the objects out of their containers and then puts them in at the location, as documented; nothing is
// copied. The location is found before anything is taken out. As an object is in no collection in between, a
// step that fails has the ones before it taken back; the message names what could not be.
// https://developer.apple.com/documentation/foundation/nsmovecommand
- (id)performDefaultImplementation
{
    NSArray *sources = places(self);
    if (sources == nil)
        return nil;
    // An object named twice is inserted once.
    NSMutableArray *objects = [NSMutableArray array];
    for (id object in namedObjects(sources)) {
        if ([objects indexOfObjectIdenticalTo:object] == NSNotFound)
            [objects addObject:object];
    }
    if ([objects count] == 0)
        return objects;
    id location = [self _argumentWithCode:DarlingInsertHereKeyword];
    if (location == nil) {
        [self _fail:NSRequiredArgumentsMissingScriptError reason:@"There is no location to move to."];
        return nil;
    }
    NSUInteger wanted;
    BOOL replaces;
    DarlingScriptPlace *target = destination(self, location,
        [NSScriptClassDescription classDescriptionForClass:[[objects objectAtIndex:0] class]], &wanted, &replaces);
    if (target == nil || !accepts(self, target, objects))
        return nil;
    if ([self scriptErrorNumber] != NSNoScriptError)
        return nil;
    // Within one container nothing gets deeper than it is, so there is nothing to look for.
    BOOL within = YES;
    for (DarlingScriptPlace *source in sources)
        within = within && source->container == target->container;
    int held = within ? DarlingNotHeld : holds(objects, target->container);
    // GUESS: both are refused.
    if (held == DarlingHeld) {
        [self _fail:NSArgumentsWrongScriptError reason:@"An object cannot be moved into itself."];
        return nil;
    }
    if (held == DarlingCannotTell) {
        [self _fail:NSInternalScriptError reason:@"Whether an object would be moved into itself could not be told."];
        return nil;
    }
    NSMutableArray *removals = [NSMutableArray array];
    addRemovals(sources, removals);
    // GUESS: refused, as what was moved or taken back could not be told from anything else.
    BOOL stable = target->stable;
    for (DarlingScriptPlace *source in sources)
        stable = stable && source->stable;
    if (!stable) {
        [self _fail:NSOperationNotSupportedForKeyScriptError
             reason:@"A collection gives other objects each time it is read, so nothing is moved."];
        return nil;
    }

    // Positions in the target, corrected by each step that changes it: where the objects go, and where the object
    // they replace is. The same collection may be under another key, so its contents tell.
    NSUInteger index = wanted, replaced = replaces ? wanted : NSNotFound;
    id doomed = replaces ? [target->elements objectAtIndex:wanted] : nil;
    NSMutableArray *journal = [NSMutableArray array];
    NSString *failure = nil;
    for (DarlingScriptChange *one in removals) {
        NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
        id before = nil, after = nil;
        readList(target, &before);
        performChange(self, one, &failure);
        if (one->happened)
            [journal addObject:one];
        readList(target, &after);
        if (failure == nil && !sameObjects(before, after)) {
            NSUInteger at = stepPosition(after, before, one->index);
            if (at == NSNotFound)
                failure = @"The location is no longer there.";
            index -= at < index ? 1 : 0;
            if (at == replaced)
                replaced = NSNotFound;
            else if (replaced != NSNotFound && at < replaced)
                replaced--;
        }
        [failure retain];
        [pool drain];
        [failure autorelease];
        if (failure != nil)
            break;
    }
    for (NSUInteger i = 0; failure == nil && i < [objects count]; i++) {
        DarlingScriptChange *one = change(DarlingScriptInsert, target, index + i, [objects objectAtIndex:i]);
        performChange(self, one, &failure);
        if (one->happened)
            [journal addObject:one];
        if (replaced != NSNotFound && one->index <= replaced)
            replaced++;
    }
    // The replaced object goes last.
    if (failure == nil && replaced != NSNotFound) {
        DarlingScriptChange *one = change(DarlingScriptRemove, target, replaced, doomed);
        performChange(self, one, &failure);
        if (one->happened)
            [journal addObject:one];
    }
    if (failure == nil)
        return oneOrSeveral(objects);
    takeBack(self, journal);
    failLeaving(self, failure, differences([sources arrayByAddingObject:target]));
    return nil;
}

@end

// Whether a value may be set on a property declared with the type. A list is a value only where the declared class
// is an array: _NSScriptValueConformsToType takes one for any class if its elements fit, so an empty one always.
static BOOL fitsProperty(id value, NSString *type)
{
    if ([value isKindOfClass:[NSArray class]]) {
        NSRange bracket = [type rangeOfString:@"<"];
        NSString *name = bracket.location != NSNotFound ? [type substringToIndex:bracket.location] : type;
        if (![NSClassFromString(name) isSubclassOfClass:[NSArray class]])
            return NO;
    }
    return type == nil || _NSScriptValueConformsToType(value, type);
}

// A value of another class than declared, by the container's -coerceValueFor<Key>: or else by the coercion
// handler.
static id coercedValue(id container, NSString *key, id value, NSString *type)
{
    SEL own = DarlingScriptingSelector(container, @"coerceValueFor%@:", key);
    id result;
    if (own != NULL) {
        result = [container performSelector:own withObject:value];
    } else {
        NSRange bracket = [type rangeOfString:@"<"];
        NSString *name = bracket.location != NSNotFound ? [type substringToIndex:bracket.location] : type;
        result = [[NSScriptCoercionHandler sharedCoercionHandler] coerceValue:value toClass:NSClassFromString(name)];
    }
    return result;
}

@implementation NSSetCommand

SPLITS_RECEIVERS_SPECIFIER

// Sets a property of the receivers, or each element the key specifier names, to the value. A value of another
// class than declared is coerced, by the receiver's -coerceValue:forKey: if it has one, which Foundation here
// does not give every object, and refused if that fails. Everything is checked before the first change, and the
// first change that fails ends the command.
// https://developer.apple.com/documentation/foundation/nssetcommand
- (id)performDefaultImplementation
{
    NSArray *containers = containersOf(self);
    if (containers == nil)
        return nil;
    id value = [self _argumentWithCode:DarlingDataKeyword];
    if (value == nil) {
        [self _fail:NSRequiredArgumentsMissingScriptError reason:@"There is no value to set."];
        return nil;
    }
    NSScriptObjectSpecifier *specifier = [self _keySpecifier];
    NSString *key = [specifier key];
    SEL coercion = NSSelectorFromString(@"coerceValue:forKey:");
    NSMutableArray *changes = [NSMutableArray array];

    for (id container in containers) {
        NSScriptClassDescription *description =
            [NSScriptClassDescription classDescriptionForClass:[container class]];
        if (![specifier isKindOfClass:[NSPropertySpecifier class]]
            || [[description toManyRelationshipKeys] containsObject:key]) {
            DarlingScriptPlace *place = placeIn(self, container);
            if (place == nil)
                return nil;
            // GUESS: each element gets the one value; a list is not spread over them or put in each.
            if ([value isKindOfClass:[NSArray class]] || !accepts(self, place, [NSArray arrayWithObject:value])) {
                [self _fail:NSArgumentsWrongScriptError reason:@"The value cannot be an element."];
                return nil;
            }
            for (NSUInteger i = [place->indices firstIndex]; i != NSNotFound;
                 i = [place->indices indexGreaterThanIndex:i]) {
                DarlingScriptChange *one = change(DarlingScriptReplace, place, i, value);
                one->previous = [[place->elements objectAtIndex:i] retain];
                [changes addObject:one];
            }
            continue;
        }
        @try {
            [container valueForKey:key];
        } @catch (NSException *exception) {
            BOOL unknown = [[exception name] isEqualToString:NSUndefinedKeyException];
            [self _fail:unknown ? NSUnknownKeyScriptError : NSInternalScriptError
                 reason:unknown ? @"The object does not have the property." : @"The property could not be read."];
            return nil;
        }
        if ([description isReadOnlyKey:key]) {
            [self _fail:NSOperationNotSupportedForKeyScriptError reason:@"The property cannot be changed."];
            return nil;
        }
        id coerced = value;
        NSString *type = [description typeForKey:key];
        if ([container respondsToSelector:coercion])
            coerced = [container performSelector:coercion withObject:value withObject:key];
        else if (!fitsProperty(value, type))
            coerced = coercedValue(container, key, value, type);
        if (coerced == nil || !fitsProperty(coerced, type)) {
            [self _fail:NSArgumentsWrongScriptError reason:@"The value is of the wrong type."];
            return nil;
        }
        [changes addObject:change(DarlingScriptSet, placeOf(container, key, nil), 0, coerced)];
    }
    return applyChanges(self, changes) ? value : nil;
}

@end

static BOOL isOfClass(id object, NSScriptClassDescription *wanted)
{
    return [[[NSScriptClassDescription classDescriptionForClass:[object class]] _superclassChain]
        containsObject:wanted];
}

// How many objects of a class a container has: those of the collection declared to hold exactly that class if
// there is one, else those of the class found in any of its collections. An object without collections counts if
// it is of the class. NSNotFound if a collection cannot be read.
static NSUInteger countIn(id container, NSScriptClassDescription *wanted)
{
    NSScriptClassDescription *description = [NSScriptClassDescription classDescriptionForClass:[container class]];
    NSArray *keys = [description toManyRelationshipKeys];
    if ([keys count] == 0)
        return isOfClass(container, wanted) ? 1 : 0;
    NSString *exact = [description _toManyKeyForClass:wanted];
    id held = nil;
    if (exact != nil && [description classDescriptionForKey:exact] == wanted)
        return readKey(container, exact, &held) ? [held count] : NSNotFound;
    NSMutableArray *found = [NSMutableArray array];
    for (NSString *key in keys) {
        if (!readKey(container, key, &held))
            return NSNotFound;
        for (id element in held) {
            if (isOfClass(element, wanted) && [found indexOfObjectIdenticalTo:element] == NSNotFound)
                [found addObject:element];
        }
    }
    return [found count];
}

@implementation NSCountCommand

// The number of objects the receivers specifier names, or with a class argument, of that class in them.
// https://developer.apple.com/documentation/foundation/nscountcommand
- (id)performDefaultImplementation
{
    if (![self _hasReceiversSpecifier] || [self evaluatedArguments] == nil)
        return nil;
    id receivers = [self evaluatedReceivers];
    if (receivers == nil)
        return nil;
    NSArray *objects = _NSScriptFlatList(receivers);
    NSUInteger count = [objects count];
    id argument = [self _argumentWithCode:DarlingObjectClassKeyword];
    if (argument != nil) {
        NSScriptClassDescription *wanted = describedClass(argument);
        if (wanted == nil) {
            [self _fail:NSArgumentsWrongScriptError reason:@"The class to count is unknown."];
            return nil;
        }
        count = 0;
        for (id container in objects) {
            NSUInteger held = countIn(container, wanted);
            if (held == NSNotFound) {
                [self _fail:NSInternalScriptError reason:@"A collection could not be read."];
                return nil;
            }
            count += held;
        }
    }
    return [NSNumber numberWithUnsignedInteger:count];
}

@end

@implementation NSExistsCommand

// Only "not found" is an answer: an unknown key, no top level object or an internal error stays an error.
- (BOOL)_acceptsMissingReceivers:(NSInteger)specifierError
{
    // For the failure of a container, the reason is that of the specifier that failed first.
    if (specifierError == NSContainerSpecifierError)
        specifierError = [[[self receiversSpecifier] evaluationErrorSpecifier] evaluationErrorNumber];
    return specifierError == NSNoSpecifierError || specifierError == NSInvalidIndexSpecifierError;
}

// Whether the receivers specifier names objects. GUESS: with several containers, an object in one of them is
// enough.
// https://developer.apple.com/documentation/foundation/nsexistscommand
// https://developer.apple.com/library/archive/technotes/tn2002/tn2106.html
- (id)performDefaultImplementation
{
    if (![self _hasReceiversSpecifier])
        return nil;
    NSScriptObjectSpecifier *specifier = [self receiversSpecifier];
    id found = [specifier objectsByEvaluatingSpecifier];
    NSInteger error = [specifier evaluationErrorNumber];
    if (error != NSNoSpecifierError && ![self _acceptsMissingReceivers:error]) {
        [self _fail:NSReceiverEvaluationScriptError reason:@"The receivers could not be evaluated."];
        return nil;
    }
    return [NSNumber numberWithBool:[_NSScriptFlatList(found) count] != 0];
}

@end

@implementation NSGetCommand

// A property that has no value is not a failure.
- (BOOL)_acceptsMissingReceivers:(NSInteger)specifierError
{
    return specifierError == NSNoSpecifierError;
}

// What the receivers specifier evaluates to. https://developer.apple.com/documentation/foundation/nsgetcommand
- (id)performDefaultImplementation
{
    return [self _hasReceiversSpecifier] ? [self evaluatedReceivers] : nil;
}

@end

// The saving argument, found by the key the Cocoa Scripting Guide gives it. Asking is the default, and the
// answer for anything not understood, as it discards nothing. GUESS: the value may be an NSSaveOptions number or
// the code of one of the three enumerators of the save options enumeration.
// https://developer.apple.com/library/archive/documentation/Cocoa/Conceptual/ScriptableCocoaApplications/SAppsCreateSdef/SAppsCreateSdef.html
static NSSaveOptions saveOptionsOf(NSScriptCommand *command)
{
    id value = [[command arguments] objectForKey:@"SaveOptions"];
    if (![value isKindOfClass:[NSNumber class]])
        return NSSaveOptionsAsk;
    switch ([value unsignedIntValue]) {
    case NSSaveOptionsYes:
    case 'yes ':
        return NSSaveOptionsYes;
    case NSSaveOptionsNo:
    case 'no  ':
        return NSSaveOptionsNo;
    default:
        return NSSaveOptionsAsk;
    }
}

// Windows, documents and the application belong to AppKit, which handles these commands with methods the classes
// name for them. Foundation alone can close and quit nothing, and says so.
@implementation NSCloseCommand

- (NSSaveOptions)saveOptions
{
    return saveOptionsOf(self);
}

- (id)performDefaultImplementation
{
    [self _fail:NSReceiversCantHandleCommandScriptError reason:@"The receivers cannot be closed."];
    return nil;
}

@end

@implementation NSQuitCommand

- (NSSaveOptions)saveOptions
{
    return saveOptionsOf(self);
}

- (id)performDefaultImplementation
{
    [self _fail:NSReceiversCantHandleCommandScriptError reason:@"There is no application to quit."];
    return nil;
}

@end
