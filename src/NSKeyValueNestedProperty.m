//
//  NSKeyValueNestedProperty.m
//  Foundation
//
//  Copyright (c) 2014 Apportable. All rights reserved.
//

#import "NSKeyValueNestedProperty.h"

#import "NSKeyValueUnnestedProperty.h"
#import "NSKeyValueObservance.h"
#import <Foundation/NSArray.h>
#import <Foundation/NSNull.h>
#import <Foundation/NSKeyValueCoding.h>
#import <Foundation/NSOrderedSet.h>
#import <Foundation/NSSet.h>
#import <Foundation/NSString.h>

// A key path that crosses a to-many relationship (enabledEncodings.localizedName) has to be observed on the
// members: -[NSArray addObserver:forKeyPath:options:context:] and its removal counterpart always raise.
static BOOL _NSKeyValueNestedIsCollection(NSObject *nextObject)
{
    return [nextObject isKindOfClass:[NSArray class]] || [nextObject isKindOfClass:[NSSet class]] || [nextObject isKindOfClass:[NSOrderedSet class]];
}

static NSArray *_NSKeyValueNestedObservables(NSObject *nextObject)
{
    if (nextObject == nil)
    {
        return nil;
    }
    if (_NSKeyValueNestedIsCollection(nextObject))
    {
        NSMutableArray *observables = [NSMutableArray array];
        for (id member in (id<NSFastEnumeration>)nextObject)
        {
            if ([member isKindOfClass:[NSObject class]])
            {
                [observables addObject:member];
            }
        }
        return observables;
    }
    return [NSArray arrayWithObject:nextObject];
}

// Collection members are removed from the targets recorded when they were added, because computed collections
// hand out fresh members on every read (and the recorded ones may be gone). A to-one value is removed from the
// value given, as before the PR, so a computed to-one value raises on removal.
static NSArray *_NSKeyValueNestedRemovalTargets(NSArray *tracked, NSObject *candidate)
{
    if (tracked.count > 0 || _NSKeyValueNestedIsCollection(candidate))
    {
        return tracked;
    }
    return _NSKeyValueNestedObservables(candidate);
}

static void *_NSKeyValueNestedChildContext(NSKeyValueNestedProperty *property, NSKeyValueObservance *observance)
{
    return [observance.property isEqual:property] ? NULL : (void *)property;
}

static void _NSKeyValueNestedAddObservables(NSKeyValueNestedProperty *property, NSObject *object, NSKeyValueObservance *observance, NSKeyValueObservingOptions options, void *context)
{
    NSKeyValueImplicitObservanceAdditionInfo *additionInfoPtr = _NSKeyValueGetImplicitObservanceAdditionInfo();
    NSKeyValueImplicitObservanceAdditionInfo saved = *additionInfoPtr;
    additionInfoPtr->originalObservable = object;
    additionInfoPtr->observance = observance;
    @try
    {
        NSObject *nextObject = [object valueForKey:property.relationshipKey];
        BOOL isCollection = _NSKeyValueNestedIsCollection(nextObject);
        for (NSObject *observable in _NSKeyValueNestedObservables(nextObject))
        {
            [observable addObserver:observance forKeyPath:property.keyPathFromRelatedObject options:options context:context];
            if (isCollection)
            {
                @try
                {
                    [observance _addNestedObservable:observable forProperty:property];
                }
                @catch (id ex)
                {
                    [observable removeObserver:observance forKeyPath:property.keyPathFromRelatedObject context:context];
                    @throw;
                }
            }
        }
    }
    @finally
    {
        *additionInfoPtr = saved;
    }
}

@implementation NSKeyValueNestedProperty
@synthesize relationshipKey = _relationshipKey;
@synthesize keyPathFromRelatedObject = _keyPathFromRelatedObject;
@synthesize relationshipProperty = _relationshipProperty;
@synthesize keyPathWithoutOperatorComponents = _keyPathWithoutOperatorComponents;
@synthesize isAllowedToResultInForwarding = _isAllowedToResultInForwarding;
@synthesize dependentValueKeyOrKeys = _dependentValueKeyOrKeys; 
@synthesize dependentValueKeyOrKeysIsASet = _dependentValueKeyOrKeysIsASet;

