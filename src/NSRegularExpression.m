//
//  NSRegularExpression.m
//  Foundation
//
//  Copyright (c) 2014 Apportable. All rights reserved.
//

#import <Foundation/NSRegularExpression.h>

#import <Foundation/NSArray.h>
#import <Foundation/NSCharacterSet.h>
#import <Foundation/NSError.h>
#import <Foundation/NSCoder.h>
#import <Foundation/NSException.h>
#import <Foundation/NSKeyedArchiver.h>
#import <Foundation/NSDictionary.h>
#import <Foundation/NSException.h>
#import "NSErrorInternal.h"
#import "NSRegularExpressionCheckingResult.h"
#if !DARLING_NO_LIBDISPATCH
#import <dispatch/dispatch.h>
#endif
#import <unicode/uregex.h>
#import <unicode/uclean.h>
#import <unicode/udata.h>
#import <CoreFoundation/CFString.h>

@implementation NSRegularExpression

+ (NSRegularExpression *)regularExpressionWithPattern:(NSString *)pattern options:(NSRegularExpressionOptions)options error:(NSError **)error
{
    return [[[self alloc] initWithPattern:pattern options:options error:error] autorelease];
}

+ (NSString *)escapedPatternForString:(NSString *)string
{
    static NSCharacterSet *regexCharacters = nil;
    static __CFOnceToken once = 0L;
    CF_ONCE_BEGIN(once)
        regexCharacters = [[NSCharacterSet characterSetWithCharactersInString:@"$^*()+[]{}\\|./"] retain];
    CF_ONCE_END(once);
    NSRange search = NSMakeRange(0, [string length]);
    NSMutableString *escaped = [string mutableCopy];
    while (search.length > 0)
    {
        NSRange found = [escaped rangeOfCharacterFromSet:regexCharacters options:0 range:search];
        if (found.location == NSNotFound)
        {
            break;
        }
        [escaped insertString:@"\\" atIndex:found.location];
        search.location = NSMaxRange(found) + 1;
        search.length += 1;
    }

    return [escaped autorelease];
}

- (id)initWithPattern:(NSString *)pattern options:(NSRegularExpressionOptions)options error:(NSError **)error
{
    self = [super init];
    if (self)
    {
        if (pattern == nil)
        {
            [NSException raise:NSInvalidArgumentException format:@"pattern is nil"];
            [self release];
            return nil;
        }
        _pattern = [pattern copy];
        _options = options;
        // The pattern and options are reported as given; only the expression
        // handed to ICU has its metacharacters escaped.
        NSString *compiledPattern = _pattern;
        if ((options & NSRegularExpressionIgnoreMetacharacters) != 0)
        {
            compiledPattern = [NSRegularExpression escapedPatternForString:_pattern];
        }

        BOOL needsFree = NO;
        int32_t len = (int32_t)[compiledPattern length];
        const UChar *pat = CFStringGetCharactersPtr((CFStringRef)compiledPattern);
        if (pat == NULL)
        {
            pat = malloc(sizeof(UChar) * len);
            if (pat == NULL)
            {
                if (error != NULL)
                {
                    *error = [NSError _outOfMemoryError];
                }
                [self release];
                return nil;
            }
            [compiledPattern getCharacters:(unichar *)pat range:NSMakeRange(0, len)];
            needsFree = YES;
        }
        UParseError parse_err = { 0 };
        UErrorCode status = 0;

        uint32_t flags = 0;
        if ((options & NSRegularExpressionCaseInsensitive) != 0)
        {
            flags |= UREGEX_CASE_INSENSITIVE;
        }
        if ((options & NSRegularExpressionAllowCommentsAndWhitespace) != 0)
        {
            flags |= UREGEX_COMMENTS;
        }
        if ((options & NSRegularExpressionDotMatchesLineSeparators) != 0)
        {
            flags |= UREGEX_DOTALL;
        }
        if ((options & NSRegularExpressionAnchorsMatchLines) != 0)
        {
            flags |= UREGEX_MULTILINE;
        }
        if ((options & NSRegularExpressionUseUnixLineSeparators) != 0)
        {
            flags |= UREGEX_UNIX_LINES;
        }
        if ((options & NSRegularExpressionUseUnicodeWordBoundaries) != 0)
        {
            flags |= UREGEX_UWORD;
        }
        _internal = uregex_open(pat, len, flags, &parse_err, &status);
        if (needsFree)
        {
            free((void *)pat);
        }
        if (_internal == NULL)
        {
            if (error)
            {
                *error = [NSError errorWithDomain:@"NSRegularExpressionError" code:status userInfo:[NSDictionary dictionaryWithObjects:(id[]){ [NSNumber numberWithInt:parse_err.line], [NSNumber numberWithInt:parse_err.offset] } forKeys:(id[]){ @"line", @"offset" } count:2]];
            }
            [self release];
            return nil;
        }
    }
    return self;
}

