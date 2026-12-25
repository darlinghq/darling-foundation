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
#include "darling-ustring.h"

// The argument slots a format string consumes: for each conversion its argument position (explicit "n$" or the next
// running one) and its argument class. Integer conversions (d i u x X o c C p U D O, any length modifier up to ll/z/t/j)
// share one class, floating point conversions (f F e E g G a A) another, with long double (L) apart, and @, s and S are
// classes of their own. Flags, width and precision are ignored. nil when the string holds a '%' that does not form a
// complete conversion of those kinds (a dangling '%', "*" widths, unknown conversion characters).
static NSArray *DarlingFormatSlots(NSString *format)
{
    NSMutableArray *slots = [NSMutableArray array];
    NSUInteger n = [format length], running = 0;
    for (NSUInteger i = 0; i < n; i++)
    {
        if ([format characterAtIndex:i] != '%')
            continue;
        i++;
        if (i < n && [format characterAtIndex:i] == '%')
            continue;
        NSUInteger position = 0, number = 0;
        BOOL haveNumber = NO, longDouble = NO, done = NO;
        unichar conversion = 0;
        for (; i < n && !done; i++)
        {
            unichar c = [format characterAtIndex:i];
            if (c >= '0' && c <= '9')
            {
                number = number * 10 + (c - '0');
                haveNumber = YES;
                continue;
            }
            if (c == '$' && haveNumber && position == 0)
            {
                position = number;
                number = 0;
                haveNumber = NO;
                continue;
            }
            if (c == '*')
                return nil;
            if (c < 128 && c != 0 && strchr(".-+ #'", (int)c))
            {
                haveNumber = NO;
                continue;
            }
            if (c == 'L')
                longDouble = YES;
            if (c < 128 && c != 0 && strchr("hlqLzjtI", (int)c))
                continue;
            conversion = c;
            done = YES;
        }
        i--;
        if (!done)
            return nil;
        NSString *kind;
        if (conversion < 128 && strchr("diuxXocCpUDO", (int)conversion))
            kind = @"i";
        else if (conversion < 128 && strchr("fFeEgGaA", (int)conversion))
            kind = longDouble ? @"L" : @"f";
        else if (conversion == '@' || conversion == 's' || conversion == 'S')
            kind = [NSString stringWithFormat:@"%C", conversion];
        else
            return nil;
        if (position == 0)
            position = ++running;
        [slots addObject:[NSArray arrayWithObjects:(id[]){ [NSNumber numberWithUnsignedInteger:position], kind } count:2]];
    }
    return slots;
}

