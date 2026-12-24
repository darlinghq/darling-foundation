//
//  NSJSONSerialization.m
//  Foundation
//
//  Copyright (c) 2014 Apportable. All rights reserved.
//

#include <limits.h>
#include <math.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <xlocale.h>
#import <Foundation/NSJSONSerialization.h>
#import <Foundation/NSArray.h>
#import <Foundation/NSData.h>
#import <Foundation/NSDecimalNumber.h>
#import <Foundation/NSDictionary.h>
#import <Foundation/FoundationErrors.h>
#import <Foundation/NSError.h>
#import <Foundation/NSNull.h>
#import <Foundation/NSStream.h>
#import <Foundation/NSString.h>
#import "NSObjectInternal.h"
#import "NSBOMEncoding.h"

#define MAX_JSON_DEPTH 512
#define CONTAINER_STACK_SIZE 31
#define STRING_STACK_SIZE 128
#define READER_STACK_CHARS 1024
#define WRITER_CHUNK_CHARS 256
#define WRITER_STREAM_FLUSH_SIZE 4096

@interface _NSJSONReader : NSObject
{
    id input;
    NSJSONReadingOptions kind;
    NSError *error;
}
- (void)setError:(NSError *)err;
- (NSError *)error;
- (id)parseData:(NSData *)data options:(NSJSONReadingOptions)opts;
- (id)parseUTF8JSONData:(NSData *)data skipBytes:(NSUInteger)skip options:(NSJSONReadingOptions)opts;
- (NSStringEncoding)findEncodingFromData:(NSData *)data withBOMSkipLength:(NSUInteger *)bomLength;
@end

@interface _NSJSONWriter : NSObject
{
    NSOutputStream *outputStream;
    NSJSONWritingOptions kind;
    char *dataBuffer;
    NSUInteger dataBufferLen;
    NSUInteger dataLen;
    BOOL freeDataBuffer;
    char *tempBuffer;
    NSUInteger tempBufferLen;
    NSInteger totalDataWritten;
}
- (int)appendString:(NSString *)string range:(NSRange)range;
- (NSInteger)writeRootObject:(id)object toStream:(NSOutputStream *)stream options:(NSJSONWritingOptions)opts error:(NSError **)error;
- (NSData *)dataWithRootObject:(id)object options:(NSJSONWritingOptions)options error:(NSError **)error;
@end

static inline NSError *_jsonCorruptError(NSString *message)
{
    id key = NSLocalizedDescriptionKey;
    id val = message;
    return [NSError errorWithDomain:NSCocoaErrorDomain
                               code:NSPropertyListReadCorruptError
                           userInfo:[NSDictionary dictionaryWithObjects:&val forKeys:&key count:1]];
}

static inline BOOL is_json_whitespace(unichar c)
{
    return c == ' ' || c == '\t' || c == '\n' || c == '\r';
}

static inline BOOL is_surrogate_lead(unichar c)
{
    return c >= 0xD800 && c <= 0xDBFF;
}

static inline BOOL is_surrogate_trail(unichar c)
{
    return c >= 0xDC00 && c <= 0xDFFF;
}

static inline BOOL unichar_match_ascii(const char *lit, const unichar *ustr, int len)
{
    for (int i = 0; i < len; i++)
    {
        if (ustr[i] != (unichar)(unsigned char)lit[i])
        {
            return NO;
        }
    }
    return YES;
}

typedef enum {
    JSONErrorNone = 0,
    JSONErrorEOF,
    JSONErrorMalformedDictionary,
    JSONErrorMalformedArray,
    JSONErrorMalformedStringEscaping,
    JSONErrorUnterminatedString,
    JSONErrorMaxDepth,
    JSONErrorData,
    JSONErrorCatastrophic,
} JSONError;

static inline void handleParseFailure(_NSJSONReader *reader, JSONError failure)
{
    switch (failure)
    {
        case JSONErrorEOF:
            [reader setError:_jsonCorruptError(@"unexpected end of document")];
            break;
        case JSONErrorMalformedDictionary:
            [reader setError:_jsonCorruptError(@"unable to parse dictionary")];
            break;
        case JSONErrorMalformedArray:
            [reader setError:_jsonCorruptError(@"unable to parse array")];
            break;
        case JSONErrorMalformedStringEscaping:
            [reader setError:_jsonCorruptError(@"unable to parse string; invalid escaping")];
            break;
        case JSONErrorUnterminatedString:
            [reader setError:_jsonCorruptError(@"unterminated string literal")];
            break;
        case JSONErrorMaxDepth:
            [reader setError:_jsonCorruptError(@"maximum JSON nesting depth exceeded")];
            break;
        case JSONErrorCatastrophic:
            [reader setError:_jsonCorruptError(@"unable to parse document; out of memory")];
            break;
        case JSONErrorNone:
        case JSONErrorData:
        default:
            break;
    }
}

static inline BOOL skipWhitespace(_NSJSONReader *reader, const unichar **buffer)
{
    const unichar *data = *buffer;
    while (is_json_whitespace(*data))
    {
        data++;
    }
    *buffer = data;
    if (*data == '\0')
    {
        [reader setError:_jsonCorruptError(@"unexpected end of document")];
        return NO;
    }
    return YES;
}

static id parseObject(_NSJSONReader *reader, const unichar **buffer, NSJSONReadingOptions opts, NSUInteger depth);

static BOOL parseHex4(const unichar **buffer, unichar *out)
{
    unichar num = 0;
    for (int idx = 0; idx < 4; idx++)
    {
        unichar ch = **buffer;
        if (ch == '\0')
        {
            return NO;
        }
        num = (unichar)(num * 16);
        if (ch >= '0' && ch <= '9')
        {
            num = (unichar)(num + (ch - '0'));
        }
        else if (ch >= 'a' && ch <= 'f')
        {
            num = (unichar)(num + (ch - 'a' + 10));
        }
        else if (ch >= 'A' && ch <= 'F')
        {
            num = (unichar)(num + (ch - 'A' + 10));
        }
        else
        {
            return NO;
        }
        (*buffer)++;
    }
    *out = num;
    return YES;
}

