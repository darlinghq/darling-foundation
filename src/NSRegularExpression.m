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

static inline const unichar *_nsregexAcquireChars(NSString *str, NSUInteger len, unichar *stackBuf, NSUInteger stackCap, unichar **heapOut)
{
    static const unichar emptyChar = 0;
    *heapOut = NULL;
    if (len == 0)
    {
        return &emptyChar;
    }
    const unichar *ptr = CFStringGetCharactersPtr((CFStringRef)str);
    if (ptr != NULL)
    {
        return ptr;
    }
    if (len <= stackCap)
    {
        [str getCharacters:stackBuf range:NSMakeRange(0, len)];
        return stackBuf;
    }
    if (len > SIZE_MAX / sizeof(unichar))
    {
        return NULL;
    }
    unichar *heap = malloc(sizeof(unichar) * len);
    if (heap == NULL)
    {
        return NULL;
    }
    @try
    {
        [str getCharacters:heap range:NSMakeRange(0, len)];
    }
    @catch (id ex)
    {
        free(heap);
        @throw;
    }
    *heapOut = heap;
    return heap;
}

static inline BOOL isRegexMeta(unichar c)
{
    switch (c)
    {
        case '$':
        case '^':
        case '*':
        case '(':
        case ')':
        case '+':
        case '[':
        case ']':
        case '{':
        case '}':
        case '\\':
        case '|':
        case '.':
        case '/':
        case '?':
            return YES;
        default:
            return NO;
    }
}

+ (NSString *)escapedPatternForString:(NSString *)string
{
    if (string == nil)
    {
        return nil;
    }
    NSUInteger len = [string length];
    if (len == 0)
    {
        return @"";
    }

    unichar inStack[256];
    unichar outStack[512];
    unichar *inHeap = NULL;
    unichar *outHeap = NULL;
    NSString *result = nil;
    @try
    {
        const unichar *inBuf = _nsregexAcquireChars(string, len, inStack, 256, &inHeap);
        if (inBuf == NULL)
        {
            [NSException raise:NSMallocException format:@"out of memory"];
        }

        NSUInteger metaCount = 0;
        for (NSUInteger i = 0; i < len; i++)
        {
            if (isRegexMeta(inBuf[i]))
            {
                metaCount++;
            }
        }
        if (metaCount == 0)
        {
            result = [[string copy] autorelease];
        }
        else
        {
            if (metaCount > SIZE_MAX / sizeof(unichar) || len > SIZE_MAX / sizeof(unichar) - metaCount)
            {
                [NSException raise:NSMallocException format:@"escaped pattern too large"];
            }
            NSUInteger outLen = len + metaCount;
            unichar *outBuf = outStack;
            if (outLen > 512)
            {
                outHeap = malloc(sizeof(unichar) * outLen);
                if (outHeap == NULL)
                {
                    [NSException raise:NSMallocException format:@"out of memory"];
                }
                outBuf = outHeap;
            }
            NSUInteger w = 0;
            for (NSUInteger i = 0; i < len; i++)
            {
                unichar c = inBuf[i];
                if (isRegexMeta(c))
                {
                    outBuf[w++] = '\\';
                }
                outBuf[w++] = c;
            }
            result = [NSString stringWithCharacters:outBuf length:w];
        }
    }
    @finally
    {
        if (inHeap != NULL)
        {
            free(inHeap);
        }
        if (outHeap != NULL)
        {
            free(outHeap);
        }
    }
    return result;
}