- (BOOL)matchesWithoutOperatorComponentsKeyPath:(NSString *)keyPath
{
    NSString *toCompare = self.keyPathWithoutOperatorComponents;
    if (toCompare == nil)
    {
        toCompare = self.keyPath;
    }
    return CFEqual(toCompare, keyPath);

}

- (id)dependentValueKeyOrKeysIsASet:(BOOL *)isASet
{
    *isASet = self.dependentValueKeyOrKeysIsASet;
    return self.dependentValueKeyOrKeys;
}

- (void)object:(NSObject *)object withObservance:(NSKeyValueObservance *)observance didChangeValueForKeyOrKeys:(id)keyOrKeys recurse:(BOOL)shouldRecurse forwardingValues:(NSKeyValueForwardingValues)forwardingValues
{
    if (self.isAllowedToResultInForwarding)
    {
        void *newContext = _NSKeyValueNestedChildContext(self, observance);
        NSKeyValueObservingOptions newOptions;
        if (newContext == NULL)
        {
            newOptions = NSKeyValueObservingOptionNestedChain | observance.options;
        }
        else
        {
            newOptions = NSKeyValueObservingOptionNestedChain | NSKeyValueObservingOptionPrior;
        }
        NSObject *prevValue = forwardingValues._field1 == [NSNull null] ? nil : forwardingValues._field1;
        NSArray *prevObservables = _NSKeyValueNestedRemovalTargets([observance _takeNestedObservablesForProperty:self], prevValue);
        NSKeyValueImplicitObservanceRemovalInfo *lastImplicitRemovalInfo = _NSKeyValueGetImplicitObservanceRemovalInfo();
        NSKeyValueImplicitObservanceRemovalInfo saved = *lastImplicitRemovalInfo;
        lastImplicitRemovalInfo->observingObservance = observance;
        lastImplicitRemovalInfo->keyPath = self.keyPathFromRelatedObject;
        lastImplicitRemovalInfo->originalObservable = object;
        lastImplicitRemovalInfo->isRecursing = YES;
        @try
        {
            for (NSObject *observable in prevObservables)
            {
                lastImplicitRemovalInfo->nextObject = observable;
                [observable removeObserver:observance forKeyPath:self.keyPathFromRelatedObject context:newContext];
            }
        }
        @finally
        {
            *lastImplicitRemovalInfo = saved;
        }

        _NSKeyValueNestedAddObservables(self, object, observance, newOptions, newContext);
    }
    if (forwardingValues.recursedMutableDictionary != nil)
    {
        [self.relationshipProperty object:object withObservance:observance didChangeValueForKeyOrKeys:keyOrKeys recurse:shouldRecurse forwardingValues:forwardingValues];
    }
}

- (BOOL)object:(NSObject *)object withObservance:(NSKeyValueObservance *)observance willChangeValueForKeyOrKeys:(id)keyOrKeys recurse:(BOOL)shouldRecurse forwardingValues:(NSKeyValueForwardingValues *)forwardingValues
{
    NSKeyValueImplicitObservanceAdditionInfo *additionInfoPtr = _NSKeyValueGetImplicitObservanceAdditionInfo();
    if (additionInfoPtr->originalObservable == object && additionInfoPtr->observance == observance)
    {
        return NO;
    }
    forwardingValues->_field1 = nil;
    forwardingValues->recursedMutableDictionary = nil;
    if (self.isAllowedToResultInForwarding)
    {
        // _field1 stays non-nil so NSKeyValueUnnestedProperty schedules didChange; collection members are tracked on the observance.
        NSObject *related = [object valueForKey:self.relationshipKey];
        forwardingValues->_field1 = _NSKeyValueNestedIsCollection(related) ? [NSNull null] : (related ?: [NSNull null]);
    }
    NSKeyValueForwardingValues tempValues = {0};
    if ([self.relationshipProperty object:object withObservance:observance willChangeValueForKeyOrKeys:keyOrKeys recurse:shouldRecurse forwardingValues:&tempValues])
    {
        forwardingValues->recursedMutableDictionary = tempValues.recursedMutableDictionary;
    }
    return YES;
}

