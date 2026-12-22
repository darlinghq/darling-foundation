#import <Foundation/NSScriptSuiteRegistry.h>
#import <Foundation/NSScriptClassDescription.h>
#import <Foundation/NSScriptCommandDescription.h>
#import <Foundation/NSArray.h>
#import <Foundation/NSBundle.h>
#import <Foundation/NSDictionary.h>
#import <Foundation/NSException.h>
#import <Foundation/NSSortDescriptor.h>
#import <Foundation/NSPathUtilities.h>
#import <Foundation/NSString.h>
#import <Foundation/NSValue.h>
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
    NSMutableDictionary *commandsBySuite; // suite name -> command name -> description
    NSMutableArray *commands;             // the same command descriptions, in registration order
    NSMutableDictionary *suiteCodes;     // suite name -> code, for loaded definitions
    NSMutableDictionary *suiteBundles;   // suite name -> bundle it was loaded from, if any
    NSMutableArray *deferred;            // during the first load: registrations NSClassDescription has yet to get
};

static void registerWithClassDescription(NSScriptClassDescription *description)
{
    Class implementation = NSClassFromString([description implementationClassName]);
    // A suite file may name a root class that lacks what the map sends its keys. Asked of the runtime, because
    // such a class cannot be messaged.
    if (implementation != Nil && class_respondsToSelector(object_getClass(implementation), @selector(hash))
        && class_respondsToSelector(object_getClass(implementation), @selector(retain)))
        [NSClassDescription registerClassDescription:description forClass:implementation];
}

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
    NSScriptSuiteRegistry *registry;
    NSArray *deferred = nil;
    @synchronized ([NSScriptSuiteRegistry class]) {
        BOOL first = sSharedScriptSuiteRegistry == nil;
        // Assigned before loading: what is loaded asks for the shared registry again.
        if (first)
            sSharedScriptSuiteRegistry = [NSScriptSuiteRegistry new];
        registry = [[sSharedScriptSuiteRegistry retain] autorelease];
        if (first)
            deferred = [registry _loadInitialSuites];
    }

    // NSClassDescription has its own lock, under which an observer may call this method, so it is told only
    // now.
    for (NSScriptClassDescription *description in deferred)
        [registry _registerLatestClassDescriptionNamed:[description className]];
    return registry;
}

// The suites of an application that says it is scriptable, and of the code it has loaded. No other
// application gets a file read here.
- (void)_loadApplicationSuites
{
    NSBundle *mainBundle = [NSBundle mainBundle];
    NSDictionary *info = [mainBundle infoDictionary];
    id enabled = [info objectForKey:@"NSAppleScriptEnabled"];
    // GUESS: NSAppleScriptEnabled is what turns loading on. With OSAScriptingDefinition only the sdef is loaded
    // (documented), and loading an sdef is not implemented.
    if (![enabled respondsToSelector:@selector(boolValue)] || ![enabled boolValue]
        || [info objectForKey:@"OSAScriptingDefinition"] != nil)
        return;

    // The latest registration wins, so the application comes last. GUESS: the order among the others.
    // +allFrameworks can hold a second NSBundle for the application, which is skipped.
    NSArray *byPath = [NSArray arrayWithObject:[NSSortDescriptor sortDescriptorWithKey:@"bundlePath" ascending:YES]];
    NSMutableArray *bundles = [NSMutableArray array];
    [bundles addObjectsFromArray:[[NSBundle allFrameworks] sortedArrayUsingDescriptors:byPath]];
    [bundles addObjectsFromArray:[[NSBundle allBundles] sortedArrayUsingDescriptors:byPath]];
    NSString *mainPath = [[mainBundle bundlePath] stringByResolvingSymlinksInPath];
    for (NSBundle *bundle in bundles) {
        if (![[[bundle bundlePath] stringByResolvingSymlinksInPath] isEqual:mainPath])
            [self loadSuitesFromBundle:bundle];
    }
    [self loadSuitesFromBundle:mainBundle];
}

