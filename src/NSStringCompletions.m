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

// NSString: validated-format initialisers and constructors, and -variantFittingPresentationWidth:, from the public
// header documentation.

#import <Foundation/Foundation.h>
#import <stdarg.h>
#import <string.h>

// Conversion tokens ("d", "ld", "@", ...) of a format string, without flags, width, precision or argument positions.
// nil when a '%' is not followed by a complete specification.
static NSArray *DarlingFormatTokens(NSString *format)
{
    NSMutableArray *tokens = [NSMutableArray array];
    NSUInteger n = [format length];
    for (NSUInteger i = 0; i < n; i++)
    {
        if ([format characterAtIndex:i] != '%')
            continue;
        i++;
        if (i < n && [format characterAtIndex:i] == '%')
            continue;
        NSMutableString *token = [NSMutableString string];
        BOOL done = NO;
        for (; i < n && !done; i++)
        {
            unichar c = [format characterAtIndex:i];
            if (c != 0 && c < 128 && strchr("0123456789.-+ #*$'", (int)c))
                continue;
            [token appendFormat:@"%C", c];
            if (!(c < 128 && strchr("hlqLzjtI", (int)c)))
            {
                done = YES;
                i--;
            }
        }
        if (!done)
            return nil;
        [tokens addObject:token];
    }
    return tokens;
}

// The format is valid when every conversion it uses (length modifier plus conversion character) also occurs in the
// valid-specifier string. QUIRK: the documentation says only that the format must contain no specifier outside the
// ones listed; matching conversions by token, ignoring flags/width/precision, is an inference. Evidence tier:
// inference. Test: tests/nsstring-validated-format.m
static BOOL DarlingFormatIsValid(NSString *format, NSString *valid, NSError **error)
{
    NSArray *used = DarlingFormatTokens(format);
    NSArray *allowed = DarlingFormatTokens(valid);
    BOOL ok = used != nil && allowed != nil;
    for (NSString *t in used)
        if (ok && ![allowed containsObject:t])
            ok = NO;
    if (!ok && error)
        *error = [NSError errorWithDomain:NSCocoaErrorDomain code:NSFormattingError userInfo:@{
            NSLocalizedDescriptionKey: @"The format contains a specifier that is not allowed.",
            NSDebugDescriptionErrorKey: [NSString stringWithFormat:@"format '%@' is not covered by '%@'", format, valid]}];
    return ok;
}

@implementation NSString (NSStringValidatedFormat)

- (instancetype)initWithValidatedFormat:(NSString *)format validFormatSpecifiers:(NSString *)valid locale:(id)locale arguments:(va_list)args error:(NSError **)error
{
    if (error)
        *error = nil;
    if (!DarlingFormatIsValid(format, valid, error))
    {
        [self release];
        return nil;
    }
    return [self initWithFormat:format locale:locale arguments:args];
}

- (instancetype)initWithValidatedFormat:(NSString *)format validFormatSpecifiers:(NSString *)valid arguments:(va_list)args error:(NSError **)error
{
    return [self initWithValidatedFormat:format validFormatSpecifiers:valid locale:nil arguments:args error:error];
}

- (instancetype)initWithValidatedFormat:(NSString *)format validFormatSpecifiers:(NSString *)valid error:(NSError **)error, ...
{
    va_list args;
    va_start(args, error);
    id result = [self initWithValidatedFormat:format validFormatSpecifiers:valid locale:nil arguments:args error:error];
    va_end(args);
    return result;
}

- (instancetype)initWithValidatedFormat:(NSString *)format validFormatSpecifiers:(NSString *)valid locale:(id)locale error:(NSError **)error, ...
{
    va_list args;
    va_start(args, error);
    id result = [self initWithValidatedFormat:format validFormatSpecifiers:valid locale:locale arguments:args error:error];
    va_end(args);
    return result;
}

+ (instancetype)stringWithValidatedFormat:(NSString *)format validFormatSpecifiers:(NSString *)valid error:(NSError **)error, ...
{
    va_list args;
    va_start(args, error);
    id result = [[[self alloc] initWithValidatedFormat:format validFormatSpecifiers:valid locale:nil arguments:args error:error] autorelease];
    va_end(args);
    return result;
}

+ (instancetype)localizedStringWithValidatedFormat:(NSString *)format validFormatSpecifiers:(NSString *)valid error:(NSError **)error, ...
{
    va_list args;
    va_start(args, error);
    id result = [[[self alloc] initWithValidatedFormat:format validFormatSpecifiers:valid locale:[NSLocale currentLocale] arguments:args error:error] autorelease];
    va_end(args);
    return result;
}