- (id)initWithPattern:(NSString *)pattern options:(NSRegularExpressionOptions)options error:(NSError **)error
{
    self = [super init];
    if (self)
    {
        if (pattern == nil)
        {
            [self release];
            [NSException raise:NSInvalidArgumentException format:@"pattern is nil"];
            return nil;
        }
        _pattern = [pattern copy];
        _options = options;
        unichar *patHeap = NULL;
        @try
        {
            // The pattern and options are reported as given; only the expression
            // handed to ICU has its metacharacters escaped.
            NSString *compiledPattern = _pattern;
            if ((options & NSRegularExpressionIgnoreMetacharacters) != 0)
            {
                compiledPattern = [NSRegularExpression escapedPatternForString:_pattern];
            }

            NSUInteger ulen = [compiledPattern length];
            if (ulen > (NSUInteger)INT32_MAX)
            {
                if (error != NULL)
                {
                    *error = [NSError errorWithDomain:@"NSRegularExpressionError" code:U_ILLEGAL_ARGUMENT_ERROR userInfo:nil];
                }
                [self release];
                return nil;
            }

            UChar stackPat[256];
            const UChar *pat = _nsregexAcquireChars(compiledPattern, ulen, (unichar *)stackPat, 256, &patHeap);
            if (pat == NULL)
            {
                if (error != NULL)
                {
                    *error = [NSError _outOfMemoryError];
                }
                [self release];
                return nil;
            }
            UParseError parse_err = { 0 };
            UErrorCode status = U_ZERO_ERROR;

            uint32_t flags = 0;
            if ((options & NSRegularExpressionCaseInsensitive) != 0)
            {
                flags |= UREGEX_CASE_INSENSITIVE;
            }
            if ((options & NSRegularExpressionIgnoreMetacharacters) == 0)
            {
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
            }
            _internal = uregex_open(pat, (int32_t)ulen, flags, &parse_err, &status);
            if (patHeap != NULL)
            {
                free(patHeap);
                patHeap = NULL;
            }
            if (_internal == NULL || U_FAILURE(status))
            {
                if (_internal != NULL)
                {
                    uregex_close(_internal);
                    _internal = NULL;
                }
                if (error)
                {
                    *error = [NSError errorWithDomain:@"NSRegularExpressionError" code:status userInfo:[NSDictionary dictionaryWithObjects:(id[]){ [NSNumber numberWithInt:parse_err.line], [NSNumber numberWithInt:parse_err.offset] } forKeys:(id[]){ @"line", @"offset" } count:2]];
                }
                [self release];
                return nil;
            }
        }
        @catch (id ex)
        {
            if (patHeap != NULL)
            {
                free(patHeap);
            }
            [self release];
            @throw;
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
        _internal = NULL;
    }
    [_pattern release];
    _pattern = nil;
    [super dealloc];
}

- (id)copyWithZone:(NSZone *)zone
{
    return [self retain];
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
    URegularExpression *regexp = (URegularExpression *)_internal;
    if (regexp == NULL)
    {
        return 0;
    }
    UErrorCode status = U_ZERO_ERROR;
    int32_t count = uregex_groupCount(regexp, &status);
    if (U_FAILURE(status) || count < 0)
    {
        return 0;
    }
    return (NSUInteger)count;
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
typedef struct {
    void (^block)(NSTextCheckingResult *result, NSMatchingFlags flags, BOOL *stop);
    BOOL *shouldStop;
    id thrown;
} _NSRegexProgressCtx;

static UBool enumerateProgressCommon(const void *context)
{
    _NSRegexProgressCtx *ctx = (_NSRegexProgressCtx *)context;
    @try
    {
        ctx->block(nil, NSMatchingProgress, ctx->shouldStop);
    }
    @catch (id ex)
    {
        if (ctx->thrown == nil)
        {
            ctx->thrown = [ex retain];
        }
        *ctx->shouldStop = YES;
        return 0;
    }
    return (UBool)!(*ctx->shouldStop);
}

static UBool enumerateMatchCallback(const void *context, int32_t steps)
{
    (void)steps;
    return enumerateProgressCommon(context);
}

static UBool enumerateFindProgressCallback(const void *context, int64_t matchIndex)
{
    (void)matchIndex;
    return enumerateProgressCommon(context);
}
#endif /* __BLOCKS__ */

#if __BLOCKS__
- (void)enumerateMatchesInString:(NSString *)string options:(NSMatchingOptions)options range:(NSRange)range usingBlock:(void (^)(NSTextCheckingResult *result, NSMatchingFlags flags, BOOL *stop))block
{
    if (string == nil || block == nil)
    {
        [NSException raise:NSInvalidArgumentException format:@"Nil argument passed to NSRegularExpression API"];
        return;
    }

    NSUInteger strLen = [string length];
    if (range.location > strLen || range.length > strLen - range.location)
    {
        [NSException raise:NSRangeException format:@"Range {%lu, %lu} out of bounds; string length %lu",
            (unsigned long)range.location, (unsigned long)range.length, (unsigned long)strLen];
        return;
    }
    if (strLen > (NSUInteger)INT32_MAX)
    {
        [NSException raise:NSRangeException format:@"String length %lu exceeds ICU regex limit",
            (unsigned long)strLen];
        return;
    }
    if (_internal == NULL)
    {
        return;
    }

    // a copy of the compiled expression for this call: the text, region and match state are the matcher's, and an
    // expression is used from several threads at once (SwiftLint's rules share theirs), which macOS allows
    UErrorCode cloneError = U_ZERO_ERROR;
    URegularExpression *regexp = uregex_clone((const URegularExpression *)_internal, &cloneError);
    if (regexp == NULL || U_FAILURE(cloneError))
    {
        if (regexp != NULL)
        {
            uregex_close(regexp);
        }
        DEBUG_LOG("ICU failure %s (%d)", u_errorName(cloneError), (int)cloneError);
        return;
    }
    UChar stackText[512];
    const UChar *text = NULL;
    unichar *textHeap = NULL;
    NSRange stackRanges[16];
    NSRange *ranges = stackRanges;
    NSRange *heapRanges = NULL;
    UErrorCode error = U_ZERO_ERROR;
    id thrownEx = nil;
    @try
    {
        int32_t gCount = uregex_groupCount(regexp, &error);
        if (U_FAILURE(error) || gCount < 0)
        {
            return;
        }
        NSUInteger rangeCount = (NSUInteger)gCount + 1;
        if (rangeCount > 16)
        {
            if (rangeCount > SIZE_MAX / sizeof(NSRange))
            {
                return;
            }
            heapRanges = malloc(sizeof(NSRange) * rangeCount);
            if (heapRanges == NULL)
            {
                return;
            }
            ranges = heapRanges;
        }

        // Caller must not mutate string during enumeration (uregex_setText borrows the buffer).
        text = _nsregexAcquireChars(string, strLen, (unichar *)stackText, 512, &textHeap);
        if (text == NULL)
        {
            return;
        }

        uregex_setText(regexp, text, (int32_t)strLen, &error);
        // NSMatchingReportProgress: ICU's progress callbacks (while a long match runs, and each time the search moves
        // on) call the block with no result and NSMatchingProgress
        BOOL shouldStop = NO;
        BOOL progress = (options & NSMatchingReportProgress) != 0;
        _NSRegexProgressCtx progressCtx = { block, &shouldStop, nil };

        if (U_SUCCESS(error))
        {
            uregex_useAnchoringBounds(regexp, (options & NSMatchingWithoutAnchoringBounds) == 0, &error);
        }

        if (U_SUCCESS(error))
        {
            uregex_useTransparentBounds(regexp, (options & NSMatchingWithTransparentBounds) != 0, &error);
        }

        // set (or clear) both every time: the regex keeps them, and the context lives only during this call
        if (U_SUCCESS(error))
        {
            uregex_setFindProgressCallback(regexp, progress ? &enumerateFindProgressCallback : NULL, progress ? &progressCtx : NULL, &error);
        }

        if (U_SUCCESS(error))
        {
            uregex_setMatchCallback(regexp, progress ? &enumerateMatchCallback : NULL, progress ? &progressCtx : NULL, &error);
        }

        if (U_SUCCESS(error))
        {
            // uregex_setRegion64 takes (regionStart, regionLimit), not (location, length).
            uregex_setRegion64(regexp, (int64_t)range.location, (int64_t)(range.location + range.length), &error);
        }

        BOOL anchored = (options & NSMatchingAnchored) != 0;
        BOOL matched = NO;
        while (U_SUCCESS(error) && !shouldStop &&
               (anchored ? (!matched && uregex_lookingAt64(regexp, -1, &error))
                         : uregex_findNext(regexp, &error)))
        {
            matched = YES;
            for (NSUInteger i = 0; U_SUCCESS(error) && i < rangeCount; i++)
            {
                int64_t location = uregex_start64(regexp, (int32_t)i, &error);
                if (U_SUCCESS(error))
                {
                    if (location == -1)
                    {
                        ranges[i] = NSMakeRange(NSNotFound, 0);
                    }
                    else
                    {
                        int64_t endLoc = uregex_end64(regexp, (int32_t)i, &error);
                        if (U_SUCCESS(error) && location >= 0 && endLoc >= location && endLoc <= (int64_t)strLen)
                        {
                            ranges[i].location = (NSUInteger)location;
                            ranges[i].length = (NSUInteger)(endLoc - location);
                        }
                        else if (U_SUCCESS(error))
                        {
                            error = U_INTERNAL_PROGRAM_ERROR;
                        }
                    }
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
        if (progressCtx.thrown != nil)
        {
            thrownEx = progressCtx.thrown;
            progressCtx.thrown = nil;
        }

        // once more after the last match, unless the block stopped the enumeration
        if ((options & NSMatchingReportCompletion) != 0 && !shouldStop && thrownEx == nil)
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
    }
    @finally
    {
        uregex_close(regexp);
        if (heapRanges != NULL)
        {
            free(heapRanges);
        }
        if (textHeap != NULL)
        {
            free(textHeap);
        }
    }

    if (thrownEx != nil)
    {
        @throw [thrownEx autorelease];
    }
    if (U_FAILURE(error) && error != U_REGEX_STOPPED_BY_CALLER)
    {
        DEBUG_LOG("ICU failure %s (%d)", u_errorName(error), (int)error);
    }
}
#endif /* __BLOCKS__ */

- (NSArray *)matchesInString:(NSString *)string options:(NSMatchingOptions)options range:(NSRange)range
{
    NSMutableArray *matches = [NSMutableArray array];
    
#if __BLOCKS__
[self enumerateMatchesInString:string options:options range:range usingBlock:^(NSTextCheckingResult *result, NSMatchingFlags flags, BOOL *stop) {
        if (result == nil)
        {
            return;
        }
        [matches addObject:result];
    }];
#endif /* __BLOCKS__ */

    return matches;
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