// Loads with NSClassDescription registrations held back, and returns them.
- (NSArray *)_loadInitialSuites
{
    @synchronized (self) {
        _state->deferred = [[NSMutableArray alloc] init];
    }
    @try {
        [self _loadApplicationSuites];
    } @catch (id exception) {
        NSLog(@"NSScriptSuiteRegistry: loading the script suites failed: %@", exception);
    }
    @synchronized (self) {
        NSArray *deferred = [_state->deferred autorelease];
        _state->deferred = nil;
        return deferred;
    }
}

- (instancetype)init
{
    if ((self = [super init])) {
        _state = calloc(1, sizeof(*_state));
        _state->suiteNames = [[NSMutableArray alloc] init];
        _state->classesBySuite = [[NSMutableDictionary alloc] init];
        _state->descriptions = [[NSMutableArray alloc] init];
        _state->commandsBySuite = [[NSMutableDictionary alloc] init];
        _state->commands = [[NSMutableArray alloc] init];
        _state->suiteCodes = [[NSMutableDictionary alloc] init];
        _state->suiteBundles = [[NSMutableDictionary alloc] init];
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
        [_state->commandsBySuite release];
        [_state->commands release];
        [_state->suiteCodes release];
        [_state->suiteBundles release];
        free(_state);
    }
    [super dealloc];
}

// The classes of a suite, listing the suite if it is new. Call with the lock held.
- (NSMutableDictionary *)_classesOfSuite:(NSString *)suiteName
{
    NSMutableDictionary *classes = [_state->classesBySuite objectForKey:suiteName];
    if (classes == nil) {
        classes = [NSMutableDictionary dictionary];
        [_state->classesBySuite setObject:classes forKey:suiteName];
        [_state->commandsBySuite setObject:[NSMutableDictionary dictionary] forKey:suiteName];
        [_state->suiteNames addObject:suiteName];
    }
    return classes;
}

- (void)loadSuitesFromBundle:(NSBundle *)bundle
{
    // GUESS: the files of one bundle are loaded in path order, so of two that describe a class the last wins.
    NSArray *paths = [bundle pathsForResourcesOfType:@"scriptSuite" inDirectory:nil];
    for (NSString *path in [paths sortedArrayUsingSelector:@selector(compare:)]) {
        @try {
            NSDictionary *declaration = [NSDictionary dictionaryWithContentsOfFile:path];
            if (declaration == nil)
                NSLog(@"NSScriptSuiteRegistry: no suite dictionary in %@", path);
            else
                [self loadSuiteWithDictionary:declaration fromBundle:bundle];
        } @catch (id exception) {
            NSLog(@"NSScriptSuiteRegistry: could not load %@: %@", path, exception);
        }
    }
}

