/* SPDX-License-Identifier: GPL-3.0-or-later */
/* Host unit test harness for src/NSBundle.m fixes and image-path caching. */
#include "mock.h"
#include "nsbundle_body.inc"

static int g_pass = 0, g_fail = 0;
static void check(int cond, const char *name) {
    if (cond) g_pass++;
    else { g_fail++; printf("FAIL: %s\n", name); }
}

@interface MockClsA : NSObject @end
@implementation MockClsA @end
@interface MockClsB : NSObject @end
@implementation MockClsB @end
@interface MockClsC : NSObject @end
@implementation MockClsC @end
@interface MockClsEv1 : NSObject @end
@implementation MockClsEv1 @end
@interface MockClsEv2 : NSObject @end
@implementation MockClsEv2 @end
@interface MockRootPrincipal @end
@implementation MockRootPrincipal @end
@interface MockCustomBundleCls : NSObject
+ (NSBundle *)bundleForClass;
@end
static NSBundle *g_custom_bundle_ret = nil;
@implementation MockCustomBundleCls
+ (NSBundle *)bundleForClass { return g_custom_bundle_ret; }
@end

int main(void) {
    setvbuf(stdout, NULL, _IONBF, 0);

    /* 1. initWithPath:nil / initWithURL:nil / bundleWithPath:nil / bundleWithURL:nil */
    check([NSBundle bundleWithPath:nil] == nil, "bundleWithPath:nil returns nil");
    {
        BOOL raised = NO;
        @try { (void)[NSBundle bundleWithURL:nil]; }
        @catch (NSException *e) { raised = [[e name] isEqualToString:NSInvalidArgumentException]; }
        check(raised, "bundleWithURL:nil raises");
    }
    check([[NSBundle alloc] initWithPath:nil] == nil, "initWithPath:nil returns nil");
    {
        BOOL raised = NO;
        @try { (void)[[NSBundle alloc] initWithURL:nil]; }
        @catch (NSException *e) { raised = [[e name] isEqualToString:NSInvalidArgumentException]; }
        check(raised, "initWithURL:nil raises");
    }

    /* 2. Nil class -> mainBundle, custom +bundleForClass override */
    NSBundle *mainB = [NSBundle mainBundle];
    check(mainB != nil && [NSBundle bundleForClass:Nil] == mainB, "bundleForClass:Nil returns mainBundle");
    g_custom_bundle_ret = mainB;
    check([NSBundle bundleForClass:[MockCustomBundleCls class]] == mainB,
          "bundleForClass honors custom +bundleForClass");

    /* 3. developmentLocalization must retain+autorelease (Get rule), never over-release */
    reset_counters();
    NSString *dev = [mainB developmentLocalization];
    check(dev == g_dev_region_obj && ((NSObject *)dev)->_rc == g_dev_region_rc_start + 1 &&
          ((NSObject *)dev)->_autoreleaseCount >= 1,
          "developmentLocalization retains before autoreleasing");
    g_mock_dev_region = NULL;
    check([mainB developmentLocalization] == nil, "developmentLocalization returns nil when CFBundle region is NULL");
    g_mock_dev_region = "en";

    /* 4. +bundleForClass: caches by image path (3 classes -> 1 symlink resolve + 1 CFBundleCreate) */
    reset_counters();
    g_custom_image = "/Frameworks/Foo.framework/Versions/A/Foo";
    g_mock_bundle_id = "com.test.foo";
    g_mock_exec_path = "/Frameworks/Foo.framework/Versions/A/Foo";
    NSBundle *fb1 = [NSBundle bundleForClass:[MockClsA class]];
    long resolvesAfterFirst = g_symlink_resolves;
    long createsAfterFirst = g_cfbundle_creates;
    NSBundle *fb2 = [NSBundle bundleForClass:[MockClsB class]];
    NSBundle *fb3 = [NSBundle bundleForClass:[MockClsC class]];
    check(fb1 != nil && fb1 == fb2 && fb2 == fb3, "bundleForClass returns same bundle for same image");
    check(resolvesAfterFirst >= 1 && g_symlink_resolves == resolvesAfterFirst &&
          createsAfterFirst == 1 && g_cfbundle_creates == 1,
          "image-path cache avoids repeat symlink resolves and CFBundleCreate");

    /* 5. Repeated bundleWithPath: hits bundlesByPath BEFORE CFBundleCreate */
    reset_counters();
    NSBundle *fbAgain = [NSBundle bundleWithPath:@"/Frameworks/Foo.framework"];
    check(fbAgain == fb1 && g_cfbundle_creates == 0, "bundleWithPath hits cache before CFBundleCreate");

    /* 6. Trailing-slash / canonical path dedup + non-file URL rejection */
    reset_counters();
    g_mock_canonical_path = "/Frameworks/Foo.framework";
    NSBundle *fbSlash = [NSBundle bundleWithPath:@"/Frameworks/Foo.framework/"];
    check(fbSlash == fb1, "trailing-slash path deduplicates against canonical bundlePath");
    NSURL *httpUrl = [[NSURL alloc] initFileURLWithPath:@"/Frameworks/Foo.framework" isDirectory:YES];
    httpUrl->_nonFile = 1;
    check([[NSBundle alloc] initWithURL:httpUrl] == nil, "non-file URL rejected before cache lookup");
    [httpUrl release];

    /* 7. _NSBundlePathFromExecutablePath handles Executables inside loop & standard path */
    extern NSString *_NSBundlePathFromExecutablePath(NSString *path);
    NSString *execRes1 = _NSBundlePathFromExecutablePath(@"/Bundles/My.bundle/Contents/Executables/Tool");
    check([execRes1 isEqualToString:@"/Bundles/My.bundle"], "_NSBundlePathFromExecutablePath Contents/Executables");
    NSString *execRes2 = _NSBundlePathFromExecutablePath(@"/Bundles/My.bundle/Support Files/Executables/Sub/Tool");
    check([execRes2 isEqualToString:@"/Bundles/My.bundle/Support Files/Executables/Sub"],
          "_NSBundlePathFromExecutablePath Support Files/Executables");

    /* 8. _cfBundle == NULL and NULL CFURLs return nil safely with 0 CFURL leaks */
    reset_counters();
    NSBundle *bareB = [[NSBundle alloc] init];
    check([bareB bundlePath] == nil && [bareB executablePath] == nil &&
          [bareB pathForAuxiliaryExecutable:@"x"] == nil && [bareB privateFrameworksPath] == nil &&
          [bareB sharedFrameworksPath] == nil && [bareB sharedSupportPath] == nil &&
          [bareB builtInPlugInsPath] == nil && [bareB developmentLocalization] == nil,
          "_cfBundle == NULL returns nil safely on *Path and developmentLocalization");
    [bareB release];

    g_return_null_urls = 1;
    NSBundle *nullUrlB = [NSBundle bundleWithPath:@"/Bundles/NullURL.bundle"];
    check(nullUrlB != nil && [nullUrlB bundlePath] == nil && [nullUrlB executablePath] == nil &&
          [nullUrlB pathForAuxiliaryExecutable:@"x"] == nil && [nullUrlB privateFrameworksPath] == nil &&
          [nullUrlB sharedFrameworksPath] == nil && [nullUrlB sharedSupportPath] == nil &&
          [nullUrlB builtInPlugInsPath] == nil && g_cfurl_live == 0,
          "NULL CFURL returns nil safely with 0 CFURL leaks");

    /* Check non-NULL URL helpers release every copied CFURL */
    reset_counters();
    g_mock_exec_path = "/Bundles/GoodURL.bundle/Contents/MacOS/GoodURL";
    NSBundle *goodB = [NSBundle bundleWithPath:@"/Bundles/GoodURL.bundle"];
    check([goodB bundlePath] != nil && [goodB executablePath] != nil &&
          [goodB pathForAuxiliaryExecutable:@"x"] != nil && [goodB privateFrameworksPath] != nil &&
          [goodB sharedFrameworksPath] != nil && [goodB sharedSupportPath] != nil &&
          [goodB builtInPlugInsPath] != nil && g_cfurl_live == 0,
          "copied CFURLs released across all *Path helpers");

    /* Non-framework .bundle with executable lands in allBundles, NOT allFrameworks */
    NSArray *allB = [NSBundle allBundles];
    BOOL foundGood = NO;
    for (NSUInteger i = 0; i < [allB count]; i++) {
        if ([allB objectAtIndex:i] == goodB) foundGood = YES;
    }
    NSArray *allF = [NSBundle allFrameworks];
    BOOL foundGoodFw = NO;
    for (NSUInteger i = 0; i < [allF count]; i++) {
        if ([allF objectAtIndex:i] == goodB) foundGoodFw = YES;
    }
    check(foundGood && !foundGoodFw, ".bundle with executable registers in allBundles, not allFrameworks");

    /* 9. preflightAndReturnError: and loadAndReturnError: autorelease CFErrorRef (+1 -> +0) */
    reset_counters();
    g_fail_preflight = 1;
    g_fail_load = 1;
    g_mock_principal_name = "MockClsA";
    NSBundle *failB = [NSBundle bundleWithPath:@"/Bundles/Fail.bundle"];
    NSError *err1 = nil, *err2 = nil;
    check(![failB preflightAndReturnError:&err1] && err1 != nil && g_cferror_autoreleased == 1,
          "preflightAndReturnError autoreleases CFErrorRef");
    check(![failB loadAndReturnError:&err2] && err2 != nil && g_cferror_autoreleased == 2,
          "loadAndReturnError autoreleases CFErrorRef");
    check(![failB preflightAndReturnError:NULL] && ![failB loadAndReturnError:NULL],
          "preflight/load with NULL error pointer safe");
    check([failB principalClass] == Nil, "principalClass returns Nil when load fails even if class exists");
    [err1 release];
    [err2 release];
    check(g_cferror_live == 0, "no leaked CFErrorRef");

    /* 10. principalClass fallback to _firstClassInLoadableBundle & root class without +self */
    reset_counters();
    g_package_type = 'BNDL';
    g_mock_principal_name = "NonExistentPrincipalClass";
    g_mock_first_class_name = "MockRootPrincipal";
    g_class_names_count = 1;
    g_mock_exec_path = "/Bundles/Plug.bundle/Contents/MacOS/Plug";
    NSBundle *plugB = [NSBundle bundleWithPath:@"/Bundles/Plug.bundle"];
    check([plugB principalClass] == objc_lookUpClass("MockRootPrincipal"),
          "principalClass falls back to root class without +self");

    /* 11. _copyExecutableClassNames: nil executablePath, NULL classNames, and >0 classes */
    reset_counters();
    g_return_null_urls = 1;
    NSBundle *noExecB = [NSBundle bundleWithPath:@"/Bundles/NoExec.bundle"];
    unsigned int cc = 99;
    check([noExecB _copyExecutableClassNames:&cc] == NULL && cc == 0,
          "_copyExecutableClassNames returns NULL for nil executablePath");
    g_return_null_class_names = 1;
    [noExecB _postDidLoadNotification];
    check(g_notifs_posted == 1 && g_last_loaded_classes == 0,
          "_postDidLoadNotification handles nil executablePath safely");
    reset_counters();
    g_mock_exec_path = "/Bundles/TwoCls.bundle/Contents/MacOS/TwoCls";
    g_return_null_class_names = 1;
    NSBundle *twoClsB = [NSBundle bundleWithPath:@"/Bundles/TwoCls.bundle"];
    [twoClsB _postDidLoadNotification];
    check(g_notifs_posted == 1 && g_last_loaded_classes == 0,
          "_postDidLoadNotification handles NULL objc_copyClassNamesForImage safely");
    g_return_null_class_names = 0;
    g_class_names_count = 2;
    [twoClsB _postDidLoadNotification];
    check(g_notifs_posted == 2 && g_last_loaded_classes == 2,
          "_postDidLoadNotification posts exact class count");

    /* 12. _removeFromGlobalTables does not evict a newer owner registered at same path/id */
    reset_counters();
    g_mock_bundle_id = "com.test.same";
    g_mock_exec_path = "/Bundles/Same.bundle/Contents/MacOS/Same";
    NSBundle *bOld = [NSBundle bundleWithPath:@"/Bundles/Same.bundle"];
    [bOld _removeFromGlobalTables];
    check([NSBundle bundleWithIdentifier:@"com.test.same"] == nil,
          "_removeFromGlobalTables removes self when owner");
    NSBundle *bNew = [NSBundle bundleWithPath:@"/Bundles/Same.bundle"];
    [bOld _setIsRegistered:YES];
    [bOld _removeFromGlobalTables];
    check(bNew != bOld && [NSBundle bundleWithIdentifier:@"com.test.same"] == bNew &&
          [NSBundle bundleWithPath:@"/Bundles/Same.bundle"] == bNew,
          "_removeFromGlobalTables does not evict newer registered owner");
    [bNew _removeFromGlobalTables];
    check([NSBundle bundleWithIdentifier:@"com.test.same"] == nil,
          "_removeFromGlobalTables removes newer owner cleanly");

    /* Evicting a bundle removes it from imagePathToBundle so new classes resolve fresh */
    g_custom_image = "/Bundles/Evict.bundle/Contents/MacOS/Evict";
    g_mock_bundle_id = "com.test.evict";
    g_mock_exec_path = "/Bundles/Evict.bundle/Contents/MacOS/Evict";
    NSBundle *ev1 = [NSBundle bundleForClass:[MockClsEv1 class]];
    [ev1 _removeFromGlobalTables];
    NSBundle *ev2 = [NSBundle bundleForClass:[MockClsEv2 class]];
    check(ev1 != nil && ev2 != nil && ev1 != ev2,
          "_removeFromGlobalTables evicts imagePathToBundle entry");

    check(g_dead_messages == 0, "no unrecognized selectors");
    printf("PASS=%d FAIL=%d symlink_resolves=%ld cfbundle_creates=%ld cfurl_live=%ld cferror_live=%ld dead_msgs=%ld\n",
           g_pass, g_fail, g_symlink_resolves, g_cfbundle_creates, g_cfurl_live, g_cferror_live, g_dead_messages);
    return g_fail ? 1 : 0;
}
