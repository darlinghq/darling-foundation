// Copyright (C) 2026 Darling Team
//
// Guest test: +[NSObject poseAsClass:] and -[NSObject autoContentAccessingProxy].
#import <Foundation/Foundation.h>

static int failures;

static void report(const char *name, BOOL ok)
{
    printf("%s: %s\n", ok ? "PASS" : "FAIL", name);
    if (!ok)
        failures++;
}

@interface DiscardableCache : NSObject <NSDiscardableContent> { @public int access; int begins, ends; BOOL allowAccess; }
- (int)answer;
@end
@implementation DiscardableCache
- (instancetype)init { self = [super init]; if (self) allowAccess = YES; return self; }
- (BOOL)beginContentAccess { begins++; if (!allowAccess) return NO; access++; return YES; }
- (void)endContentAccess { access--; ends++; }
- (void)discardContentIfPossible {}
- (BOOL)isContentDiscarded { return NO; }
- (int)answer { return 42; }
@end

int main(void)
{
    @autoreleasepool {
        BOOL raised = NO;
        @try { [NSObject poseAsClass:[NSString class]]; } @catch (NSException *e) { raised = YES; }
        report("quirk: posing does nothing and does not raise", !raised);

        DiscardableCache *cache = [[[DiscardableCache alloc] init] autorelease];
        @autoreleasepool {
            id proxy = [cache autoContentAccessingProxy];
            report("the proxy begins a content access", cache->access == 1 && cache->begins == 1);
            report("the proxy forwards messages", [proxy answer] == 42);
        }
        report("the access ends when the proxy is released", cache->access == 0 && cache->ends == 1);

        DiscardableCache *denied = [[[DiscardableCache alloc] init] autorelease];
        denied->allowAccess = NO;
        @autoreleasepool {
            id proxy = [denied autoContentAccessingProxy];
            report("denied beginContentAccess returns nil proxy", proxy == nil);
        }
        report("denied beginContentAccess never calls endContentAccess", denied->begins == 1 && denied->ends == 0 && denied->access == 0);

        id other = [[[NSObject alloc] init] autorelease];
        report("quirk: an object without discardable content gets no proxy", [other autoContentAccessingProxy] == nil);
        report("quirk: a string gets no proxy", [@"abc" autoContentAccessingProxy] == nil);
    }
    printf("%s\n", failures ? "FAIL" : "PASS");
    return failures != 0;
}
