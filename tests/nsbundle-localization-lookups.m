// CFLAGS: -framework Foundation
// Copyright (C) 2026 Darling contributors
//
// -[NSBundle localizedStringForKey:value:table:localizations:] without a list and with an empty one. The preferred
// language is set to German for this process only, so that both differ from English. The expected strings were read on
// macOS 26.
#import <Foundation/Foundation.h>
#include <stdio.h>
#include <stdlib.h>

@interface NSBundle (LocalizationLookupsTestDeclarations)
- (NSString *)localizedStringForKey:(NSString *)key value:(NSString *)value table:(NSString *)table localizations:(NSArray *)localizations;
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

        [[NSFileManager defaultManager] removeItemAtPath:root error:NULL];
        printf("%s\n", fails ? "FAIL" : "PASS");
    }
    return fails != 0;
}