+ (BOOL)supportsSecureCoding
{
    return YES;
}

- (id)initWithCoder:(NSCoder *)coder
{
    if (![coder allowsKeyedCoding])
    {
        [self release];
        return nil;
    }
    NSString *pattern = [coder decodeObjectOfClass:[NSString class] forKey:@"NSPattern"];
    int64_t options = [coder decodeInt64ForKey:@"NSOptions"];
    if (pattern == nil || options < 0)
    {
        [self release];
        return nil;
    }
    return [self initWithPattern:pattern options:(NSRegularExpressionOptions)options error:NULL];
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    if (![coder allowsKeyedCoding])
    {
        [NSException raise:NSInvalidArchiveOperationException format:@"NSRegularExpression can only be encoded by a keyed archiver."];
    }
    [coder encodeObject:_pattern forKey:@"NSPattern"];
    [coder encodeInt64:(int64_t)_options forKey:@"NSOptions"];
}

- (void)dealloc
{
    if (_internal)
    {
        uregex_close(_internal);
    }
    [super dealloc];
}

// Explicit accessors: the 32-bit runtime does not synthesize properties.
- (NSString *)pattern
{
    return _pattern;
}

- (NSRegularExpressionOptions)options
{
    return _options;
}

- (NSUInteger)numberOfCaptureGroups
{
    NSUInteger count = 0;
    URegularExpression *regexp = (URegularExpression *)_internal;
    if (regexp != NULL)
    {
        UErrorCode status = 0;
        count = uregex_groupCount(regexp, &status);
#warning TODO https://code.google.com/p/apportable/issues/detail?id=251
    }
    return count;
}


- (NSUInteger)_captureGroupIndexWithName:(NSString *)name
{
    NSUInteger length = [name lengthOfBytesUsingEncoding:NSUTF8StringEncoding];
    if (_internal == NULL || length == 0 || length > INT32_MAX)
    {
        return NSNotFound;
    }

    const char *utf8 = [name UTF8String];
    if (utf8 == NULL)
    {
        return NSNotFound;
    }

    UErrorCode status = U_ZERO_ERROR;
    int32_t index = uregex_groupNumberFromCName(_internal, utf8, (int32_t)length, &status);
    if (U_FAILURE(status) || index <= 0)
    {
        return NSNotFound;
    }
    return (NSUInteger)index;
}

@end

@implementation NSRegularExpression (NSMatching)

#if __BLOCKS__
typedef UBool (^matchBlock)(int32_t steps);
typedef UBool (^findProgressBlock)(int64_t matchIndex);

static UBool enumerateMatchCallback(const void *context, int32_t steps)
{
    
#if __BLOCKS__
return ((matchBlock)context)(steps);
#endif /* __BLOCKS__ */

}

static UBool enumerateFindProgressCallback(const void *context, int64_t matchIndex)
{
    
#if __BLOCKS__
return ((findProgressBlock)context)(matchIndex);
#endif /* __BLOCKS__ */

}
#endif /* __BLOCKS__ */