// QUIRK: the width variants come from a localization table (stringsdict "NSStringVariableWidthRuleType"), which this
// Foundation does not read. A string is therefore its own best fit, for every width. Evidence tier: inference.
// Test: tests/nsstring-validated-format.m
- (NSString *)variantFittingPresentationWidth:(NSInteger)width
{
    return [[self copy] autorelease];
}

@end

@implementation NSMutableString (NSMutableStringCStringInitialisers)

// The placeholder behind +[NSMutableString alloc] lacks the deprecated C-string initialisers that the immutable
// placeholder has; the string is decoded with the default C-string encoding.
- (instancetype)initWithCString:(const char *)bytes length:(NSUInteger)length
{
    return [self initWithBytes:bytes length:length encoding:[NSString defaultCStringEncoding]];
}

- (instancetype)initWithCString:(const char *)bytes
{
    return [self initWithCString:bytes length:strlen(bytes)];
}

@end

@implementation NSString (NSStringPathCompletion)

// Filename completion. The receiver is split into a directory part and a name prefix; the matches are the entries of
// that directory whose names begin with the prefix (case-insensitively unless caseSensitive), restricted to the given
// path extensions when filterTypes is non-nil. Paths are returned in the spelling of the receiver (no "./" is added
// for a bare name, a leading "~" is kept), the output name is the longest common prefix of the matches, with a trailing
// slash when the only match is a directory, and the result is the number of matches. QUIRK: ordering of the matches
// (sorted by name) and the slash for a single directory match are inferences; the documentation names neither.
// Evidence tier: inference. Test: tests/nsstring-path-completion.m
- (NSUInteger)completePathIntoString:(NSString **)outputName caseSensitive:(BOOL)flag matchesIntoArray:(NSArray **)outputArray filterTypes:(NSArray *)filterTypes
{
    NSString *dir = [self stringByDeletingLastPathComponent];
    NSString *prefix = [self lastPathComponent];
    if ([self hasSuffix:@"/"])
    {
        dir = self;
        prefix = @"";
    }
    NSString *listing = [dir length] ? [dir stringByExpandingTildeInPath] : @".";
    NSStringCompareOptions opts = flag ? 0 : NSCaseInsensitiveSearch;
    NSMutableArray *matches = [NSMutableArray array];
    NSArray *names = [[NSFileManager defaultManager] contentsOfDirectoryAtPath:listing error:NULL];
    for (NSString *name in [names sortedArrayUsingSelector:@selector(compare:)])
    {
        if ([prefix length] && [name rangeOfString:prefix options:(opts | NSAnchoredSearch)].location == NSNotFound)
            continue;
        if (filterTypes)
        {
            BOOL ext = NO;
            for (NSString *type in filterTypes)
                if ([[name pathExtension] caseInsensitiveCompare:type] == NSOrderedSame)
                    ext = YES;
            if (!ext)
                continue;
        }
        [matches addObject:[dir length] ? [dir stringByAppendingPathComponent:name] : name];
    }
    if (outputArray)
        *outputArray = matches;
    if (outputName)
    {
        NSString *common = nil;
        for (NSString *m in matches)
            common = common ? [common commonPrefixWithString:m options:opts] : m;
        BOOL isDir = NO;
        NSString *check = [common stringByExpandingTildeInPath];
        if ([matches count] == 1 && [[NSFileManager defaultManager] fileExistsAtPath:check isDirectory:&isDir] && isDir)
            common = [common stringByAppendingString:@"/"];
        *outputName = common;
    }
    return [matches count];
}

@end

static NSString *DarlingDecodeLossyUTF8(NSData *data, NSString *substitution)
{
    NSMutableString *out = [NSMutableString string];
    const uint8_t *p = [data bytes];
    NSUInteger n = [data length], i = 0;
    while (i < n)
    {
        uint8_t b = p[i];
        int len = b < 0x80 ? 1 : (b >> 5) == 6 ? 2 : (b >> 4) == 14 ? 3 : (b >> 3) == 30 ? 4 : 0;
        BOOL ok = len && i + len <= n;
        for (int k = 1; ok && k < len; k++)
            ok = (p[i + k] & 0xC0) == 0x80;
        if (ok)
        {
            NSString *s = [[NSString alloc] initWithBytes:p + i length:len encoding:NSUTF8StringEncoding];
            if (s)
            {
                [out appendString:s];
                [s release];
                i += len;
                continue;
            }
        }
        [out appendString:substitution];
        i++;
    }
    return [[out copy] autorelease];
}

