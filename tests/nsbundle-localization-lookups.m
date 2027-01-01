// CFLAGS: -framework Foundation
// Copyright (C) 2026 Darling contributors
//
// -[NSBundle localizedStringForKey:value:table:localizations:] without a list and with an empty one, and
// -localizedStringForKey:value:table:localization:, which apps call at run time. The preferred language is set to German
// for this process only, so that it differs from English. The expected strings were read on macOS 26.
#import <Foundation/Foundation.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/wait.h>
#include <unistd.h>

@interface NSBundle (LocalizationLookupsTestDeclarations)
- (NSString *)localizedStringForKey:(NSString *)key value:(NSString *)value table:(NSString *)table localizations:(NSArray *)localizations;
- (NSString *)localizedStringForKey:(NSString *)key value:(NSString *)value table:(NSString *)table localization:(NSString *)localization;
@end

static int fails;

static void expect(const char *label, NSString *got, NSString *wanted)
{
    BOOL ok = [got isEqualToString:wanted];
    printf("%s %s: %s\n", ok ? "PASS" : "FAIL", label, [got UTF8String] ?: "(nil)");
    fails += !ok;
}

static void writeStrings(NSString *bundlePath, NSString *localization, NSString *strings)
{
    NSString *lproj = [bundlePath stringByAppendingFormat:@"/Contents/Resources/%@.lproj", localization];
    [[NSFileManager defaultManager] createDirectoryAtPath:lproj withIntermediateDirectories:YES attributes:nil error:NULL];
    [strings writeToFile:[lproj stringByAppendingPathComponent:@"Localizable.strings"] atomically:NO encoding:NSUTF8StringEncoding error:NULL];
}

// The second process: English is preferred.
static int english(NSString *root)
{
    CFPreferencesSetAppValue(CFSTR("AppleLanguages"), (CFArrayRef)@[@"en"], kCFPreferencesCurrentApplication);
    NSBundle *d = [NSBundle bundleWithPath:[root stringByAppendingPathComponent:@"D.bundle"]];
    NSBundle *base = [NSBundle bundleWithPath:[root stringByAppendingPathComponent:@"B.bundle"]];
    expect("D, no list, English preferred", [d localizedStringForKey:@"k" value:@"V" table:nil localizations:nil], @"D.de");
    expect("Base bundle, no list, English preferred", [base localizedStringForKey:@"k" value:@"V" table:nil localizations:nil], @"V");
    return fails != 0;
}