#if __BLOCKS__
- (void)enumerateMatchesInString:(NSString *)string options:(NSMatchingOptions)options range:(NSRange)range usingBlock:(void (^)(NSTextCheckingResult *result, NSMatchingFlags flags, BOOL *stop))block
{
    if (string == nil)
    {
        [NSException raise:NSInvalidArgumentException format:@"Nil string passed to NSRegularExpression API"];
        return;
    }

    // a copy of the compiled expression for this call: the text, region and match state are the matcher's, and an
    // expression is used from several threads at once (SwiftLint's rules share theirs), which macOS allows
    UErrorCode cloneError = U_ZERO_ERROR;
    URegularExpression *regexp = uregex_clone((const URegularExpression *)_internal, &cloneError);
    if (U_FAILURE(cloneError))
    {
        DEBUG_LOG("ICU failure %s (%d)", u_errorName(cloneError), (int)cloneError);
        return;
    }
    const UChar *text = CFStringGetCharactersPtr((CFStringRef)string);
    NSUInteger captureGroups = [self numberOfCaptureGroups];
    int32_t len = (int32_t)[string length];
    BOOL needsFree = NO;
    if (text == NULL)
    {
        text = malloc(sizeof(UChar) * len);
        [string getCharacters:(unichar *)text range:NSMakeRange(0, len)];
        needsFree = YES;
    }

    UErrorCode error = U_ZERO_ERROR;
    uregex_setText(regexp, text, len, &error);
    // NSMatchingReportProgress: ICU's progress callbacks (while a long match runs, and each time the search moves
    // on) call the block with no result and NSMatchingProgress
    __block BOOL shouldStop = NO;
    matchBlock match = ^UBool(int32_t steps) {
        block(nil, NSMatchingProgress, &shouldStop);
        return (UBool)!shouldStop;
    };
    findProgressBlock findProgress = ^UBool(int64_t matchIndex) {
        block(nil, NSMatchingProgress, &shouldStop);
        return (UBool)!shouldStop;
    };

    if (U_SUCCESS(error))
    {
        if ((options & NSMatchingWithoutAnchoringBounds) != 0)
        {
            uregex_useAnchoringBounds(regexp, NO, &error);
        }
        else if ((options & NSMatchingAnchored) != 0)
        {
            uregex_useAnchoringBounds(regexp, YES, &error);
        }
    }

    if (U_SUCCESS(error))
    {
        if ((options & NSMatchingWithTransparentBounds) != 0)
        {
            uregex_useTransparentBounds(regexp, YES, &error);
        }
        else
        {
            uregex_useTransparentBounds(regexp, NO, &error);
        }
    }

    // set (or clear) both every time: the regex keeps them, and the blocks live only during this call
    BOOL progress = (options & NSMatchingReportProgress) != 0;
    if (U_SUCCESS(error))
    {
        uregex_setFindProgressCallback(regexp, progress ? &enumerateFindProgressCallback : NULL, progress ? findProgress : NULL, &error);
    }

    if (U_SUCCESS(error))
    {
        uregex_setMatchCallback(regexp, progress ? &enumerateMatchCallback : NULL, progress ? match : NULL, &error);
    }

    if (U_SUCCESS(error))
    {
        uregex_setRegion64(regexp, range.location, range.length, &error);
    }

    while (U_SUCCESS(error) && !shouldStop && uregex_findNext(regexp, &error))
    {
        NSUInteger rangeCount = captureGroups + 1;
        NSRange ranges[rangeCount];
        for (int i = 0; U_SUCCESS(error) && i < rangeCount; i++)
        {
            int64_t location = uregex_start64(regexp, i, &error);
            if (U_SUCCESS(error))
            {
                ranges[i].location = location == -1 ? NSNotFound : location;
                ranges[i].length = uregex_end64(regexp, i, &error) - location;
            }
        }

        NSTextCheckingResult *result = nil;
        if (U_SUCCESS(error))
        {
            result = [NSTextCheckingResult regularExpressionCheckingResultWithRanges:ranges count:rangeCount regularExpression:self];
        }

        NSMatchingFlags flags = 0;
        if (U_SUCCESS(error) && uregex_hitEnd(regexp, &error))
        {
            flags |= NSMatchingHitEnd;
        }

        if (U_SUCCESS(error) && uregex_requireEnd(regexp, &error))
        {
            flags |= NSMatchingRequiredEnd;
        }

        if (U_SUCCESS(error))
        {
            block(result, flags, &shouldStop);
        }
    }

    // once more after the last match, unless the block stopped the enumeration
    if ((options & NSMatchingReportCompletion) != 0 && !shouldStop)
    {
        NSMatchingFlags flags = 0;
        if (U_SUCCESS(error) && uregex_hitEnd(regexp, &error))
        {
            flags |= NSMatchingHitEnd;
        }

        if (U_SUCCESS(error) && uregex_requireEnd(regexp, &error))
        {
            flags |= NSMatchingRequiredEnd;
        }

        if (U_SUCCESS(error))
        {
            block(nil, flags | NSMatchingCompleted, &shouldStop);
        }
    }
    
    uregex_close(regexp);
    if (needsFree)
    {
        free((UChar *)text);
    }

    if (U_FAILURE(error))
    {
        DEBUG_LOG("ICU failure %s (%d)", u_errorName(error), (int)error);
    }
}
#endif /* __BLOCKS__ */

