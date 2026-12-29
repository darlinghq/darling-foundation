#import <Foundation/NSObject.h>
#import <Foundation/NSNotification.h>
#if !DARLING_NO_LIBDISPATCH
#import <dispatch/dispatch.h>
#endif

@class NSArray, NSData, NSDictionary, NSMutableDictionary, NSString, NSURL;

FOUNDATION_EXPORT NSString * const NSGlobalDomain;
FOUNDATION_EXPORT NSString * const NSArgumentDomain;
FOUNDATION_EXPORT NSString * const NSRegistrationDomain;
FOUNDATION_EXPORT NSNotificationName const NSUserDefaultsDidChangeNotification NS_SWIFT_NAME(UserDefaults.didChangeNotification);

// The keys of the locale dictionaries of the early releases of Mac OS X (formats, names of months and days, separators,
// currency formats). Each constant is a string equal to its own name.
FOUNDATION_EXPORT NSString * const NSTimeDateFormatString;
FOUNDATION_EXPORT NSString * const NSShortTimeDateFormatString;
FOUNDATION_EXPORT NSString * const NSTimeFormatString;
FOUNDATION_EXPORT NSString * const NSDateFormatString;
FOUNDATION_EXPORT NSString * const NSShortDateFormatString;
FOUNDATION_EXPORT NSString * const NSMonthNameArray;
FOUNDATION_EXPORT NSString * const NSShortMonthNameArray;
FOUNDATION_EXPORT NSString * const NSWeekDayNameArray;
FOUNDATION_EXPORT NSString * const NSShortWeekDayNameArray;
FOUNDATION_EXPORT NSString * const NSAMPMDesignation;
FOUNDATION_EXPORT NSString * const NSDecimalSeparator;
FOUNDATION_EXPORT NSString * const NSThousandsSeparator;
FOUNDATION_EXPORT NSString * const NSDecimalDigits;
FOUNDATION_EXPORT NSString * const NSCurrencySymbol;
FOUNDATION_EXPORT NSString * const NSEarlierTimeDesignations;
FOUNDATION_EXPORT NSString * const NSLaterTimeDesignations;
FOUNDATION_EXPORT NSString * const NSThisDayDesignations;
FOUNDATION_EXPORT NSString * const NSNextDayDesignations;
FOUNDATION_EXPORT NSString * const NSNextNextDayDesignations;
FOUNDATION_EXPORT NSString * const NSPriorDayDesignations;
FOUNDATION_EXPORT NSString * const NSDateTimeOrdering;
FOUNDATION_EXPORT NSString * const NSInternationalCurrencyString;
FOUNDATION_EXPORT NSString * const NSNegativeCurrencyFormatString;
FOUNDATION_EXPORT NSString * const NSPositiveCurrencyFormatString;
FOUNDATION_EXPORT NSString * const NSYearMonthWeekDesignations;
FOUNDATION_EXPORT NSString * const NSHourNameDesignations;

// The type resides in CF

@interface NSUserDefaults : NSObject
{
    NSString *_suiteName;
    NSMutableDictionary *_volatileDomains;

#if !DARLING_NO_LIBDISPATCH
    dispatch_source_t _synchronizeTimer;
#endif /* !DARLING_NO_LIBDISPATCH */
}

#undef PREFS_TYPE

@end

// The actual methods are defined in a category and
// implemented inside Foundation

@interface NSUserDefaults (NSUserDefaults)

@property (class, readonly, retain) NSUserDefaults * _Nonnull standardUserDefaults;
+ (void)resetStandardUserDefaults;

- (id)init;
- (id)initWithSuiteName:(NSString *)suiteName;
- (id)initWithUser:(NSString *)username;

- (id)objectForKey:(NSString *)key;
- (void)setObject:(id)value forKey:(NSString *)key;
- (void)removeObjectForKey:(NSString *)key;
- (NSString *)stringForKey:(NSString *)key;
- (NSArray *)arrayForKey:(NSString *)key;
- (NSDictionary *)dictionaryForKey:(NSString *)key;
- (NSData *)dataForKey:(NSString *)key;
- (NSArray *)stringArrayForKey:(NSString *)key;
- (NSInteger)integerForKey:(NSString *)key;
- (float)floatForKey:(NSString *)key;
- (double)doubleForKey:(NSString *)key;
- (BOOL)boolForKey:(NSString *)key;
- (NSURL *)URLForKey:(NSString *)key;
- (void)setInteger:(NSInteger)value forKey:(NSString *)key;
- (void)setFloat:(float)value forKey:(NSString *)key;
- (void)setDouble:(double)value forKey:(NSString *)key;
- (void)setBool:(BOOL)value forKey:(NSString *)key;
- (void)setURL:(NSURL *)URL forKey:(NSString *)key;
- (void)registerDefaults:(NSDictionary *)registrationDictionary;
- (void)addSuiteNamed:(NSString *)suiteName;
- (void)removeSuiteNamed:(NSString *)suiteName;
- (NSDictionary *)dictionaryRepresentation;
- (NSArray *)volatileDomainNames;
- (NSDictionary *)volatileDomainForName:(NSString *)domainName;
- (void)setVolatileDomain:(NSDictionary *)domain forName:(NSString *)domainName;
- (void)removeVolatileDomainForName:(NSString *)domainName;
- (NSArray *)persistentDomainNames;
- (NSDictionary *)persistentDomainForName:(NSString *)domainName;
- (void)setPersistentDomain:(NSDictionary *)domain forName:(NSString *)domainName;
- (void)removePersistentDomainForName:(NSString *)domainName;
- (BOOL)synchronize;
- (BOOL)objectIsForcedForKey:(NSString *)key;
- (BOOL)objectIsForcedForKey:(NSString *)key inDomain:(NSString *)domain;

@end
