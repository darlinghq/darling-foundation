//
//  NSUserDefaults.m
//  Foundation
//
//  Copyright (c) 2014 Apportable. All rights reserved.
//

#import <CoreFoundation/CFArray.h>
#import <CoreFoundation/CFPreferences.h>
#include "CFOnce.h"
#include "ForFoundationOnly.h"
#import <Foundation/NSUserDefaults.h>
#import <Foundation/NSPathUtilities.h>
#import <Foundation/NSDictionary.h>
#import <Foundation/NSNotification.h>
#import <Foundation/NSURL.h>
#import <Foundation/NSKeyedArchiver.h>
#import <Foundation/NSPropertyList.h>
#import <Foundation/NSCharacterSet.h>
#import <Foundation/NSData.h>
#import <Foundation/NSException.h>
#import "NSObjectInternal.h"
#import <pthread.h>
#include <stdint.h>
#include <stdlib.h>

#define STACK_BUFFER_SIZE 256

NSString * const NSGlobalDomain = @"NSGlobalDomain";
NSString * const NSArgumentDomain = @"NSArgumentDomain";
NSString * const NSRegistrationDomain = @"NSRegistrationDomain";
NSString * const NSUserDefaultsDidChangeNotification = @"NSUserDefaultsDidChangeNotification";

NSString * const NSTimeDateFormatString = @"NSTimeDateFormatString";
NSString * const NSShortTimeDateFormatString = @"NSShortTimeDateFormatString";
NSString * const NSTimeFormatString = @"NSTimeFormatString";
NSString * const NSDateFormatString = @"NSDateFormatString";
NSString * const NSShortDateFormatString = @"NSShortDateFormatString";
NSString * const NSMonthNameArray = @"NSMonthNameArray";
NSString * const NSShortMonthNameArray = @"NSShortMonthNameArray";
NSString * const NSWeekDayNameArray = @"NSWeekDayNameArray";
NSString * const NSShortWeekDayNameArray = @"NSShortWeekDayNameArray";
NSString * const NSAMPMDesignation = @"NSAMPMDesignation";
NSString * const NSDecimalSeparator = @"NSDecimalSeparator";
NSString * const NSThousandsSeparator = @"NSThousandsSeparator";
NSString * const NSDecimalDigits = @"NSDecimalDigits";
NSString * const NSCurrencySymbol = @"NSCurrencySymbol";
NSString * const NSEarlierTimeDesignations = @"NSEarlierTimeDesignations";
NSString * const NSLaterTimeDesignations = @"NSLaterTimeDesignations";
NSString * const NSThisDayDesignations = @"NSThisDayDesignations";
NSString * const NSNextDayDesignations = @"NSNextDayDesignations";
NSString * const NSNextNextDayDesignations = @"NSNextNextDayDesignations";
NSString * const NSPriorDayDesignations = @"NSPriorDayDesignations";
NSString * const NSDateTimeOrdering = @"NSDateTimeOrdering";
NSString * const NSInternationalCurrencyString = @"NSInternationalCurrencyString";
NSString * const NSNegativeCurrencyFormatString = @"NSNegativeCurrencyFormatString";
NSString * const NSPositiveCurrencyFormatString = @"NSPositiveCurrencyFormatString";
NSString * const NSYearMonthWeekDesignations = @"NSYearMonthWeekDesignations";
NSString * const NSHourNameDesignations = @"NSHourNameDesignations";

static NSUserDefaults *standardDefaults = nil;
#if __BLOCKS__
static dispatch_queue_t synchronizeQueue;
static dispatch_queue_t notificationQueue;
#endif /* __BLOCKS__ */

static pthread_mutex_t defaultsLock = PTHREAD_MUTEX_INITIALIZER;

#define SYNC_INTERVAL 30

#define APP_NAME (self->_suiteName != nil ? (CFStringRef) self->_suiteName : kCFPreferencesCurrentApplication)

