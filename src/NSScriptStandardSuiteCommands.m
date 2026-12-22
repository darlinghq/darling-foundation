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
#import <Foundation/NSException.h>
#import <Foundation/NSIndexSet.h>
#import <Foundation/NSKeyValueCoding.h>
#import <Foundation/NSScriptClassDescription.h>
#import <Foundation/NSScriptKeyValueCoding.h>
#import <Foundation/NSMethodSignature.h>
#import <Foundation/NSInvocation.h>
#import <Foundation/NSScriptObjectSpecifiers.h>
#import <Foundation/NSString.h>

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
    DarlingScriptRemove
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
// on each read, identity says nothing: a removal is made by index and judged by the count alone.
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
    id value; // the object removed
}
@end

@implementation DarlingScriptChange
- (void)dealloc
{
    [place release];
    [value release];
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
    if (!readList(one->place, &before))
        return DarlingScriptUnchanged;
    *failure = @"The collection changed while the command ran.";
    if (one->kind == DarlingScriptRemove && (one->index >= [before count]
                                             || (one->place->stable && [before objectAtIndex:one->index] != one->value)))
        return DarlingScriptUnchanged;
    *failure = nil;
    NSInteger number = [command scriptErrorNumber];
    @try {
        [one->place->container removeValueAtIndex:one->index fromPropertyWithKey:one->place->key];
    } @catch (NSException *exception) {
        *failure = [exception reason] != nil ? [exception reason] : [exception name];
    }
    if (*failure == nil && [command scriptErrorNumber] != number)
        *failure = @"A change was refused.";
    if (!readList(one->place, &after)) {
        *failure = @"The collection could not be read after a change.";
        return DarlingScriptChangedOtherwise;
    }
    BOOL done = one->place->stable ? stepPosition(after, before, one->index) == one->index
                            : [after count] + 1 == [before count];
    if (done)
        return DarlingScriptDone;
    if (*failure == nil)
        *failure = sameObjects(before, after) ? @"A change was ignored." : @"A change did something else than asked.";
    return sameObjects(before, after) ? DarlingScriptUnchanged : DarlingScriptChangedOtherwise;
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

@implementation NSCreateCommand

- (NSMethodSignature *)methodSignatureForSelector:(SEL)aSelector
{
    return [NSMethodSignature signatureWithObjCTypes: "v@:"];
}

- (void)forwardInvocation:(NSInvocation *)anInvocation
{
    NSLog(@"Stub called: %@ in %@", NSStringFromSelector([anInvocation selector]), [self class]);
}

@end

// The remaining standard suite commands. Scriptable applications subclass them, so the
// classes have to exist; like NSCreateCommand, unimplemented methods only log.

@implementation NSCloneCommand

SPLITS_RECEIVERS_SPECIFIER

- (NSMethodSignature *)methodSignatureForSelector:(SEL)aSelector
{
    return [NSMethodSignature signatureWithObjCTypes: "v@:"];
}

- (void)forwardInvocation:(NSInvocation *)anInvocation
{
    NSLog(@"Stub called: %@ in %@", NSStringFromSelector([anInvocation selector]), [self class]);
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

@implementation NSMoveCommand

SPLITS_RECEIVERS_SPECIFIER

- (NSMethodSignature *)methodSignatureForSelector:(SEL)aSelector
{
    return [NSMethodSignature signatureWithObjCTypes: "v@:"];
}

- (void)forwardInvocation:(NSInvocation *)anInvocation
{
    NSLog(@"Stub called: %@ in %@", NSStringFromSelector([anInvocation selector]), [self class]);
}

@end

@implementation NSSetCommand

SPLITS_RECEIVERS_SPECIFIER

@end