int main(int argc, char **argv)
{
    @autoreleasepool
    {
        if (argc > 1)
            return english([NSString stringWithUTF8String:argv[1]]);
        CFPreferencesSetAppValue(CFSTR("AppleLanguages"), (CFArrayRef)@[@"de"], kCFPreferencesCurrentApplication);

        const char *tmp = getenv("TMPDIR");
        NSString *root = [NSString stringWithFormat:@"%s/nsbundle-localization-lookups", tmp != NULL ? tmp : "/tmp"];
        [[NSFileManager defaultManager] removeItemAtPath:root error:NULL];
        NSString *path = [root stringByAppendingPathComponent:@"T.bundle"];
        writeStrings(path, @"en", @"\"k\" = \"S.en\";\n\"onlyen\" = \"S.en.only\";\n");
        writeStrings(path, @"de", @"\"k\" = \"S.de\";\n\"empty\" = \"\";\n");
        writeStrings(path, @"pt-BR", @"\"k\" = \"S.pt-BR\";\n");
        [@{@"CFBundleIdentifier": @"org.darlinghq.localization-lookups", @"CFBundleDevelopmentRegion": @"en"}
            writeToFile:[path stringByAppendingPathComponent:@"Contents/Info.plist"] atomically:NO];
        NSBundle *b = [NSBundle bundleWithPath:path];

        expect("no list takes the preferred language", [b localizedStringForKey:@"k" value:@"V" table:nil localizations:nil], @"S.de");
        expect("empty list", [b localizedStringForKey:@"k" value:@"V" table:nil localizations:@[]], @"S.en");
        expect("empty list, missing key", [b localizedStringForKey:@"zz" value:@"V" table:nil localizations:@[]], @"V");
        expect("list without a string", [b localizedStringForKey:@"k" value:@"V" table:nil localizations:@[@1]], @"S.en");
        expect("list order", [b localizedStringForKey:@"k" value:@"V" table:nil localizations:(@[@"pt-BR", @"de"])], @"S.pt-BR");

        // Region de, folders made in the order ja, fr, de: the fallback is the development region, not the first folder.
        NSString *dPath = [root stringByAppendingPathComponent:@"D.bundle"];
        for (NSString *localization in @[@"ja", @"fr", @"de"])
            writeStrings(dPath, localization, [NSString stringWithFormat:@"\"k\" = \"D.%@\";\n", localization]);
        [@{@"CFBundleIdentifier": @"org.darlinghq.localization-lookups.d", @"CFBundleDevelopmentRegion": @"de"}
            writeToFile:[dPath stringByAppendingPathComponent:@"Contents/Info.plist"] atomically:NO];
        // Base.lproj and de.lproj, region en: en counts as a localization although it has no folder.
        NSString *basePath = [root stringByAppendingPathComponent:@"B.bundle"];
        writeStrings(basePath, @"Base", @"\"k\" = \"B.Base\";\n");
        writeStrings(basePath, @"de", @"\"k\" = \"B.de\";\n");
        [@{@"CFBundleIdentifier": @"org.darlinghq.localization-lookups.b", @"CFBundleDevelopmentRegion": @"en"}
            writeToFile:[basePath stringByAppendingPathComponent:@"Contents/Info.plist"] atomically:NO];
        NSBundle *d = [NSBundle bundleWithPath:dPath], *base = [NSBundle bundleWithPath:basePath];
        expect("D, empty list", [d localizedStringForKey:@"k" value:@"V" table:nil localizations:@[]], @"D.de");
        expect("D, unmatched list", [d localizedStringForKey:@"k" value:@"V" table:nil localizations:@[@"xx"]], @"D.de");
        expect("Base bundle, no list", [base localizedStringForKey:@"k" value:@"V" table:nil localizations:nil], @"B.de");
        expect("Base bundle, empty list", [base localizedStringForKey:@"k" value:@"V" table:nil localizations:@[]], @"V");
        expect("Base bundle, unmatched list", [base localizedStringForKey:@"k" value:@"V" table:nil localizations:@[@"xx"]], @"V");
        expect("Base by name", [base localizedStringForKey:@"k" value:@"V" table:nil localization:@"Base"], @"B.Base");

        // A process reads the preferred languages once, so English needs a second one.
        fflush(stdout);
        pid_t child = fork();
        if (child == 0)
        {
            execl(argv[0], argv[0], [root fileSystemRepresentation], (char *)NULL);
            _exit(127);
        }
        int status = 0;
        BOOL reaped = child > 0 && waitpid(child, &status, 0) == child;
        fails += !reaped || status != 0;

        struct { const char *label; NSString *key, *value, *table, *localization, *wanted; } one[] = {
            {"en", @"k", @"V", nil, @"en", @"S.en"},
            {"de", @"k", @"V", nil, @"de", @"S.de"},
            {"pt-BR", @"k", @"V", nil, @"pt-BR", @"S.pt-BR"},
            {"unknown", @"k", @"V", nil, @"xx", @"V"},
            {"known language the bundle lacks", @"k", @"V", nil, @"fr", @"V"},
            {"region is not dropped", @"k", @"V", nil, @"de-AT", @"V"},
            {"underscore is not a hyphen", @"k", @"V", nil, @"pt_BR", @"V"},
            {"language does not find a region", @"k", @"V", nil, @"pt", @"V"},
            {"empty localization", @"k", @"V", nil, @"", @"V"},
            {"Base without Base.lproj", @"k", @"V", nil, @"Base", @"V"},
            {"missing key", @"zz", @"V", nil, @"de", @"V"},
            {"missing key, nil value", @"zz", nil, nil, @"de", @"zz"},
            {"missing key, empty value", @"zz", @"", nil, @"de", @"zz"},
            {"no fallback to another localization", @"onlyen", @"V", nil, @"de", @"V"},
            {"empty string", @"empty", @"V", nil, @"de", @""},
            {"nil key", nil, @"V", nil, @"de", @"V"},
            {"nil key, nil value", nil, nil, nil, @"de", @""},
            {"empty table name", @"k", @"V", @"", @"de", @"S.de"},
            {"named table", @"k", @"V", @"Localizable", @"de", @"S.de"},
            {"missing table", @"k", @"V", @"Absent", @"de", @"V"},
            {"missing table, nil value", @"k", nil, @"Absent", @"de", @"k"},
        };
        for (unsigned i = 0; i < sizeof one / sizeof *one; i++)
            expect(one[i].label, [b localizedStringForKey:one[i].key value:one[i].value table:one[i].table localization:one[i].localization], one[i].wanted);
        expect("nil localization is the ordinary lookup", [b localizedStringForKey:@"k" value:@"V" table:nil localization:nil],
               [b localizedStringForKey:@"k" value:@"V" table:nil]);

        [[NSFileManager defaultManager] removeItemAtPath:root error:NULL];
        printf("%s\n", fails ? "FAIL" : "PASS");
    }
    return fails != 0;
}
