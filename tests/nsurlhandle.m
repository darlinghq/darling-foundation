// NSURLHandle: registry, cache, load state machine, client notifications, built-in data handle.
#import <Foundation/Foundation.h>
static int fails, checks;
#define CK(c, ...) do { checks++; if (!(c)) { fails++; printf("FAIL line %d: ", __LINE__); printf(__VA_ARGS__); printf("\n"); } } while (0)

@interface Client : NSObject <NSURLHandleClient> { @public NSMutableArray *events; NSMutableData *got; } @end
@implementation Client
- (id)init { if ((self = [super init])) { events = [[NSMutableArray alloc] init]; got = [[NSMutableData alloc] init]; } return self; }
- (void)dealloc { [events release]; [got release]; [super dealloc]; }
- (void)URLHandle:(NSURLHandle *)s resourceDataDidBecomeAvailable:(NSData *)d { [events addObject:@"data"]; [got appendData:d]; }
- (void)URLHandleResourceDidBeginLoading:(NSURLHandle *)s { [events addObject:@"begin"]; }
- (void)URLHandleResourceDidFinishLoading:(NSURLHandle *)s { [events addObject:@"finish"]; }
- (void)URLHandleResourceDidCancelLoading:(NSURLHandle *)s { [events addObject:@"cancel"]; }
- (void)URLHandle:(NSURLHandle *)s resourceDidFailLoadingWithReason:(NSString *)r { [events addObject:[@"fail:" stringByAppendingString:r]]; }
@end

// Streams "ab" then "cd" asynchronously.
@interface StreamHandle : NSURLHandle @end
@implementation StreamHandle
+ (BOOL)canInitWithURL:(NSURL *)u { return [[u scheme] isEqual:@"stream"]; }
- (void)first { [self didLoadBytes:[@"ab" dataUsingEncoding:NSUTF8StringEncoding] loadComplete:NO]; [self performSelector:@selector(second) withObject:nil afterDelay:0.02]; }
- (void)second { [self didLoadBytes:[@"cd" dataUsingEncoding:NSUTF8StringEncoding] loadComplete:YES]; }
- (void)beginLoadInBackground { [self performSelector:@selector(first) withObject:nil afterDelay:0.02]; }
- (id)propertyForKeyIfAvailable:(NSString *)k { return [k isEqual:NSHTTPPropertyStatusCodeKey] ? @200 : nil; }
@end

@interface FailHandle : NSURLHandle @end
@implementation FailHandle
+ (BOOL)canInitWithURL:(NSURL *)u { return [[u scheme] isEqual:@"fail"]; }
- (void)beginLoadInBackground { [self backgroundLoadDidFailWithReason:@"nope"]; }
@end