#if __BLOCKS__
static void initQueues() {
    static __CFOnceToken onceToken;

    CF_ONCE_BEGIN(onceToken)
        synchronizeQueue = dispatch_queue_create("com.apportable.synchronize.userdefaults", NULL);
        notificationQueue = dispatch_queue_create("com.apportable.notify.userdefaults", NULL);
    CF_ONCE_END(onceToken);
};
#endif /* __BLOCKS__ */

@implementation NSUserDefaults (NSUserDefaults)

+ (NSUserDefaults *)standardUserDefaults
{
    pthread_mutex_lock(&defaultsLock);
    if (standardDefaults == nil)
    {
        standardDefaults = [[NSUserDefaults alloc] init];
    }
    pthread_mutex_unlock(&defaultsLock);
    return standardDefaults;
}

+ (void)resetStandardUserDefaults
{
    pthread_mutex_lock(&defaultsLock);
    [standardDefaults release];
    standardDefaults = nil;
    pthread_mutex_unlock(&defaultsLock);
}

- (id)init
{
    return [self initWithSuiteName: nil];
}

#if __BLOCKS__
- (id) initWithSuiteName: (NSString *) name {
    initQueues();

    _suiteName = [name copy];
    _volatileDomains = [self _sharedVolatileDomains];
    _synchronizeTimer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, synchronizeQueue);

    // set interval
    dispatch_source_set_timer(_synchronizeTimer, dispatch_time(DISPATCH_TIME_NOW, SYNC_INTERVAL * NSEC_PER_SEC), SYNC_INTERVAL * NSEC_PER_SEC, 0);

    CFStringRef appName = APP_NAME;
    dispatch_source_set_event_handler(_synchronizeTimer, ^{
        CFPreferencesAppSynchronize(appName);
    });

    // now that the timer is set up, start it up
    dispatch_resume(_synchronizeTimer);
    return self;
}
#else
- (id) initWithSuiteName: (NSString *) name {
    _suiteName = [name copy];
    _volatileDomains = [self _sharedVolatileDomains];

    // (no timer synchronises the preferences every SYNC_INTERVAL seconds without libdispatch: they are synchronised on request)
    return self;
}
#endif /* __BLOCKS__ */

- (id)initWithUser:(NSString *)user
{
    // Ignore the user; just init a regular defaults instance.
    return [self init];
}

- (void)dealloc
{
#if __BLOCKS__
    // An instance that is released before it was initialised has no timer.
    if (_synchronizeTimer) {
        dispatch_source_cancel(_synchronizeTimer);
        dispatch_release(_synchronizeTimer);
    }
#endif /* __BLOCKS__ */

    [_suiteName release];
    [super dealloc];
}

