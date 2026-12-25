//
//  NSKeyValueObservance.m
//  Foundation
//
//  Copyright (c) 2014 Apportable. All rights reserved.
//

#import "NSKeyValueObservance.h"
#import "NSKeyValueAccessor.h"
#import <Foundation/NSArray.h>
#import <Foundation/NSException.h>
#import <Foundation/NSString.h>
#import "NSKeyValueProperty.h"
#import <libkern/OSAtomic.h>
#import <objc/objc-internal.h>
#include <stdlib.h>

// Individual heap nodes keep &node->target at a fixed address for objc_storeWeakOrNil.
struct NSKeyValueNestedObservedNode {
    NSKeyValueProperty *property;
    id target;
    BOOL isUnsafe;
    struct NSKeyValueNestedObservedNode *next;
};

static OSSpinLock _NSKeyValueNestedObservedLock = OS_SPINLOCK_INIT;

@implementation NSKeyValueObservance
@synthesize observer = _observer;
@synthesize keyPath = _keyPath;
@synthesize property = _property;
@synthesize originalObservable = _originalObservable;
@synthesize context = _context;
@synthesize setter = _setter;
@synthesize options = _options;

- (instancetype)initWithObserver:(NSObject *)observer forKeyPath:(NSString *)keyPath ofObject:(NSObject *)object withContext:(void *)context options:(NSKeyValueObservingOptions)options
{
    self = [super init];
    if (self != nil)
    {
        self.observer = observer;
        self.keyPath = keyPath;
        self.originalObservable = object;
        self.context = context;
        self.options = options & ~NSKeyValueObservingOptionInitial; //remove initial
    }
    return self;
}

- (instancetype)initWithObserver:(NSObject *)observer forProperty:(NSKeyValueProperty *)property ofObject:(NSObject *)object context:(void *)context options:(NSKeyValueObservingOptions)options
{
    self = [super init];
    if (self != nil)
    {
        self.observer = observer;
        self.property = property;
        self.originalObservable = object;
        self.context = context;
        self.options = options & ~NSKeyValueObservingOptionInitial;
    }
    return self;
}

- (NSString *)description
{
    return [NSString stringWithFormat:@"<%@ %p: Observer: %p, Key path: %@, Options: <New:%@, Old: %@, Prior:%@> Context: %p Property: %p>\n", 
        [self class], 
        self, 
        self.observer, 
        self.keyPath, 
        self.options & NSKeyValueObservingOptionNew ? @"YES" : @"NO",
        self.options & NSKeyValueObservingOptionOld ? @"YES" : @"NO",
        self.options & NSKeyValueObservingOptionPrior ? @"YES" : @"NO",
        self.context,
        self.property];
}

- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object change:(NSDictionary *)change context:(void *)context
{
    NSObject *originalObservable = [change objectForKey:NSKeyValueChangeOriginalObservableKey];
    if (originalObservable != nil)
    {
        BOOL isASet;
        NSDictionary *dictToPass = change;
        if (context != NULL)
        {
            NSKeyValueProperty *ctxProperty = (NSKeyValueProperty *)context;
            id dependentValueKeyOrKeys = [ctxProperty dependentValueKeyOrKeysIsASet:&isASet];
            if ([[change objectForKey:NSKeyValueChangeNotificationIsPriorKey] boolValue])
            {
                _NSKeyValueWillChangeForObservance(originalObservable, dependentValueKeyOrKeys, isASet, self);
            }
            else
            {
                _NSKeyValueDidChangeForObservance(originalObservable, dependentValueKeyOrKeys, isASet, self);
            }
        }
        else
        {
            if ([change isKindOfClass:[NSKeyValueChangeDictionary class]])
            {
                [(NSKeyValueChangeDictionary *)change setOriginalObservable:self.originalObservable];
            }
            else
            {
                NSMutableDictionary *mutableChange = [change mutableCopy];
                if (self.originalObservable != nil)
                {
                    [mutableChange setObject:self.originalObservable forKeyedSubscript:NSKeyValueChangeOriginalObservableKey];
                }
                else
                {
                    [mutableChange removeObjectForKey:NSKeyValueChangeOriginalObservableKey];
                }
                dictToPass = mutableChange;
            }
            [self.observer observeValueForKeyPath:self.property.keyPath ofObject:originalObservable change:dictToPass context:self.context];
            if (change != dictToPass)
            {
                [dictToPass release];
            }
        }
    }
}

- (void)_addNestedObservable:(NSObject *)observable forProperty:(NSKeyValueProperty *)property
{
    if (observable == nil)
    {
        return;
    }

    struct NSKeyValueNestedObservedNode *node = calloc(1, sizeof(*node));
    if (node == NULL)
    {
        [NSException raise:NSMallocException format:@"Could not allocate nested KVO tracking node"];
    }

    node->property = property;
    node->isUnsafe = objc_storeWeakOrNil(&node->target, observable) == nil;
    if (node->isUnsafe)
    {
        if (_objc_rootIsDeallocating(observable))
        {
            free(node);
            return;
        }
        node->target = [observable retain];
    }

    OSSpinLockLock(&_NSKeyValueNestedObservedLock);
    node->next = _nestedObserved;
    _nestedObserved = node;
    OSSpinLockUnlock(&_NSKeyValueNestedObservedLock);
}

- (NSArray *)_takeNestedObservablesForProperty:(NSKeyValueProperty *)property
{
    struct NSKeyValueNestedObservedNode *taken = NULL;
    struct NSKeyValueNestedObservedNode **takenTail = &taken;

    OSSpinLockLock(&_NSKeyValueNestedObservedLock);
    struct NSKeyValueNestedObservedNode **link = &_nestedObserved;
    while (*link != NULL)
    {
        struct NSKeyValueNestedObservedNode *node = *link;
        if (node->property == property)
        {
            *link = node->next;
            node->next = NULL;
            *takenTail = node;
            takenTail = &node->next;
        }
        else
        {
            link = &node->next;
        }
    }
    OSSpinLockUnlock(&_NSKeyValueNestedObservedLock);

    if (taken == NULL)
    {
        return nil;
    }

    NSMutableArray *result = [NSMutableArray array];
    struct NSKeyValueNestedObservedNode *node = taken;
    while (node != NULL)
    {
        struct NSKeyValueNestedObservedNode *next = node->next;
        if (node->isUnsafe)
        {
            if (node->target != nil)
            {
                [result addObject:node->target];
                [node->target release];
            }
        }
        else
        {
            id target = objc_loadWeakRetained(&node->target);
            objc_storeWeak(&node->target, nil);
            if (target != nil)
            {
                [result addObject:target];
                [target release];
            }
        }
        free(node);
        node = next;
    }
    return result;
}

- (void)dealloc
{
    OSSpinLockLock(&_NSKeyValueNestedObservedLock);
    struct NSKeyValueNestedObservedNode *node = _nestedObserved;
    _nestedObserved = NULL;
    OSSpinLockUnlock(&_NSKeyValueNestedObservedLock);

    while (node != NULL)
    {
        struct NSKeyValueNestedObservedNode *next = node->next;
        if (node->isUnsafe)
        {
            [node->target release];
        }
        else
        {
            objc_storeWeak(&node->target, nil);
        }
        free(node);
        node = next;
    }

    [_setter release];
    [_keyPath release];
    [_property release];
    [super dealloc];
}

@end
