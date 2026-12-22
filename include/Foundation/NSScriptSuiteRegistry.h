#import <Foundation/NSObject.h>
#include <MacTypes.h>

@class NSArray, NSBundle, NSDictionary, NSString, NSScriptClassDescription;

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

@property (copy, readonly) NSArray *suiteNames;

@end