- (NSArray *)matchesInString:(NSString *)string options:(NSMatchingOptions)options range:(NSRange)range
{
    NSMutableArray *matches = [[NSMutableArray alloc] init];
    
#if __BLOCKS__
[self enumerateMatchesInString:string options:options range:range usingBlock:^(NSTextCheckingResult *result, NSMatchingFlags flags, BOOL *stop) {
        if (result == nil)
        {
            return;
        }
        [matches addObject:result];
    }];
#endif /* __BLOCKS__ */

    return [matches autorelease];
}

- (NSUInteger)numberOfMatchesInString:(NSString *)string options:(NSMatchingOptions)options range:(NSRange)range
{
    __block NSUInteger count = 0;
    
#if __BLOCKS__
[self enumerateMatchesInString:string options:options range:range usingBlock:^(NSTextCheckingResult *result, NSMatchingFlags flags, BOOL *stop) {
        if (result == nil)
        {
            return;
        }
        count++;
    }];
#endif /* __BLOCKS__ */

    return count;
}

- (NSTextCheckingResult *)firstMatchInString:(NSString *)string options:(NSMatchingOptions)options range:(NSRange)range
{
    __block NSTextCheckingResult *first = nil;
    
#if __BLOCKS__
[self enumerateMatchesInString:string options:options range:range usingBlock:^(NSTextCheckingResult *result, NSMatchingFlags flags, BOOL *stop) {
        if (result == nil)
        {
            return;
        }
        first = result;
        *stop = YES;
    }];
#endif /* __BLOCKS__ */

    return first;
}

- (NSRange)rangeOfFirstMatchInString:(NSString *)string options:(NSMatchingOptions)options range:(NSRange)range
{
    __block NSRange found = NSMakeRange(NSNotFound, 0);
    
#if __BLOCKS__
[self enumerateMatchesInString:string options:options range:range usingBlock:^(NSTextCheckingResult *result, NSMatchingFlags flags, BOOL *stop) {
        if (result == nil)
        {
            return;
        }
        found = result.range;
        *stop = YES;
    }];
#endif /* __BLOCKS__ */

    return found;
}

