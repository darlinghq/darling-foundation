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