// The format is valid when every argument slot it uses has, in the valid-specifier string, an argument of the same
// class at the same position (so "%@ %d" is not covered by "%d %@", a format may use fewer arguments than the string
// lists but not more, and "%1$d %1$d" is covered by "%d").
// QUIRK: the documentation says only that the format must not contain specifiers other than the valid ones. The
// positional, class-based reading (integer conversions of any length interchangeable, "%f" and "%e" interchangeable,
// "%s", "%S" and "%@" each apart, "*" refused) is what +stringWithValidatedFormat:validFormatSpecifiers:error: does on
// macOS 26.7.3 (black-box probe, evidence tier 2). Mac OS X 10.14.4 is stricter (the length modifier and conversion
// character must match exactly, and an empty list refuses every format); this follows the newer, more permissive
// answer. Test: tests/nsstring-validated-format.m
static BOOL DarlingFormatIsValid(NSString *format, NSString *valid, NSError **error)
{
    NSArray *used = DarlingFormatSlots(format);
    NSArray *allowed = DarlingFormatSlots(valid);
    BOOL ok = used != nil && allowed != nil;
    NSMutableDictionary *kindAt = [NSMutableDictionary dictionary];
    for (NSArray *slot in allowed)
        if (![kindAt objectForKey:[slot objectAtIndex:0]])
            [kindAt setObject:[slot objectAtIndex:1] forKeyedSubscript:[slot objectAtIndex:0]];
    for (NSArray *slot in used)
        if (ok && ![[kindAt objectForKey:[slot objectAtIndex:0]] isEqual:[slot objectAtIndex:1]])
            ok = NO;
    if (!ok && error)
        *error = [NSError errorWithDomain:NSCocoaErrorDomain code:NSFormattingError userInfo:[NSDictionary dictionaryWithObjects:(id[]){ @"The format contains a specifier that is not allowed.", [NSString stringWithFormat:@"format '%@' is not covered by '%@'", format, valid] } forKeys:(id[]){ NSLocalizedDescriptionKey, NSDebugDescriptionErrorKey } count:2]];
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
// path extensions when filterTypes is non-empty. Paths are returned in the spelling of the receiver (no "./" is added
// for a bare name, a leading "~" is kept), the output name is the longest common prefix of the matches,
// slash when the only match is a directory, and the result is the number of matches. QUIRK: ordering of the matches
// (sorted by name) is an inference; the documentation does not name it (macOS lists them in directory order, which
// is not reproducible). Observed on macOS 26.7.3 and Mac OS X 10.14.4 (black-box probe, evidence tier 2): a single
// directory match gets no trailing slash, the extension filter is compared the way the names are (exactly when
// caseSensitive is YES, ignoring case when it is NO), and an empty filter array filters nothing.
// Test: tests/nsstring-path-completion.m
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
        if ([filterTypes count])
        {
            BOOL ext = NO;
            for (NSString *type in filterTypes)
                if ([[name pathExtension] compare:type options:(flag ? NSLiteralSearch : NSCaseInsensitiveSearch)] == NSOrderedSame)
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
// ASCII (only for data of 7-bit bytes), UTF-8, Windows-1252 and ISO Latin 1. Disallowed encodings are skipped
// everywhere. When no encoding converts the data and lossy conversion is allowed (the default) the data is decoded as
// UTF-8 with invalid bytes replaced by the substitution string (U+FFFD by default); otherwise 0 is returned.
// QUIRK: the documentation lists the options but not the detection itself, which on macOS is statistical (it
// recognises Shift JIS or Cyrillic text that this order decodes as Windows-1252). What a black-box probe of macOS
// 26.7.3 and Mac OS X 10.14.4 showed and this follows (evidence tier 2): plain 7-bit text is ASCII, not UTF-8; data
// holding a NUL byte without a byte order mark is refused with 0 and the output arguments are left alone; text with
// 0xE9 and similar is Windows-1252; a UTF-8 byte order mark is dropped from the string; a little-endian UTF-32 mark
// gives NSUTF32StringEncoding without the mark in the string, a big-endian one NSUTF32BigEndianStringEncoding.
// Not followed: the statistical choice, and what macOS returns when the data is not valid in the one suggested
// encoding (it answers with that encoding and a truncated string). Test: tests/nsstring-encoding-detection.m
+ (NSStringEncoding)stringEncodingForData:(NSData *)data encodingOptions:(NSDictionary *)opts convertedString:(NSString **)string usedLossyConversion:(BOOL *)lossy
{
    NSArray *suggested = [opts objectForKey:NSStringEncodingDetectionSuggestedEncodingsKey];
    NSArray *disallowed = [opts objectForKey:NSStringEncodingDetectionDisallowedEncodingsKey];
    if ((suggested && ![suggested isKindOfClass:[NSArray class]]) || (disallowed && ![disallowed isKindOfClass:[NSArray class]]))
        [NSException raise:NSInvalidArgumentException format:@"+[NSString stringEncodingForData:encodingOptions:convertedString:usedLossyConversion:]: encoding option arrays must be NSArrays"];
    BOOL only = [[opts objectForKey:NSStringEncodingDetectionUseOnlySuggestedEncodingsKey] boolValue];
    BOOL allowLossy = [opts objectForKey:NSStringEncodingDetectionAllowLossyKey] ? [[opts objectForKey:NSStringEncodingDetectionAllowLossyKey] boolValue] : YES;
    NSString *substitution = [opts objectForKey:NSStringEncodingDetectionLossySubstitutionKey] ?: DARLING_USTR("�");
    NSMutableArray *candidates = [NSMutableArray array];
    const uint8_t *b = [data bytes];
    NSUInteger n = [data length];
    BOOL sevenBit = YES, hasNUL = NO;
    for (NSUInteger k = 0; k < n; k++)
    {
        if (b[k] >= 0x80)
            sevenBit = NO;
        else if (b[k] == 0)
            hasNUL = YES;
    }
    BOOL utf8BOM = n >= 3 && b[0] == 0xEF && b[1] == 0xBB && b[2] == 0xBF;
    if (utf8BOM) [candidates addObject:[NSNumber numberWithUnsignedInt:NSUTF8StringEncoding]];
    else if (n >= 4 && b[0] == 0xFF && b[1] == 0xFE && b[2] == 0 && b[3] == 0) [candidates addObject:[NSNumber numberWithUnsignedInt:NSUTF32StringEncoding]];
    else if (n >= 4 && b[0] == 0 && b[1] == 0 && b[2] == 0xFE && b[3] == 0xFF) [candidates addObject:[NSNumber numberWithUnsignedInt:NSUTF32BigEndianStringEncoding]];
    else if (n >= 2 && ((b[0] == 0xFF && b[1] == 0xFE) || (b[0] == 0xFE && b[1] == 0xFF))) [candidates addObject:[NSNumber numberWithUnsignedInt:NSUTF16StringEncoding]];
    if ([candidates count] == 0 && hasNUL)
        return 0;
    if (string) *string = nil;
    if (lossy) *lossy = NO;
    [candidates addObjectsFromArray:suggested ?: [NSArray array]];
    if (!only)
    {
        if (sevenBit)
            [candidates addObject:[NSNumber numberWithUnsignedInt:NSASCIIStringEncoding]];
        [candidates addObjectsFromArray:[NSArray arrayWithObjects:(id[]){ [NSNumber numberWithUnsignedInt:NSUTF8StringEncoding], [NSNumber numberWithUnsignedInt:NSWindowsCP1252StringEncoding], [NSNumber numberWithUnsignedInt:NSISOLatin1StringEncoding] } count:3]];
    }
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
    if (allowLossy && ![disallowed containsObject:[NSNumber numberWithUnsignedInt:NSUTF8StringEncoding]])
    {
        if (string) *string = DarlingDecodeLossyUTF8(data, substitution);
        if (lossy) *lossy = YES;
        return NSUTF8StringEncoding;
    }
    return 0;
}

@end