// Suite declarations come from files: every value is checked, and what is unusable is logged and skipped.
- (void)loadSuiteWithDictionary:(NSDictionary *)suiteDeclaration fromBundle:(NSBundle *)bundle
{
    NSString *suiteName = nil;
    FourCharCode code = 0;
    if ([suiteDeclaration isKindOfClass:[NSDictionary class]]) {
        // The documented key is "name"; suite files also use "Name".
        suiteName = [suiteDeclaration objectForKey:@"Name"];
        if (suiteName == nil)
            suiteName = [suiteDeclaration objectForKey:@"name"];
        code = _NSScriptFourCharCode([suiteDeclaration objectForKey:@"AppleEventCode"]);
    }
    if (![suiteName isKindOfClass:[NSString class]] || code == 0) {
        // GUESS: without a dictionary, a name and a code, the whole suite is skipped.
        NSLog(@"NSScriptSuiteRegistry: skipped a suite without a name or code in %@", [bundle bundlePath]);
        return;
    }
    suiteName = [[suiteName copy] autorelease];

    // GUESS: loading a suite name again replaces its code and bundle and adds to its classes.
    @synchronized (self) {
        [self _classesOfSuite:suiteName];
        [_state->suiteCodes setObject:[NSNumber numberWithUnsignedInt:code] forKey:suiteName];
        if (bundle != nil)
            [_state->suiteBundles setObject:bundle forKey:suiteName];
        else
            [_state->suiteBundles removeObjectForKey:suiteName];
    }

    NSDictionary *classes = [suiteDeclaration objectForKey:@"Classes"];
    if (classes != nil && ![classes isKindOfClass:[NSDictionary class]]) {
        NSLog(@"NSScriptSuiteRegistry: skipped the classes of suite %@", suiteName);
        classes = nil;
    }
    for (NSString *className in classes) {
        NSScriptClassDescription *description = [[NSScriptClassDescription alloc]
            initWithSuiteName:suiteName className:className dictionary:[classes objectForKey:className]];
        if (description == nil)
            NSLog(@"NSScriptSuiteRegistry: skipped class %@ of suite %@", className, suiteName);
        // The init registered it with the shared registry.
        else if ([NSScriptSuiteRegistry sharedScriptSuiteRegistry] != self)
            [self registerClassDescription:description];
        [description release];
    }

    NSDictionary *commands = [suiteDeclaration objectForKey:@"Commands"];
    if (commands != nil && ![commands isKindOfClass:[NSDictionary class]]) {
        NSLog(@"NSScriptSuiteRegistry: skipped the commands of suite %@", suiteName);
        commands = nil;
    }
    for (NSString *commandName in commands) {
        NSScriptCommandDescription *description = [[NSScriptCommandDescription alloc]
            initWithSuiteName:suiteName commandName:commandName dictionary:[commands objectForKey:commandName]];
        if (description == nil) {
            NSLog(@"NSScriptSuiteRegistry: skipped command %@ of suite %@", commandName, suiteName);
        } else if ([NSScriptSuiteRegistry sharedScriptSuiteRegistry] != self) {
            // The init registered it with the shared registry.
            [description _setDefaultEventClassCode:code];
            [self registerCommandDescription:description];
        }
        [description release];
    }

    // After the classes, so that a synonym may name any of them.
    NSDictionary *synonyms = [suiteDeclaration objectForKey:@"Synonyms"];
    if (synonyms != nil && ![synonyms isKindOfClass:[NSDictionary class]]) {
        NSLog(@"NSScriptSuiteRegistry: skipped the synonyms of suite %@", suiteName);
        synonyms = nil;
    }
    for (NSString *synonym in synonyms) {
        FourCharCode synonymCode = _NSScriptFourCharCode(synonym);
        NSString *className = [synonyms objectForKey:synonym];
        NSScriptClassDescription *description = nil;
        // GUESS: the name resolves as in a declaration, so the class may belong to another suite.
        if (synonymCode != 0 && [className isKindOfClass:[NSString class]])
            description = [[NSScriptSuiteRegistry sharedScriptSuiteRegistry] _classDescriptionNamed:className
                                                                                           inSuite:suiteName
                                                                                         excluding:nil];
        if (description == nil)
            NSLog(@"NSScriptSuiteRegistry: skipped synonym %@ of suite %@", synonym, suiteName);
        [description _addSynonymCode:synonymCode];
    }
}

- (FourCharCode)appleEventCodeForSuite:(NSString *)suiteName
{
    @synchronized (self) {
        return [[_state->suiteCodes objectForKey:suiteName] unsignedIntValue];
    }
}

- (NSBundle *)bundleForSuite:(NSString *)suiteName
{
    @synchronized (self) {
        return [[[_state->suiteBundles objectForKey:suiteName] retain] autorelease];
    }
}

