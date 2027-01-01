// NSNetService and NSNetServiceBrowser report every result to their delegate. Without an mDNS daemon
// that is the documented failure; with one, a service of our own is published, found, resolved and stopped, and a
// second one of the same name is renamed. TXT records are parsed as RFC 6763 says.
// Build: clang netservices-callbacks.m -framework Foundation
// CFLAGS: -framework Foundation -fobjc-arc
#import <Foundation/Foundation.h>
#include <netinet/in.h>
#include <stdio.h>
#include <unistd.h>

static int failures;

static void expect(BOOL ok, const char *what) {
    if (!ok) {
        printf("FAIL %s\n", what);
        failures++;
    }
}

@interface Recorder : NSObject <NSNetServiceDelegate, NSNetServiceBrowserDelegate>
{
    BOOL _published;
    BOOL _resolved;
    BOOL _searchStopped;
    int _stops;
    BOOL _stopInside;
    BOOL _releaseInside;
    NSNumber *_publishError;
    NSNumber *_resolveError;
    NSNumber *_searchError;
    NSString *_wanted;
    NSNetService *_found;
    NSNetService *_removed;
    NSNetService *_held;
    NSNetServiceBrowser *_heldBrowser;
    NSMutableString *_log;
}
@property BOOL published, resolved, searchStopped;
@property int stops;
@property BOOL stopInside, releaseInside;
@property(strong) NSNumber *publishError, *resolveError, *searchError;
@property(copy) NSString *wanted;
@property(strong) NSNetService *found, *removed, *held;
@property(strong) NSNetServiceBrowser *heldBrowser;
@property(strong) NSMutableString *log; // the order of the messages, a letter each
@end

@implementation Recorder
@synthesize published = _published, resolved = _resolved, searchStopped = _searchStopped, stops = _stops, stopInside = _stopInside, releaseInside = _releaseInside, publishError = _publishError, resolveError = _resolveError, searchError = _searchError, wanted = _wanted, found = _found, removed = _removed, held = _held, heldBrowser = _heldBrowser, log = _log;   // i386 has no automatic synthesis
- (void)note:(NSString *)letter { if (![self.log hasSuffix:letter]) [self.log appendString:letter]; }
// What a delegate may do from any message about a service
- (void)endingOf:(NSNetService *)sender {
    if (self.stopInside) [sender stop];
    if (self.releaseInside) self.held = nil;
}
- (void)netServiceWillPublish:(NSNetService *)sender { [self note:@"w"]; }
- (void)netServiceDidPublish:(NSNetService *)sender { [self note:@"p"]; self.published = [NSThread isMainThread]; }
- (void)netService:(NSNetService *)sender didNotPublish:(NSDictionary *)errorDict {
    expect([errorDict[NSNetServicesErrorDomain] integerValue] != 0, "publish: no error domain");
    self.publishError = errorDict[NSNetServicesErrorCode];
    [self endingOf:sender];
}
- (void)netServiceWillResolve:(NSNetService *)sender { [self note:@"v"]; }
- (void)netServiceDidResolveAddress:(NSNetService *)sender {
    [self note:@"r"];
    self.resolved = [NSThread isMainThread];
    [self endingOf:sender];
}
- (void)netService:(NSNetService *)sender didNotResolve:(NSDictionary *)errorDict {
    self.resolveError = errorDict[NSNetServicesErrorCode];
    [self endingOf:sender];
}
- (void)netServiceDidStop:(NSNetService *)sender {
    self.stops++;
    if (self.stops < 3) [self endingOf:sender];
}
- (void)netServiceBrowserWillSearch:(NSNetServiceBrowser *)browser { [self note:@"s"]; }
- (void)netServiceBrowser:(NSNetServiceBrowser *)browser didNotSearch:(NSDictionary *)errorDict {
    self.searchError = errorDict[NSNetServicesErrorCode];
}
- (void)netServiceBrowserDidStopSearch:(NSNetServiceBrowser *)browser { self.searchStopped = YES; }
- (void)netServiceBrowser:(NSNetServiceBrowser *)browser didFindService:(NSNetService *)service moreComing:(BOOL)more {
    [self note:@"f"];
    if ([service.name isEqualToString:self.wanted]) {
        self.found = service;
        if (browser == self.heldBrowser) self.heldBrowser = nil;
    }
}
- (void)netServiceBrowser:(NSNetServiceBrowser *)browser didRemoveService:(NSNetService *)service moreComing:(BOOL)more {
    if ([service.name isEqualToString:self.wanted]) self.removed = service;
}
@end

