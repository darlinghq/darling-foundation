#import <Foundation/NSObject.h>
#include <MacTypes.h>

@class NSArray, NSDictionary, NSString, NSScriptClassDescription;

@interface NSScriptSuiteRegistry : NSObject
{
    struct _NSScriptSuiteRegistryState *_state;
}

+ (void)setSharedScriptSuiteRegistry:(NSScriptSuiteRegistry *)registry;
+ (NSScriptSuiteRegistry *)sharedScriptSuiteRegistry;

- (void)registerClassDescription:(NSScriptClassDescription *)classDescription;
- (NSDictionary *)classDescriptionsInSuite:(NSString *)suiteName;
- (NSScriptClassDescription *)classDescriptionWithAppleEventCode:(FourCharCode)appleEventCode;

@property (copy, readonly) NSArray *suiteNames;

@end