static NSUInteger parseEscape(_NSJSONReader *reader, const unichar **buffer, unichar *characters, NSUInteger idx)
{
    (*buffer)++; // skip '\\'
    unichar esc = **buffer;
    switch (esc)
    {
        case '\\': characters[idx] = '\\'; (*buffer)++; return 1;
        case '"':  characters[idx] = '"';  (*buffer)++; return 1;
        case '/':  characters[idx] = '/';  (*buffer)++; return 1;
        case 'b':  characters[idx] = '\b'; (*buffer)++; return 1;
        case 'f':  characters[idx] = '\f'; (*buffer)++; return 1;
        case 'n':  characters[idx] = '\n'; (*buffer)++; return 1;
        case 'r':  characters[idx] = '\r'; (*buffer)++; return 1;
        case 't':  characters[idx] = '\t'; (*buffer)++; return 1;
        case 'u':
        {
            (*buffer)++; // skip 'u'
            unichar c = 0;
            if (!parseHex4(buffer, &c))
            {
                return 0;
            }
            if (is_surrogate_lead(c))
            {
                if ((*buffer)[0] != '\\' || (*buffer)[1] != 'u')
                {
                    return 0;
                }
                *buffer += 2;
                unichar c2 = 0;
                if (!parseHex4(buffer, &c2) || !is_surrogate_trail(c2))
                {
                    return 0;
                }
                characters[idx] = c;
                characters[idx + 1] = c2;
                return 2;
            }
            if (is_surrogate_trail(c))
            {
                [reader setError:_jsonCorruptError(@"illegal surrogate code point")];
                return 0;
            }
            characters[idx] = c;
            return 1;
        }
        default:
            return 0;
    }
}

static NSString *parseString(_NSJSONReader *reader, const unichar **buffer, NSJSONReadingOptions opts, NSUInteger depth)
{
    if (depth <= 1 && (opts & NSJSONReadingAllowFragments) == 0)
    {
        return nil;
    }
    if (**buffer != '"')
    {
        handleParseFailure(reader, JSONErrorMalformedStringEscaping);
        return nil;
    }
    (*buffer)++; // skip opening '"'

    unichar stack_characters[STRING_STACK_SIZE];
    unichar *characters = stack_characters;
    NSUInteger count = 0;
    NSUInteger capacity = STRING_STACK_SIZE;
    JSONError failure = JSONErrorNone;

    while (**buffer != '\0' && **buffer != '"')
    {
        if (count + 2 > capacity)
        {
            if (capacity > SIZE_MAX / (2 * sizeof(unichar)))
            {
                failure = JSONErrorCatastrophic;
                break;
            }
            NSUInteger newCap = capacity * 2;
            unichar *newBuf = NULL;
            if (characters == stack_characters)
            {
                newBuf = malloc(newCap * sizeof(unichar));
                if (newBuf != NULL)
                {
                    memcpy(newBuf, stack_characters, count * sizeof(unichar));
                }
            }
            else
            {
                newBuf = realloc(characters, newCap * sizeof(unichar));
            }
            if (newBuf == NULL)
            {
                failure = JSONErrorCatastrophic;
                break;
            }
            characters = newBuf;
            capacity = newCap;
        }

        if (**buffer == '\\')
        {
            NSUInteger written = parseEscape(reader, buffer, characters, count);
            if (written == 0)
            {
                failure = JSONErrorMalformedStringEscaping;
                break;
            }
            count += written;
        }
        else if (**buffer < 0x20)
        {
            failure = JSONErrorMalformedStringEscaping;
            break;
        }
        else
        {
            characters[count++] = **buffer;
            (*buffer)++;
        }
    }

    if (!failure && **buffer == '\0')
    {
        failure = JSONErrorUnterminatedString;
    }

    NSString *result = nil;
    if (!failure)
    {
        (*buffer)++; // consume closing '"'
        if ((opts & NSJSONReadingMutableLeaves) != 0)
        {
            result = [[NSMutableString alloc] initWithCharacters:characters length:count];
        }
        else if (characters != stack_characters)
        {
            result = [[NSString alloc] initWithCharactersNoCopy:characters length:count freeWhenDone:YES];
            characters = NULL;
        }
        else
        {
            result = [[NSString alloc] initWithCharacters:characters length:count];
        }
    }
    else
    {
        if (failure != JSONErrorMalformedStringEscaping || [reader error] == nil)
        {
            handleParseFailure(reader, failure);
        }
    }

    if (characters != stack_characters && characters != NULL)
    {
        free(characters);
    }
    return result;
}

