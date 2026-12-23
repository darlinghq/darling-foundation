// Copyright (C) 2026 Lubos Dolezel
//
// The URL loading constants are declared by Foundation and defined by CFNetwork. A program linked against
// Foundation alone must bind them on every architecture, i386 included; it does not link otherwise.
//
// Build: clang -arch i386 -arch x86_64 -framework Foundation url-loading-constants-reexport.m
#import <Foundation/Foundation.h>

#define CHECK(name, value) \
	do { \
		if (![name isKindOfClass:[NSString class]] || (value && ![name isEqualToString:value])) { \
			printf("FAIL " #name "\n"); \
			failures++; \
		} \
	} while (0)

int main(void)
{
	@autoreleasepool {
		int failures = 0;

		CHECK(NSURLAuthenticationMethodDefault, @"NSURLAuthenticationMethodDefault");
		CHECK(NSURLAuthenticationMethodHTTPBasic, @"NSURLAuthenticationMethodHTTPBasic");
		CHECK(NSURLAuthenticationMethodHTTPDigest, @"NSURLAuthenticationMethodHTTPDigest");
		CHECK(NSURLAuthenticationMethodHTMLForm, @"NSURLAuthenticationMethodHTMLForm");
		CHECK(NSURLAuthenticationMethodNegotiate, @"NSURLAuthenticationMethodNegotiate");
		CHECK(NSURLAuthenticationMethodNTLM, @"NSURLAuthenticationMethodNTLM");
		CHECK(NSURLAuthenticationMethodOAuth, nil);
		CHECK(NSURLAuthenticationMethodClientCertificate, @"NSURLAuthenticationMethodClientCertificate");
		CHECK(NSURLAuthenticationMethodServerTrust, @"NSURLAuthenticationMethodServerTrust");

		CHECK(NSURLProtectionSpaceHTTP, @"http");
		CHECK(NSURLProtectionSpaceHTTPS, @"https");
		CHECK(NSURLProtectionSpaceFTP, @"ftp");
		CHECK(NSURLProtectionSpaceHTTPProxy, nil);
		CHECK(NSURLProtectionSpaceHTTPSProxy, nil);
		CHECK(NSURLProtectionSpaceFTPProxy, nil);
		CHECK(NSURLProtectionSpaceSOCKSProxy, nil);
		CHECK(NSURLCredentialStorageChangedNotification, nil);

		CHECK(NSHTTPCookieComment, nil);
		CHECK(NSHTTPCookieCommentURL, nil);
		CHECK(NSHTTPCookieDiscard, nil);
		CHECK(NSHTTPCookieDomain, nil);
		CHECK(NSHTTPCookieExpires, nil);
		CHECK(NSHTTPCookieMaximumAge, nil);
		CHECK(NSHTTPCookieName, nil);
		CHECK(NSHTTPCookieOriginURL, nil);
		CHECK(NSHTTPCookiePath, nil);
		CHECK(NSHTTPCookiePort, nil);
		CHECK(NSHTTPCookieSecure, nil);
		CHECK(NSHTTPCookieValue, nil);
		CHECK(NSHTTPCookieVersion, nil);
		CHECK(NSHTTPCookieManagerAcceptPolicyChangedNotification, nil);
		CHECK(NSHTTPCookieManagerCookiesChangedNotification, nil);

		if (!(NSURLSessionTaskPriorityLow < NSURLSessionTaskPriorityDefault
				&& NSURLSessionTaskPriorityDefault < NSURLSessionTaskPriorityHigh)) {
			printf("FAIL task priorities\n");
			failures++;
		}

		printf(failures ? "FAILED %d checks\n" : "PASS url-loading-constants-reexport\n", failures);
		return failures != 0;
	}
}
