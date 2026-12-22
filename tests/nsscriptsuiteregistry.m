// Guest test: NSScriptSuiteRegistry, public API only. Build without ARC. Cases that the public
// documentation does not define expect the implementation's own conservative choice.
#import <Foundation/Foundation.h>
#include <stdio.h>

static int fails;
#define CHECK(c, what) do { if (!(c)) { fails++; printf("FAIL line %d: %s\n", __LINE__, [(what) UTF8String]); } } while (0)

@interface SRModel : NSObject
@end
@implementation SRModel
@end

static int deallocatedRegistries;
@interface SRRegistry : NSScriptSuiteRegistry
@end
@implementation SRRegistry
- (void)dealloc
{
    deallocatedRegistries++;
    [super dealloc];
}
@end

static NSScriptClassDescription *describe(NSString *suite, NSString *name, NSString *code)
{
    return [[[NSScriptClassDescription alloc] initWithSuiteName:suite className:name
        dictionary:[NSDictionary dictionaryWithObject:code forKey:@"AppleEventCode"]] autorelease];
}

static void testRegistration(void)
{
    [[NSScriptSuiteRegistry alloc] release]; // must not crash
    NSScriptSuiteRegistry *shared = [NSScriptSuiteRegistry sharedScriptSuiteRegistry];
    CHECK([shared classDescriptionsInSuite:@"SRFirst"] == nil, @"unknown suite");
    NSScriptClassDescription *a = describe(@"SRFirst", @"SRModel", @"srA1");
    NSScriptClassDescription *b = describe(@"SRSecond", @"SRNoSuchClass", @"srB1");
    NSScriptClassDescription *c = describe(@"SRFirst", @"SROther", @"srC1");
    NSDictionary *first = [shared classDescriptionsInSuite:@"SRFirst"];
    CHECK([first count] == 2 && [first objectForKey:@"SRModel"] == a && [first objectForKey:@"SROther"] == c,
          @"init registers, per suite and by class name");
    CHECK([[shared classDescriptionsInSuite:@"SRSecond"] objectForKey:@"SRNoSuchClass"] == b,
          @"a class that does not exist is still registered");
    NSArray *names = [shared suiteNames];
    NSUInteger i = [names indexOfObject:@"SRFirst"], j = [names indexOfObject:@"SRSecond"];
    CHECK(i != NSNotFound && j != NSNotFound && i < j, @"suiteNames in first-seen order");
    CHECK([NSClassDescription classDescriptionForClass:[SRModel class]] == a,
          @"an existing class is registered with NSClassDescription");

    NSScriptClassDescription *a2 = describe(@"SRFirst", @"SRModel", @"srA2");
    CHECK([[shared classDescriptionsInSuite:@"SRFirst"] objectForKey:@"SRModel"] == a2, @"the later description replaces");
    CHECK([NSClassDescription classDescriptionForClass:[SRModel class]] == a2, @"and replaces in NSClassDescription");

    NSScriptSuiteRegistry *own = [[[NSScriptSuiteRegistry alloc] init] autorelease];
    CHECK([own suiteNames] != nil && [[own suiteNames] count] == 0, @"a new registry has no suites");
    [own registerClassDescription:a];
    CHECK([[own classDescriptionsInSuite:@"SRFirst"] objectForKey:@"SRModel"] == a, @"explicit registration");
    CHECK([[shared classDescriptionsInSuite:@"SRFirst"] objectForKey:@"SRModel"] == a2, @"registries are independent");
    [own registerClassDescription:nil];
    [own registerClassDescription:(NSScriptClassDescription *)@"text"];
    [own registerClassDescription:[[[NSScriptClassDescription alloc] init] autorelease]];
    CHECK([[own suiteNames] isEqual:[NSArray arrayWithObject:@"SRFirst"]], @"unusable registrations are ignored");
}

static NSScriptClassDescription *withSuperclass(NSString *name, NSString *code, NSString *superclassName)
{
    return [[[NSScriptClassDescription alloc] initWithSuiteName:@"SRCodes" className:name
        dictionary:[NSDictionary dictionaryWithObjectsAndKeys:code, @"AppleEventCode", superclassName, @"Superclass", nil]]
        autorelease];
}

static void testLookupByCode(void)
{
    NSScriptSuiteRegistry *registry = [NSScriptSuiteRegistry sharedScriptSuiteRegistry];
    CHECK([registry classDescriptionWithAppleEventCode:0] == nil, @"code 0");
    CHECK([registry classDescriptionWithAppleEventCode:'srNo'] == nil, @"unknown code");

    // The leaf is neither the first nor the last registered.
    withSuperclass(@"SRRoot", @"srCh", nil);
    NSScriptClassDescription *leaf = withSuperclass(@"SRLeaf", @"srCh", @"SRMiddle");
    withSuperclass(@"SRMiddle", @"srCh", @"SRRoot");
    CHECK([registry classDescriptionWithAppleEventCode:'srCh'] == leaf, @"the deepest subclass of a chain");

    NSScriptClassDescription *earlier = describe(@"SRCodes", @"SRUnrelatedA", @"srUn");
    NSScriptClassDescription *other = describe(@"SRCodes", @"SRUnrelatedB", @"srUn");
    CHECK([registry classDescriptionWithAppleEventCode:'srUn'] == other, @"unrelated classes: the latest");

    NSScriptClassDescription *replacement = describe(@"SRCodes", @"SRUnrelatedB", @"srNw");
    CHECK([registry classDescriptionWithAppleEventCode:'srNw'] == replacement, @"the replacement is found");
    CHECK([registry classDescriptionWithAppleEventCode:'srUn'] == earlier, @"a replaced description is gone");
}

static void testSetShared(void)
{
    NSScriptSuiteRegistry *original = [[NSScriptSuiteRegistry sharedScriptSuiteRegistry] retain];
    SRRegistry *replacement = [[SRRegistry alloc] init];
    [NSScriptSuiteRegistry setSharedScriptSuiteRegistry:replacement];
    [replacement release];
    // The shared pointer is now the only owner.
    [NSScriptSuiteRegistry setSharedScriptSuiteRegistry:replacement];
    CHECK(deallocatedRegistries == 0, @"setting the current registry again keeps it alive");
    [NSScriptSuiteRegistry setSharedScriptSuiteRegistry:original];
    CHECK(deallocatedRegistries == 1, @"the replaced registry is released");
    [original release];
}

int main(void)
{
    @autoreleasepool {
        @try {
            testRegistration();
            testLookupByCode();
            testSetShared();
        } @catch (NSException *e) {
            CHECK(NO, [e description]);
        }
    }
    printf("%s fails=%d\n", fails ? "FAILED" : "PASSED", fails);
    return fails != 0;
}
