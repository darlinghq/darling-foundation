#import <Foundation/NSObject.h>
#import <Foundation/NSDate.h>

@class NSData, NSDictionary, NSInputStream, NSString, NSURL;

typedef NS_ENUM(NSUInteger, NSURLRequestCachePolicy) {
    NSURLRequestUseProtocolCachePolicy                = 0,
    NSURLRequestReloadIgnoringLocalCacheData          = 1,
    NSURLRequestReloadIgnoringLocalAndRemoteCacheData = 4,
    NSURLRequestReloadIgnoringCacheData               = NSURLRequestReloadIgnoringLocalCacheData,
    NSURLRequestReturnCacheDataElseLoad               = 2,
    NSURLRequestReturnCacheDataDontLoad               = 3,
    NSURLRequestReloadRevalidatingCacheData           = 5,
};

typedef NS_ENUM(NSUInteger, NSURLRequestNetworkServiceType) {
    NSURLNetworkServiceTypeDefault    = 0,
    NSURLNetworkServiceTypeVoIP       = 1,
    NSURLNetworkServiceTypeVideo      = 2,
    NSURLNetworkServiceTypeBackground = 3,
    NSURLNetworkServiceTypeVoice      = 4
};

// Apple's NSURLRequestAttribution (macOS 12, iOS 15). It says whether the
// request comes from the user or from an app; only Foundation stores it.
typedef NS_ENUM(NSUInteger, NSURLRequestAttribution) {
    NSURLRequestAttributionDeveloper = 0,
    NSURLRequestAttributionUser      = 1
};

@class NSURLRequestInternal;

@interface NSURLRequest : NSObject <NSSecureCoding, NSCopying, NSMutableCopying>
{
    NSURLRequestInternal *_internal;
}

+ (id)requestWithURL:(NSURL *)URL;
+ (id)requestWithURL:(NSURL *)URL cachePolicy:(NSURLRequestCachePolicy)cachePolicy timeoutInterval:(NSTimeInterval)timeoutInterval;
- (id)initWithURL:(NSURL *)URL;
- (id)initWithURL:(NSURL *)URL cachePolicy:(NSURLRequestCachePolicy)cachePolicy timeoutInterval:(NSTimeInterval)timeoutInterval;
@property (readonly, copy) NSURL *URL;
@property (readonly) NSURLRequestCachePolicy cachePolicy;
@property (readonly) NSTimeInterval timeoutInterval;
@property (readonly, copy) NSURL *mainDocumentURL;
@property (readonly) NSURLRequestNetworkServiceType networkServiceType;
@property (readonly) BOOL allowsCellularAccess;
@property (readonly) BOOL allowsExpensiveNetworkAccess;
@property (readonly) BOOL allowsConstrainedNetworkAccess;
// These three are only stored: Darling's loading does not act on them, so DNS
// answers are not persisted, HTTP/3 is not attempted and cookies are not partitioned.
@property (readonly) BOOL allowsPersistentDNS;
@property (readonly) BOOL assumesHTTP3Capable;
@property (readonly, copy) NSString *cookiePartitionIdentifier;
@property (readonly) NSURLRequestAttribution attribution;

@end

@interface NSMutableURLRequest : NSURLRequest

- (void)setURL:(NSURL *)URL;
- (void)setCachePolicy:(NSURLRequestCachePolicy)policy;
- (void)setTimeoutInterval:(NSTimeInterval)seconds;
- (void)setMainDocumentURL:(NSURL *)URL;
- (void)setNetworkServiceType:(NSURLRequestNetworkServiceType)networkServiceType;
@property BOOL allowsCellularAccess;
@property BOOL allowsExpensiveNetworkAccess;
@property BOOL allowsConstrainedNetworkAccess;
@property BOOL allowsPersistentDNS;
@property BOOL assumesHTTP3Capable;
@property (copy) NSString *cookiePartitionIdentifier;
@property NSURLRequestAttribution attribution;

@end

@interface NSURLRequest (NSHTTPURLRequest)

@property (readonly, copy) NSString *HTTPMethod;
@property (readonly, copy) NSDictionary *allHTTPHeaderFields;
- (NSString *)valueForHTTPHeaderField:(NSString *)field;
@property (readonly, copy) NSData *HTTPBody;
@property (readonly) NSInputStream *HTTPBodyStream;
@property (readonly) BOOL HTTPShouldHandleCookies;
@property (readonly) BOOL HTTPShouldUsePipelining;

@end

@interface NSMutableURLRequest (NSMutableHTTPURLRequest)

- (void)setHTTPMethod:(NSString *)method;
- (void)setAllHTTPHeaderFields:(NSDictionary *)headerFields;
- (void)setValue:(NSString *)value forHTTPHeaderField:(NSString *)field;
- (void)addValue:(NSString *)value forHTTPHeaderField:(NSString *)field;
- (void)setHTTPBody:(NSData *)data;
- (void)setHTTPBodyStream:(NSInputStream *)inputStream;
- (void)setHTTPShouldHandleCookies:(BOOL)should;
- (void)setHTTPShouldUsePipelining:(BOOL)shouldUsePipelining;

@end
