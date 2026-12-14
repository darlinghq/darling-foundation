#import <Foundation/Foundation.h>
#include <stdio.h>

/* All NSKeyedUnarchiverDelegate methods are @optional: a delegate implementing none of them must
 * not raise "unrecognized selector" while decoding. */

@interface NoMethodsDelegate : NSObject <NSKeyedUnarchiverDelegate>
@end
@implementation NoMethodsDelegate
@end

@interface FinishOnlyDelegate : NSObject <NSKeyedUnarchiverDelegate> {
    int _finishCount;
}
@property (nonatomic) int finishCount;
@end
@implementation FinishOnlyDelegate
@synthesize finishCount = _finishCount; // the i386 runtime does not synthesize properties by itself
- (void)unarchiverDidFinish:(NSKeyedUnarchiver *)unarchiver
{
    self.finishCount++;
}
@end

static int failures;

static void expect(BOOL ok, const char *what)
{
    printf("%s %s\n", ok ? "PASS" : "FAIL", what);
    if (!ok) failures++;
}

static NSData *archive(id graph)
{
    NSKeyedArchiver *a = [[NSKeyedArchiver alloc] initRequiringSecureCoding:NO];
    [a encodeObject:graph forKey:NSKeyedArchiveRootObjectKey];
    [a finishEncoding];
    return a.encodedData;
}

static id decode(NSData *data, id delegate, NSString **error)
{
    @try {
        NSKeyedUnarchiver *u = [[NSKeyedUnarchiver alloc] initForReadingFromData:data error:NULL];
        u.requiresSecureCoding = NO;
        u.delegate = delegate;
        id result = [u decodeObjectForKey:NSKeyedArchiveRootObjectKey];
        [u finishDecoding];
        return result;
    } @catch (NSException *e) {
        *error = [NSString stringWithFormat:@"%@: %@", e.name, e.reason];
        return nil;
    }
}

int main(void)
{
    @autoreleasepool {
        NSDictionary *graph = @{ @"name": @"darling", @"list": @[ @1, @2, @3 ], @"when": [NSDate dateWithTimeIntervalSince1970:42] };
        NSData *data = archive(graph);
        NSString *error = nil;

        id none = decode(data, [NoMethodsDelegate new], &error);
        expect(error == nil, "delegate with no optional methods does not raise");
        if (error) printf("  %s\n", error.UTF8String);
        expect([none isEqual:graph], "graph decodes unchanged with a no-method delegate");

        error = nil;
        FinishOnlyDelegate *finish = [FinishOnlyDelegate new];
        id only = decode(data, finish, &error);
        expect(error == nil, "delegate implementing only unarchiverDidFinish: does not raise");
        expect([only isEqual:graph], "graph decodes unchanged with a finish-only delegate");
        expect(finish.finishCount == 1, "unarchiverDidFinish: is called once");
    }
    return failures != 0;
}
