#import <Foundation/NSScriptSuiteRegistry.h>
#import <Foundation/NSScriptClassDescription.h>
#import <Foundation/NSArray.h>
#import <Foundation/NSDictionary.h>
#import <Foundation/NSMethodSignature.h>
#import <Foundation/NSInvocation.h>
#import <Foundation/NSString.h>
#import <objc/runtime.h>

#include <stdlib.h>

static NSScriptSuiteRegistry *sSharedScriptSuiteRegistry = nil;

// Guarded by @synchronized on the registry. NSClassDescription must not be called while it is held: it has
// its own lock, under which an observer may call +sharedScriptSuiteRegistry.
struct _NSScriptSuiteRegistryState {
    NSMutableArray *suiteNames;          // in first-seen order
    NSMutableDictionary *classesBySuite; // suite name -> class name -> description
};

@implementation NSScriptSuiteRegistry

+ (void) setSharedScriptSuiteRegistry:(NSScriptSuiteRegistry *) registry {
    @synchronized (self) {
        if (sSharedScriptSuiteRegistry != nil)
            [sSharedScriptSuiteRegistry release];
        sSharedScriptSuiteRegistry = [registry retain];
    }
}

+ (NSScriptSuiteRegistry *) sharedScriptSuiteRegistry {
    @synchronized (self) {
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
    }
    return self;
}

- (void)dealloc
{
    // NULL if the registry was never initialized.
    if (_state != NULL) {
        [_state->suiteNames release];
        [_state->classesBySuite release];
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
        if ([classes objectForKey:className] == classDescription)
            return;
        [classes setObject:classDescription forKey:className];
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

- (NSMethodSignature *)methodSignatureForSelector:(SEL)aSelector
{
    return [NSMethodSignature signatureWithObjCTypes: "v@:"];
}

- (void)forwardInvocation:(NSInvocation *)anInvocation
{
    NSLog(@"Stub called: %@ in %@", NSStringFromSelector([anInvocation selector]), [self class]);
}

@end
