//
//  NSUserDefaults.m
//  Foundation
//
//  Copyright (c) 2014 Apportable. All rights reserved.
//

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
#import "NSObjectInternal.h"
#import <pthread.h>
#include <stdlib.h>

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
    _volatileDomains = [[NSMutableDictionary alloc] init];
    _synchronizeTimer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, synchronizeQueue);

    // set interval
    dispatch_source_set_timer(_synchronizeTimer, dispatch_time(DISPATCH_TIME_NOW, SYNC_INTERVAL * NSEC_PER_SEC), SYNC_INTERVAL * NSEC_PER_SEC, 0);

    CFStringRef appName = APP_NAME;
    dispatch_source_set_event_handler(_synchronizeTimer, ^{
        CFPreferencesAppSynchronize(appName);
    });

    // now that the timer is set up, start it up
    dispatch_resume(_synchronizeTimer);

    [self setVolatileDomain: [self parseArguments] forName: NSArgumentDomain];
    return self;
}
#else
- (id) initWithSuiteName: (NSString *) name {
    _suiteName = [name copy];
    _volatileDomains = [[NSMutableDictionary alloc] init];

    // (no timer synchronises the preferences every SYNC_INTERVAL seconds without libdispatch: they are synchronised on request)
    [self setVolatileDomain: [self parseArguments] forName: NSArgumentDomain];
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
    [_volatileDomains release];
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

// one value of a volatile domain, without copying the domain as
// -volatileDomainForName: does; AppKit reads defaults on every display pass.
- (id) _volatileObjectForKey: (NSString *) key inDomain: (NSString *) domainName {
    id value;

    @synchronized (_volatileDomains) {
        value = [[[_volatileDomains objectForKey:domainName] objectForKeyedSubscript:key] retain];
    }

    return [value autorelease];
}

#if __BLOCKS__
- (id)objectForKey:(NSString *)key
{
    __block id value = nil;

    value = [self _volatileObjectForKey: key inDomain: NSArgumentDomain];
    if (value != nil) {
        return value;
    }

    dispatch_sync(synchronizeQueue, ^{
        value = [[(id)CFPreferencesCopyAppValue((CFStringRef)key, APP_NAME) retain] autorelease];
    });
    if (value != nil) {
        return value;
    }

    value = [self _volatileObjectForKey: key inDomain: NSRegistrationDomain];
    return value;
}
#else
- (id)objectForKey:(NSString *)key
{
    id value = [self _volatileObjectForKey: key inDomain: NSArgumentDomain];
    if (value != nil) {
        return value;
    }

    // there is no dispatch queue to serialise the access to the preferences: the preferences are thread safe themselves
    value = [[(id)CFPreferencesCopyAppValue((CFStringRef)key, APP_NAME) retain] autorelease];
    if (value != nil) {
        return value;
    }

    return [self _volatileObjectForKey: key inDomain: NSRegistrationDomain];
}
#endif /* __BLOCKS__ */

#if __BLOCKS__
- (void)setObject:(id)value forKey:(NSString *)key
{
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
   [self setVolatileDomain: dictionary forName: NSRegistrationDomain];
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
    if ([value isNSArray__])
    {
        NSUInteger count = [value count];
        if (count == 0)
        {
            return [NSArray array];
        }

        id *objects = malloc(count * sizeof(id));
        id *result = malloc(count * sizeof(id));
        NSUInteger resultCount = 0;
        if (objects == NULL || result == NULL)
        {
            free(objects);
            free(result);
            [NSException raise:NSMallocException format:@"Could not allocate buffer"];
            return nil;
        }

        [value getObjects:objects range:NSMakeRange(0, count)];

        for (NSUInteger idx = 0; idx < count; idx++)
        {
            if ([objects[idx] isNSString__])
            {
                result[resultCount] = objects[idx];
                resultCount++;
            }
        }
        NSArray *found = [[NSArray alloc] initWithObjects:result count:resultCount];
        free(objects);
        free(result);
        return [found autorelease];
    }
    return nil;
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

    NSMutableDictionary *res = [[cfPrefs autorelease] mutableCopy];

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

    NSMutableDictionary *res = [[cfPrefs autorelease] mutableCopy];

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

    return [res autorelease];
}

- (void) setVolatileDomain: (NSDictionary *) domain forName: (NSString *) domainName {
    if (!NSIsPlistType(domain)) {
        NSLog(@"%@ is not a valid type to set in NSUserDefaults", domain);
        return;
    }

    @synchronized (_volatileDomains) {
        NSMutableDictionary<NSString *, id> *existing = [_volatileDomains objectForKey:domainName];
        if (existing == nil) {
            existing = [[[NSMutableDictionary alloc] init] autorelease];
        }
        for (NSString *key in [domain allKeys]) {
            [existing setObject:[domain objectForKey:key] forKeyedSubscript:key];
        }
        [_volatileDomains setObject:existing forKeyedSubscript:domainName];
    }
}

- (void) removeVolatileDomainForName: (NSString *) domainName {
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

#if __BLOCKS__
- (void) setPersistentDomain: (NSDictionary *) domain forName: (NSString *) domainName {
    dispatch_sync(synchronizeQueue, ^{
        CFArrayRef existingKeys = CFPreferencesCopyKeyList((CFStringRef) domainName,
            kCFPreferencesCurrentUser, kCFPreferencesAnyHost);
        if (existingKeys != NULL) {
            CFPreferencesSetMultiple(NULL, existingKeys, (CFStringRef) domainName,
                kCFPreferencesCurrentUser, kCFPreferencesAnyHost);
        }
        CFPreferencesSetMultiple((CFDictionaryRef) domain, NULL, (CFStringRef) domainName,
            kCFPreferencesCurrentUser, kCFPreferencesAnyHost);
        if (existingKeys != NULL) {
            CFRelease(existingKeys);
        }
        CFPreferencesSynchronize((CFStringRef) domainName,
            kCFPreferencesCurrentUser, kCFPreferencesAnyHost);
    });

    // Post a notification on self.
    [[NSNotificationCenter defaultCenter] postNotificationName:NSUserDefaultsDidChangeNotification object:self userInfo:nil];
}
#else
- (void) setPersistentDomain: (NSDictionary *) domain forName: (NSString *) domainName {
    CFArrayRef existingKeys = CFPreferencesCopyKeyList((CFStringRef) domainName,
        kCFPreferencesCurrentUser, kCFPreferencesAnyHost);
    if (existingKeys != NULL) {
        CFPreferencesSetMultiple(NULL, existingKeys, (CFStringRef) domainName,
            kCFPreferencesCurrentUser, kCFPreferencesAnyHost);
    }
    CFPreferencesSetMultiple((CFDictionaryRef) domain, NULL, (CFStringRef) domainName,
        kCFPreferencesCurrentUser, kCFPreferencesAnyHost);
    if (existingKeys != NULL) {
        CFRelease(existingKeys);
    }
    CFPreferencesSynchronize((CFStringRef) domainName,
        kCFPreferencesCurrentUser, kCFPreferencesAnyHost);

    // Post a notification on self.
    [[NSNotificationCenter defaultCenter] postNotificationName:NSUserDefaultsDidChangeNotification object:self userInfo:nil];
}
#endif /* __BLOCKS__ */

- (void) removePersistentDomainForName: (NSString *) domainName
{
    [self setPersistentDomain:[NSDictionary dictionary] forName:domainName];
}

- (void) addSuiteNamed: (NSString *) suiteName {
    CFPreferencesAddSuitePreferencesToApp(kCFPreferencesCurrentApplication, (CFStringRef) suiteName);
}

- (void) removeSuiteNamed: (NSString *) suiteName {
    CFPreferencesRemoveSuitePreferencesFromApp(kCFPreferencesCurrentApplication, (CFStringRef) suiteName);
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
