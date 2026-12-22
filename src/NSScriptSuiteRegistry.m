#import <Foundation/NSScriptSuiteRegistry.h>
#import <Foundation/NSScriptClassDescription.h>
#import <Foundation/NSArray.h>
#import <Foundation/NSDictionary.h>
#import <Foundation/NSMethodSignature.h>
#import <Foundation/NSInvocation.h>
#import <Foundation/NSString.h>
#import <objc/runtime.h>

#include <stdlib.h>

#import "NSScriptSuitesPrivate.h"

static NSScriptSuiteRegistry *sSharedScriptSuiteRegistry = nil;

// Guarded by @synchronized on the registry. NSClassDescription must not be called while it is held: it has
// its own lock, under which an observer may call +sharedScriptSuiteRegistry.
struct _NSScriptSuiteRegistryState {
    NSMutableArray *suiteNames;          // in first-seen order
    NSMutableDictionary *classesBySuite; // suite name -> class name -> description
    NSMutableArray *descriptions;        // the same descriptions, in registration order
};

@implementation NSScriptSuiteRegistry

+ (void) setSharedScriptSuiteRegistry:(NSScriptSuiteRegistry *) registry {
    @synchronized ([NSScriptSuiteRegistry class]) {
        // Retain first: the new registry may be the current one.
        [registry retain];
        [sSharedScriptSuiteRegistry release];
        sSharedScriptSuiteRegistry = registry;
    }
}

+ (NSScriptSuiteRegistry *) sharedScriptSuiteRegistry {
    @synchronized ([NSScriptSuiteRegistry class]) {
        if (sSharedScriptSuiteRegistry == nil) {
            sSharedScriptSuiteRegistry = [NSScriptSuiteRegistry new];
        }
        return [[sSharedScriptSuiteRegistry retain] autorelease];
    }
}

- (instancetype)init
{
    if ((self = [super init])) {
        _state = calloc(1, sizeof(*_state));
        _state->suiteNames = [[NSMutableArray alloc] init];
        _state->classesBySuite = [[NSMutableDictionary alloc] init];
        _state->descriptions = [[NSMutableArray alloc] init];
    }
    return self;
}

- (void)dealloc
{
    // NULL if the registry was never initialized.
    if (_state != NULL) {
        [_state->suiteNames release];
        [_state->classesBySuite release];
        [_state->descriptions release];
        free(_state);
    }
    [super dealloc];
}

- (void)registerClassDescription:(NSScriptClassDescription *)classDescription
{
    NSString *suiteName = nil, *className = nil;
    if ([classDescription isKindOfClass:[NSScriptClassDescription class]]) {
        suiteName = [classDescription suiteName];
        className = [classDescription className];
    }
    if (suiteName == nil || className == nil) {
        // GUESS: ignore what is not an initialized class description.
        NSLog(@"-[NSScriptSuiteRegistry registerClassDescription:] ignored %@", classDescription);
        return;
    }

    @synchronized (self) {
        NSMutableDictionary *classes = [_state->classesBySuite objectForKey:suiteName];
        if (classes == nil) {
            classes = [NSMutableDictionary dictionary];
            [_state->classesBySuite setObject:classes forKey:suiteName];
            // GUESS: a suite known only through a class description's init is listed too.
            [_state->suiteNames addObject:suiteName];
        }
        NSScriptClassDescription *replaced = [classes objectForKey:className];
        if (replaced == classDescription)
            return;
        if (replaced != nil)
            [_state->descriptions removeObjectIdenticalTo:replaced];
        [classes setObject:classDescription forKey:className];
        [_state->descriptions addObject:classDescription];
    }

    Class implementation = NSClassFromString([classDescription implementationClassName]);
    if (implementation != Nil)
        [NSClassDescription registerClassDescription:classDescription forClass:implementation];
}

- (NSDictionary *)classDescriptionsInSuite:(NSString *)suiteName
{
    @synchronized (self) {
        return [[[_state->classesBySuite objectForKey:suiteName] copy] autorelease];
    }
}

- (NSArray *)suiteNames
{
    @synchronized (self) {
        return [[_state->suiteNames copy] autorelease];
    }
}

- (NSScriptClassDescription *)_latestClassDescriptionNamed:(NSString *)name excluding:(NSScriptClassDescription *)excluded
{
    @synchronized (self) {
        for (NSScriptClassDescription *description in [_state->descriptions reverseObjectEnumerator]) {
            if (description != excluded && [[description className] isEqualToString:name])
                return [[description retain] autorelease];
        }
    }
    return nil;
}

- (NSScriptClassDescription *)_classDescriptionNamed:(NSString *)name referrer:(NSScriptClassDescription *)referrer
                                           excluding:(NSScriptClassDescription *)excluded
{
    NSString *suiteName = [referrer suiteName];
    NSRange dot = [name rangeOfString:@"." options:NSBackwardsSearch];
    BOOL qualified = dot.location != NSNotFound;
    if (qualified) {
        suiteName = [name substringToIndex:dot.location];
        name = [name substringFromIndex:NSMaxRange(dot)];
    }

    NSScriptClassDescription *description;
    @synchronized (self) {
        description = [[[[_state->classesBySuite objectForKey:suiteName] objectForKey:name] retain] autorelease];
    }
    if (description != nil && description != excluded)
        return description;
    // GUESS: an unqualified name not found in the referrer's suite takes the latest one of any suite.
    return qualified ? nil : [self _latestClassDescriptionNamed:name excluding:excluded];
}

- (NSScriptClassDescription *)classDescriptionWithAppleEventCode:(FourCharCode)appleEventCode
{
    if (appleEventCode == 0)
        return nil;

    NSMutableArray *candidates = [NSMutableArray array];
    @synchronized (self) {
        for (NSScriptClassDescription *description in _state->descriptions) {
            if ([description appleEventCode] == appleEventCode)
                [candidates addObject:description];
        }
    }

    // Unlocked, because following superclasses takes the shared registry's lock. A subclass wins over its
    // superclass; GUESS: between unrelated classes the latest registered wins.
    NSScriptClassDescription *result = nil;
    for (NSScriptClassDescription *candidate in [candidates reverseObjectEnumerator]) {
        if (result == nil || [[candidate _superclassChain] indexOfObjectIdenticalTo:result] != NSNotFound)
            result = candidate;
    }
    return result;
}

- (NSMethodSignature *)methodSignatureForSelector:(SEL)aSelector
{
    return [NSMethodSignature signatureWithObjCTypes: "v@:"];
}

- (void)forwardInvocation:(NSInvocation *)anInvocation
{
    NSLog(@"Stub called: %@ in %@", NSStringFromSelector([anInvocation selector]), [self class]);
}

@end
