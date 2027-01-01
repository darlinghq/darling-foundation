// CFLAGS: -framework Foundation
// Copyright (C) 2026 Darling contributors
//
// -[NSBundle localizedStringForKey:value:table:localizations:] without a list and with an empty one, and
// -localizedStringForKey:value:table:localization:, which apps call at run time. The preferred language is set to German
// for this process only, so that it differs from English. The expected strings were read on macOS 26.
#import <Foundation/Foundation.h>
#include <stdio.h>
#include <stdlib.h>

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

int main(void)
{
    @autoreleasepool
    {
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