static NSNumber *parseNumber(_NSJSONReader *reader, const unichar **buffer, NSJSONReadingOptions opts, NSUInteger depth)
{
    if (depth <= 1 && (opts & NSJSONReadingAllowFragments) == 0)
    {
        return nil;
    }

    const unichar *start = *buffer;
    const unichar *p = start;
    BOOL negativeMantissa = NO;
    if (*p == '-')
    {
        negativeMantissa = YES;
        p++;
    }

    uint64_t mantissa = 0;
    BOOL mantissaOverflow = NO;
    if (*p == '0')
    {
        p++;
    }
    else if (*p >= '1' && *p <= '9')
    {
        while (*p >= '0' && *p <= '9')
        {
            unsigned digit = (unsigned)(*p - '0');
            if (!mantissaOverflow)
            {
                if (mantissa > UINT64_MAX / 10ULL || (mantissa == UINT64_MAX / 10ULL && digit > UINT64_MAX % 10ULL))
                {
                    mantissaOverflow = YES;
                }
                else
                {
                    mantissa = mantissa * 10ULL + digit;
                }
            }
            p++;
        }
    }
    else
    {
        [reader setError:_jsonCorruptError(@"unable to parse number")];
        return nil;
    }

    BOOL floatingPoint = NO;
    int fraction = 0;
    if (*p == '.')
    {
        floatingPoint = YES;
        p++;
        if (*p < '0' || *p > '9')
        {
            [reader setError:_jsonCorruptError(@"unable to parse number")];
            return nil;
        }
        while (*p >= '0' && *p <= '9')
        {
            unsigned digit = (unsigned)(*p - '0');
            if (!mantissaOverflow)
            {
                if (mantissa > UINT64_MAX / 10ULL || (mantissa == UINT64_MAX / 10ULL && digit > UINT64_MAX % 10ULL))
                {
                    mantissaOverflow = YES;
                }
                else
                {
                    mantissa = mantissa * 10ULL + digit;
                    fraction++;
                }
            }
            p++;
        }
    }

    BOOL hasExponent = NO;
    BOOL negativeExponent = NO;
    int expMag = 0;
    const int MAX_EXP_MAG = 10000;
    if (*p == 'e' || *p == 'E')
    {
        hasExponent = YES;
        p++;
        if (*p == '+' || *p == '-')
        {
            negativeExponent = (*p == '-');
            p++;
        }
        if (*p < '0' || *p > '9')
        {
            [reader setError:_jsonCorruptError(@"unable to parse number")];
            return nil;
        }
        while (*p >= '0' && *p <= '9')
        {
            if (expMag < MAX_EXP_MAG)
            {
                expMag = expMag * 10 + (int)(*p - '0');
            }
            p++;
        }
    }

    *buffer = p;

    if (!hasExponent && !floatingPoint && !mantissaOverflow)
    {
        if (negativeMantissa)
        {
            unsigned long long negMag = (unsigned long long)(-(LLONG_MIN + 1)) + 1ULL;
            if (mantissa <= negMag)
            {
                long long val = (mantissa == negMag) ? LLONG_MIN : -(long long)mantissa;
                return [[NSNumber alloc] initWithLongLong:val];
            }
        }
        else
        {
            return [[NSNumber alloc] initWithUnsignedLongLong:mantissa];
        }
    }

    if (!mantissaOverflow && expMag <= 128)
    {
        long long netExp = (negativeExponent ? -(long long)expMag : (long long)expMag) - (long long)fraction;
        if (netExp >= -128 && netExp <= 127)
        {
            return [[NSDecimalNumber alloc] initWithMantissa:mantissa exponent:(short)netExp isNegative:negativeMantissa];
        }
    }

    NSUInteger sliceLen = (NSUInteger)(p - start);
    char stackNum[128];
    char *numBuf = stackNum;
    if (sliceLen >= sizeof(stackNum))
    {
        if (sliceLen == SIZE_MAX)
        {
            [reader setError:_jsonCorruptError(@"unable to parse number; out of memory")];
            return nil;
        }
        numBuf = malloc(sliceLen + 1);
        if (numBuf == NULL)
        {
            [reader setError:_jsonCorruptError(@"unable to parse number; out of memory")];
            return nil;
        }
    }
    for (NSUInteger i = 0; i < sliceLen; i++)
    {
        numBuf[i] = (char)start[i];
    }
    numBuf[sliceLen] = '\0';
    double dv = strtod_l(numBuf, NULL, (locale_t)NULL);
    if (numBuf != stackNum)
    {
        free(numBuf);
    }
    if (!isfinite(dv))
    {
        [reader setError:_jsonCorruptError(@"number out of range")];
        return nil;
    }
    return [[NSNumber alloc] initWithDouble:dv];
}

static inline NSNumber *parseBoolean(_NSJSONReader *reader, const unichar **buffer, NSJSONReadingOptions opts, NSUInteger depth)
{
    if (depth <= 1 && (opts & NSJSONReadingAllowFragments) == 0)
    {
        return nil;
    }
    if (unichar_match_ascii("true", *buffer, 4))
    {
        *buffer += 4;
        return [[NSNumber numberWithBool:YES] retain];
    }
    if (unichar_match_ascii("false", *buffer, 5))
    {
        *buffer += 5;
        return [[NSNumber numberWithBool:NO] retain];
    }
    [reader setError:_jsonCorruptError(@"unable to parse boolean")];
    return nil;
}

static inline NSNull *parseNull(_NSJSONReader *reader, const unichar **buffer, NSJSONReadingOptions opts, NSUInteger depth)
{
    if (depth <= 1 && (opts & NSJSONReadingAllowFragments) == 0)
    {
        return nil;
    }
    if (unichar_match_ascii("null", *buffer, 4))
    {
        *buffer += 4;
        return [[NSNull null] retain];
    }
    [reader setError:_jsonCorruptError(@"unable to parse null element")];
    return nil;
}

