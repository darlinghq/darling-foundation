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

// The strings table is that of the localization which +preferredLocalizationsFromArray:forPreferences: puts first when the
// given localizations are the preferences; with no list the user's preferred languages are, whatever the main bundle is
// localized in. The key is looked up only in that table: a key missing there gives the value (or the key when the value is
// empty), without trying another localization. An empty list, and one that matches nothing, gets English if the bundle
// has it, otherwise the development localization. A bundle with English and another development region was not measured.
// QUIRK: the documentation of this method is brief; this is what macOS 26 does (black-box probe, evidence tier 2;
// the method does not exist in Mac OS X 10.14.4). Tests: tests/nsbundle-completions.m,
// tests/nsbundle-localizations-matching.m, tests/nsbundle-localization-lookups.m
- (NSString *)localizedStringForKey:(NSString *)key value:(NSString *)value table:(NSString *)tableName localizations:(NSArray<NSString *> *)localizations
{
    if (!key)
        return value ?: @"";

    // An entry that is not a string is skipped, as it names no localization.
    NSMutableArray *preferences = [NSMutableArray arrayWithCapacity:[localizations count]];
    for (id localization in localizations ?: [NSLocale preferredLanguages])
    {
        if ([localization isKindOfClass:[NSString class]])
            [preferences addObject:localization];
    }

    // The class method falls back to the first entry, and -localizations is in directory order: the development
    // localization goes first, so that it is the fallback.
    NSMutableArray *available = [NSMutableArray arrayWithArray:[self localizations]];
    NSString *development = [self developmentLocalization];
    if ([available containsObject:development])
    {
        [available removeObject:development];
        [available insertObject:development atIndex:0];
    }

    NSString *match = [[NSBundle preferredLocalizationsFromArray:available forPreferences:preferences] firstObject];
    if (match)
        return [self localizedStringForKey:key value:value table:tableName localization:match];
    return [self localizedStringForKey:key value:value table:tableName];
}

// One localization by its exact name, with no matching of regions or scripts and no fallback: a localization or a key that
// is not there gives the value, or the key when the value is empty. Without a localization this is the ordinary lookup.
// QUIRK: private on macOS, and apps call it at run time. Black-box probe of macOS 26 by name, results only (evidence
// tier 2). Test: tests/nsbundle-localization-lookups.m
- (NSString *)localizedStringForKey:(NSString *)key value:(NSString *)value table:(NSString *)tableName localization:(NSString *)localizationName
{
    if (!localizationName)
        return [self localizedStringForKey:key value:value table:tableName];
    if (!key)
        return value ?: @"";

    id found = [[self localizedStringsForTable:tableName localization:localizationName] objectForKey:key];
    if ([found isKindOfClass:[NSString class]])
        return found;
    return [value length] ? value : key;
}

@end