- (NSString *)suiteForAppleEventCode:(FourCharCode)appleEventCode
{
    if (appleEventCode == 0)
        return nil;
    @synchronized (self) {
        // GUESS: of two suites with one code, the one listed first.
        for (NSString *suiteName in _state->suiteNames) {
            if ([[_state->suiteCodes objectForKey:suiteName] unsignedIntValue] == appleEventCode)
                return [[suiteName retain] autorelease];
        }
    }
    return nil;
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
        // GUESS: a suite known only through a class description's init is listed too.
        NSMutableDictionary *classes = [self _classesOfSuite:suiteName];
        NSScriptClassDescription *replaced = [classes objectForKey:className];
        if (replaced == classDescription)
            return;
        if (replaced != nil)
            [_state->descriptions removeObjectIdenticalTo:replaced];
        [classes setObject:classDescription forKey:className];
        [_state->descriptions addObject:classDescription];
        if (_state->deferred != nil) {
            [_state->deferred addObject:classDescription];
            return;
        }
    }
    [self _registerLatestClassDescriptionNamed:className];
}

// Tells NSClassDescription the latest description of a class name. Another thread may register one between
// reading it and telling, and be overwritten, so it is read again afterwards. Call without the lock.
- (void)_registerLatestClassDescriptionNamed:(NSString *)name
{
    NSScriptClassDescription *latest = [self _latestClassDescriptionNamed:name excluding:nil];
    NSScriptClassDescription *told;
    do {
        told = latest;
        registerWithClassDescription(told);
        latest = [self _latestClassDescriptionNamed:name excluding:nil];
    } while (latest != told);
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

- (NSScriptClassDescription *)_classDescriptionNamed:(NSString *)name inSuite:(NSString *)suiteName
                                           excluding:(NSScriptClassDescription *)excluded
{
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
    // GUESS: an unqualified name not found in that suite takes the latest one of any suite.
    return qualified ? nil : [self _latestClassDescriptionNamed:name excluding:excluded];
}

- (NSScriptClassDescription *)classDescriptionWithAppleEventCode:(FourCharCode)appleEventCode
{
    if (appleEventCode == 0)
        return nil;

    // GUESS: synonym codes are not looked up, only the classes' own codes.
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

// The documented installation of an Apple event handler is left out: nothing dispatches events to commands yet.
- (void)registerCommandDescription:(NSScriptCommandDescription *)commandDescription
{
    NSString *suiteName = nil, *commandName = nil;
    if ([commandDescription isKindOfClass:[NSScriptCommandDescription class]]) {
        suiteName = [commandDescription suiteName];
        commandName = [commandDescription commandName];
    }
    if (suiteName == nil || commandName == nil) {
        // GUESS: ignore what is not an initialized command description.
        NSLog(@"-[NSScriptSuiteRegistry registerCommandDescription:] ignored %@", commandDescription);
        return;
    }

    @synchronized (self) {
        [self _classesOfSuite:suiteName];
        NSMutableDictionary *commands = [_state->commandsBySuite objectForKey:suiteName];
        // GUESS: another description of the same suite and name replaces the earlier one.
        NSScriptCommandDescription *replaced = [commands objectForKey:commandName];
        if (replaced == commandDescription)
            return;
        if (replaced != nil)
            [_state->commands removeObjectIdenticalTo:replaced];
        [commands setObject:commandDescription forKey:commandName];
        [_state->commands addObject:commandDescription];
    }
}

- (NSDictionary *)commandDescriptionsInSuite:(NSString *)suiteName
{
    @synchronized (self) {
        return [[[_state->commandsBySuite objectForKey:suiteName] copy] autorelease];
    }
}

- (NSScriptCommandDescription *)commandDescriptionWithAppleEventClass:(FourCharCode)appleEventClassCode
                                                    andAppleEventCode:(FourCharCode)appleEventIDCode
{
    if (appleEventClassCode == 0 || appleEventIDCode == 0)
        return nil;
    NSArray *commands;
    @synchronized (self) {
        commands = [[_state->commands copy] autorelease];
    }
    // Unlocked: a description without its own class code asks the shared registry for its suite's.
    // GUESS: of two commands with the same codes, the latest registered.
    for (NSScriptCommandDescription *description in [commands reverseObjectEnumerator]) {
        if ([description appleEventCode] == appleEventIDCode && [description appleEventClassCode] == appleEventClassCode)
            return description;
    }
    return nil;
}

@end
