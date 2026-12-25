#import <Foundation/NSObject.h>
#import <Foundation/NSLegacyIvarLayout.h>

@class NSURLAuthenticationChallenge, NSURLCredential, NSURLProtectionSpace, NSURLResponse, NSError;

@protocol NSURLAuthenticationChallengeSender <NSObject>
@required

- (void)useCredential:(NSURLCredential *)credential forAuthenticationChallenge:(NSURLAuthenticationChallenge *)challenge;
- (void)continueWithoutCredentialForAuthenticationChallenge:(NSURLAuthenticationChallenge *)challenge;
- (void)cancelAuthenticationChallenge:(NSURLAuthenticationChallenge *)challenge;

@optional

- (void)performDefaultHandlingForAuthenticationChallenge:(NSURLAuthenticationChallenge *)challenge;
- (void)rejectProtectionSpaceAndContinueWithChallenge:(NSURLAuthenticationChallenge *)challenge;

@end

@interface NSURLAuthenticationChallenge : NSObject <NSCoding>
{
    NS_EXTRA_IVARS_BEGIN(NSURLAuthenticationChallenge)
    NSURLProtectionSpace *_protectionSpace;
    NSURLCredential *_proposedCredential;
    NSInteger _previousFailureCount;
    NSURLResponse *_failureResponse;
    NSError *_error;
    id<NSURLAuthenticationChallengeSender> _sender;
    NS_EXTRA_IVARS_END(NSURLAuthenticationChallenge)
}

- (id)initWithProtectionSpace:(NSURLProtectionSpace *)space proposedCredential:(NSURLCredential *)credential previousFailureCount:(NSInteger)previousFailureCount failureResponse:(NSURLResponse *)response error:(NSError *)error sender:(id<NSURLAuthenticationChallengeSender>)sender;
- (id)initWithAuthenticationChallenge:(NSURLAuthenticationChallenge *)challenge sender:(id<NSURLAuthenticationChallengeSender>)sender;
- (NSURLProtectionSpace *)protectionSpace;
- (NSURLCredential *)proposedCredential;
- (NSInteger)previousFailureCount;
- (NSURLResponse *)failureResponse;
- (NSError *)error;
- (id<NSURLAuthenticationChallengeSender>)sender;

@end