static BOOL waitFor(BOOL (^done)(void)) {
    NSDate *end = [NSDate dateWithTimeIntervalSinceNow:10];
    while (!done() && [end timeIntervalSinceNow] > 0) {
        [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
    }
    return done();
}

static NSString *const type = @"_darlingtest._tcp.";

static NSData *bytes(const char *string, size_t length) { return [NSData dataWithBytes:string length:length]; }

static void checkTXTRecords(void) {
    // A boolean key, an empty value, "=" in a value, a key repeated in another case, a missing key, an empty string
    const char record[] = "\004flag\006empty=\005v=a=b\003V=c\002=x\000";
    NSDictionary *d = [NSNetService dictionaryFromTXTRecordData:bytes(record, sizeof(record) - 1)];
    expect(d.count == 3 && d[@"flag"] == [NSNull null] && [d[@"empty"] length] == 0, "txt: keys");
    expect([d[@"v"] isEqual:bytes("a=b", 3)] && d[@"V"] == nil, "txt: first occurrence");
    expect([[NSNetService dictionaryFromTXTRecordData:bytes("\005ab", 3)] isEqual:@{}], "txt: truncated record");
    NSData *made = [NSNetService dataFromTXTRecordDictionary:@{@"k" : bytes("\0\xff", 2)}];
    expect([made isEqual:bytes("\004k=\0\xff", 5)], "txt: encoding");
    expect([NSNetService dataFromTXTRecordDictionary:@{}] == nil, "txt: empty record");
    expect([NSNetService dataFromTXTRecordDictionary:@{@"a=b" : @"c"}] == nil, "txt: bad key");
    NSString *longValue = [@"" stringByPaddingToLength:254 withString:@"a" startingAtIndex:0];
    expect([NSNetService dataFromTXTRecordDictionary:@{@"k" : longValue}] == nil, "txt: too long");
}

static NSNetService *serviceNamed(Recorder *r, NSString *name, int port) {
    NSNetService *service = [[NSNetService alloc] initWithDomain:@"local." type:type name:name port:port];
    service.delegate = r;
    return service;
}

// Without a daemon every request fails, once, with the documented message
static void checkWithoutDaemon(Recorder *r) {
    expect(r.searchError.integerValue == NSNetServicesUnknownError, "search: wrong code");
    NSNetService *service = serviceNamed(r, r.wanted, 9);
    r.publishError = nil;
    r.stopInside = YES;
    [service publish];
    expect(waitFor(^{ return (BOOL)(r.publishError != nil); }), "publish: no answer");
    expect(r.publishError.integerValue == NSNetServicesUnknownError, "publish: wrong code");
    [service resolveWithTimeout:2];
    expect(waitFor(^{ return (BOOL)(r.resolveError != nil); }), "resolve: no answer");
    expect(r.resolveError.integerValue == NSNetServicesUnknownError, "resolve: wrong code");
    expect(r.stops == 0, "stop inside a failure message: told of an end");
    expect(r.log.length == 0, "a success or will message without a daemon");
    printf("SKIP publish, find and resolve: no mDNS daemon answers\n");
}

static void checkWithDaemon(Recorder *r, NSNetServiceBrowser *browser) {
    NSNetService *service = serviceNamed(r, r.wanted, 9);
    NSData *txt = [NSNetService dataFromTXTRecordDictionary:@{@"key" : bytes("value", 5)}];
    expect([service setTXTRecordData:txt], "publish: TXT record refused");
    [r.log setString:@""];
    [service publish];
    expect(waitFor(^{ return r.published; }), "publish: no netServiceDidPublish:");
    expect([r.log rangeOfString:@"w"].location < [r.log rangeOfString:@"p"].location, "publish: order");
    expect(waitFor(^{ return (BOOL)(r.found != nil); }), "browse: service not found");
    NSNetService *found = r.found;
    found.delegate = r;
    expect(found.addresses != nil && found.addresses.count == 0, "addresses before resolving");
    [r.log setString:@""];
    [found resolveWithTimeout:5];
    expect(waitFor(^{ return r.resolved; }), "resolve: no netServiceDidResolveAddress:");
    expect([r.log hasPrefix:@"vr"], "resolve: order");
    expect(found.addresses.count > 0 && found.port == 9 && found.hostName.length > 0, "resolve: no data");
    for (NSData *address in found.addresses) {
        expect(((const struct sockaddr_in *)address.bytes)->sin_port == htons(9), "resolve: port in address");
    }
    expect([found.TXTRecordData isEqual:txt], "resolve: TXT record differs");
    [found stop];

    // The end of the time: a stop after addresses, a failure without any
    NSNetService *timed = serviceNamed(r, r.wanted, -1);
    r.stops = 0;
    [timed resolveWithTimeout:2];
    expect(waitFor(^{ return (BOOL)(r.stops > 0); }) && r.stops == 1, "timeout: one netServiceDidStop:");
    r.stopInside = YES;
    NSNetService *absent = serviceNamed(r, @"darling-test-absent", -1);
    r.stops = 0;
    r.resolveError = nil;
    [absent resolveWithTimeout:1];
    expect(waitFor(^{ return (BOOL)(r.resolveError != nil); }), "timeout: no netService:didNotResolve:");
    expect(r.resolveError.integerValue == NSNetServicesTimeoutError && r.stops == 0, "timeout: wrong end");

    // Stop and release from inside a callback, of the service and of a browser
    r.releaseInside = YES;
    r.stops = 0;
    __weak NSNetService *gone = nil;
    @autoreleasepool {
        r.held = serviceNamed(r, r.wanted, -1);
        gone = r.held;
        r.resolved = NO;
        [r.held resolveWithTimeout:5];
        expect(waitFor(^{ return r.resolved; }) && r.held == nil && r.stops == 1, "stop and release in a callback");
    }
    expect(gone == nil, "service released in a callback: not deallocated");
    r.stopInside = r.releaseInside = NO;
    __weak NSNetServiceBrowser *goneBrowser = nil;
    @autoreleasepool {
        r.heldBrowser = [NSNetServiceBrowser new];
        goneBrowser = r.heldBrowser;
        r.heldBrowser.delegate = r;
        [r.heldBrowser searchForServicesOfType:type inDomain:@"local."];
        expect(waitFor(^{ return (BOOL)(r.heldBrowser == nil); }), "browser released in a callback");
    }
    expect(goneBrowser == nil, "browser released in a callback: not deallocated");

    // A release without stop, while a resolve runs: nothing more is heard
    r.resolved = NO;
    @autoreleasepool {
        gone = r.held = serviceNamed(r, r.wanted, -1);
        [r.held resolveWithTimeout:1];
        r.held = nil;
    }
    expect(gone == nil, "service released while resolving: not deallocated");
    r.stops = 0;
    [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:2]];
    expect(!r.resolved && r.stops == 0, "a released service still speaks");

    NSNetService *twin = serviceNamed(r, r.wanted, 10);
    NSSet *set = [NSSet setWithObject:twin];
    r.published = NO;
    [twin publish];
    expect(waitFor(^{ return r.published; }), "clash: second service not published");
    expect(![twin.name isEqualToString:r.wanted], "clash: second service not renamed");
    expect([set containsObject:twin], "clash: renamed service lost in a set");
    [twin stop];
    r.stops = 0;
    [service stop];
    expect(r.stops == 1, "publish: no netServiceDidStop:");
    expect(waitFor(^{ return (BOOL)(r.removed != nil); }), "browse: removal not reported");
    expect([r.removed isEqual:found], "browse: removed service differs from the found one");
    [browser stop];
    expect(waitFor(^{ return r.searchStopped; }), "browse: no netServiceBrowserDidStopSearch:");
}