// Argument values that start with one of these characters (after leading white space) are
// property lists (old-style or XML); anything else stays the string it was given.
- (id) parseArgumentValue: (NSString *) value {
    NSString *lead = [value stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if ([lead length] == 0 || [@"({<\"[" rangeOfString: [lead substringToIndex: 1]].location == NSNotFound) {
        return value;
    }

    NSData *data = [value dataUsingEncoding: NSUTF8StringEncoding];
    id plist = [data length] != 0 ? [NSPropertyListSerialization propertyListWithData: data
                                                                              options: NSPropertyListImmutable
                                                                               format: NULL
                                                                                error: NULL] : nil;
    // a property list that does not parse sets nothing: the caller drops the argument
    return plist;
}

- (NSDictionary *) parseArguments {
    NSArray *args = [[NSProcessInfo processInfo] arguments];
    NSMutableDictionary *res = [[NSMutableDictionary alloc] init];

    NSUInteger count = [args count];

    for (NSUInteger i = 1; i + 1 < count; i++) {
        NSString *key = [args objectAtIndex:i];
        NSString *value = [args objectAtIndex:i + 1];

        // "-Key value": the value is the next argument unless that starts with "-", in which
        // case the key has no value and the scan goes on at that argument. Neither the key
        // nor the value is trimmed ("--" and "-psn_..." are keys like any other).
        if (![key hasPrefix: @"-"] || [value hasPrefix: @"-"]) continue;
        key = [key substringFromIndex: 1];

        id parsed = [self parseArgumentValue: value];
        if (parsed != nil) {
            [res setObject:parsed forKeyedSubscript:key];
        }

        // Skip the value and move to the next pair.
        i++;
    }

    return [res autorelease];
}

// Every instance sees the same volatile domains, as on macOS 26.7.3, also after +resetStandardUserDefaults.
// Test: tests/userdefaults-volatile-domains.m
- (NSMutableDictionary *) _sharedVolatileDomains {
    static NSMutableDictionary *domains = nil;
    static __CFOnceToken once;

    CF_ONCE_BEGIN(once)
        domains = [[NSMutableDictionary alloc] initWithObjectsAndKeys: [self parseArguments], NSArgumentDomain, nil];
        _CFPreferencesReplaceArguments((CFDictionaryRef) [domains objectForKey: NSArgumentDomain]);
    CF_ONCE_END(once);
    return domains;
}

// one value of a volatile domain, without copying the domain as
// -volatileDomainForName: does; AppKit reads defaults on every display pass.
- (id) _volatileObjectForKey: (NSString *) key inDomain: (NSString *) domainName {
    id value;

    @synchronized (_volatileDomains) {
        value = [[[_volatileDomains objectForKey:domainName] objectForKeyedSubscript:key] retain];
    }

    return [value autorelease];
}

- (id)objectForKey:(NSString *)key
{
    if (key == nil)
        return nil;

    id value = [self _volatileObjectForKey:key inDomain:NSArgumentDomain];
    if (value != nil)
        return value;

    // CFPreferencesCopyAppValue locks __CFApplicationPreferencesLock in steady state and returns +1.
    CFPropertyListRef cfVal = CFPreferencesCopyAppValue((CFStringRef)key, APP_NAME);
    if (cfVal != NULL)
        return [(id)cfVal autorelease];

    return [self _volatileObjectForKey:key inDomain:NSRegistrationDomain];
}

// Precedence confirmed by guest probe 04g ud-probe-apple: NSArgumentDomain -> CFPreferencesCopyAppValue -> NSRegistrationDomain.
- (id)objectForKey:(NSString *)key inDomain:(NSString *)domainName
{
    if (domainName == nil || [domainName length] == 0)
    {
        [NSException raise:NSInvalidArgumentException
                    format:@"objectForKey:inDomain: needs the name of a domain"];
    }

    if (key == nil)
        return nil;

    id value = [self _volatileObjectForKey:key inDomain:NSArgumentDomain];
    if (value != nil)
        return value;

    // CFPreferencesCopyAppValue locks __CFApplicationPreferencesLock in steady state and returns +1.
    CFPropertyListRef cfVal = CFPreferencesCopyAppValue((CFStringRef)key, (CFStringRef)domainName);
    if (cfVal != NULL)
        return [(id)cfVal autorelease];

    return [self _volatileObjectForKey:key inDomain:NSRegistrationDomain];
}

#if __BLOCKS__
- (void)setObject:(id)value forKey:(NSString *)key
{
    if (key == nil)
        return;

    if (value != NULL && !NSIsPlistType(value))
    {
        NSLog(@"%@ is not a valid type to set in NSUserDefaults", value);
        return;
    }

    // Avoid nuking AppleLanguages since it is used for CFLocale to write plists and such
    // This is likley yet another variation on CFXPreferences vs CFApplicationPreferences
    if (value == nil && [key isEqualToString:@"AppleLanguages"])
    {
        return;
    }

    // For KVO to work, we must synchronize on the value setter; otherwise the
    // "will" and "did" set notifications will lie and wrong values will be
    // received by observers. We additionally dispatch the notification
    // asynchronously to avoid blocking on observers of the notification itself.
    [self willChangeValueForKey:key];
    dispatch_sync(synchronizeQueue, ^{
        CFPreferencesSetAppValue((CFStringRef)key, (CFTypeRef)value, APP_NAME);
        dispatch_async(notificationQueue, ^{
            [[NSNotificationCenter defaultCenter] postNotificationName:NSUserDefaultsDidChangeNotification object:self userInfo:nil];
        });
    });
    [self didChangeValueForKey:key];
}
#else
- (void)setObject:(id)value forKey:(NSString *)key
{
    if (key == nil)
        return;

    if (value != NULL && !NSIsPlistType(value))
    {
        NSLog(@"%@ is not a valid type to set in NSUserDefaults", value);
        return;
    }

    if (value == nil && [key isEqualToString:@"AppleLanguages"])
    {
        return;
    }

    // without queues the change notification is posted before the call returns
    [self willChangeValueForKey:key];
    CFPreferencesSetAppValue((CFStringRef)key, (CFTypeRef)value, APP_NAME);
    [[NSNotificationCenter defaultCenter] postNotificationName:NSUserDefaultsDidChangeNotification object:self userInfo:nil];
    [self didChangeValueForKey:key];
}
#endif /* __BLOCKS__ */

- (void)registerDefaults:(NSDictionary *)dictionary
{
    [self _addValues: dictionary toVolatileDomain: NSRegistrationDomain replacing: NO];
}

- (void)removeObjectForKey:(NSString *)key
{
    [self setObject:nil forKey:key];
}

- (NSString *)stringForKey:(NSString *)key
{
    id value = [self objectForKey:key];
    if ([value isNSString__])
    {
        return value;
    }
    else if ([value isNSNumber__])
    {
        return [value stringValue];
    }
    return nil;
}

- (NSArray *)arrayForKey:(NSString *)key
{
    id value = [self objectForKey:key];
    if ([value isNSArray__])
    {
        return value;
    }
    return nil;
}

- (NSDictionary *)dictionaryForKey:(NSString *)key
{
    id value = [self objectForKey:key];
    if ([value isNSDictionary__])
    {
        return value;
    }
    return nil;
}

- (NSData *)dataForKey:(NSString *)key
{
    id value = [self objectForKey:key];
    if ([value isNSData__])
    {
        return value;
    }
    return nil;
}

- (NSArray *)stringArrayForKey:(NSString *)key
{
    NSArray *value = [self objectForKey:key];
    if (![value isNSArray__])
        return nil;

    NSUInteger count = [value count];
    if (count == 0)
        return [NSArray array];
    if (count > SIZE_MAX / sizeof(id))
    {
        [NSException raise:NSMallocException format:@"Could not allocate buffer"];
        return nil;
    }

    id stackObjects[STACK_BUFFER_SIZE];
    id stackResult[STACK_BUFFER_SIZE];
    id * volatile objects = (count <= STACK_BUFFER_SIZE) ? stackObjects : malloc(count * sizeof(id));
    id * volatile result = (count <= STACK_BUFFER_SIZE) ? stackResult : (objects != NULL ? malloc(count * sizeof(id)) : NULL);

    NSArray * volatile found = nil;
    @try
    {
        if (objects == NULL || result == NULL)
            [NSException raise:NSMallocException format:@"Could not allocate buffer"];
        [value getObjects:objects range:NSMakeRange(0, count)];
        NSUInteger resultCount = 0;
        for (NSUInteger idx = 0; idx < count; idx++)
        {
            if ([objects[idx] isNSString__])
                result[resultCount++] = objects[idx];
        }
        found = [[NSArray alloc] initWithObjects:result count:resultCount];
    }
    @finally
    {
        if (objects != stackObjects)
            free(objects);
        if (result != stackResult)
            free(result);
    }
    return [found autorelease];
}

- (NSInteger)integerForKey:(NSString *)key
{
    id value = [self objectForKey:key];
    if ([value isNSString__] || [value isNSNumber__])
    {
        return [value integerValue];
    }
    return 0;
}

- (float)floatForKey:(NSString *)key
{
    id value = [self objectForKey:key];
    if ([value isNSString__] || [value isNSNumber__])
    {
        return [value floatValue];
    }
    return 0.0f;
}

- (double)doubleForKey:(NSString *)key
{
    id value = [self objectForKey:key];
    if ([value isNSString__] || [value isNSNumber__])
    {
        return [value doubleValue];
    }
    return 0.0f;
}

- (BOOL)boolForKey:(NSString *)key
{
    id value = [self objectForKey:key];
    if ([value isNSString__] || [value isNSNumber__])
    {
        return [value boolValue]; // this is not exactly correct, but should work ok
    }
    return 0.0f;
}

- (NSURL *)URLForKey:(NSString *)key
{
    id value = [self objectForKey:key];
    if ([value isNSString__])
    {
        return [NSURL fileURLWithPath:[value stringByExpandingTildeInPath]];
    }
    else if ([value isNSData__])
    {
        value = [NSKeyedUnarchiver unarchiveObjectWithData:value];
        if ([value isKindOfClass:[NSURL class]])
        {
            return value;
        }
    }
    return nil;
}

- (void)setInteger:(NSInteger)value forKey:(NSString *)key
{
    [self setObject:[NSNumber numberWithInteger:value] forKey:key];
}

- (void)setFloat:(float)value forKey:(NSString *)key
{
    [self setObject:[NSNumber numberWithFloat:value] forKey:key];
}

- (void)setDouble:(double)value forKey:(NSString *)key
{
    [self setObject:[NSNumber numberWithDouble:value] forKey:key];
}

- (void)setBool:(BOOL)value forKey:(NSString *)key
{
    [self setObject:[NSNumber numberWithBool:value] forKey:key];
}

- (void)setURL:(NSURL *)URL forKey:(NSString *)key
{
    if (key == nil)
        return;

    if ([URL isFileURL] || [URL isFileReferenceURL])
    {
        [self setObject:[[URL absoluteURL] path] forKey:key];
    }
    else
    {
        [self setObject:[NSKeyedArchiver archivedDataWithRootObject:URL] forKey:key];
    }
}

#if __BLOCKS__
- (BOOL)synchronize
{
    __block BOOL synced = NO;
    dispatch_sync(synchronizeQueue, ^{
        synced = CFPreferencesAppSynchronize(APP_NAME);
    });
    return synced;
}
#else
- (BOOL)synchronize
{
    return CFPreferencesAppSynchronize(APP_NAME);
}
#endif /* __BLOCKS__ */

#if __BLOCKS__
- (NSDictionary *)dictionaryRepresentation
{
    __block NSDictionary *cfPrefs = nil;

    dispatch_sync(synchronizeQueue, ^{
        cfPrefs = (NSDictionary *) CFPreferencesCopyMultiple(
            /* fetch all keys */ nil,
            APP_NAME,
            kCFPreferencesCurrentUser,
            kCFPreferencesAnyHost
        );
    });

    NSMutableDictionary *res = (cfPrefs != nil)
        ? [[cfPrefs autorelease] mutableCopy]
        : [[NSMutableDictionary alloc] init];

    NSDictionary *domain = [self volatileDomainForName: NSArgumentDomain];
    for (NSString *key in domain) {
        if ([res objectForKey:key] == nil) {
            [res setObject:[domain objectForKey:key] forKeyedSubscript:key];
        }
    }

    domain = [self volatileDomainForName: NSRegistrationDomain];
    for (NSString *key in domain) {
        if ([res objectForKey:key] == nil) {
            [res setObject:[domain objectForKey:key] forKeyedSubscript:key];
        }
    }

    return [res autorelease];
}
#else
- (NSDictionary *)dictionaryRepresentation
{
    NSDictionary *cfPrefs = (NSDictionary *) CFPreferencesCopyMultiple(
        /* fetch all keys */ nil,
        APP_NAME,
        kCFPreferencesCurrentUser,
        kCFPreferencesAnyHost
    );

    NSMutableDictionary *res = (cfPrefs != nil)
        ? [[cfPrefs autorelease] mutableCopy]
        : [[NSMutableDictionary alloc] init];

    NSDictionary *domain = [self volatileDomainForName: NSArgumentDomain];
    for (NSString *key in domain) {
        if ([res objectForKey: key] == nil) {
            [res setObject: [domain objectForKey: key] forKey: key];
        }
    }

    domain = [self volatileDomainForName: NSRegistrationDomain];
    for (NSString *key in domain) {
        if ([res objectForKey: key] == nil) {
            [res setObject: [domain objectForKey: key] forKey: key];
        }
    }

    return [res autorelease];
}
#endif /* __BLOCKS__ */

- (NSArray *) volatileDomainNames {
    NSArray *res = nil;

    @synchronized (_volatileDomains) {
        res = [[_volatileDomains allKeys] copy];
    }

    return [res autorelease];
}

- (NSDictionary *) volatileDomainForName: (NSString *) domainName {
    NSDictionary<NSString *, id> *res = nil;

    @synchronized (_volatileDomains) {
        res = [[_volatileDomains objectForKey:domainName] copy];
    }

    return res != nil ? [res autorelease] : [NSDictionary dictionary];
}

- (void) _addValues: (NSDictionary *) values toVolatileDomain: (NSString *) domainName replacing: (BOOL) replacing {
    for (NSString *key in values) {
        id value = [values objectForKey: key];
        if (!NSIsPlistType(value)) {
            [NSException raise: NSInvalidArgumentException
                        format: @"The value %@ of default %@ is not a property list", value, key];
        }
    }

    @synchronized (_volatileDomains) {
        NSDictionary *existing = replacing ? nil : [_volatileDomains objectForKey: domainName];
        NSMutableDictionary *domain = [[NSMutableDictionary alloc] initWithCapacity: [existing count] + [values count]];
        @try {
            for (NSString *key in existing)
                [domain setObject: [existing objectForKey: key] forKeyedSubscript: key];
            for (NSString *key in values)
                [domain setObject: [values objectForKey: key] forKeyedSubscript: key];
            [_volatileDomains setObject: domain forKeyedSubscript: domainName];
            // CFPreferences finds these values too. Others also register defaults there, which only a replacement drops.
            if ([domainName isEqualToString: NSArgumentDomain])
                _CFPreferencesReplaceArguments((CFDictionaryRef) domain);
            else if ([domainName isEqualToString: NSRegistrationDomain] && replacing)
                _CFPreferencesReplaceRegisteredDefaults((CFDictionaryRef) domain);
            else if ([domainName isEqualToString: NSRegistrationDomain])
                _CFXPreferencesRegisterDefaultValues((CFDictionaryRef) values);
        }
        @finally {
            [domain release];
        }
    }
    [[NSNotificationCenter defaultCenter] postNotificationName: NSUserDefaultsDidChangeNotification object: self userInfo: nil];
}

- (void) setVolatileDomain: (NSDictionary *) domain forName: (NSString *) domainName {
    [self _addValues: domain toVolatileDomain: domainName replacing: YES];
}

// The two domains that always exist stay as they are.
- (void) removeVolatileDomainForName: (NSString *) domainName {
    if ([domainName isEqualToString: NSArgumentDomain] || [domainName isEqualToString: NSRegistrationDomain])
        return;

    @synchronized (_volatileDomains) {
        [_volatileDomains removeObjectForKey: domainName];
    }
}

- (NSArray *) persistentDomainNames {
    NSArray *domains = (NSArray *) _CFPreferencesCreateDomainList(
        kCFPreferencesCurrentUser, kCFPreferencesAnyHost);
    return [domains autorelease];
}

- (NSDictionary *) persistentDomainForName: (NSString *) domainName {
    CFPreferencesDomainRef domain = _CFPreferencesStandardDomain((CFStringRef) domainName,
        kCFPreferencesCurrentUser, kCFPreferencesAnyHost);
    if (domain == NULL) {
        return nil;
    }
    NSDictionary *res = (NSDictionary *) _CFPreferencesDomainDeepCopyDictionary(domain);
    return [res autorelease];
}

static BOOL _applyPersistentDomain(NSDictionary *domain, NSString *domainName)
{
    CFArrayRef volatile existingKeys = CFPreferencesCopyKeyList((CFStringRef)domainName,
        kCFPreferencesCurrentUser, kCFPreferencesAnyHost);
    CFMutableArrayRef volatile keysToRemove = NULL;
    BOOL ok = YES;
    @try
    {
        if (existingKeys != NULL)
        {
            CFIndex n = CFArrayGetCount(existingKeys);
            for (CFIndex i = 0; i < n; i++)
            {
                id k = (id)CFArrayGetValueAtIndex(existingKeys, i);
                if ([domain objectForKey:k] == nil)
                {
                    if (keysToRemove == NULL)
                    {
                        keysToRemove = CFArrayCreateMutable(NULL, n - i, &kCFTypeArrayCallBacks);
                        if (keysToRemove == NULL)
                        {
                            ok = NO;
                            break;
                        }
                    }
                    CFArrayAppendValue(keysToRemove, k);
                }
            }
        }
        if (ok)
        {
            // Apply additions and removals in one call (CFPreferencesSetMultiple sets before removing).
            CFPreferencesSetMultiple((CFDictionaryRef)domain, keysToRemove, (CFStringRef)domainName,
                kCFPreferencesCurrentUser, kCFPreferencesAnyHost);
            CFPreferencesSynchronize((CFStringRef)domainName,
                kCFPreferencesCurrentUser, kCFPreferencesAnyHost);
        }
    }
    @finally
    {
        if (keysToRemove != NULL)
            CFRelease(keysToRemove);
        if (existingKeys != NULL)
            CFRelease(existingKeys);
    }
    return ok;
}

#if __BLOCKS__
- (void) setPersistentDomain: (NSDictionary *) domain forName: (NSString *) domainName {
    __block BOOL ok = YES;
    dispatch_sync(synchronizeQueue, ^{
        ok = _applyPersistentDomain(domain, domainName);
    });
    if (!ok) {
        [NSException raise:NSMallocException format:@"Could not allocate removed keys list"];
        return;
    }

    // Post a notification on self.
    [[NSNotificationCenter defaultCenter] postNotificationName:NSUserDefaultsDidChangeNotification object:self userInfo:nil];
}
#else
- (void) setPersistentDomain: (NSDictionary *) domain forName: (NSString *) domainName {
    if (!_applyPersistentDomain(domain, domainName)) {
        [NSException raise:NSMallocException format:@"Could not allocate removed keys list"];
        return;
    }

    // Post a notification on self.
    [[NSNotificationCenter defaultCenter] postNotificationName:NSUserDefaultsDidChangeNotification object:self userInfo:nil];
}
#endif /* __BLOCKS__ */

- (void) removePersistentDomainForName: (NSString *) domainName
{
    [self setPersistentDomain:[NSDictionary dictionary] forName:domainName];
}

- (void) addSuiteNamed: (NSString *) suiteName {
    CFPreferencesAddSuitePreferencesToApp(APP_NAME, (CFStringRef) suiteName);
}

- (void) removeSuiteNamed: (NSString *) suiteName {
    CFPreferencesRemoveSuitePreferencesFromApp(APP_NAME, (CFStringRef) suiteName);
}

- (BOOL)objectIsForcedForKey:(NSString *)key {
    return CFPreferencesAppValueIsForced((CFStringRef)key, APP_NAME);
}

- (BOOL)objectIsForcedForKey:(NSString *)key inDomain:(NSString *)domain {
    return CFPreferencesAppValueIsForced((CFStringRef)key, (CFStringRef)domain);
}

@end


@implementation NSUserDefaults(NSKeyValueCoding)

- (id)valueForKey:(NSString *)key
{
#warning TODO https://code.google.com/p/apportable/issues/detail?id=253
    return [self objectForKey:key];
}

- (void)setValue:(id)value forKey:(NSString *)key
{
    if (value == nil)
    {
        [self removeObjectForKey:key];
    }
    else
    {
        [self setObject:value forKey:key];
    }
}

@end