@implementation NSString (NSStringEncodingDetection)

// Detection order: a byte order mark; then the suggested encodings; then, unless only the suggested ones are allowed,
// UTF-8, ASCII, Windows-1252 (when the data comes from Windows) or Mac Roman, and ISO Latin 1. Disallowed encodings are
// skipped everywhere. When no encoding converts the data and lossy conversion is allowed (the default) the data is
// decoded as UTF-8 with invalid bytes replaced by the substitution string (U+FFFD by default); otherwise 0 is returned.
// QUIRK: the documentation lists the options but not the order, and Mac Roman and ISO Latin 1 accept any byte
// sequence, so with the unrestricted list the lossy branch is reached only when those are disallowed or when only the
// suggested encodings are allowed. Evidence tier: inference. Test: tests/nsstring-encoding-detection.m
+ (NSStringEncoding)stringEncodingForData:(NSData *)data encodingOptions:(NSDictionary *)opts convertedString:(NSString **)string usedLossyConversion:(BOOL *)lossy
{
    if (string) *string = nil;
    if (lossy) *lossy = NO;
    NSArray *suggested = opts[NSStringEncodingDetectionSuggestedEncodingsKey];
    NSArray *disallowed = opts[NSStringEncodingDetectionDisallowedEncodingsKey];
    if ((suggested && ![suggested isKindOfClass:[NSArray class]]) || (disallowed && ![disallowed isKindOfClass:[NSArray class]]))
        [NSException raise:NSInvalidArgumentException format:@"+[NSString stringEncodingForData:encodingOptions:convertedString:usedLossyConversion:]: encoding option arrays must be NSArrays"];
    BOOL only = [opts[NSStringEncodingDetectionUseOnlySuggestedEncodingsKey] boolValue];
    BOOL allowLossy = opts[NSStringEncodingDetectionAllowLossyKey] ? [opts[NSStringEncodingDetectionAllowLossyKey] boolValue] : YES;
    BOOL windows = [opts[NSStringEncodingDetectionFromWindowsKey] boolValue];
    NSString *substitution = opts[NSStringEncodingDetectionLossySubstitutionKey] ?: @"�";
    NSMutableArray *candidates = [NSMutableArray array];
    const uint8_t *b = [data bytes];
    NSUInteger n = [data length];
    BOOL utf8BOM = n >= 3 && b[0] == 0xEF && b[1] == 0xBB && b[2] == 0xBF;
    if (utf8BOM) [candidates addObject:@(NSUTF8StringEncoding)];
    else if (n >= 4 && b[0] == 0xFF && b[1] == 0xFE && b[2] == 0 && b[3] == 0) [candidates addObject:@(NSUTF32LittleEndianStringEncoding)];
    else if (n >= 4 && b[0] == 0 && b[1] == 0 && b[2] == 0xFE && b[3] == 0xFF) [candidates addObject:@(NSUTF32BigEndianStringEncoding)];
    else if (n >= 2 && ((b[0] == 0xFF && b[1] == 0xFE) || (b[0] == 0xFE && b[1] == 0xFF))) [candidates addObject:@(NSUTF16StringEncoding)];
    [candidates addObjectsFromArray:suggested ?: @[]];
    if (!only)
        [candidates addObjectsFromArray:@[@(NSUTF8StringEncoding), @(NSASCIIStringEncoding), @(windows ? NSWindowsCP1252StringEncoding : NSMacOSRomanStringEncoding), @(NSISOLatin1StringEncoding)]];
    for (NSNumber *c in candidates)
    {
        if ([disallowed containsObject:c])
            continue;
        NSString *s = [[NSString alloc] initWithData:data encoding:[c unsignedIntegerValue]];
        if (s)
        {
            // The byte order mark that selected the encoding is not part of the text.
            if (utf8BOM && [s length] && [s characterAtIndex:0] == 0xFEFF)
            {
                NSString *stripped = [[s substringFromIndex:1] retain];
                [s release];
                s = stripped;
            }
            if (string) *string = [s autorelease];
            else [s release];
            return [c unsignedIntegerValue];
        }
    }
    if (allowLossy && ![disallowed containsObject:@(NSUTF8StringEncoding)])
    {
        if (string) *string = DarlingDecodeLossyUTF8(data, substitution);
        if (lossy) *lossy = YES;
        return NSUTF8StringEncoding;
    }
    return 0;
}

@end