int main(void) {
    @autoreleasepool {
        checkTXTRecords();
        Recorder *r = [Recorder new];
        r.log = [NSMutableString string];
        r.wanted = [NSString stringWithFormat:@"darling-test-%d", getpid()];

        // Listening for connections is not implemented, so this fails with or without a daemon
        NSNetService *listening = serviceNamed(r, r.wanted, 9);
        [listening publishWithOptions:(NSNetServiceOptions)2];
        expect(waitFor(^{ return (BOOL)(r.publishError != nil); }), "listening publish: no answer");
        expect(r.publishError.integerValue == NSNetServicesUnknownError, "listening publish: wrong code");
        NSNetService *datagram = [[NSNetService alloc] initWithDomain:@"local." type:@"_darlingtest._udp." name:r.wanted port:9];
        datagram.delegate = r;
        r.publishError = nil;
        [datagram publishWithOptions:(NSNetServiceOptions)2];
        expect(r.publishError.integerValue == NSNetServicesBadArgumentError, "listening on UDP: wrong code");
        [listening stop];
        expect(r.stops == 0, "stop of an idle service: told of an end");

        NSNetServiceBrowser *browser = [NSNetServiceBrowser new];
        browser.delegate = r;
        [browser searchForServicesOfType:type inDomain:@"local."];
        if (r.searchError != nil) {
            checkWithoutDaemon(r);
        } else {
            expect([r.log isEqualToString:@"s"], "search: no netServiceBrowserWillSearch:");
            checkWithDaemon(r, browser);
        }
    }
    if (failures == 0) {
        printf("PASS\n");
    }
    return failures != 0;
}
