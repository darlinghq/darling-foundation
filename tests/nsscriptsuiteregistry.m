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

// Has its code without the superclass's initializer having run.
@interface SRCoded : NSScriptClassDescription
@end
@implementation SRCoded
- (FourCharCode)appleEventCode
{
    return 'srOv';
}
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

// Suite declarations shaped like the documented tables. The key and value of one extra entry may be nil.
static NSDictionary *suite(NSString *nameKey, id name, id code, id key, id value)
{
    NSMutableDictionary *declaration = [NSMutableDictionary dictionary];
    if (name)
        [declaration setObject:name forKey:nameKey];
    if (code)
        [declaration setObject:code forKey:@"AppleEventCode"];
    if (value)
        [declaration setObject:value forKey:key];
    return declaration;
}

static NSDictionary *classEntry(NSString *code, NSString *superclassName)
{
    NSDictionary *documents = [NSDictionary dictionaryWithObject:
        [NSDictionary dictionaryWithObjectsAndKeys:@"SRDocument", @"Type", @"docu", @"AppleEventCode", nil]
                                                          forKey:@"orderedDocuments"];
    return [NSDictionary dictionaryWithObjectsAndKeys:code, @"AppleEventCode", documents, @"ToManyRelationships",
                                                      superclassName, @"Superclass", nil];
}

static void testLoadSuite(void)
{
    NSScriptSuiteRegistry *shared = [NSScriptSuiteRegistry sharedScriptSuiteRegistry];
    NSScriptSuiteRegistry *own = [[[NSScriptSuiteRegistry alloc] init] autorelease];
    NSBundle *bundle = [NSBundle bundleForClass:[NSString class]];
    NSDictionary *classes = [NSDictionary dictionaryWithObjectsAndKeys:
        classEntry(@"srAp", @"SRNoSuite.AbstractThing"), @"SRApplication", classEntry(@"srDc", nil), @"SRDocument",
        @"text", @"SRBroken", nil];
    NSDictionary *synonyms = [NSDictionary dictionaryWithObjectsAndKeys:@"SRDocument", @"srSy", @"SRNowhere", @"srSz",
        @"SRApplication", @"bad", [NSNumber numberWithInt:1], @"srSn", nil];
    NSMutableDictionary *declaration = [NSMutableDictionary dictionaryWithDictionary:
        suite(@"Name", @"SRText", @"srTx", @"Classes", classes)];
    [declaration setObject:synonyms forKey:@"Synonyms"];
    [own loadSuiteWithDictionary:declaration fromBundle:bundle];

    CHECK([own appleEventCodeForSuite:@"SRText"] == 'srTx', @"the code of a suite");
    CHECK([own bundleForSuite:@"SRText"] == bundle, @"the bundle of a suite");
    CHECK([[own suiteForAppleEventCode:'srTx'] isEqual:@"SRText"], @"the suite of a code");
    CHECK([own suiteForAppleEventCode:0] == nil && [own suiteForAppleEventCode:'srXX'] == nil, @"no such code");
    CHECK([own appleEventCodeForSuite:@"SRMissing"] == 0 && [own bundleForSuite:@"SRMissing"] == nil, @"no such suite");
    NSDictionary *loaded = [own classDescriptionsInSuite:@"SRText"];
    CHECK([loaded count] == 2, @"a bad class entry is skipped, the others are loaded");
    CHECK([[shared classDescriptionsInSuite:@"SRText"] count] == 2, @"init also registers with the shared registry");
    NSScriptClassDescription *document = [loaded objectForKey:@"SRDocument"];
    CHECK([document matchesAppleEventCode:'srSy'] && [document matchesAppleEventCode:'srDc'], @"synonym and own code");
    CHECK(![document matchesAppleEventCode:'srSz'] && ![document matchesAppleEventCode:'srSn'], @"unusable synonyms");
    CHECK([own classDescriptionWithAppleEventCode:'srSy'] == nil, @"lookup by code does not use synonyms");
    CHECK([[[[SRCoded alloc] init] autorelease] matchesAppleEventCode:'srOv'], @"a subclass matches its own code");

    [own loadSuiteWithDictionary:suite(@"name", @"SRSecond", @"srTx", nil, nil) fromBundle:nil];
    CHECK([own appleEventCodeForSuite:@"SRSecond"] == 'srTx' && [own bundleForSuite:@"SRSecond"] == nil,
          @"a name under \"name\", no bundle");
    CHECK([[own classDescriptionsInSuite:@"SRSecond"] count] == 0 && [[own suiteNames] containsObject:@"SRSecond"],
          @"a suite without classes");
    CHECK([[own suiteForAppleEventCode:'srTx'] isEqual:@"SRText"], @"two suites with one code: the first");

    NSDictionary *more = [NSDictionary dictionaryWithObject:classEntry(@"srWn", nil) forKey:@"SRWindow"];
    [own loadSuiteWithDictionary:suite(@"Name", @"SRText", @"srT2", @"Classes", more) fromBundle:nil];
    CHECK([own appleEventCodeForSuite:@"SRText"] == 'srT2' && [own bundleForSuite:@"SRText"] == nil,
          @"loading again replaces code and bundle");
    CHECK([[own classDescriptionsInSuite:@"SRText"] count] == 3, @"and merges the classes");

    NSArray *before = [own suiteNames];
    NSNumber *number = [NSNumber numberWithInt:1];
    [own loadSuiteWithDictionary:nil fromBundle:nil];
    [own loadSuiteWithDictionary:(NSDictionary *)@"text" fromBundle:bundle];
    [own loadSuiteWithDictionary:suite(@"Name", nil, @"srNo", nil, nil) fromBundle:nil];
    [own loadSuiteWithDictionary:suite(@"Name", number, @"srNo", nil, nil) fromBundle:nil];
    [own loadSuiteWithDictionary:suite(@"Name", @"SRNoCode", nil, nil, nil) fromBundle:nil];
    [own loadSuiteWithDictionary:suite(@"Name", @"SRBadCode", number, nil, nil) fromBundle:nil];
    CHECK([[own suiteNames] isEqual:before], @"a suite without name or code is skipped");
    [own loadSuiteWithDictionary:suite(@"Name", @"SRBadClasses", @"srBc", @"Classes", @"text") fromBundle:nil];
    [own loadSuiteWithDictionary:suite(@"Name", @"SRBadSynonyms", @"srBs", @"Synonyms", [NSArray array]) fromBundle:nil];
    CHECK([own appleEventCodeForSuite:@"SRBadClasses"] == 'srBc' && [own appleEventCodeForSuite:@"SRBadSynonyms"] == 'srBs',
          @"wrongly typed classes or synonyms leave the suite");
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
            testLoadSuite();
            testSetShared();
        } @catch (NSException *e) {
            CHECK(NO, [e description]);
        }
    }
    printf("%s fails=%d\n", fails ? "FAILED" : "PASSED", fails);
    return fails != 0;
}