- (void)object:(NSObject *)object didRemoveObservance:(NSKeyValueObservance *)observance recurse:(BOOL)shouldRecurse
{
    if (self.isAllowedToResultInForwarding)
    {
        void *childContext = _NSKeyValueNestedChildContext(self, observance);
        NSArray *tracked = [observance _takeNestedObservablesForProperty:self];
        NSArray *prevObservables = (tracked.count > 0) ? tracked : _NSKeyValueNestedRemovalTargets(tracked, [object valueForKey:self.relationshipKey]);
        NSKeyValueImplicitObservanceRemovalInfo* lastImplicitRemovalInfo = _NSKeyValueGetImplicitObservanceRemovalInfo(); // load it.
        NSKeyValueImplicitObservanceRemovalInfo saved = *lastImplicitRemovalInfo; // save it.
        lastImplicitRemovalInfo->observingObservance = observance;
        lastImplicitRemovalInfo->keyPath = self.keyPathFromRelatedObject;
        lastImplicitRemovalInfo->originalObservable = object;
        lastImplicitRemovalInfo->isRecursing = YES;
        lastImplicitRemovalInfo->property = (childContext == NULL) ? nil : self;
        @try
        {
            for (NSObject *observable in prevObservables)
            {
                lastImplicitRemovalInfo->nextObject = observable;
                [observable removeObserver:observance forKeyPath:self.keyPathFromRelatedObject context:childContext];
            }
        }
        @finally
        {
            *lastImplicitRemovalInfo = saved;
        }
    }
    [self.relationshipProperty object:object didRemoveObservance:observance recurse:shouldRecurse];
}

- (void)object:(NSObject *)object didAddObservance:(NSKeyValueObservance *)observance recurse:(BOOL)shouldRecurse
{
    if (self.isAllowedToResultInForwarding)
    {
        void *newContext = _NSKeyValueNestedChildContext(self, observance);
        NSKeyValueObservingOptions newOptions;
        if (newContext == NULL)
        {
            newOptions = observance.options | NSKeyValueObservingOptionNestedChain; // This hack is seriously wacky. 
        }
        else
        {
            newOptions = NSKeyValueObservingOptionNestedChain | NSKeyValueObservingOptionPrior;
        }
        _NSKeyValueNestedAddObservables(self, object, observance, newOptions, newContext);
    }
    [self.relationshipProperty object:object didAddObservance:observance recurse:shouldRecurse];
}

- (NSString *)_keyPathIfAffectedByValueForMemberOfKeys:(NSSet *)keys
{
    if ([self.relationshipProperty keyPathIfAffectedByValueForMemberOfKeys:keys])
    {
        return self.keyPath;
    }
    return nil;
}

- (NSString *)_keyPathIfAffectedByValueForKey:(NSString *)key exactMatch:(BOOL *)exactMatch
{
    if (exactMatch != NULL)
    {
        *exactMatch = NO;
    }
    if ([self.relationshipProperty keyPathIfAffectedByValueForKey:key exactMatch:NULL] != nil)
    {
        return self.keyPath;
    }
    return nil;
}

- (NSString *)keyPathIfAffectedByValueForMemberOfKeys:(NSSet *)keys
{
    return [self _keyPathIfAffectedByValueForMemberOfKeys:keys];
}

- (NSString *)keyPathIfAffectedByValueForKey:(NSString *)key exactMatch:(BOOL *)exactMatch
{
    return [self _keyPathIfAffectedByValueForKey:key exactMatch:exactMatch];
}

