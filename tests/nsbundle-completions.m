// Copyright (C) 2026 Darling Team
//
// Guest test: NSBundle localisation and in-bundle resource lookups, NSUserDefaults forced-value queries.
#import <Foundation/Foundation.h>
static int fails, checks;
#define CK(c, ...) do { checks++; if (!(c)) { fails++; printf("FAIL line %d: ", __LINE__); printf(__VA_ARGS__); printf("\n"); } } while (0)

int main(void)
{
    setvbuf(stdout, NULL, _IONBF, 0);
    @autoreleasepool {
        NSFileManager *fm = [NSFileManager defaultManager];
        NSString *root = [NSTemporaryDirectory() stringByAppendingPathComponent:@"selmisc-bundle"];
        [fm removeItemAtPath:root error:NULL];
        NSString *bundlePath = [root stringByAppendingPathComponent:@"T.bundle"];
        NSString *res = [bundlePath stringByAppendingPathComponent:@"Contents/Resources"];
        [fm createDirectoryAtPath:[res stringByAppendingPathComponent:@"en.lproj"] withIntermediateDirectories:YES attributes:nil error:NULL];
        [fm createDirectoryAtPath:[res stringByAppendingPathComponent:@"fr.lproj"] withIntermediateDirectories:YES attributes:nil error:NULL];
        [fm createDirectoryAtPath:[res stringByAppendingPathComponent:@"de.lproj"] withIntermediateDirectories:YES attributes:nil error:NULL];
        [@"\"k\" = \"auf deutsch\";\n" writeToFile:[res stringByAppendingPathComponent:@"de.lproj/Localizable.strings"] atomically:NO encoding:NSUTF8StringEncoding error:NULL];
        [@{@"CFBundleIdentifier": @"t.bundle", @"CFBundleName": @"T"} writeToFile:[bundlePath stringByAppendingPathComponent:@"Contents/Info.plist"] atomically:NO];
        [@"hello" writeToFile:[res stringByAppendingPathComponent:@"a.txt"] atomically:NO encoding:NSUTF8StringEncoding error:NULL];
        [@"\"k\" = \"in english\";\n\"onlyen\" = \"only english\";\n" writeToFile:[res stringByAppendingPathComponent:@"en.lproj/Localizable.strings"] atomically:NO encoding:NSUTF8StringEncoding error:NULL];
        [@"\"k\" = \"en francais\";\n" writeToFile:[res stringByAppendingPathComponent:@"fr.lproj/Localizable.strings"] atomically:NO encoding:NSUTF8StringEncoding error:NULL];
        NSDictionary *loctable = @{
            @"en": @{@"lt_key": @"loctable en"},
            @"fr": @{@"lt_key": @"loctable fr"}
        };
        [loctable writeToFile:[res stringByAppendingPathComponent:@"Extra.loctable"] atomically:NO];
        NSURL *bURL = [NSURL fileURLWithPath:bundlePath];
        // NSBundle
        CK([[NSBundle URLForResource:@"a" withExtension:@"txt" subdirectory:nil inBundleWithURL:bURL] isFileURL], "URLForResource inBundleWithURL");
        CK([[NSBundle URLsForResourcesWithExtension:@"txt" subdirectory:nil inBundleWithURL:bURL] count] == 1, "URLsForResources inBundleWithURL");
        CK([[NSBundle pathForResource:@"a" ofType:@"txt" inDirectory:bundlePath] hasSuffix:@"a.txt"], "pathForResource inDirectory");
        NSArray *pl = [NSBundle preferredLocalizationsFromArray:@[@"en", @"fr"] forPreferences:@[@"fr"]];
        CK([pl count] == 1 && [pl[0] isEqual:@"fr"], "preferredLocalizationsFromArray");
        NSBundle *b = [NSBundle bundleWithPath:bundlePath];
        NSArray *frOnly = @[@"fr"], *deFr = @[@"de", @"fr"], *frEn = @[@"fr", @"en"], *enOnly = @[@"en"];
        NSString *nilKey = nil;
        CK([[b localizedStringForKey:@"k" value:@"dflt" table:nil localizations:frOnly] isEqualToString:@"en francais"], "localized string single localization");
        // Observed on macOS 26.7.3: the first localization of the array that the bundle has is used, in the order given.
        CK([[b localizedStringForKey:@"k" value:@"dflt" table:nil localizations:deFr] isEqualToString:@"auf deutsch"], "localized string uses the first localization the bundle has");
        CK([[b localizedStringForKey:@"k" value:@"dflt" table:nil localizations:(@[@"xx", @"fr"])] isEqualToString:@"en francais"], "localized string skips localizations the bundle lacks");
        CK([[b localizedStringForKey:@"k" value:@"dflt" table:nil localizations:frEn] isEqualToString:@"en francais"], "localized string follows the order given");
        CK([[b localizedStringForKey:@"k" value:@"dflt" table:nil localizations:enOnly] isEqualToString:@"in english"], "localized string in english");
        CK([[b localizedStringForKey:@"k" value:@"dflt" table:nil localizations:@[@"fr_FR"]] isEqualToString:@"en francais"] && [[b localizedStringForKey:@"k" value:@"dflt" table:nil localizations:@[@"fr-CA"]] isEqualToString:@"en francais"] && [[b localizedStringForKey:@"k" value:@"dflt" table:nil localizations:@[@"FR"]] isEqualToString:@"en francais"], "region and case variants of a localization");
        CK([[b localizedStringForKey:@"onlyen" value:@"dflt" table:nil localizations:frEn] isEqualToString:@"dflt"], "a key missing from the chosen localization is not looked up in the next");
        CK([[b localizedStringForKey:@"lt_key" value:@"dflt" table:@"Extra" localizations:frOnly] isEqualToString:@"loctable fr"], "localized string loctable");
        CK([[b localizedStringForKey:@"k" value:@"dflt" table:nil localizations:@[]] isEqualToString:[b localizedStringForKey:@"k" value:@"dflt" table:nil]], "empty localizations agree with the ordinary lookup when English is preferred");
        CK([[b localizedStringForKey:@"k" value:@"dflt" table:nil localizations:@[@"cs"]] isEqualToString:[b localizedStringForKey:@"k" value:@"dflt" table:nil]], "unmatched localizations use the ordinary lookup");
        CK([[b localizedStringForKey:@"zz" value:@"dflt" table:nil localizations:@[@"cs"]] isEqualToString:@"dflt"], "unmatched localizations and a missing key give the value");
        CK([[b localizedStringForKey:@"zz" value:@"dflt" table:nil localizations:enOnly] isEqualToString:@"dflt"], "missing key returns value");
        CK([[b localizedStringForKey:@"zz" value:@"" table:nil localizations:enOnly] isEqualToString:@"zz"], "empty value returns key");
        CK([[b localizedStringForKey:@"zz" value:nil table:nil localizations:enOnly] isEqualToString:@"zz"], "nil value returns key");
        CK([[b localizedStringForKey:nilKey value:@"dflt" table:nil localizations:enOnly] isEqualToString:@"dflt"], "nil key returns value");
        CK([[b localizedStringForKey:nilKey value:nil table:nil localizations:enOnly] isEqualToString:@""], "nil key and nil value returns empty");
        CK([[[b localizedAttributedStringForKey:@"nokey" value:@"fallback" table:nil] string] isEqualToString:@"fallback"], "localizedAttributedString");
        // NSUserDefaults
        CK(![[NSUserDefaults standardUserDefaults] objectIsForcedForKey:@"darling.selmisc.unforced"] && ![[NSUserDefaults standardUserDefaults] objectIsForcedForKey:@"darling.selmisc.unforced" inDomain:@"darling.selmisc"], "objectIsForcedForKey");
        NSUserDefaults *suite = [[[NSUserDefaults alloc] initWithSuiteName:@"darling.selmisc.suite"] autorelease];
        CK(![suite objectIsForcedForKey:@"darling.selmisc.unforced"], "suite objectIsForcedForKey");
        [fm removeItemAtPath:root error:NULL];
        printf("%s: %d checks, %d failures\n%s\n", "nsbundle-completions", checks, fails, fails ? "FAIL" : "PASS");
    }
    return fails != 0;
}
