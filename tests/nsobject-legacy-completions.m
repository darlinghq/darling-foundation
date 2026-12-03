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

@interface Cache : NSObject <NSDiscardableContent> { @public int access; int begins, ends; BOOL allowAccess; }
- (int)answer;
@end
@implementation Cache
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
        @try { [NSObject poseAsClass:[NSString class]]; } @catch (NSException *e) { raised = [[e name] isEqualToString:NSInvalidArgumentException]; }
        report("posing raises", raised);

        Cache *cache = [[[Cache alloc] init] autorelease];
        @autoreleasepool {
            id proxy = [cache autoContentAccessingProxy];
            report("the proxy begins a content access", cache->access == 1 && cache->begins == 1);
            report("the proxy forwards messages", [proxy answer] == 42);
        }
        report("the access ends when the proxy is released", cache->access == 0 && cache->ends == 1);

        Cache *denied = [[[Cache alloc] init] autorelease];
        denied->allowAccess = NO;
        @autoreleasepool {
            id proxy = [denied autoContentAccessingProxy];
            report("denied beginContentAccess returns nil proxy", proxy == nil);
        }
        report("denied beginContentAccess never calls endContentAccess", denied->begins == 1 && denied->ends == 0 && denied->access == 0);

        id other = [[[NSObject alloc] init] autorelease];
        report("an object without discardable content is its own proxy", [other autoContentAccessingProxy] == other);
    }
    printf("%s\n", failures ? "FAIL" : "PASS");
    return failures != 0;
}