- (NSString *)replacementStringForResult:(NSTextCheckingResult *)result inString:(NSString *)string offset:(NSInteger)offset template:(NSString *)templ
{
    static __CFOnceToken once = 0L;
    static NSCharacterSet *replacementCharacterSet = nil;
    CF_ONCE_BEGIN(once)
        replacementCharacterSet = [[NSCharacterSet characterSetWithCharactersInString:@"\\$"] retain];
    CF_ONCE_END(once);

    if (result == nil || string == nil || templ == nil)
    {
        [NSException raise:NSInvalidArgumentException format:@"nil argument"];
        return nil;
    }
    NSRange r = [templ rangeOfCharacterFromSet:replacementCharacterSet];
    if (r.location == NSNotFound)
    {
        return templ;
    }

    NSUInteger rangeCount = [result numberOfRanges];
    NSMutableString *str = [NSMutableString stringWithString:templ];
    unichar last = 0;
    for (NSUInteger idx = 0; idx < [str length]; idx++)
    {
        unichar ch = [str characterAtIndex:idx];

        if (ch == '\\' && last == '\\')
        {
            [str replaceCharactersInRange:NSMakeRange(idx - 1, 2) withString:@"\\"];

            // Decrementing idx to account for mutated result string
            idx--;
            // Prevent _next_ character from being escaped
            last = 0;
            continue;
        }
        else if (ch == '$' && last == '\\')
        {
            [str replaceCharactersInRange:NSMakeRange(idx - 1, 2) withString:@"$"];

            // Decrementing idx to account for mutated result string
            idx--;
        }
        else if (ch == '$')
        {
            if (idx < [str length] - 1)
            {
                unichar nextch = [str characterAtIndex:idx + 1];
         
                if ('0' <= nextch && nextch <= '9')
                {
                    NSUInteger ridx = nextch - '0';
                    NSString *repl = @"";
         
                    if (ridx < rangeCount)
                    {
                        repl = [string substringWithRange:[result rangeAtIndex:ridx]];
                    }
         
                    [str replaceCharactersInRange:NSMakeRange(idx, 2) withString:repl];
                    idx += [repl length];
                }
            }
        }

        last = ch;
    }

    return str;
}

- (NSString *)stringByReplacingMatchesInString:(NSString *)string options:(NSMatchingOptions)options range:(NSRange)range withTemplate:(NSString *)templ
{
    if (string == nil)
    {
        [NSException raise:NSInvalidArgumentException format:@"source string cannot be nil"];
        return nil;
    }

    NSMutableString *result = [NSMutableString string];

    NSArray *matches = [self matchesInString:string options:options range:range];
    NSUInteger lastLoc = 0;
    for (NSTextCheckingResult *match in matches)
    {
        NSRange matchRange = [match range];
        
        if (matchRange.length == 0)
        {
            continue;
        }

        NSString *replacement = [self replacementStringForResult:match inString:string offset:0 template:templ];
        if (lastLoc < matchRange.location)
        {
            [result appendString:[string substringWithRange:NSMakeRange(lastLoc, matchRange.location - lastLoc)]];
        }
        [result appendString:replacement];
        lastLoc = NSMaxRange(matchRange);
    }
    NSUInteger length = [string length];

    if (lastLoc < length)
    {
        [result appendString:[string substringWithRange:NSMakeRange(lastLoc, length - lastLoc)]];
    }

    return result;
}

- (NSUInteger)replaceMatchesInString:(NSMutableString *)string options:(NSMatchingOptions)options range:(NSRange)range withTemplate:(NSString *)templ
{
    if (string == nil)
    {
        [NSException raise:NSInvalidArgumentException format:@"source string cannot be nil"];
        return 0;
    }

    NSMutableString *result = [NSMutableString string];

    NSArray *matches = [self matchesInString:string options:options range:range];
    NSUInteger lastLoc = 0;
    for (NSTextCheckingResult *match in matches)
    {
        NSRange matchRange = [match range];
        
        if (matchRange.length == 0)
        {
            continue;
        }

        NSString *replacement = [self replacementStringForResult:match inString:string offset:0 template:templ];
        if (lastLoc < matchRange.location)
        {
            [result appendString:[string substringWithRange:NSMakeRange(lastLoc, matchRange.location - lastLoc)]];
        }
        [result appendString:replacement];
        lastLoc = NSMaxRange(matchRange);
    }
    NSUInteger length = [string length];

    if (lastLoc < length)
    {
        [result appendString:[string substringWithRange:NSMakeRange(lastLoc, length - lastLoc)]];
    }

    // https://code.google.com/p/apportable/issues/detail?id=614 incorrect funneling
    [string setString:result];

    return [matches count];
}

- (NSString *)description
{  
    return [NSString stringWithFormat:@"%@{pattern = %@}", [super description], _pattern];
}

@end
