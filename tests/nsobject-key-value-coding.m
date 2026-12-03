// Copyright (C) 2026 Darling Team
//
// Guest test: NSObject key-value coding validation, the deprecated key-value coding names and the default
// -observeValueForKeyPath:ofObject:change:context:.
#import <Foundation/Foundation.h>
#import <Foundation/NSDeprecatedKeyValueCoding.h>

static int failures;

static void report(const char *name, BOOL ok)
{
    printf("%s: %s\n", ok ? "PASS" : "FAIL", name);
    if (!ok)
        failures++;
}

@interface Inner : NSObject { NSString *label; }
@property (copy) NSString *label;
@end
@implementation Inner
@synthesize label;
- (BOOL)validateLabel:(id *)v error:(NSError **)e
{
    if ([*v length] > 3) { if (e) *e = [NSError errorWithDomain:@"t" code:1 userInfo:nil]; return NO; }
    if ([*v isEqual:@"fix"]) *v = @"fixed";
    return YES;
}
@end
@interface Outer : NSObject { Inner *inner; id nothing; }
@property (retain) Inner *inner;
@property (retain) id nothing;
@end
@implementation Outer
@synthesize inner, nothing;
@end
@interface Unobserving : NSObject @end
@implementation Unobserving @end

int main(void)
{
    @autoreleasepool {
        Inner *inner = [[Inner alloc] init];
        id value = @"toolong";
        NSError *err = nil;
        report("a failing validator reports NO and the error", ![inner validateValue:&value forKey:@"label" error:&err] && [err code] == 1);
        value = @"ok";
        report("a passing validator", [inner validateValue:&value forKey:@"label" error:NULL]);
        value = @"fix";
        [inner validateValue:&value forKey:@"label" error:NULL];
        report("the validator may replace the value", [value isEqual:@"fixed"]);
        value = @"x";
        report("no validator means valid", [inner validateValue:&value forKey:@"nothing" error:NULL]);
        Outer *outer = [[Outer alloc] init];
        outer.inner = inner;
        value = @"toolong";
        err = nil;
        report("key path validation reaches the owner of the last key", ![outer validateValue:&value forKeyPath:@"inner.label" error:&err] && [err code] == 1);
        value = @"ok";
        outer.inner = nil;
        err = nil;
        value = @"ok";
        report("key path through a nil relationship answers NO and leaves the error alone (macOS 26.7.3)", ![outer validateValue:&value forKeyPath:@"inner.label" error:&err] && err == nil);
        outer.inner = inner;
        report("key path with a single component", [outer validateValue:&value forKeyPath:@"nothing" error:NULL]);
        inner.label = @"ab";
        NSDictionary *vals = [outer valuesForKeys:@[@"nothing", @"inner"]];
        report("valuesForKeys: returns NSNull for nil", [vals[@"nothing"] isEqual:[NSNull null]] && vals[@"inner"] == inner);
        [outer takeValue:@"cd" forKeyPath:@"inner.label"];
        report("takeValue:forKeyPath:", [inner.label isEqual:@"cd"]);
        [inner takeValuesFromDictionary:@{@"label": @"ef"}];
        report("takeValuesFromDictionary:", [inner.label isEqual:@"ef"]);
        BOOL threw = NO;
        NSString *reason = nil;
        @try { [[[Unobserving alloc] init] observeValueForKeyPath:@"k" ofObject:inner change:@{} context:NULL]; }
        @catch (NSException *e) { threw = [[e name] isEqualToString:NSInternalInconsistencyException]; reason = [e reason]; }
        report("an unhandled observation raises", threw && [reason containsString:@"was received but not handled"] && [reason containsString:@"Key path: k"]);
    }
    printf("%s\n", failures ? "FAIL" : "PASS");
    return failures != 0;
}