static NSDictionary *parseDictionary(_NSJSONReader *reader, const unichar **buffer, NSJSONReadingOptions opts, NSUInteger depth)
{
    if (depth > MAX_JSON_DEPTH)
    {
        handleParseFailure(reader, JSONErrorMaxDepth);
        return nil;
    }

    NSDictionary *dictionary = nil;
    id stack_keys[CONTAINER_STACK_SIZE];
    id stack_values[CONTAINER_STACK_SIZE];
    id *keys = stack_keys;
    id *values = stack_values;
    NSUInteger count = 0;
    NSUInteger capacity = CONTAINER_STACK_SIZE;
    JSONError failure = JSONErrorNone;

    (*buffer)++; // skip '{'

    while (true)
    {
        if (!skipWhitespace(reader, buffer))
        {
            failure = JSONErrorData;
            break;
        }
        if (**buffer == '}')
        {
            break;
        }
        if (**buffer != '"')
        {
            failure = JSONErrorMalformedDictionary;
            break;
        }

        id key = parseString(reader, buffer, opts, depth + 1);
        if (key == nil)
        {
            failure = JSONErrorData;
            break;
        }

        if (!skipWhitespace(reader, buffer))
        {
            [key release];
            failure = JSONErrorData;
            break;
        }
        if (**buffer != ':')
        {
            [key release];
            failure = JSONErrorMalformedDictionary;
            break;
        }
        (*buffer)++; // skip ':'

        if (!skipWhitespace(reader, buffer))
        {
            [key release];
            failure = JSONErrorData;
            break;
        }

        id value = parseObject(reader, buffer, opts, depth);
        if (value == nil)
        {
            [key release];
            failure = JSONErrorData;
            break;
        }

        if (count >= capacity)
        {
            if (capacity > SIZE_MAX / (2 * sizeof(id)))
            {
                [key release];
                [value release];
                failure = JSONErrorCatastrophic;
                break;
            }
            NSUInteger newCap = capacity * 2;
            id *newKeys = (keys == stack_keys) ? malloc(newCap * sizeof(id)) : realloc(keys, newCap * sizeof(id));
            if (newKeys == NULL)
            {
                [key release];
                [value release];
                failure = JSONErrorCatastrophic;
                break;
            }
            if (keys == stack_keys)
            {
                memcpy(newKeys, stack_keys, count * sizeof(id));
            }
            keys = newKeys;

            id *newVals = (values == stack_values) ? malloc(newCap * sizeof(id)) : realloc(values, newCap * sizeof(id));
            if (newVals == NULL)
            {
                [key release];
                [value release];
                failure = JSONErrorCatastrophic;
                break;
            }
            if (values == stack_values)
            {
                memcpy(newVals, stack_values, count * sizeof(id));
            }
            values = newVals;
            capacity = newCap;
        }

        keys[count] = key;
        values[count] = value;
        count++;

        if (!skipWhitespace(reader, buffer))
        {
            failure = JSONErrorData;
            break;
        }
        if (**buffer == ',')
        {
            (*buffer)++;
            if (!skipWhitespace(reader, buffer))
            {
                failure = JSONErrorData;
                break;
            }
            if (**buffer == '}')
            {
                failure = JSONErrorMalformedDictionary;
                break;
            }
        }
        else if (**buffer == '}')
        {
            break;
        }
        else
        {
            failure = (**buffer == '\0') ? JSONErrorEOF : JSONErrorMalformedDictionary;
            break;
        }
    }

    if (!failure)
    {
        (*buffer)++; // consume '}'
        if ((opts & NSJSONReadingMutableContainers) != 0)
        {
            CFMutableDictionaryRef mdict = CFDictionaryCreateMutable(kCFAllocatorDefault, (CFIndex)count, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
            for (NSUInteger idx = 0; idx < count; idx++)
            {
                CFDictionarySetValue(mdict, keys[idx], values[idx]);
            }
            dictionary = (NSDictionary *)mdict;
        }
        else
        {
            dictionary = (NSDictionary *)CFDictionaryCreate(kCFAllocatorDefault, (const void **)keys, (const void **)values, (CFIndex)count, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
        }
    }
    else
    {
        handleParseFailure(reader, failure);
    }

    for (NSUInteger idx = 0; idx < count; idx++)
    {
        [keys[idx] release];
        [values[idx] release];
    }
    if (keys != stack_keys)
    {
        free(keys);
    }
    if (values != stack_values)
    {
        free(values);
    }
    return dictionary;
}

static NSArray *parseArray(_NSJSONReader *reader, const unichar **buffer, NSJSONReadingOptions opts, NSUInteger depth)
{
    if (depth > MAX_JSON_DEPTH)
    {
        handleParseFailure(reader, JSONErrorMaxDepth);
        return nil;
    }

    NSArray *array = nil;
    id stack_values[CONTAINER_STACK_SIZE];
    id *values = stack_values;
    NSUInteger count = 0;
    NSUInteger capacity = CONTAINER_STACK_SIZE;
    JSONError failure = JSONErrorNone;

    (*buffer)++; // skip '['

    while (true)
    {
        if (!skipWhitespace(reader, buffer))
        {
            failure = JSONErrorData;
            break;
        }
        if (**buffer == ']')
        {
            break;
        }

        id value = parseObject(reader, buffer, opts, depth);
        if (value == nil)
        {
            failure = JSONErrorData;
            break;
        }

        if (count >= capacity)
        {
            if (capacity > SIZE_MAX / (2 * sizeof(id)))
            {
                [value release];
                failure = JSONErrorCatastrophic;
                break;
            }
            NSUInteger newCap = capacity * 2;
            id *newVals = (values == stack_values) ? malloc(newCap * sizeof(id)) : realloc(values, newCap * sizeof(id));
            if (newVals == NULL)
            {
                [value release];
                failure = JSONErrorCatastrophic;
                break;
            }
            if (values == stack_values)
            {
                memcpy(newVals, stack_values, count * sizeof(id));
            }
            values = newVals;
            capacity = newCap;
        }

        values[count++] = value;

        if (!skipWhitespace(reader, buffer))
        {
            failure = JSONErrorData;
            break;
        }
        if (**buffer == ',')
        {
            (*buffer)++;
            if (!skipWhitespace(reader, buffer))
            {
                failure = JSONErrorData;
                break;
            }
            if (**buffer == ']')
            {
                failure = JSONErrorMalformedArray;
                break;
            }
        }
        else if (**buffer == ']')
        {
            break;
        }
        else
        {
            failure = (**buffer == '\0') ? JSONErrorEOF : JSONErrorMalformedArray;
            break;
        }
    }

    if (!failure)
    {
        (*buffer)++; // consume ']'
        if ((opts & NSJSONReadingMutableContainers) != 0)
        {
            CFMutableArrayRef marr = CFArrayCreateMutable(kCFAllocatorDefault, (CFIndex)count, &kCFTypeArrayCallBacks);
            for (NSUInteger idx = 0; idx < count; idx++)
            {
                CFArrayAppendValue(marr, values[idx]);
            }
            array = (NSArray *)marr;
        }
        else
        {
            array = (NSArray *)CFArrayCreate(kCFAllocatorDefault, (const void **)values, (CFIndex)count, &kCFTypeArrayCallBacks);
        }
    }
    else
    {
        handleParseFailure(reader, failure);
    }

    for (NSUInteger idx = 0; idx < count; idx++)
    {
        [values[idx] release];
    }
    if (values != stack_values)
    {
        free(values);
    }
    return array;
}

static id parseObject(_NSJSONReader *reader, const unichar **buffer, NSJSONReadingOptions opts, NSUInteger depth)
{
    if (depth >= MAX_JSON_DEPTH)
    {
        handleParseFailure(reader, JSONErrorMaxDepth);
        return nil;
    }
    switch (**buffer)
    {
        case '[':  return parseArray(reader, buffer, opts, depth + 1);
        case '{':  return parseDictionary(reader, buffer, opts, depth + 1);
        case '"':  return parseString(reader, buffer, opts, depth + 1);
        case 'n':  return parseNull(reader, buffer, opts, depth + 1);
        case 't':
        case 'f':  return parseBoolean(reader, buffer, opts, depth + 1);
        case '\0': return nil;
        default:   return parseNumber(reader, buffer, opts, depth + 1);
    }
}

@implementation _NSJSONReader

+ (BOOL)validForJSON:(id)obj depth:(NSUInteger)depth allowFragments:(BOOL)frags
{
    if (depth > MAX_JSON_DEPTH)
    {
        return NO;
    }
    if ([obj isNSString__] || [obj isNSNumber__] || obj == [NSNull null])
    {
        return depth != 1 || frags;
    }
    if ([obj isNSArray__])
    {
        for (id item in (NSArray *)obj)
        {
            if (![_NSJSONReader validForJSON:item depth:depth + 1 allowFragments:frags])
            {
                return NO;
            }
        }
        return YES;
    }
    if ([obj isNSDictionary__])
    {
        for (id key in (NSDictionary *)obj)
        {
            if (![key isNSString__])
            {
                return NO;
            }
            id item = [(NSDictionary *)obj objectForKey:key];
            if (![_NSJSONReader validForJSON:item depth:depth + 1 allowFragments:frags])
            {
                return NO;
            }
        }
        return YES;
    }
    return NO;
}

- (void)dealloc
{
    [input release];
    [error release];
    [super dealloc];
}

- (id)parseStream:(NSInputStream *)stream options:(NSJSONReadingOptions)opts
{
    if (kind != 0)
    {
        return nil;
    }
    NSMutableData *data = [[NSMutableData alloc] init];
    uint8_t stackBuf[4096];
    BOOL readFailed = NO;

    while ([stream hasBytesAvailable])
    {
        NSInteger readLen = [stream read:stackBuf maxLength:sizeof(stackBuf)];
        if (readLen < 0)
        {
            readFailed = YES;
            break;
        }
        if (readLen == 0)
        {
            break;
        }
        [data appendBytes:stackBuf length:(NSUInteger)readLen];
    }

    if (readFailed || [stream streamStatus] == NSStreamStatusError)
    {
        NSError *streamErr = [stream streamError];
        [self setError:(streamErr != nil ? streamErr : _jsonCorruptError(@"stream read error"))];
        [data release];
        return nil;
    }

    id parsed = [self parseData:data options:opts];
    [data release];
    return parsed;
}

- (id)parseData:(NSData *)data options:(NSJSONReadingOptions)opts
{
    if (kind != 0)
    {
        return nil;
    }
    if (data == nil || [data length] == 0)
    {
        [self setError:_jsonCorruptError(@"unexpected end of document")];
        return nil;
    }
    NSUInteger bom = 0;
    NSStringEncoding encoding = [self findEncodingFromData:data withBOMSkipLength:&bom];
    if (encoding != NSUTF8StringEncoding)
    {
        NSUInteger dataLen = [data length];
        if (bom >= dataLen)
        {
            [self setError:_jsonCorruptError(@"unexpected end of document")];
            return nil;
        }
        NSString *str = [[NSString alloc] initWithBytes:(const uint8_t *)[data bytes] + bom
                                                 length:dataLen - bom
                                               encoding:encoding];
        data = [str dataUsingEncoding:NSUTF8StringEncoding];
        [str release];
        if (data == nil)
        {
            [self setError:_jsonCorruptError(@"unable to decode JSON data")];
            return nil;
        }
        bom = 0;
    }
    return [self parseUTF8JSONData:data skipBytes:bom options:opts];
}

- (NSStringEncoding)findEncodingFromData:(NSData *)data withBOMSkipLength:(NSUInteger *)bomLength
{
    NSStringEncoding encoding = NSUTF8StringEncoding;
    if ([data length] >= 4)
    {
        uint8_t b[4] = { 0, 0, 0, 0 };
        [data getBytes:b length:4];
        // _NSDetectEncodingFromBOM compares against big-endian constants.
        uint32_t BOM = ((uint32_t)b[0] << 24) | ((uint32_t)b[1] << 16) | ((uint32_t)b[2] << 8) | (uint32_t)b[3];
        _NSDetectEncodingFromBOM(BOM, &encoding, bomLength);
    }
    return encoding;
}

- (id)parseUTF8JSONData:(NSData *)data skipBytes:(NSUInteger)skip options:(NSJSONReadingOptions)opts
{
    if (kind != 0)
    {
        return nil;
    }
    if (data == nil || skip >= [data length])
    {
        [self setError:_jsonCorruptError(@"unexpected end of document")];
        return nil;
    }

    kind = opts;
    input = [data retain];
    const uint8_t *rawBytes = (const uint8_t *)[data bytes];
    NSString *str = [[NSString alloc] initWithBytes:rawBytes + skip
                                             length:[data length] - skip
                                           encoding:NSUTF8StringEncoding];
    if (str == nil)
    {
        [self setError:_jsonCorruptError(@"invalid UTF-8 JSON data")];
        return nil;
    }

    NSUInteger strLen = [str length];
    unichar stackBuf[READER_STACK_CHARS];
    unichar *jsonBuffer = stackBuf;
    if (strLen >= READER_STACK_CHARS)
    {
        if (strLen >= SIZE_MAX / sizeof(unichar))
        {
            [str release];
            [self setError:_jsonCorruptError(@"unable to parse document; out of memory")];
            return nil;
        }
        jsonBuffer = malloc((strLen + 1) * sizeof(unichar));
        if (jsonBuffer == NULL)
        {
            [str release];
            [self setError:_jsonCorruptError(@"unable to parse document; out of memory")];
            return nil;
        }
    }

    [str getCharacters:jsonBuffer range:NSMakeRange(0, strLen)];
    jsonBuffer[strLen] = '\0';
    [str release];

    id jsonObject = nil;
    const unichar *jsonData = jsonBuffer;
    do
    {
        if (!skipWhitespace(self, &jsonData))
        {
            break;
        }
        if ((opts & NSJSONReadingAllowFragments) == 0 && *jsonData != '[' && *jsonData != '{')
        {
            [self setError:_jsonCorruptError(@"expected object or array when NSJSONReadingAllowFragments is not set")];
            break;
        }
        jsonObject = parseObject(self, &jsonData, opts, 0);
        if (jsonObject == nil)
        {
            if ([self error] == nil)
            {
                [self setError:_jsonCorruptError(@"unexpected end of document")];
            }
            break;
        }
        while (is_json_whitespace(*jsonData))
        {
            jsonData++;
        }
        if ((NSUInteger)(jsonData - jsonBuffer) != strLen)
        {
            [jsonObject release];
            jsonObject = nil;
            [self setError:_jsonCorruptError(@"garbage at end of document")];
        }
    } while (0);

    if (jsonBuffer != stackBuf)
    {
        free(jsonBuffer);
    }
    return [jsonObject autorelease];
}

- (void)setError:(NSError *)err
{
    if (![error isEqual:err])
    {
        [error release];
        error = [err retain];
    }
}

- (NSError *)error
{
    return error;
}

@end

@implementation _NSJSONWriter

- (void)dealloc
{
    if (freeDataBuffer && dataBuffer != NULL)
    {
        free(dataBuffer);
    }
    [outputStream release];
    [super dealloc];
}

static BOOL _writerFlush(_NSJSONWriter *w)
{
    if (w->outputStream == nil || w->dataLen == 0)
    {
        return YES;
    }
    NSUInteger written = 0;
    while (written < w->dataLen)
    {
        NSInteger n = [w->outputStream write:(const uint8_t *)(w->dataBuffer + written)
                                   maxLength:w->dataLen - written];
        if (n <= 0)
        {
            if (written > 0)
            {
                memmove(w->dataBuffer, w->dataBuffer + written, w->dataLen - written);
                w->dataLen -= written;
            }
            return NO;
        }
        written += (NSUInteger)n;
        w->totalDataWritten += n;
    }
    w->dataLen = 0;
    return YES;
}

static BOOL _writerEnsure(_NSJSONWriter *w, NSUInteger extra)
{
    if (extra > SIZE_MAX - w->dataLen)
    {
        return NO;
    }
    if (w->outputStream != nil && w->dataLen > 0 &&
        (extra > WRITER_STREAM_FLUSH_SIZE || w->dataLen + extra > WRITER_STREAM_FLUSH_SIZE))
    {
        if (!_writerFlush(w))
        {
            return NO;
        }
    }
    NSUInteger needed = w->dataLen + extra;
    if (needed <= w->dataBufferLen)
    {
        return YES;
    }
    NSUInteger newCap = w->dataBufferLen ? w->dataBufferLen : (w->outputStream != nil ? WRITER_STREAM_FLUSH_SIZE : 256);
    while (newCap < needed)
    {
        if (newCap > SIZE_MAX / 2)
        {
            newCap = needed;
            break;
        }
        newCap *= 2;
    }
    char *newBuf = w->freeDataBuffer ? realloc(w->dataBuffer, newCap) : malloc(newCap);
    if (newBuf == NULL)
    {
        return NO;
    }
    w->dataBuffer = newBuf;
    w->dataBufferLen = newCap;
    w->freeDataBuffer = YES;
    return YES;
}

static inline BOOL _writerAppendBytes(_NSJSONWriter *w, const char *bytes, NSUInteger len)
{
    if (len == 0)
    {
        return YES;
    }
    if (!_writerEnsure(w, len))
    {
        return NO;
    }
    memcpy(w->dataBuffer + w->dataLen, bytes, len);
    w->dataLen += len;
    return YES;
}

static inline BOOL _writerAppendByte(_NSJSONWriter *w, char ch)
{
    if (!_writerEnsure(w, 1))
    {
        return NO;
    }
    w->dataBuffer[w->dataLen++] = ch;
    return YES;
}

static BOOL _writerEmitCodePoint(_NSJSONWriter *w, uint32_t cp)
{
    char utf8[4];
    if (cp <= 0x7F)
    {
        return _writerAppendByte(w, (char)cp);
    }
    if (cp <= 0x7FF)
    {
        utf8[0] = (char)(0xC0 | (cp >> 6));
        utf8[1] = (char)(0x80 | (cp & 0x3F));
        return _writerAppendBytes(w, utf8, 2);
    }
    if (cp <= 0xFFFF)
    {
        utf8[0] = (char)(0xE0 | (cp >> 12));
        utf8[1] = (char)(0x80 | ((cp >> 6) & 0x3F));
        utf8[2] = (char)(0x80 | (cp & 0x3F));
        return _writerAppendBytes(w, utf8, 3);
    }
    utf8[0] = (char)(0xF0 | (cp >> 18));
    utf8[1] = (char)(0x80 | ((cp >> 12) & 0x3F));
    utf8[2] = (char)(0x80 | ((cp >> 6) & 0x3F));
    utf8[3] = (char)(0x80 | (cp & 0x3F));
    return _writerAppendBytes(w, utf8, 4);
}

static BOOL _writerWriteString(_NSJSONWriter *w, NSString *string)
{
    static const char hex[] = "0123456789abcdef";
    if (!_writerAppendByte(w, '"'))
    {
        return NO;
    }

    NSUInteger length = [string length];
    unichar chunk[WRITER_CHUNK_CHARS];
    char ascii[WRITER_CHUNK_CHARS];
    NSUInteger asciiLen = 0;
    unichar pendingLead = 0;

    for (NSUInteger pos = 0; pos < length; pos += WRITER_CHUNK_CHARS)
    {
        NSUInteger rem = length - pos;
        NSUInteger n = rem < WRITER_CHUNK_CHARS ? rem : WRITER_CHUNK_CHARS;
        [string getCharacters:chunk range:NSMakeRange(pos, n)];

        for (NSUInteger i = 0; i < n; i++)
        {
            unichar c = chunk[i];
            if (pendingLead != 0)
            {
                if (is_surrogate_trail(c))
                {
                    uint32_t cp = 0x10000u + ((((uint32_t)pendingLead - 0xD800u) << 10) | ((uint32_t)c - 0xDC00u));
                    pendingLead = 0;
                    if (!_writerEmitCodePoint(w, cp))
                    {
                        return NO;
                    }
                    continue;
                }
                pendingLead = 0;
                if (!_writerEmitCodePoint(w, 0xFFFDu))
                {
                    return NO;
                }
            }

            if (c >= 0x20 && c < 0x80 && c != '"' && c != '\\')
            {
                ascii[asciiLen++] = (char)c;
                continue;
            }
            if (asciiLen > 0)
            {
                if (!_writerAppendBytes(w, ascii, asciiLen))
                {
                    return NO;
                }
                asciiLen = 0;
            }

            switch (c)
            {
                case '"':  if (!_writerAppendBytes(w, "\\\"", 2)) return NO; break;
                case '\\': if (!_writerAppendBytes(w, "\\\\", 2)) return NO; break;
                case '\b': if (!_writerAppendBytes(w, "\\b", 2)) return NO; break;
                case '\f': if (!_writerAppendBytes(w, "\\f", 2)) return NO; break;
                case '\n': if (!_writerAppendBytes(w, "\\n", 2)) return NO; break;
                case '\r': if (!_writerAppendBytes(w, "\\r", 2)) return NO; break;
                case '\t': if (!_writerAppendBytes(w, "\\t", 2)) return NO; break;
                default:
                    if (c < 0x20)
                    {
                        char esc[6] = { '\\', 'u', '0', '0', hex[(c >> 4) & 0xF], hex[c & 0xF] };
                        if (!_writerAppendBytes(w, esc, 6)) return NO;
                    }
                    else if (is_surrogate_lead(c))
                    {
                        pendingLead = c;
                    }
                    else if (is_surrogate_trail(c))
                    {
                        if (!_writerEmitCodePoint(w, 0xFFFDu)) return NO;
                    }
                    else if (!_writerEmitCodePoint(w, c))
                    {
                        return NO;
                    }
                    break;
            }
        }
        if (asciiLen > 0)
        {
            if (!_writerAppendBytes(w, ascii, asciiLen))
            {
                return NO;
            }
            asciiLen = 0;
        }
    }

    if (pendingLead != 0 && !_writerEmitCodePoint(w, 0xFFFDu))
    {
        return NO;
    }
    return _writerAppendByte(w, '"');
}

static BOOL _writerWriteObject(_NSJSONWriter *w, id object, NSJSONWritingOptions opts, NSUInteger depth);

static BOOL _writerWriteDictionary(_NSJSONWriter *w, NSDictionary *object, NSJSONWritingOptions opts, NSUInteger depth)
{
    BOOL pretty = (opts & NSJSONWritingPrettyPrinted) != 0;
    if (!_writerAppendBytes(w, pretty ? "{\n" : "{", pretty ? 2 : 1))
    {
        return NO;
    }
    NSUInteger count = [object count];
    NSUInteger idx = 0;
    for (id key in object)
    {
        id value = [object objectForKey:key];
        if (pretty)
        {
            for (NSUInteger i = 0; i < depth; i++)
            {
                if (!_writerAppendByte(w, '\t')) return NO;
            }
        }
        if (!_writerWriteString(w, (NSString *)key) || !_writerAppendByte(w, ':'))
        {
            return NO;
        }
        if (!_writerWriteObject(w, value, opts, depth))
        {
            return NO;
        }
        if (idx + 1 < count && !_writerAppendByte(w, ','))
        {
            return NO;
        }
        if (pretty && !_writerAppendByte(w, '\n'))
        {
            return NO;
        }
        idx++;
    }
    return _writerAppendByte(w, '}');
}

static BOOL _writerWriteArray(_NSJSONWriter *w, NSArray *object, NSJSONWritingOptions opts, NSUInteger depth)
{
    BOOL pretty = (opts & NSJSONWritingPrettyPrinted) != 0;
    if (!_writerAppendBytes(w, pretty ? "[\n" : "[", pretty ? 2 : 1))
    {
        return NO;
    }
    NSUInteger count = [object count];
    NSUInteger idx = 0;
    for (id value in object)
    {
        if (pretty)
        {
            for (NSUInteger i = 0; i < depth; i++)
            {
                if (!_writerAppendByte(w, '\t')) return NO;
            }
        }
        if (!_writerWriteObject(w, value, opts, depth))
        {
            return NO;
        }
        if (idx + 1 < count && !_writerAppendByte(w, ','))
        {
            return NO;
        }
        if (pretty && !_writerAppendByte(w, '\n'))
        {
            return NO;
        }
        idx++;
    }
    return _writerAppendByte(w, ']');
}

static BOOL _writerWriteObject(_NSJSONWriter *w, id object, NSJSONWritingOptions opts, NSUInteger depth)
{
    if ([object isNSString__])
    {
        return _writerWriteString(w, (NSString *)object);
    }
    if ([object isNSDictionary__])
    {
        return _writerWriteDictionary(w, (NSDictionary *)object, opts, depth + 1);
    }
    if ([object isNSArray__])
    {
        return _writerWriteArray(w, (NSArray *)object, opts, depth + 1);
    }
    if (object == [NSNull null])
    {
        return _writerAppendBytes(w, "null", 4);
    }
    if ((CFBooleanRef)object == kCFBooleanTrue)
    {
        return _writerAppendBytes(w, "true", 4);
    }
    if ((CFBooleanRef)object == kCFBooleanFalse)
    {
        return _writerAppendBytes(w, "false", 5);
    }
    if ([object isNSNumber__])
    {
        NSString *value = [object stringValue];
        const char *utf8 = [value UTF8String];
        if (utf8 == NULL)
        {
            return NO;
        }
        return _writerAppendBytes(w, utf8, strlen(utf8));
    }
    return NO;
}

- (int)appendString:(NSString *)string range:(NSRange)range
{
    NSString *slice = (range.location == 0 && range.length == [string length])
        ? string
        : [string substringWithRange:range];
    const char *utf8 = [slice UTF8String];
    if (utf8 == NULL)
    {
        return -1;
    }
    NSUInteger len = strlen(utf8);
    if (len > INT_MAX || !_writerAppendBytes(self, utf8, len) || !_writerFlush(self))
    {
        return -1;
    }
    return (int)len;
}

- (NSInteger)writeRootObject:(id)object toStream:(NSOutputStream *)stream options:(NSJSONWritingOptions)opts error:(NSError **)error
{
    if (outputStream != stream)
    {
        [outputStream release];
        outputStream = [stream retain];
    }
    kind = opts;
    totalDataWritten = 0;
    dataLen = 0;
    if (!_writerWriteObject(self, object, opts, 0) || !_writerFlush(self))
    {
        if (error != NULL)
        {
            NSError *streamErr = [outputStream streamError];
            *error = (streamErr != nil) ? streamErr : _jsonCorruptError(@"unable to serialize JSON object");
        }
        return 0;
    }
    return totalDataWritten;
}

- (NSData *)dataWithRootObject:(id)object options:(NSJSONWritingOptions)options error:(NSError **)error
{
    [outputStream release];
    outputStream = nil;
    kind = options;
    totalDataWritten = 0;
    dataLen = 0;
    if (!_writerWriteObject(self, object, options, 0))
    {
        if (error != NULL)
        {
            *error = _jsonCorruptError(@"unable to serialize JSON object");
        }
        return nil;
    }
    if (dataLen == 0)
    {
        return [NSData data];
    }
    NSData *data = [[NSData alloc] initWithBytesNoCopy:dataBuffer length:dataLen freeWhenDone:YES];
    dataBuffer = NULL;
    dataBufferLen = 0;
    dataLen = 0;
    freeDataBuffer = NO;
    return [data autorelease];
}

@end

// Writing an object that would not give valid JSON raises, as documented.
static void raiseIfInvalidForWriting(id obj, NSJSONWritingOptions opt)
{
    if (![_NSJSONReader validForJSON:obj depth:1 allowFragments:(opt & NSJSONWritingFragmentsAllowed) != 0])
    {
        [NSException raise:NSInvalidArgumentException format:@"Invalid type in JSON write"];
    }
}

@implementation NSJSONSerialization

+ (BOOL)isValidJSONObject:(id)obj
{
    return [_NSJSONReader validForJSON:obj depth:1 allowFragments:NO];
}

+ (NSData *)dataWithJSONObject:(id)obj options:(NSJSONWritingOptions)opt error:(NSError **)error
{
    if (obj == nil)
    {
        [NSException raise:NSInvalidArgumentException format:@"object parameter is nil"];
        return nil;
    }
    raiseIfInvalidForWriting(obj, opt);
    _NSJSONWriter *writer = [[_NSJSONWriter alloc] init];
    NSData *data = [writer dataWithRootObject:obj options:opt error:error];
    [writer release];
    return data;
}

+ (id)JSONObjectWithData:(NSData *)data options:(NSJSONReadingOptions)opt error:(NSError **)error
{
    _NSJSONReader *reader = [[_NSJSONReader alloc] init];
    id parsed = [reader parseData:data options:opt];
    if (error != NULL && parsed == nil)
    {
        *error = [[[reader error] retain] autorelease];
    }
    [reader release];
    return parsed;
}

+ (NSInteger)writeJSONObject:(id)obj toStream:(NSOutputStream *)stream options:(NSJSONWritingOptions)opt error:(NSError **)error
{
    if (obj == nil)
    {
        [NSException raise:NSInvalidArgumentException format:@"object parameter is nil"];
        return 0;
    }
    if ([stream streamStatus] < NSStreamStatusOpen)
    {
        [NSException raise:NSInvalidArgumentException format:@"stream must be open before usage"];
        return 0;
    }
    raiseIfInvalidForWriting(obj, opt);
    _NSJSONWriter *writer = [[_NSJSONWriter alloc] init];
    NSInteger written = [writer writeRootObject:obj toStream:stream options:opt error:error];
    [writer release];
    return written;
}

+ (id)JSONObjectWithStream:(NSInputStream *)stream options:(NSJSONReadingOptions)opt error:(NSError **)error
{
    if ([stream streamStatus] < NSStreamStatusOpen)
    {
        [NSException raise:NSInvalidArgumentException format:@"stream must be open before usage"];
        return nil;
    }
    _NSJSONReader *reader = [[_NSJSONReader alloc] init];
    id parsed = [reader parseStream:stream options:opt];
    if (error != NULL && parsed == nil)
    {
        *error = [[[reader error] retain] autorelease];
    }
    [reader release];
    return parsed;
}

@end
