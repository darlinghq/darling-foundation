#import <Foundation/NSObject.h>
#include <MacTypes.h>

@class NSArray, NSBundle, NSDictionary, NSString, NSScriptClassDescription, NSScriptCommandDescription;

@interface NSScriptSuiteRegistry : NSObject
{
    struct _NSScriptSuiteRegistryState *_state;
}

+ (void)setSharedScriptSuiteRegistry:(NSScriptSuiteRegistry *)registry;
+ (NSScriptSuiteRegistry *)sharedScriptSuiteRegistry;

- (void)loadSuitesFromBundle:(NSBundle *)bundle;
- (void)loadSuiteWithDictionary:(NSDictionary *)suiteDeclaration fromBundle:(NSBundle *)bundle;
- (void)registerClassDescription:(NSScriptClassDescription *)classDescription;
- (NSDictionary *)classDescriptionsInSuite:(NSString *)suiteName;
- (NSScriptClassDescription *)classDescriptionWithAppleEventCode:(FourCharCode)appleEventCode;
- (FourCharCode)appleEventCodeForSuite:(NSString *)suiteName;
- (NSBundle *)bundleForSuite:(NSString *)suiteName;
- (NSString *)suiteForAppleEventCode:(FourCharCode)appleEventCode;
- (void)registerCommandDescription:(NSScriptCommandDescription *)commandDescription;
- (NSDictionary *)commandDescriptionsInSuite:(NSString *)suiteName;
- (NSScriptCommandDescription *)commandDescriptionWithAppleEventClass:(FourCharCode)appleEventClassCode
                                                    andAppleEventCode:(FourCharCode)appleEventIDCode;

@property (copy, readonly) NSArray *suiteNames;

@end
