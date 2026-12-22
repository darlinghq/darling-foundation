// Guest test: NSScriptSuiteRegistry, public API only. Build without ARC. Cases that the public
// documentation does not define expect the implementation's own conservative choice.
// Not tested: two threads registering one class at once, which cannot be made to interleave from outside.
#import <Foundation/Foundation.h>
#include <mach-o/dyld.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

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

// A root class that the map of NSClassDescription cannot hold.
__attribute__((objc_root_class))
@interface SRBare
@end
@implementation SRBare
+ (void)initialize
{
}
@end

@interface SRUndescribed : NSObject
@end
@implementation SRUndescribed
@end

// Asks for the shared registry from an observer, that is under the lock of NSClassDescription.
// Each lock gets condition 1: the observer is running; it has its answer.
@interface SRAsker : NSObject
{
@public
    NSConditionLock *running;
    NSConditionLock *answered;
}
@end
@implementation SRAsker
- (void)ask:(id)unused
{
    @autoreleasepool {
        [NSClassDescription classDescriptionForClass:[SRUndescribed class]];
    }
}
- (void)needed:(NSNotification *)notification
{
    if ([notification object] != [SRUndescribed class])
        return;
    [running lock];
    [running unlockWithCondition:1];
    // Lets the other thread get into its load first. The sleep is not needed to pass: it makes it likely that
    // a registry which registers under its own lock deadlocks here.
    [NSThread sleepForTimeInterval:1];
    [NSScriptSuiteRegistry sharedScriptSuiteRegistry];
    [answered lock];
    [answered unlockWithCondition:1];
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

// Makes X.bundle or X.app under the directory, with an Info.plist and the given files in Resources.
static NSString *makeBundle(NSString *directory, NSString *name, NSDictionary *info, NSDictionary *files)
{
    NSFileManager *manager = [NSFileManager defaultManager];
    NSString *bundle = [directory stringByAppendingPathComponent:name];
    NSString *resources = [bundle stringByAppendingPathComponent:@"Contents/Resources"];
    [manager createDirectoryAtPath:resources withIntermediateDirectories:YES attributes:nil error:NULL];
    [info writeToFile:[bundle stringByAppendingPathComponent:@"Contents/Info.plist"] atomically:NO];
    for (NSString *file in files)
        [[files objectForKey:file] writeToFile:[resources stringByAppendingPathComponent:file] atomically:NO];
    return bundle;
}

static void testLoadSuitesFromBundle(NSString *directory)
{
    NSDictionary *classes = [NSDictionary dictionaryWithObject:classEntry(@"srFi", nil) forKey:@"SRFiled"];
    NSDictionary *files = [NSDictionary dictionaryWithObjectsAndKeys:
        suite(@"Name", @"SRFile", @"srFl", @"Classes", classes), @"Good.scriptSuite",
        [NSArray arrayWithObject:@"x"], @"List.scriptSuite",
        [@"{ not a property list" dataUsingEncoding:NSUTF8StringEncoding], @"Garbage.scriptSuite",
        suite(@"Name", @"SRNotASuiteFile", @"srNs", nil, nil), @"Other.plist",
        suite(@"Name", @"SRFile", @"srFl", @"Classes",
              [NSDictionary dictionaryWithObject:classEntry(@"srO2", nil) forKey:@"SRTwice"]), @"Order2.scriptSuite",
        suite(@"Name", @"SRFile", @"srFl", @"Classes",
              [NSDictionary dictionaryWithObject:classEntry(@"srO1", nil) forKey:@"SRTwice"]), @"Order1.scriptSuite",
        nil];
    NSBundle *bundle = [NSBundle bundleWithPath:makeBundle(directory, @"Suites.bundle",
        [NSDictionary dictionaryWithObject:@"test.scriptsuites" forKey:@"CFBundleIdentifier"], files)];
    NSScriptSuiteRegistry *own = [[[NSScriptSuiteRegistry alloc] init] autorelease];
    [own loadSuitesFromBundle:bundle];
    CHECK([[own suiteNames] isEqual:[NSArray arrayWithObject:@"SRFile"]], @"only the readable suite file is loaded");
    CHECK([own bundleForSuite:@"SRFile"] == bundle, @"with its bundle");
    CHECK([[own classDescriptionsInSuite:@"SRFile"] objectForKey:@"SRFiled"] != nil, @"and its classes");
    // Can pass by luck: the directory may list the two files in this order anyway.
    CHECK([[[own classDescriptionsInSuite:@"SRFile"] objectForKey:@"SRTwice"] appleEventCode] == 'srO2',
          @"files are loaded in path order");
}

// The copy of this tool in the temporary application: 40 if the suite was loaded on the first use of the shared
// registry, 41 if not, anything else if something is wrong. No code is a signal number, so a crash or a
// deadlock, which ends in SIGALRM, is not taken for an answer.
static int child(void)
{
    @autoreleasepool {
        if (![[[NSBundle mainBundle] bundlePath] hasSuffix:@".app"]) {
            printf("child: the main bundle is %s, not the application\n", [[[NSBundle mainBundle] bundlePath] UTF8String]);
            return 42;
        }
        alarm(60);
        // A loaded bundle with its own description of SRModel, which the application's must override.
        [NSBundle bundleWithPath:[[[[NSBundle mainBundle] bundlePath] stringByDeletingLastPathComponent]
                                     stringByAppendingPathComponent:@"Other.bundle"]];
        SRAsker *asker = [[SRAsker new] autorelease];
        asker->running = [[[NSConditionLock alloc] initWithCondition:0] autorelease];
        asker->answered = [[[NSConditionLock alloc] initWithCondition:0] autorelease];
        [[NSNotificationCenter defaultCenter] addObserver:asker selector:@selector(needed:)
            name:NSClassDescriptionNeededForClassNotification object:nil];
        [NSThread detachNewThreadSelector:@selector(ask:) toTarget:asker withObject:nil];
        [asker->running lockWhenCondition:1];
        [asker->running unlock];
        NSScriptSuiteRegistry *registry = [NSScriptSuiteRegistry sharedScriptSuiteRegistry];
        [asker->answered lockWhenCondition:1];
        [asker->answered unlock];
        NSArray *names = [registry suiteNames];
        if (![names containsObject:@"SRAuto"])
            return 41;
        if (![names containsObject:@"SROther"] || [names indexOfObject:@"SROther"] > [names indexOfObject:@"SRAuto"])
            return 44;
        // SRModel is a class of this tool, so NSClassDescription must have been told after the load.
        NSClassDescription *description = [NSClassDescription classDescriptionForClass:[SRModel class]];
        if (![description isKindOfClass:[NSScriptClassDescription class]]
            || description != [[registry classDescriptionsInSuite:@"SRAuto"] objectForKey:@"SRModel"])
            return 43;
        return 40;
    }
}

static void testAutomaticLoading(NSString *directory, NSString *executable, NSString *appName, NSDictionary *scripting,
                                 int expected)
{
    NSMutableDictionary *info = [NSMutableDictionary dictionaryWithDictionary:scripting];
    [info setObject:@"Tool" forKey:@"CFBundleExecutable"];
    [info setObject:[@"test." stringByAppendingString:appName] forKey:@"CFBundleIdentifier"];
    [info setObject:@"APPL" forKey:@"CFBundlePackageType"];
    NSDictionary *classes = [NSDictionary dictionaryWithObject:classEntry(@"srMo", nil) forKey:@"SRModel"];
    NSString *app = makeBundle(directory, appName, info, [NSDictionary dictionaryWithObject:
        suite(@"Name", @"SRAuto", @"srAu", @"Classes", classes) forKey:@"Auto.scriptSuite"]);
    NSString *programs = [app stringByAppendingPathComponent:@"Contents/MacOS"];
    NSString *copy = [programs stringByAppendingPathComponent:@"Tool"];
    NSFileManager *manager = [NSFileManager defaultManager];
    [manager createDirectoryAtPath:programs withIntermediateDirectories:YES attributes:nil error:NULL];
    if (![manager copyItemAtPath:executable toPath:copy error:NULL] || ![manager isExecutableFileAtPath:copy]) {
        CHECK(NO, @"cannot make an executable copy of this tool: automatic loading is NOT tested");
        return;
    }

    NSTask *task = [[[NSTask alloc] init] autorelease];
    [task setLaunchPath:copy];
    [task setArguments:[NSArray arrayWithObject:@"--child"]];
    @try {
        [task launch];
        [task waitUntilExit];
    } @catch (NSException *e) {
        CHECK(NO, ([NSString stringWithFormat:@"cannot run the copied tool, automatic loading is NOT tested: %@", e]));
        return;
    }
    CHECK([task terminationStatus] == expected,
          ([NSString stringWithFormat:@"%@: child exit %d, expected %d", appName, [task terminationStatus], expected]));
}

static void testBundles(void)
{
    char path[4096];
    uint32_t size = sizeof(path);
    if (_NSGetExecutablePath(path, &size) != 0) {
        CHECK(NO, @"no path of this tool");
        return;
    }
    NSString *executable = [[NSFileManager defaultManager] stringWithFileSystemRepresentation:path length:strlen(path)];
    NSString *pattern = [[executable stringByDeletingLastPathComponent] stringByAppendingPathComponent:@"srsuites.XXXXXX"];
    char *template = strdup([pattern fileSystemRepresentation]);
    if (mkdtemp(template) == NULL) {
        CHECK(NO, @"no temporary directory next to this tool");
        free(template);
        return;
    }
    NSString *directory = [[NSFileManager defaultManager] stringWithFileSystemRepresentation:template length:strlen(template)];
    free(template);

    @try {
        testLoadSuitesFromBundle(directory);
        NSDictionary *other = [NSDictionary dictionaryWithObject:classEntry(@"srOt", nil) forKey:@"SRModel"];
        makeBundle(directory, @"Other.bundle",
            [NSDictionary dictionaryWithObject:@"test.other" forKey:@"CFBundleIdentifier"],
            [NSDictionary dictionaryWithObject:suite(@"Name", @"SROther", @"srOs", @"Classes", other)
                                        forKey:@"Other.scriptSuite"]);
        testAutomaticLoading(directory, executable, @"Scriptable.app",
            [NSDictionary dictionaryWithObject:@"YES" forKey:@"NSAppleScriptEnabled"], 40);
        testAutomaticLoading(directory, executable, @"Plain.app", [NSDictionary dictionary], 41);
        testAutomaticLoading(directory, executable, @"Sdef.app", [NSDictionary dictionaryWithObjectsAndKeys:
            [NSNumber numberWithBool:YES], @"NSAppleScriptEnabled", @"A.sdef", @"OSAScriptingDefinition", nil], 41);
    } @finally {
        // Only the directory made above.
        [[NSFileManager defaultManager] removeItemAtPath:directory error:NULL];
    }
}

static void testRootClass(void)
{
    NSScriptClassDescription *bare = describe(@"SRBareSuite", @"SRBare", @"srBr");
    NSScriptSuiteRegistry *shared = [NSScriptSuiteRegistry sharedScriptSuiteRegistry];
    CHECK([[shared classDescriptionsInSuite:@"SRBareSuite"] objectForKey:@"SRBare"] == bare,
          @"a root class without -hash is kept out of NSClassDescription");
}

int main(int argc, char **argv)
{
    if (argc > 1 && strcmp(argv[1], "--child") == 0)
        return child();
    @autoreleasepool {
        @try {
            testRegistration();
            testLookupByCode();
            testLoadSuite();
            testSetShared();
            testBundles();
            // Last: without the check for -hash it ends the process.
            testRootClass();
        } @catch (NSException *e) {
            CHECK(NO, [e description]);
        }
    }
    printf("%s fails=%d\n", fails ? "FAILED" : "PASSED", fails);
    return fails != 0;
}