- (Class)isaForAutonotifying
{
    return [self _isaForAutonotifying];
}

- (Class)_isaForAutonotifying
{
    return [(NSKeyValueNestedProperty *)self.relationshipProperty _isaForAutonotifying]; //it's not always nested, but it always responds to _isaForAutonotifying
}

- (void)_addDependentValueKey:(NSString *)key
{
    if (self.dependentValueKeyOrKeys != nil)
    {
        if (self.dependentValueKeyOrKeysIsASet)
        {
            self.dependentValueKeyOrKeys = [self.dependentValueKeyOrKeys setByAddingObject:key];
        }
        else
        {
            self.dependentValueKeyOrKeys = [[[NSSet alloc] initWithObjects:self.dependentValueKeyOrKeys, key, nil] autorelease];
            self.dependentValueKeyOrKeysIsASet = YES;
        }
    }
    else
    {
        self.dependentValueKeyOrKeys = key;
    }
}

- (void)_givenPropertiesBeingInitialized:(CFMutableSetRef)propertiesBeingInitialized getAffectingProperties:(NSMutableArray *)toBeFilled
{
    [(NSKeyValueNestedProperty *)self.relationshipProperty _givenPropertiesBeingInitialized:propertiesBeingInitialized getAffectingProperties:toBeFilled]; //same as _isaForAutonotifying 
}

- (NSString *)description
{
    return [NSString stringWithFormat:@"<%@: Container Class: %@, Relationship Property: %@, Key Path From Related Object:%@>", 
        [self class], 
        self.containerClass, 
        self.relationshipProperty, 
        self.keyPathFromRelatedObject];
}

- (void)dealloc
{
    [_dependentValueKeyOrKeys release];
    [_keyPathWithoutOperatorComponents release];
    [_relationshipProperty release];
    [_keyPathFromRelatedObject release];
    [_relationshipKey release];
    [super dealloc];
}

- (instancetype)_initWithContainerClass:(NSKeyValueContainerClass *)containerClass keyPath:(NSString *)keyPath firstDotIndex:(NSUInteger)firstDotIndex propertiesBeingInitialized:(CFMutableSetRef)propertiesBeingInitialized
{
    self = [super _initWithContainerClass:containerClass keyPath:keyPath propertiesBeingInitialized:propertiesBeingInitialized];
    if (self != nil)
    {
        self.relationshipKey = [keyPath substringToIndex:firstDotIndex];
        self.keyPathFromRelatedObject = [keyPath substringFromIndex:firstDotIndex+1];
        self.relationshipProperty = _NSKeyValuePropertyForIsaAndKeyPathInner(self.containerClass.originalClass, self.relationshipKey, propertiesBeingInitialized); 
        NSRange dotAt = [keyPath rangeOfString:@".@"]; // this looks like a bug. Seems like it should check for a starting @ as well.
                                                    // seems like it would also miss multiple operations in a keypath as well. 
        if (dotAt.length != 0)
        {
            NSString *prePath = [keyPath substringToIndex:dotAt.location];
            NSUInteger keyPathLength = [keyPath length];
            NSUInteger exclude = dotAt.location+dotAt.length;
            NSRange dot = [keyPath rangeOfString:@"." options:0 range:NSMakeRange(exclude, keyPathLength-exclude)];
            if (dot.length != 0)
            {
                NSString *postPath = [keyPath substringFromIndex:dot.location];
                self.keyPathWithoutOperatorComponents = [prePath stringByAppendingString:postPath];
            }
            else
            {
                self.keyPathWithoutOperatorComponents = prePath;
            }
        }
        _isAllowedToResultInForwarding = YES;
        if ([self.keyPathFromRelatedObject hasPrefix:@"@"] && [self.keyPathFromRelatedObject rangeOfString:@"."].location == NSNotFound)
        {
            self.isAllowedToResultInForwarding = NO;
        }
    }
    return self;
}

@end
