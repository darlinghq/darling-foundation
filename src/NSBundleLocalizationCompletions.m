/*
 This file is part of Darling.

 Copyright (C) 2026 Darling Team

 Darling is free software: you can redistribute it and/or modify
 it under the terms of the GNU General Public License as published by
 the Free Software Foundation, either version 3 of the License, or
 (at your option) any later version.

 Darling is distributed in the hope that it will be useful,
 but WITHOUT ANY WARRANTY; without even the implied warranty of
 MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 GNU General Public License for more details.

 You should have received a copy of the GNU General Public License
 along with Darling.  If not, see <http://www.gnu.org/licenses/>.
*/

// NSBundle localisation and resource lookup methods that the public headers declare and that were missing.
// Behaviour follows the header documentation.

#import <Foundation/Foundation.h>

@interface NSBundle (DarlingLocalizedTable)
- (NSDictionary *)localizedStringsForTable:(NSString *)tableName localization:(NSString *)localizationName;
@end

static NSString *DarlingCanonicalLocalization(NSString *loc)
{
    return [(NSString *)CFLocaleCreateCanonicalLanguageIdentifierFromString(kCFAllocatorDefault, (CFStringRef)loc) autorelease];
}

@implementation NSBundle (DarlingPublicCompletions)

+ (NSURL *)URLForResource:(NSString *)name withExtension:(NSString *)ext subdirectory:(NSString *)subpath inBundleWithURL:(NSURL *)bundleURL
{
    return [[NSBundle bundleWithURL:bundleURL] URLForResource:name withExtension:ext subdirectory:subpath];
}

+ (NSArray *)URLsForResourcesWithExtension:(NSString *)ext subdirectory:(NSString *)subpath inBundleWithURL:(NSURL *)bundleURL
{
    return [[NSBundle bundleWithURL:bundleURL] URLsForResourcesWithExtension:ext subdirectory:subpath];
}

// The directory is the bundle (or plain resource directory) to look in.
+ (NSString *)pathForResource:(NSString *)name ofType:(NSString *)ext inDirectory:(NSString *)bundlePath
{
    return [[NSBundle bundleWithPath:bundlePath] pathForResource:name ofType:ext];
}

+ (NSArray *)preferredLocalizationsFromArray:(NSArray *)localizationsArray forPreferences:(NSArray *)preferencesArray
{
    return [(NSArray *)CFBundleCopyLocalizationsForPreferences((CFArrayRef)localizationsArray, (CFArrayRef)preferencesArray) autorelease];
}

- (NSAttributedString *)localizedAttributedStringForKey:(NSString *)key value:(NSString *)value table:(NSString *)tableName
{
    NSString *str = [self localizedStringForKey:key value:value table:tableName];
    return [[[NSAttributedString alloc] initWithString:str ?: @""] autorelease];
}

// The first of the given localizations that the bundle has decides which strings table is read; the given order is the
// order of preference, not the system's. A localization names a bundle one when the identifiers are equal ignoring case
// and the difference between "_" and "-", or when only its language part equals the bundle's ("fr_FR" and "fr-CA" use
// "fr"). The key is looked up only in that table: a key missing there gives the value (or the key when the value is
// empty), without trying the next localization. With no localizations, or none the bundle has, the ordinary lookup
// through the bundle's own preferred localizations is used.
// QUIRK: the documentation of this method is brief; this is what macOS 26.7.3 does (black-box probe, evidence tier 2;
// the method does not exist in Mac OS X 10.14.4). Test: tests/nsbundle-completions.m
- (NSString *)localizedStringForKey:(NSString *)key value:(NSString *)value table:(NSString *)tableName localizations:(NSArray<NSString *> *)localizations
{
    if (!key)
        return value ?: @"";

    NSArray *bundleLocalizations = [self localizations];
    for (NSString *loc in localizations)
    {
        if (![loc isKindOfClass:[NSString class]])
            continue;
        NSString *wanted = [loc stringByReplacingOccurrencesOfString:@"_" withString:@"-"];
        NSString *wantedLanguage = [[wanted componentsSeparatedByString:@"-"] firstObject];
        NSString *match = nil;
        for (NSString *bLoc in bundleLocalizations)
        {
            NSString *have = [bLoc stringByReplacingOccurrencesOfString:@"_" withString:@"-"];
            if ([have caseInsensitiveCompare:wanted] == NSOrderedSame)
            {
                match = bLoc;
                break;
            }
            if (!match && [[[have componentsSeparatedByString:@"-"] firstObject] caseInsensitiveCompare:wantedLanguage] == NSOrderedSame)
                match = bLoc;
        }
        if (match)
        {
            id found = [[self localizedStringsForTable:tableName localization:match] objectForKey:key];
            if ([found isKindOfClass:[NSString class]])
                return found;
            return [value length] ? value : key;
        }
    }
    return [self localizedStringForKey:key value:value table:tableName];
}

@end
