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

// Small public methods of NSScanner, NSIndexPath, NSMutableData, NSOrthography, NSRunLoop and NSProxy that the
// headers declare and that were missing.

#import <Foundation/Foundation.h>
#include <ctype.h>
#include <stdlib.h>
#include <xlocale.h>

#pragma mark - NSScanner, NSIndexPath, NSMutableData, NSOrthography

@implementation NSScanner (DarlingHexFloatCompletions)

// Scans a hexadecimal floating-point number requiring the 0x or 0X prefix (with optional sign), after the characters to be skipped.
- (BOOL)_darlingScanHexDouble:(double *)result
{
    NSString *s = [self string];
    NSUInteger len = [s length];
    NSUInteger loc = [self scanLocation];
    NSCharacterSet *skip = [self charactersToBeSkipped];
    while (loc < len && [skip characterIsMember:[s characterAtIndex:loc]])
        loc++;
    NSUInteger endLoc = loc;
    while (endLoc < len)
    {
        unichar ch = [s characterAtIndex:endLoc];
        if (!((ch >= '0' && ch <= '9') || (ch >= 'a' && ch <= 'f') || (ch >= 'A' && ch <= 'F') ||
              ch == 'x' || ch == 'X' || ch == 'p' || ch == 'P' || ch == '+' || ch == '-' || ch == '.'))
            break;
        endLoc++;
    }
    NSUInteger span = endLoc - loc;
    if (span < 3)
        return NO;
    char stackBuf[256];
    char *buf = (span < sizeof(stackBuf)) ? stackBuf : malloc(span + 1);
    if (!buf)
        return NO;
    for (NSUInteger i = 0; i < span; i++)
        buf[i] = (char)[s characterAtIndex:loc + i];
    buf[span] = '\0';
    size_t signLength = (buf[0] == '+' || buf[0] == '-') ? 1 : 0;
    BOOL ok = (span >= signLength + 3 && buf[signLength] == '0' && (buf[signLength + 1] == 'x' || buf[signLength + 1] == 'X'));
    if (ok)
    {
        size_t digitsStart = signLength + 2;
        if (!(isxdigit((unsigned char)buf[digitsStart]) || (buf[digitsStart] == '.' && isxdigit((unsigned char)buf[digitsStart + 1]))))
            ok = NO;
    }
    double v = 0;
    size_t used = 0;
    if (ok)
    {
        char *end = NULL;
        v = strtod_l(buf, &end, (locale_t)NULL);
        used = (size_t)(end - buf);
        if (end == buf || used <= signLength + 2)
            ok = NO;
    }
    if (buf != stackBuf)
        free(buf);
    if (!ok)
        return NO;
    if (result)
        *result = v;
    [self setScanLocation:loc + used];
    return YES;
}

- (BOOL)scanHexDouble:(double *)result
{
    return [self _darlingScanHexDouble:result];
}

- (BOOL)scanHexFloat:(float *)result
{
    double d;
    if (![self _darlingScanHexDouble:&d])
        return NO;
    if (result)
        *result = (float)d;
    return YES;
}

@end

@implementation NSIndexPath (DarlingPublicCompletions)

- (void)getIndexes:(NSUInteger *)indexes range:(NSRange)positionRange
{
    NSUInteger selfLen = [self length];
    if (positionRange.location > selfLen || positionRange.length > selfLen - positionRange.location)
        [NSException raise:NSRangeException format:@"Range %@ out of bounds for index path of length %lu", NSStringFromRange(positionRange), (unsigned long)selfLen];
    for (NSUInteger i = 0; i < positionRange.length; i++)
        indexes[i] = [self indexAtPosition:positionRange.location + i];
}

@end

@implementation NSMutableData (DarlingPublicCompletions)

- (BOOL)compressUsingAlgorithm:(NSDataCompressionAlgorithm)algorithm error:(NSError **)error
{
    NSData *result = [self compressedDataUsingAlgorithm:algorithm error:error];
    if (!result)
        return NO;
    [self setData:result];
    return YES;
}

- (BOOL)decompressUsingAlgorithm:(NSDataCompressionAlgorithm)algorithm error:(NSError **)error
{
    NSData *result = [self decompressedDataUsingAlgorithm:algorithm error:error];
    if (!result)
        return NO;
    [self setData:result];
    return YES;
}

@end

@implementation NSOrthography (DarlingPublicCompletions)

static BOOL DarlingIsAlphaScriptSubtag(NSString *subtag)
{
    if ([subtag length] != 4)
        return NO;
    for (NSUInteger i = 0; i < 4; i++)
    {
        unichar ch = [subtag characterAtIndex:i];
        if (!((ch >= 'a' && ch <= 'z') || (ch >= 'A' && ch <= 'Z')))
            return NO;
    }
    return YES;
}

// The dominant script by language, honoring explicit script and region subtags where relevant; Latin otherwise.
+ (instancetype)defaultOrthographyForLanguage:(NSString *)language
{
    if (language == nil)
        return nil;
    NSArray *parts = [language componentsSeparatedByCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"-_"]];
    NSString *code = [[parts firstObject] lowercaseString];
    NSString *script = nil;
    NSString *region = nil;
    for (NSUInteger i = 1; i < [parts count]; i++)
    {
        NSString *part = parts[i];
        if (script == nil && DarlingIsAlphaScriptSubtag(part))
            script = [NSString stringWithFormat:@"%@%@", [[part substringToIndex:1] uppercaseString], [[part substringFromIndex:1] lowercaseString]];
        else if (region == nil && [part length] == 2)
            region = [part uppercaseString];
    }
    if (script == nil && [code isEqualToString:@"zh"] &&
        ([region isEqualToString:@"TW"] || [region isEqualToString:@"HK"] || [region isEqualToString:@"MO"]))
        script = @"Hant";
    if (script == nil)
    {
        NSDictionary *scripts = @{@"ru": @"Cyrl", @"uk": @"Cyrl", @"bg": @"Cyrl", @"sr": @"Cyrl", @"mk": @"Cyrl", @"be": @"Cyrl",
            @"kk": @"Cyrl", @"ky": @"Cyrl", @"mn": @"Cyrl", @"tg": @"Cyrl",
            @"ar": @"Arab", @"fa": @"Arab", @"ur": @"Arab", @"ps": @"Arab", @"he": @"Hebr", @"iw": @"Hebr", @"yi": @"Hebr",
            @"el": @"Grek", @"zh": @"Hans", @"ja": @"Jpan", @"ko": @"Kore", @"hi": @"Deva", @"mr": @"Deva", @"ne": @"Deva",
            @"th": @"Thai", @"bn": @"Beng", @"ta": @"Taml", @"te": @"Telu", @"kn": @"Knda", @"ml": @"Mlym",
            @"gu": @"Gujr", @"pa": @"Guru", @"or": @"Orya", @"si": @"Sinh", @"my": @"Mymr", @"km": @"Khmr", @"lo": @"Laoo",
            @"ka": @"Geor", @"hy": @"Armn", @"am": @"Ethi", @"ti": @"Ethi"};
        script = scripts[code] ?: @"Latn";
    }
    return [self orthographyWithDominantScript:script languageMap:@{script: @[language]}];
}

@end


#pragma mark - NSRunLoop, NSProxy

@implementation NSRunLoop (DarlingPublicCompletions)

// Documented as having no effect on the receiver's behavior in current systems.
- (void)configureAsServer
{
}

@end

@implementation NSProxy (DarlingPublicCompletions)

// Garbage collection no longer exists; the method is declared for source compatibility and does nothing.
- (void)finalize
{
}

@end
