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

// Compares localizations against the bundle's available localizations, picks the best preferred match, and looks up
// the key in the resolved localization's strings table (including .loctable and .stringsdict).
- (NSString *)localizedStringForKey:(NSString *)key value:(NSString *)value table:(NSString *)tableName localizations:(NSArray<NSString *> *)localizations
{
    if (!key)
        return value ?: @"";
    if ([localizations count] == 0)
        return [value length] ? value : key;

    NSArray *bundleLocalizations = [self localizations];
    NSMutableArray *matched = [NSMutableArray array];
    for (NSString *loc in localizations)
    {
        if (![loc isKindOfClass:[NSString class]])
            continue;
        NSString *canonLoc = DarlingCanonicalLocalization(loc);
        for (NSString *bLoc in bundleLocalizations)
        {
            if ([bLoc caseInsensitiveCompare:loc] == NSOrderedSame
                || (canonLoc && [DarlingCanonicalLocalization(bLoc) isEqualToString:canonLoc]))
            {
                if (![matched containsObject:bLoc])
                    [matched addObject:bLoc];
                break;
            }
        }
    }
    if ([matched count] == 0)
        return [value length] ? value : key;

    NSArray *preferred = [(NSArray *)CFBundleCopyPreferredLocalizationsFromArray((CFArrayRef)matched) autorelease];
    for (NSString *localization in preferred)
    {
        NSDictionary *strings = [self localizedStringsForTable:tableName localization:localization];
        id found = strings[key];
        if ([found isKindOfClass:[NSString class]])
            return found;
    }
    return [value length] ? value : key;
}

@end
