// NSItemProvider: registering a data representation and loading an object from it.
//
// Per Apple's documentation the completion handlers of the load methods run asynchronously on a background queue.
// This test registers a UTF-8 text representation, loads a text object (the ProviderText reader below) through -loadObjectOfClass:completionHandler:,
// and checks that the handler runs off the calling thread and delivers the string; a missing type must deliver an
// NSItemProviderErrorDomain error, also asynchronously. Expected values come from the public documentation and
// NSItemProvider.h; there is no macOS probe for the thread hop beyond the documentation.
#import <Foundation/Foundation.h>
#import <dispatch/dispatch.h>
#import <unistd.h>

static int fails, checks;
#define CK(c, ...) do { checks++; if (!(c)) { fails++; printf("FAIL line %d: ", __LINE__); printf(__VA_ARGS__); printf("\n"); } } while (0)

// NSString and NSURL do not yet adopt NSItemProviderReading in this Foundation (follow-up), so the test uses its own
// reader class: UTF-8 text in, a ProviderText object out.
@interface ProviderText : NSObject <NSItemProviderReading>
@property (nonatomic, copy) NSString *text;
@end
@implementation ProviderText
+ (NSArray<NSString *> *)readableTypeIdentifiersForItemProvider { return @[@"public.utf8-plain-text"]; }
+ (instancetype)objectWithItemProviderData:(NSData *)data typeIdentifier:(NSString *)typeIdentifier error:(NSError **)outError
{
    ProviderText *t = [[[ProviderText alloc] init] autorelease];
    t.text = [[[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] autorelease];
    return t;
}
@end

static NSString *const kUTF8Text = @"public.utf8-plain-text";

// The load handlers run on a global queue, so a plain semaphore wait on the calling thread cannot deadlock.
static BOOL waitFor(dispatch_semaphore_t sem)
{
    return dispatch_semaphore_wait(sem, dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_SEC)) == 0;
}

static void test_load_string(void)
{
    NSItemProvider *p = [[NSItemProvider alloc] init];
    [p registerDataRepresentationForTypeIdentifier:kUTF8Text visibility:NSItemProviderRepresentationVisibilityAll loadHandler:^NSProgress *(void (^done)(NSData *, NSError *)) {
        // Completes inline, on the calling thread: the load method must still deliver asynchronously.
        done([@"hello provider" dataUsingEncoding:NSUTF8StringEncoding], nil);
        return nil;
    }];
    CK([p canLoadObjectOfClass:[ProviderText class]], "a ProviderText can be loaded from a UTF-8 text representation");

    NSThread *caller = [NSThread currentThread];
    __block BOOL sameThread = YES, onMain = YES;
    __block id loaded = nil;
    __block NSError *loadError = nil;
    dispatch_semaphore_t sem = dispatch_semaphore_create(0);
    NSProgress *progress = [p loadObjectOfClass:[ProviderText class] completionHandler:^(id object, NSError *error) {
        sameThread = ([NSThread currentThread] == caller);
        onMain = [NSThread isMainThread];
        loaded = [object retain];
        loadError = [error retain];
        dispatch_semaphore_signal(sem);
    }];
    CK(progress != nil, "loadObjectOfClass returns a progress");
    CK(waitFor(sem), "the handler is eventually called");
    CK(!sameThread && !onMain, "the handler runs off the calling thread");
    CK([[(ProviderText *)loaded text] isEqual:@"hello provider"] && loadError == nil, "the handler delivers the text, got %s", [[loaded description] UTF8String]);
}

static void test_missing_type(void)
{
    NSItemProvider *p = [[NSItemProvider alloc] init];
    [p registerDataRepresentationForTypeIdentifier:@"public.png" visibility:NSItemProviderRepresentationVisibilityAll loadHandler:^NSProgress *(void (^done)(NSData *, NSError *)) {
        done([NSData data], nil);
        return nil;
    }];
    CK(![p canLoadObjectOfClass:[ProviderText class]], "no readable type for ProviderText");

    NSThread *caller = [NSThread currentThread];
    __block BOOL sameThread = YES;
    __block id loaded = (id)kCFNull;
    __block NSError *loadError = nil;
    dispatch_semaphore_t sem = dispatch_semaphore_create(0);
    [p loadObjectOfClass:[ProviderText class] completionHandler:^(id object, NSError *error) {
        sameThread = ([NSThread currentThread] == caller);
        loaded = object;
        loadError = [error retain];
        dispatch_semaphore_signal(sem);
    }];
    CK(waitFor(sem), "the handler is eventually called for a missing type");
    CK(!sameThread, "the missing-type handler runs off the calling thread");
    CK(loaded == nil && [[loadError domain] isEqualToString:NSItemProviderErrorDomain] && [loadError code] == NSItemProviderUnexpectedValueClassError, "missing type delivers an NSItemProviderErrorDomain error with code NSItemProviderUnexpectedValueClassError (a GUESS, not probed), got %s", [[loadError description] UTF8String]);

    __block NSError *dataError = nil;
    __block BOOL dataSameThread = YES;
    [p loadDataRepresentationForTypeIdentifier:@"public.jpeg" completionHandler:^(NSData *data, NSError *error) {
        dataSameThread = ([NSThread currentThread] == caller);
        dataError = [error retain];
        dispatch_semaphore_signal(sem);
    }];
    CK(waitFor(sem) && !dataSameThread, "loadDataRepresentation of a missing type is asynchronous");
    CK([[dataError domain] isEqualToString:NSItemProviderErrorDomain] && [dataError code] == NSItemProviderItemUnavailableError, "missing data type delivers NSItemProviderItemUnavailableError");
}

// A file load that is not in place hands the caller a copy, never the registered file itself.
static void test_file_copy(void)
{
    NSString *dir = [NSTemporaryDirectory() stringByAppendingPathComponent:[[NSUUID UUID] UUIDString]];
    [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:NULL];
    NSURL *source = [NSURL fileURLWithPath:[dir stringByAppendingPathComponent:@"source.txt"]];
    [@"file body" writeToURL:source atomically:YES encoding:NSUTF8StringEncoding error:NULL];
    NSItemProvider *p = [[NSItemProvider alloc] initWithContentsOfURL:source];
    __block NSURL *got = nil;
    __block NSString *body = nil;
    dispatch_semaphore_t sem = dispatch_semaphore_create(0);
    [p loadFileRepresentationForTypeIdentifier:@"public.data" completionHandler:^(NSURL *url, NSError *error) {
        got = [url retain];
        body = [[NSString stringWithContentsOfURL:url encoding:NSUTF8StringEncoding error:NULL] retain];
        dispatch_semaphore_signal(sem);
    }];
    CK(waitFor(sem), "the file handler is called");
    CK(got != nil && ![got isEqual:source] && [body isEqualToString:@"file body"], "the file handed out is a copy with the same contents");
    // The handler signals before it returns, and the copy is removed after that, so give the removal time.
    BOOL gone = NO;
    for (int i = 0; i < 200 && !(gone = ![[NSFileManager defaultManager] fileExistsAtPath:[got path]]); i++)
        usleep(10000);
    CK(gone, "the copy is removed after the handler returns");
    CK([[NSFileManager defaultManager] fileExistsAtPath:[source path]], "the registered file is untouched");
    [[NSFileManager defaultManager] removeItemAtPath:dir error:NULL];
}

int main(void)
{
    @autoreleasepool {
        test_load_string();
        test_missing_type();
        test_file_copy();
    }
    printf("%s: %d checks, %d failures\n", fails ? "FAIL" : "PASS", checks, fails);
    return fails ? 1 : 0;
}
