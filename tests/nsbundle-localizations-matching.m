// Copyright (C) 2026 Darling contributors
//
// -[NSBundle localizedStringForKey:value:table:localizations:] reads the table of the localization that
// +preferredLocalizationsFromArray:forPreferences: puts first for the given localizations: script, region and the old
// names of localizations count, not only the language. The expected localizations were read on macOS 26.7.3.
#import <Foundation/Foundation.h>
#include <objc/runtime.h>
#include <stdio.h>
#include <stdlib.h>

@interface NSBundle (LocalizationsTestDeclaration)
- (NSString *)localizedStringForKey:(NSString *)key value:(NSString *)value table:(NSString *)table localizations:(NSArray *)localizations;
@end

static int fails;

// A bundle with these localizations; the string "k" of each is the name of the localization.
static NSBundle *makeBundle(NSString *root, NSString *name, NSArray *localizations)
{
    NSString *path = [root stringByAppendingPathComponent:name];
    for (NSString *localization in localizations)
    {
        NSString *lproj = [path stringByAppendingFormat:@"/Contents/Resources/%@.lproj", localization];
        [[NSFileManager defaultManager] createDirectoryAtPath:lproj withIntermediateDirectories:YES attributes:nil error:NULL];
        [[NSString stringWithFormat:@"\"k\" = \"%@\";\n", localization] writeToFile:[lproj stringByAppendingPathComponent:@"Localizable.strings"]
                                                                        atomically:NO encoding:NSUTF8StringEncoding error:NULL];
    }
    [@{@"CFBundleIdentifier": name, @"CFBundleDevelopmentRegion": @"en"} writeToFile:[path stringByAppendingPathComponent:@"Contents/Info.plist"] atomically:NO];
    return [NSBundle bundleWithPath:path];
}

// wanted: "given=expected" pairs; several given localizations are separated by commas.
static void checkLookups(NSBundle *bundle, NSString *wanted)
{
    for (NSString *pair in [wanted componentsSeparatedByString:@" "])
    {
        NSArray *parts = [pair componentsSeparatedByString:@"="];
        NSString *string = [bundle localizedStringForKey:@"k" value:@"value" table:nil localizations:[parts[0] componentsSeparatedByString:@","]];
        BOOL ok = [string isEqualToString:parts[1]];
        printf("%s %s: %s\n", ok ? "PASS" : "FAIL", [pair UTF8String], [string UTF8String]);
        if (!ok)
            fails++;
    }
}

// Entries that are not strings do no harm: without a string among them the ordinary lookup is used.
static void checkOtherObjects(NSBundle *bundle)
{
    NSString *ordinary = [bundle localizedStringForKey:@"k" value:@"value" table:nil];
    for (id other in @[@1, [NSNull null], @[@"fr"], [NSData data], [NSDate date]])
    {
        NSString *alone = nil, *last = nil;
        @try
        {
            alone = [bundle localizedStringForKey:@"k" value:@"value" table:nil localizations:@[other]];
            last = [bundle localizedStringForKey:@"k" value:@"value" table:nil localizations:@[@"fr", other]];
        }
        @catch (NSException *exception)
        {
        }
        BOOL ok = [alone isEqualToString:ordinary] && [last isEqualToString:@"fr"];
        printf("%s %s: %s, after fr: %s\n", ok ? "PASS" : "FAIL", object_getClassName(other), [alone UTF8String] ?: "raised", [last UTF8String] ?: "raised");
        if (!ok)
            fails++;
    }
}

int main(void)
{
    @autoreleasepool
    {
        const char *tmp = getenv("TMPDIR");
        NSString *root = [NSString stringWithFormat:@"%s/nsbundle-localizations-matching", tmp != NULL ? tmp : "/tmp"];
        [[NSFileManager defaultManager] removeItemAtPath:root error:NULL];
        checkLookups(makeBundle(root, @"new.bundle", @[@"en", @"en-GB", @"fr", @"zh-Hans", @"zh-Hant", @"pt-BR", @"pt-PT", @"sr", @"sr-Latn"]),
              @"fr=fr xx,fr=fr fr-CA=fr FR=fr en-GB=en-GB en-US=en en-AU=en-GB zh=zh-Hans zh-CN=zh-Hans zh-Hans-CN=zh-Hans "
              @"zh-TW=zh-Hant zh-HK=zh-Hant zh-Hant=zh-Hant pt=pt-BR pt-BR=pt-BR pt-PT=pt-PT pt-AO=pt-PT sr=sr sr-Cyrl=sr "
              @"sr-Latn-RS=sr-Latn it=en");
        checkLookups(makeBundle(root, @"old.bundle", @[@"English", @"French", @"zh_TW", @"zh_CN", @"nb"]),
              @"en=English fr=French zh-TW=zh_TW zh-Hant=zh_TW zh-Hans=zh_CN zh=zh_CN nb=nb no=nb nn=nb");
        checkOtherObjects(makeBundle(root, @"other.bundle", @[@"en", @"fr"]));
        [[NSFileManager defaultManager] removeItemAtPath:root error:NULL];
        printf("%s\n", fails ? "FAIL" : "PASS");
    }
    return fails != 0;
}