int main(void)
{
    setvbuf(stdout, NULL, _IONBF, 0);
    @autoreleasepool {
        // quirk: property key values are the constant names
        CK([NSHTTPPropertyStatusCodeKey isEqual:@"NSHTTPPropertyStatusCodeKey"], "quirk: NSHTTPPropertyStatusCodeKey value");
        CK([NSHTTPPropertyStatusReasonKey isEqual:@"NSHTTPPropertyStatusReasonKey"], "quirk: NSHTTPPropertyStatusReasonKey value");
        CK([NSHTTPPropertyServerHTTPVersionKey isEqual:@"NSHTTPPropertyServerHTTPVersionKey"], "quirk: NSHTTPPropertyServerHTTPVersionKey value");
        CK([NSHTTPPropertyRedirectionHeadersKey isEqual:@"NSHTTPPropertyRedirectionHeadersKey"], "quirk: NSHTTPPropertyRedirectionHeadersKey value");
        CK([NSHTTPPropertyErrorPageDataKey isEqual:@"NSHTTPPropertyErrorPageDataKey"], "quirk: NSHTTPPropertyErrorPageDataKey value");
        CK([NSHTTPPropertyHTTPProxy isEqual:@"NSHTTPPropertyHTTPProxy"], "quirk: NSHTTPPropertyHTTPProxy value");
        CK([NSFTPPropertyUserLoginKey isEqual:@"NSFTPPropertyUserLoginKey"], "quirk: NSFTPPropertyUserLoginKey value");
        CK([NSFTPPropertyUserPasswordKey isEqual:@"NSFTPPropertyUserPasswordKey"], "quirk: NSFTPPropertyUserPasswordKey value");
        CK([NSFTPPropertyActiveTransferModeKey isEqual:@"NSFTPPropertyActiveTransferModeKey"], "quirk: NSFTPPropertyActiveTransferModeKey value");
        CK([NSFTPPropertyFileOffsetKey isEqual:@"NSFTPPropertyFileOffsetKey"], "quirk: NSFTPPropertyFileOffsetKey value");
        CK([NSFTPPropertyFTPProxy isEqual:@"NSFTPPropertyFTPProxy"], "quirk: NSFTPPropertyFTPProxy value");
        CK([NSURLHandle canInitWithURL:[NSURL URLWithString:@"stream://x"]] == NO, "abstract class cannot init");
        NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:@"urlhandle-test.txt"];
        [@"hello" writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:NULL];
        NSURL *fileURL = [NSURL fileURLWithPath:path];

        // built-in handle
        Class c = [NSURLHandle URLHandleClassForURL:fileURL];
        CK(c != Nil && [c isSubclassOfClass:[NSURLHandle class]], "built-in handle class for file URLs");
        NSURLHandle *h = [[c alloc] initWithURL:fileURL cached:NO];
        CK([h status] == NSURLHandleNotLoaded && [h availableResourceData] == nil && [h expectedResourceDataSize] == -1, "initial state");
        Client *cl = [[Client alloc] init];
        [h addClient:cl]; [h addClient:cl];
        NSData *d = [h resourceData];
        CK([[[[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding] autorelease] isEqual:@"hello"], "resourceData loads in foreground");
        CK([h status] == NSURLHandleLoadSucceeded && [h expectedResourceDataSize] == 5, "status after load");
        CK([cl->events isEqualToArray:(@[@"begin", @"data", @"finish"])], "events: %s", [[cl->events description] UTF8String]);
        CK([[h availableResourceData] isEqual:d], "availableResourceData");
        [h flushCachedData];
        CK([h status] == NSURLHandleNotLoaded && [h availableResourceData] == nil, "flush");
        [h removeClient:cl];
        [cl->events removeAllObjects];
        [h loadInForeground];
        CK([cl->events count] == 0, "removed client is not notified");
        CK([h propertyForKey:@"x"] == nil && ![h writeProperty:@"v" forKey:@"x"], "base properties");
        [cl release];
        [h release];
        NSURL *outURL = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:@"urlhandle-out.txt"]];
        NSURLHandle *w = [[c alloc] initWithURL:outURL cached:NO];
        CK([w writeData:[@"written" dataUsingEncoding:NSUTF8StringEncoding]], "write data to a file URL");
        [w release];
        CK([[NSString stringWithContentsOfURL:outURL encoding:NSUTF8StringEncoding error:NULL] isEqual:@"written"], "written content");
        [[NSFileManager defaultManager] removeItemAtURL:outURL error:NULL];

        // failure of the built-in handle
        NSURLHandle *bad = [[c alloc] initWithURL:[NSURL fileURLWithPath:@"/nonexistent/zzz"] cached:NO];
        Client *bc = [[Client alloc] init]; [bad addClient:bc];
        CK([bad loadInForeground] == nil && [bad status] == NSURLHandleLoadFailed && [[bad failureReason] length] > 0, "missing file fails");
        CK([[bc->events lastObject] hasPrefix:@"fail:"], "fail notification");
        [bc release];
        [bad release];

        // registry: later registrations win, subclass check
        [NSURLHandle registerURLHandleClass:[StreamHandle class]];
        [NSURLHandle registerURLHandleClass:[FailHandle class]];
        CK([NSURLHandle URLHandleClassForURL:[NSURL URLWithString:@"stream://a"]] == [StreamHandle class], "registered class found");
        CK([NSURLHandle URLHandleClassForURL:fileURL] == c, "falls back to the built-in handle");
        BOOL raised = NO;
        @try { [NSURLHandle registerURLHandleClass:[NSString class]]; } @catch (NSException *e) { raised = YES; }
        CK(raised, "non-subclass registration raises");

        // asynchronous subclass
        NSURL *su = [NSURL URLWithString:@"stream://a/b"];
        NSURLHandle *s = [NSURLHandle cachedHandleForURL:su];
        CK([s isKindOfClass:[StreamHandle class]] && [NSURLHandle cachedHandleForURL:su] == s, "cached handle is reused");
        Client *sc = [[Client alloc] init]; [s addClient:sc];
        [s loadInBackground];
        CK([s status] == NSURLHandleLoadInProgress, "in progress after loadInBackground");
        NSData *all = [s resourceData]; // spins the run loop
        CK([[[[NSString alloc] initWithData:all encoding:NSUTF8StringEncoding] autorelease] isEqual:@"abcd"], "streamed data joined");
        CK([sc->events isEqualToArray:(@[@"begin", @"data", @"data", @"finish"])], "stream events: %s", [[sc->events description] UTF8String]);
        CK([[s propertyForKey:NSHTTPPropertyStatusCodeKey] isEqual:@200], "subclass property");
        [sc release];
        [s flushCachedData];

        // cancel
        Client *cc = [[Client alloc] init]; [s addClient:cc];
        [s loadInBackground];
        [s cancelLoadInBackground];
        CK([s status] == NSURLHandleNotLoaded && [cc->events isEqualToArray:(@[@"begin", @"cancel"])], "cancel: %s", [[cc->events description] UTF8String]);
        // late failure after cancel is ignored
        [s backgroundLoadDidFailWithReason:@"late"];
        CK([s status] == NSURLHandleNotLoaded && [s failureReason] == nil, "late fail ignored when not in progress");
        [cc release];
        [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.1]];

        // failing subclass and property keys
        NSURLHandle *f = [NSURLHandle cachedHandleForURL:[NSURL URLWithString:@"fail://x"]];
        CK([f loadInForeground] == nil && [[f failureReason] isEqual:@"nope"], "subclass failure reason");
        CK(NSHTTPPropertyHTTPProxy != nil && NSFTPPropertyUserLoginKey != nil && NSFTPPropertyUserPasswordKey != nil
            && NSFTPPropertyActiveTransferModeKey != nil && NSFTPPropertyFileOffsetKey != nil && NSFTPPropertyFTPProxy != nil,
            "proxy and FTP property keys defined");
        [[NSFileManager defaultManager] removeItemAtPath:path error:NULL];
    }
    printf("%s: %d checks, %d failures\n", fails ? "FAIL" : "PASS", checks, fails);
    return fails != 0;
}
