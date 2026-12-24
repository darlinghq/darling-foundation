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

@implementation _NSJSONReader

+ (BOOL)validForJSON:(id)obj depth:(NSUInteger)depth allowFragments:(BOOL)frags
{
    BOOL isString = [obj isNSString__];
    BOOL isNumber = [obj isNSNumber__];
    BOOL isArray = [obj isNSArray__];
    BOOL isDictionary = [obj isNSDictionary__];
    BOOL isNull = obj == [NSNull null];

    if (isString || isNumber || isNull)
    {
        // At the top level, only with fragments allowed.
        return depth != 1 || frags;
    }
    else if (isArray)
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
    else if (isDictionary)
    {
        for (id key in (NSDictionary *)obj)
        {
            id item = [(NSDictionary *)obj objectForKey:key];
            if (![_NSJSONReader validForJSON:key depth:depth + 1 allowFragments:frags])
            {
                return NO;
            }
            if (![_NSJSONReader validForJSON:item depth:depth + 1 allowFragments:frags])
            {
                return NO;
            }
        }
        return YES;
    }
    return NO;
}

- (id)init
{
    self = [super init];
    if (self)
    {

    }
    return self;
}

- (void)dealloc
{
    [input release];
    [error release];
    [super dealloc];
}

- (id)parseStream:(NSInputStream *)stream options:(NSJSONReadingOptions)opts
{
    id parsed = nil;
    if (kind == 0)
    {
        NSMutableData *data = [[NSMutableData alloc] init];

        while ([stream hasBytesAvailable])
        {
            uint8_t *buffer = NULL;
            NSUInteger len = 0;
            BOOL needsFree = NO;
            if (![stream getBuffer:&buffer length:&len])
            {
                len = 1024;
                buffer = malloc(len);
                needsFree = YES;
                len = [stream read:buffer maxLength:len];
            }

            [data appendBytes:buffer length:len];

            if (needsFree)
            {
                free(buffer);
            }
        }
        NSStreamStatus status = [stream streamStatus];
        if (status == NSStreamStatusError)
        {
            [self setError:[stream streamError]];
        }
        parsed = [self parseData:data options:opts];
        [data release];
    }
    return parsed;
}

- (id)parseData:(NSData *)data options:(NSJSONReadingOptions)opts
{
    id parsed = nil;
    if (kind == 0)
    {
        NSUInteger bom = 0;
        NSStringEncoding encoding = [self findEncodingFromData:data withBOMSkipLength:&bom];
        if (encoding != NSUTF8StringEncoding)
        {
            NSString *str = [[NSString alloc] initWithBytes:[data bytes] length:[data length] encoding:encoding];
            data = [str dataUsingEncoding:NSUTF8StringEncoding];
            [str release];
            if (data == nil)
            {
                // TODO: fault here with an error?
                // and how can this even reasonably happen? JSON
                return nil;
            }
        }
        return [self parseUTF8JSONData:data skipBytes:bom options:opts];
    }
    return [parsed autorelease];
}

- (NSStringEncoding)findEncodingFromData:(NSData *)data withBOMSkipLength:(NSUInteger *)bomLength
{
    NSStringEncoding encoding = NSUTF8StringEncoding;
    uint32_t BOM;

    if ([data length] > 4)
    {
        [data getBytes:&BOM length:4];
        _NSDetectEncodingFromBOM(BOM, &encoding, bomLength);
    }

    return encoding;
}

static inline unichar incrementBuffer(unichar **buffer) {
    *buffer = *buffer + 1;
    return **buffer;
}

static inline BOOL is_utf8_whitespace(unichar *buffer) {
    if (isspace(*buffer)) {
        return YES;
    }
    // TODO: does JSON support other whitespace characters other than 0x20, 0x09, 0x0a, 0x0b, 0x0c, and 0x0d?
    /*
     U+0020  SPACE
     U+00A0  NO-BREAK SPACE
     U+1680  OGHAM SPACE MARK
     U+180E  MONGOLIAN VOWEL SEPARATOR
     U+2000  EN QUAD
     U+2001  EM QUAD
     U+2002  EN SPACE
     U+2003  EM SPACE
     U+2004  THREE-PER-EM SPACE
     U+2005  FOUR-PER-EM SPACE
     U+2006  SIX-PER-EM SPACE
     U+2007  FIGURE SPACE
     U+2008  PUNCTUATION SPACE
     U+2009  THIN SPACE
     U+200A  HAIR SPACE
     U+200B  ZERO WIDTH SPACE
     U+202F  NARROW NO-BREAK SPACE
     U+205F  MEDIUM MATHEMATICAL SPACE
     U+3000  IDEOGRAPHIC SPACE
     U+FEFF  ZERO WIDTH NO-BREAK SPACE
     */
    return NO;
}

static inline BOOL is_surrogate_lead(unichar c)
{
    return 0xD800 <= c && c <= 0xDBFF;
}

static inline BOOL is_surrogate_trail(unichar c)
{
    return 0xDC00 <= c && c <= 0xDFFF;
}

static inline BOOL skipWhitespace(_NSJSONReader *reader, unichar **buffer) {
    unichar *data = *buffer;
    BOOL success = YES;

    while (is_utf8_whitespace(data)) {
        if (!incrementBuffer(&data)) {
            success = NO;
            [reader setError:[NSError errorWithDomain:NSCocoaErrorDomain code:NSPropertyListReadCorruptError userInfo:[NSDictionary dictionaryWithObjects:(id[]){ @"unexpected end of document" } forKeys:(id[]){ NSLocalizedDescriptionKey } count:1]]];
            break;
        }
    }

    *buffer = data;
    return success;
}



static inline NSDictionary *parseDictionary(_NSJSONReader *reader, unichar **buffer, NSJSONReadingOptions opts, NSUInteger depth);
static inline NSArray *parseArray(_NSJSONReader *reader, unichar **buffer, NSJSONReadingOptions opts, NSUInteger depth);
static inline NSString *parseString(_NSJSONReader *reader, unichar **buffer, NSJSONReadingOptions opts, NSUInteger depth);
static inline NSNumber *parseNumber(_NSJSONReader *reader, unichar **buffer, NSJSONReadingOptions opts, NSUInteger depth);
static inline NSNumber *parseBoolean(_NSJSONReader *reader, unichar **buffer, NSJSONReadingOptions opts, NSUInteger depth);
static inline NSNull *parseNull(_NSJSONReader *reader, unichar **buffer, NSJSONReadingOptions opts, NSUInteger depth);
static inline id parseObject(_NSJSONReader *reader, unichar **buffer, NSJSONReadingOptions opts, NSUInteger depth);

#define STACK_SIZE 31

typedef enum {
    JSONErrorNone = 0,
    JSONErrorEOF,
    JSONErrorMalformedDictionary,
    JSONErrorMalformedArray,
    JSONErrorMalformedStringEscaping,
    JSONErrorUnterminatedString,
    JSONErrorData, // NOTE: pass-through, handled by non-collection element's parser, e.g. parseNumber
    JSONErrorCatastrophic,
} JSONError;

@class _NSJSONReader;
static inline void handleParseFailure(_NSJSONReader *reader, JSONError failure);

static inline NSDictionary *parseDictionary(_NSJSONReader *reader, unichar **buffer, NSJSONReadingOptions opts, NSUInteger depth)
{
    NSDictionary *dictionary = nil;
    id stack_keys[STACK_SIZE];
    id stack_values[STACK_SIZE];
    id *keys = &stack_keys[0];
    id *values = &stack_values[0];
    NSUInteger count = 0;
    NSUInteger capacity = STACK_SIZE;
    JSONError failure = JSONErrorNone;

    incrementBuffer(buffer); //skip '{'

    while (**buffer != '}') {
        if (!skipWhitespace(reader, buffer)) {
            failure = JSONErrorData;
            break;
        }
        if (**buffer == '}') {
            failure = JSONErrorNone;
            break;
        }

        id key = parseObject(reader, buffer, opts, depth);
        if (key == nil) {
            failure = JSONErrorData;
            break;
        }

        if (!skipWhitespace(reader, buffer)) {
            failure = JSONErrorData;
            break;
        }

        if (**buffer != ':') {
            failure = JSONErrorMalformedDictionary;
            break;
        } else if (!incrementBuffer(buffer)) {
            failure = JSONErrorEOF;
            break;
        }

        if (!skipWhitespace(reader, buffer)) {
            failure = JSONErrorData;
            break;
        }

        id value = parseObject(reader, buffer, opts, depth);
        if (value == nil) {
            failure = JSONErrorData;
            break;
        }

        if (!skipWhitespace(reader, buffer)) {
            failure = JSONErrorData;
            break;
        }

        if (**buffer == ',') {
            incrementBuffer(buffer);
        } else if (**buffer == '}') {
            failure = JSONErrorNone;
        } else {
            if (**buffer == '\0') {
                failure = JSONErrorEOF;
            } else {
                failure = JSONErrorMalformedDictionary;
            }
            break;
        }

        if (count + 1 > STACK_SIZE &&
            keys == &stack_keys[0] &&
            values == &stack_values[0]) {
            capacity *= 2;
            keys = malloc(sizeof(id) * capacity);
            if (keys == NULL) {
                failure = JSONErrorCatastrophic;
                break;
            }
            values = malloc(sizeof(id) * capacity);
            if (values == NULL) {
                failure = JSONErrorCatastrophic;
                break;
            }
            memcpy(keys, &stack_keys[0], sizeof(id) * count);
            memcpy(values, &stack_values[0], sizeof(id) * count);
        } else if (count + 1 > capacity) {
            capacity *= 2;
            keys = realloc(keys, sizeof(id) * capacity);
            if (keys == NULL) {
                failure = JSONErrorCatastrophic;
                break;
            }
            values = realloc(values, sizeof(id) * capacity);
            if (values == NULL) {
                failure = JSONErrorCatastrophic;
                break;
            }
        }

        keys[count] = key;
        values[count] = value;
        count++;
    }

    if (!failure) {
        incrementBuffer(buffer); // consume }
        if ((opts & NSJSONReadingMutableContainers) != 0) {
            dictionary = (NSDictionary *)CFDictionaryCreateMutable(kCFAllocatorDefault, count, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
            for (NSUInteger idx = 0; idx < count; idx++) {
                if ([(NSObject *)keys[idx] respondsToSelector:@selector(copyWithZone:)]) {
                    CFDictionarySetValue((CFMutableDictionaryRef)dictionary, keys[idx], values[idx]);
                } else {
                    CFRelease((CFMutableDictionaryRef)dictionary);
                    dictionary = nil;
                    // does this throw?
                    // @throw [NSException exceptionWithName:NSInvalidArgumentException reason:[NSString stringWithFormat:@""] userInfo:@{}];
                    break;
                }
            }
        } else {
            dictionary = (NSDictionary *)CFDictionaryCreate(kCFAllocatorDefault, (const void **)keys, (const void **)values, count, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
        }
    } else {
        handleParseFailure(reader, failure);
    }

    for (NSUInteger idx = 0; idx < count; idx++) {
        if (keys != &stack_keys[0] && keys != NULL) {
            [keys[idx] release];
        } else if (keys == NULL) {
            [stack_keys[idx] release];
        }
        if (values != NULL) {
            [values[idx] release];
        } else if (values == NULL) {
            [stack_values[idx] release];
        }
    }

    if (keys != &stack_keys[0] && keys != NULL) {
        free(keys);
    }

    if (values != &stack_values[0] && values != NULL) {
        free(values);
    }

    return dictionary;
}

static inline NSArray *parseArray(_NSJSONReader *reader, unichar **buffer, NSJSONReadingOptions opts, NSUInteger depth) {
    NSArray *array = nil;
    id stack_values[STACK_SIZE];
    id *values = &stack_values[0];
    NSUInteger count = 0;
    NSUInteger capacity = STACK_SIZE;
    JSONError failure = JSONErrorNone;

    incrementBuffer(buffer); //skip '['

    while (**buffer != ']') {
        if (!skipWhitespace(reader, buffer)) {
            failure = JSONErrorData;
            break;
        }
        if (**buffer == ']') {
            failure = JSONErrorNone;
            break;
        }

        id value = parseObject(reader, buffer, opts, depth);
        if (value == nil) {
            failure = JSONErrorData;
            break;
        }

        if (!skipWhitespace(reader, buffer)) {
            failure = JSONErrorData;
            break;
        }

        if (**buffer == ',') {
            incrementBuffer(buffer);
        } else if (**buffer == ']') {
            failure = JSONErrorNone;
        } else {
            if (**buffer == '\0') {
                failure = JSONErrorEOF;
            } else {
                failure = JSONErrorMalformedArray;
            }
            break;
        }

        if (count + 1 > STACK_SIZE &&
            values == &stack_values[0]) {
            capacity *= 2;
            values = malloc(sizeof(id) * capacity);
            if (values == NULL) {
                failure = JSONErrorCatastrophic;
                break;
            }
            memcpy(values, &stack_values[0], sizeof(id) * count);
        } else if (count + 1 > capacity) {
            capacity *= 2;
            values = realloc(values, sizeof(id) * capacity);
            if (values == NULL) {
                failure = JSONErrorCatastrophic;
                break;
            }
        }

        values[count] = value;
        count++;
    }

    if (!failure) {
        incrementBuffer(buffer); // consume ]
        if ((opts & NSJSONReadingMutableContainers) != 0) {
            array = (NSArray *)CFArrayCreateMutable(kCFAllocatorDefault, count, &kCFTypeArrayCallBacks);
            for (CFIndex idx = 0; idx < count; idx++) {
                id object = values[idx];
                CFArrayInsertValueAtIndex((CFMutableArrayRef)array, idx, (const void *)object);
            }
        } else {
            array = (NSArray *)CFArrayCreate(kCFAllocatorDefault, (const void **)values, count, &kCFTypeArrayCallBacks);
        }
    } else {
        handleParseFailure(reader, failure);
    }

    for (NSUInteger idx = 0; idx < count; idx++) {
        if (values != NULL) {
            [values[idx] release];
        } else if (values == NULL) {
            [stack_values[idx] release];
        }
    }

    if (values != &stack_values[0] && values != NULL) {
        free(values);
    }

    return array;
}

static inline void handleParseFailure(_NSJSONReader *reader, JSONError failure) {
    switch(failure) {
        case JSONErrorEOF:
            // "{\"foo\" : \"bar\""
            // "[1,2" (improper terminator)
            [reader setError:[NSError errorWithDomain:NSCocoaErrorDomain code:NSPropertyListReadCorruptError userInfo:[NSDictionary dictionaryWithObjects:(id[]){ @"unexpected end of document" } forKeys:(id[]){ NSLocalizedDescriptionKey } count:1]]];
            break;
        case JSONErrorMalformedDictionary:
            // "{\"foo\" \"bar\"" (improper separator)
            [reader setError:[NSError errorWithDomain:NSCocoaErrorDomain code:NSPropertyListReadCorruptError userInfo:[NSDictionary dictionaryWithObjects:(id[]){ @"unable to parse dictionary" } forKeys:(id[]){ NSLocalizedDescriptionKey } count:1]]];
            break;
        case JSONErrorMalformedArray:
            // "[1 2" (improper separator)
            [reader setError:[NSError errorWithDomain:NSCocoaErrorDomain code:NSPropertyListReadCorruptError userInfo:[NSDictionary dictionaryWithObjects:(id[]){ @"unable to parse array" } forKeys:(id[]){ NSLocalizedDescriptionKey } count:1]]];
            break;
        case JSONErrorMalformedStringEscaping:
            [reader setError:[NSError errorWithDomain:NSCocoaErrorDomain code:NSPropertyListReadCorruptError userInfo:[NSDictionary dictionaryWithObjects:(id[]){ @"unable to parse string; invalid escaping" } forKeys:(id[]){ NSLocalizedDescriptionKey } count:1]]];
            break;
        case JSONErrorUnterminatedString:
            [reader setError:[NSError errorWithDomain:NSCocoaErrorDomain code:NSPropertyListReadCorruptError userInfo:[NSDictionary dictionaryWithObjects:(id[]){ @"unterminated string literal" } forKeys:(id[]){ NSLocalizedDescriptionKey } count:1]]];
            break;
        case JSONErrorCatastrophic:
            [reader setError:[NSError errorWithDomain:NSCocoaErrorDomain code:NSPropertyListReadCorruptError userInfo:[NSDictionary dictionaryWithObjects:(id[]){ @"unable to parse document; out of memory" } forKeys:(id[]){ NSLocalizedDescriptionKey } count:1]]];
            break;
        case JSONErrorNone:
        case JSONErrorData:
        default:
            break;
    }
}

static inline unichar parseUnicode(_NSJSONReader *reader, unichar **buffer, BOOL *success) {
    unichar num = 0;
    if (success) {
        *success = NO;
    }
    NSUInteger idx;
    for (idx = 0; idx < 4; idx++) {
        num *= 16;
        char ch = **buffer;
        if (ch == '\0') {
            return 0;
        }
        *buffer = *buffer + 1;
        if ('0' <= ch && ch <= '9') {
            num += ch - '0' + 0x00;
        } else if ('a' <= ch && ch <= 'f') {
            num += ch - 'a' + 0x0a;
        } else if ('A' <= ch && ch <= 'F') {
            num += ch - 'A' + 0x0a;
        } else {
            return 0;
        }
    }
    if (idx == 4 && success) {
        *success = YES;
    }
    return num;
}

static inline NSUInteger parseEscape(_NSJSONReader *reader, unichar **buffer, unichar *characters, NSUInteger idx) {
    switch (incrementBuffer(buffer)) {
        case '\\':
            characters[idx] = '\\';
            incrementBuffer(buffer);
            return 1;
        case '"':
            characters[idx] = '"';
            incrementBuffer(buffer);
            return 1;
        case '/':
            characters[idx] = '/';
            incrementBuffer(buffer);
            return 1;
        case 'b':
            characters[idx] = '\b';
            incrementBuffer(buffer);
            return 1;
        case 'f':
            characters[idx] = '\f';
            incrementBuffer(buffer);
            return 1;
        case 'n':
            characters[idx] = '\n';
            incrementBuffer(buffer);
            return 1;
        case 'r':
            characters[idx] = '\r';
            incrementBuffer(buffer);
            return 1;
        case 't':
            characters[idx] = '\t';
            incrementBuffer(buffer);
            return 1;
        case 'u':
            if (*(*buffer + 1) == 0) {
                return 0;
            }
            incrementBuffer(buffer);
            BOOL success = NO;
            unichar c = parseUnicode(reader, buffer, &success);
            if (success)
            {
                if (is_surrogate_lead(c))
                {
                    if (**buffer != '\\')
                    {
                        return 0;
                    }
                    incrementBuffer(buffer);
                    if (**buffer != 'u')
                    {
                        return 0;
                    }
                    incrementBuffer(buffer);
                    unichar c2 = parseUnicode(reader, buffer, &success);
                    if (!success || !is_surrogate_trail(c2))
                    {
                        return 0;
                    }
                    characters[idx] = c;
                    characters[idx + 1] = c2;
                    return 2;
                }
                else if (is_surrogate_trail(c))
                {
                    [reader setError:[NSError errorWithDomain:NSCocoaErrorDomain code:NSPropertyListReadCorruptError userInfo:[NSDictionary dictionaryWithObjects:(id[]){ @"illegal surrogate code point" } forKeys:(id[]){ NSLocalizedDescriptionKey } count:1]]];
                    return 0;
                }
                else {
                    characters[idx] = c;
                    return 1;
                }
            }
            else
            {
                return 0;
            }
        default:
            return 0;
    }
}

static inline NSString *parseString(_NSJSONReader *reader, unichar **buffer, NSJSONReadingOptions opts, NSUInteger depth) {
    NSString *string = nil;
    unichar stack_characters[STACK_SIZE];
    unichar *characters = stack_characters;
    NSUInteger count = 0;
    NSUInteger capacity = STACK_SIZE;
    BOOL escaped = NO;
    JSONError failure = JSONErrorNone;

    if (depth <= 1 && (opts & NSJSONReadingAllowFragments) == 0) {
        return nil;
    }

    incrementBuffer(buffer); // skip "

    while (**buffer != '\0' && **buffer != '"' && !escaped) {
        if (**buffer == '\\') {
            escaped = YES;
        }

        if (count + 1 > STACK_SIZE &&
            characters == stack_characters) {
            capacity *= 2;
            characters = malloc(sizeof(unichar) * capacity);
            if (characters == NULL) {
                failure = JSONErrorCatastrophic;
                break;
            }
            memcpy(characters, stack_characters, sizeof(unichar) * count);
        } else if (count + 1 > capacity) {
            capacity *= 2;
            characters = realloc(characters, sizeof(unichar) * capacity);
            if (characters == NULL) {
                failure = JSONErrorCatastrophic;
                break;
            }
        }

        if (escaped) {
            NSUInteger written = parseEscape(reader, buffer, characters, count);
            if (written)
            {
                escaped = NO;
                count += written;
            } else {
                failure = JSONErrorMalformedStringEscaping;
                break;
            }
        } else {
            characters[count++] = **buffer;
            incrementBuffer(buffer);
        }
    }

    if (**buffer == '\0')
    {
        failure = JSONErrorUnterminatedString;
    }

    if (!failure) {
        incrementBuffer(buffer); // consume the "
        if ((opts & NSJSONReadingMutableLeaves) != 0) {
            string = [[NSMutableString alloc] initWithCharacters:characters length:count];
        } else {
            if (characters != stack_characters) {
                string = [[NSString alloc] initWithCharactersNoCopy:characters length:count freeWhenDone:YES];
                characters = NULL;
            } else {
                string = [[NSString alloc] initWithCharacters:characters length:count];
            }
        }
    } else {
        handleParseFailure(reader, failure);
    }

    if (characters != stack_characters && characters != NULL) {
        free(characters);
    }

    return string;
}

typedef enum {
    JSONNumberPhaseStart,
    JSONNumberPhaseWholeNumberStart,
    JSONNumberPhaseWholeNumberMinus,
    JSONNumberPhaseWholeNumberZero,
    JSONNumberPhaseWholeNumber,
    JSONNumberPhaseFractionalNumberStart,
    JSONNumberPhaseFractionalNumber,
    JSONNumberPhaseExponentStart,
    JSONNumberPhaseExponentPlusMinus,
    JSONNumberPhaseExponent,
    JSONNumberPhaseEnd,
} JSONNumberPhase;

static inline NSNumber *parseNumber(_NSJSONReader *reader, unichar **buffer, NSJSONReadingOptions opts, NSUInteger depth) {
    if (depth <= 1 && (opts & NSJSONReadingAllowFragments) == 0) {
        return nil;
    }

    JSONNumberPhase phase = JSONNumberPhaseStart;
    unichar *last = NULL;
    BOOL negativeMantissa = NO;
    uint64_t mantissa = 0;
    BOOL negativeExponent = NO;
    BOOL hasExponent = NO;
    short exponent = 0;
    short fraction = 0;
    BOOL floatingPoint = NO;

    while (true) {
        switch (phase) {

            case JSONNumberPhaseStart:
                if (**buffer == '-') {
                    phase = JSONNumberPhaseWholeNumberMinus;
                    negativeMantissa = YES;
                    break;
                }
                // FALL THROUGH!
            case JSONNumberPhaseWholeNumberMinus:
                if (**buffer == '0') {
                    phase = JSONNumberPhaseWholeNumberZero;
                    break;
                } else if ('1' <= **buffer && **buffer <= '9') {
                    phase = JSONNumberPhaseWholeNumber;
                    mantissa *= 10;
                    mantissa += **buffer - '0';
                    break;
                } else {
                    [reader setError:[NSError errorWithDomain:NSCocoaErrorDomain code:NSPropertyListReadCorruptError userInfo:[NSDictionary dictionaryWithObjects:(id[]){ @"unable to parse number" } forKeys:(id[]){ NSLocalizedDescriptionKey } count:1]]];
                    return nil;
                }



            case JSONNumberPhaseExponentStart:
                if (**buffer == '+' || **buffer == '-') {
                    phase = JSONNumberPhaseExponentPlusMinus;
                    negativeExponent = (**buffer == '-');
                    break;
                }
                // FALL THROUGH!
            case JSONNumberPhaseFractionalNumberStart:
                // FALL THROUGH!
            case JSONNumberPhaseExponentPlusMinus:
                if (!('0' <= **buffer && **buffer <= '9')) {
                    [reader setError:[NSError errorWithDomain:NSCocoaErrorDomain code:NSPropertyListReadCorruptError userInfo:[NSDictionary dictionaryWithObjects:(id[]){ @"unable to parse number" } forKeys:(id[]){ NSLocalizedDescriptionKey } count:1]]];
                    return nil;
                } else {
                    if (phase == JSONNumberPhaseFractionalNumberStart) {
                        phase = JSONNumberPhaseFractionalNumber;
                    } else {
                        phase = JSONNumberPhaseExponent;
                        exponent *= 10;
                        exponent += **buffer - '0';
                        break;
                    }
                }



            case JSONNumberPhaseWholeNumberZero:
            case JSONNumberPhaseWholeNumber:
                if (**buffer == '.') {
                    phase = JSONNumberPhaseFractionalNumberStart;
                    break;
                }
                // FALL THROUGH!
            case JSONNumberPhaseFractionalNumber:
                if (**buffer == 'e' || **buffer == 'E') {
                    phase = JSONNumberPhaseExponentStart;
                    break;
                }
                // FALL THROUGH!
            case JSONNumberPhaseExponent:
                if (!('0' <= **buffer && **buffer <= '9') ||
                    phase == JSONNumberPhaseWholeNumberZero) {
                    phase = JSONNumberPhaseEnd;
                    *buffer = last;
                } else if (('0' <= **buffer && **buffer <= '9') &&
                           phase == JSONNumberPhaseExponent) {
                    exponent *= 10;
                    exponent += **buffer - '0';
                    hasExponent = YES;
                } else if (('0' <= **buffer && **buffer <= '9') &&
                           phase == JSONNumberPhaseFractionalNumber) {
                    mantissa *= 10;
                    mantissa += **buffer - '0';
                    fraction ++;
                    floatingPoint = YES;
                } else if (('0' <= **buffer && **buffer <= '9') &&
                           phase == JSONNumberPhaseWholeNumber) {
                    mantissa *= 10;
                    mantissa += **buffer - '0';
                }
                // FALL THROUGH!
            case JSONNumberPhaseEnd:
                break;


            default:
                [reader setError:[NSError errorWithDomain:NSCocoaErrorDomain code:NSPropertyListReadCorruptError userInfo:[NSDictionary dictionaryWithObjects:(id[]){ @"unhandle number transition; likely invalid number" } forKeys:(id[]){ NSLocalizedDescriptionKey } count:1]]];
                return nil;
        }
        last = *buffer;
        incrementBuffer(buffer);
        if (phase == JSONNumberPhaseEnd) {
            break;
        }
    }
    if (hasExponent || floatingPoint) {
        return [[NSDecimalNumber alloc] initWithMantissa:mantissa exponent:exponent * (negativeExponent ? -1 : 1) - fraction isNegative:negativeMantissa];
    } else if (negativeMantissa) {
        return [[NSNumber alloc] initWithLongLong:-mantissa];
    } else {
        return [[NSNumber alloc] initWithUnsignedLongLong:mantissa];
    }
}

static inline int unichar_strncasecmp(const char *str, unichar *ustr, int len) {
    for (int i = 0; i < len; i++)
    {
        if (*ustr == 0) {
            return -1;
        }
        if (str[i] > ustr[i])
        {
            return -1;
        }
        else if (str[i] < ustr[i])
        {
            return 1;
        }
    }
    return 0;
}

static inline NSNumber *parseBoolean(_NSJSONReader *reader, unichar **buffer, NSJSONReadingOptions opts, NSUInteger depth) {
    if (depth <= 1 && (opts & NSJSONReadingAllowFragments) == 0) {
        return nil;
    }

    if (unichar_strncasecmp("true", *buffer, 4) == 0) {
        *buffer = *buffer + 4;
        return [NSNumber numberWithBool:YES];
    } else if (unichar_strncasecmp("false", *buffer, 5) == 0) {
        *buffer = *buffer + 5;
        return [NSNumber numberWithBool:NO];
    }

    [reader setError:[NSError errorWithDomain:NSCocoaErrorDomain code:NSPropertyListReadCorruptError userInfo:[NSDictionary dictionaryWithObjects:(id[]){ @"unable to parse boolean" } forKeys:(id[]){ NSLocalizedDescriptionKey } count:1]]];
    return nil;
}

static inline NSNull *parseNull(_NSJSONReader *reader, unichar **buffer, NSJSONReadingOptions opts, NSUInteger depth) {
    if (depth <= 1 && (opts & NSJSONReadingAllowFragments) == 0) {
        return nil;
    }

    if (unichar_strncasecmp("null", *buffer, 4) == 0) {
        *buffer = *buffer + 4;
        return [NSNull null];
    }

    [reader setError:[NSError errorWithDomain:NSCocoaErrorDomain code:NSPropertyListReadCorruptError userInfo:[NSDictionary dictionaryWithObjects:(id[]){ @"unable to parse null element" } forKeys:(id[]){ NSLocalizedDescriptionKey } count:1]]];
    return nil;
}

static inline id parseObject(_NSJSONReader *reader, unichar **buffer, NSJSONReadingOptions opts, NSUInteger depth) {
    id obj = nil;
    switch (**buffer) {
        case '[':
            obj = parseArray(reader, buffer, opts, depth + 1);
            break;
        case '{':
            obj = parseDictionary(reader, buffer, opts, depth + 1);
            break;
        case '"':
            obj = parseString(reader, buffer, opts, depth + 1);
            break;
        case 'n':
            obj = parseNull(reader, buffer, opts, depth + 1);
            break;
        case 't':
        case 'T':
        case 'f':
        case 'F':
            obj = parseBoolean(reader, buffer, opts, depth + 1);
        case '\0':
            break;
        default:
            obj = parseNumber(reader, buffer, opts, depth + 1);
            break;
    }
    return obj;
}

- (id)parseUTF8JSONData:(NSData *)data skipBytes:(NSUInteger)skip options:(NSJSONReadingOptions)opts
{
    id jsonObject = nil;
    unichar *jsonBuffer = NULL;
    unichar *jsonData = NULL;
    NSString *str = nil;
    if (kind == 0)
    {
        do {
            kind = opts;
            input = [data retain];
            str = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
            jsonBuffer = (unichar *)malloc(sizeof(unichar) * ([str length] + 1));
            if (jsonBuffer == NULL)
            {
                break;
            }
            jsonData = jsonBuffer;

            [str getCharacters:jsonData range:NSMakeRange(0, [str length])];
            jsonData[[str length]] = '\0';
            jsonData += skip;
            if (!skipWhitespace(self, &jsonData))
            {
                break;
            }
            if ((opts & NSJSONReadingAllowFragments) == 0 &&
                *jsonData != '[' &&
                *jsonData != '{')
            {
                [self setError:[NSError errorWithDomain:NSCocoaErrorDomain code:NSPropertyListReadCorruptError userInfo:[NSDictionary dictionaryWithObjects:(id[]){ @"expected object or array when NSJSONReadingAllowFragments is not set" } forKeys:(id[]){ NSLocalizedDescriptionKey } count:1]]];
            }
            jsonObject = parseObject(self, &jsonData, opts, 0);
            if (jsonObject == nil)
            {
                if ([self error] == nil)
                {
                    [self setError:[NSError errorWithDomain:NSCocoaErrorDomain code:NSPropertyListReadCorruptError userInfo:[NSDictionary dictionaryWithObjects:(id[]){ @"unexpected end of document" } forKeys:(id[]){ NSLocalizedDescriptionKey } count:1]]];
                }
                break;
            }
            // Only whitespace may follow the top-level value.
            while (*jsonData != '\0' && is_utf8_whitespace(jsonData))
            {
                jsonData++;
            }
            if (*jsonData != '\0')
            {
                [jsonObject release];
                jsonObject = nil;
                [self setError:[NSError errorWithDomain:NSCocoaErrorDomain code:NSPropertyListReadCorruptError userInfo:[NSDictionary dictionaryWithObjects:(id[]){ @"garbage at end of document" } forKeys:(id[]){ NSLocalizedDescriptionKey } count:1]]];
            }

        } while (0);
    }
    if (jsonBuffer != NULL)
    {
        free(jsonBuffer);
    }
    [str release];
    return jsonObject;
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

static inline BOOL writeString(_NSJSONWriter *writer, NSString *object, NSJSONWritingOptions opts, NSUInteger depth);
static inline BOOL writeDictionary(_NSJSONWriter *writer, NSDictionary *object, NSJSONWritingOptions opts, NSUInteger depth);
static inline BOOL writeArray(_NSJSONWriter *writer, id object, NSJSONWritingOptions opt, NSUInteger depth);
static inline BOOL writeNull(_NSJSONWriter *writer, NSNull *object, NSJSONWritingOptions opt, NSUInteger depth);
static inline BOOL writeBoolean(_NSJSONWriter *writer, NSNumber *object, NSJSONWritingOptions opt, NSUInteger depth);
static inline BOOL writeNumber(_NSJSONWriter *writer, NSNumber *object, NSJSONWritingOptions opt, NSUInteger depth);
static inline BOOL writeObject(_NSJSONWriter *writer, id object, NSJSONWritingOptions opts, NSUInteger depth);

// JSON strings may not contain '"', '\\' or control characters (RFC 8259, 7).
static NSString *escapeString(NSString *string) {
    NSUInteger length = [string length];
    unichar *chars = malloc(length * sizeof(unichar));
    if (chars == NULL && length != 0) {
        return nil;
    }
    [string getCharacters:chars range:NSMakeRange(0, length)];
    NSMutableString *result = [NSMutableString stringWithCapacity:length];
    NSUInteger start = 0;
    for (NSUInteger i = 0; i < length; i++) {
        unichar c = chars[i];
        NSString *escape = nil;
        switch (c) {
            case '"': escape = @"\\\""; break;
            case '\\': escape = @"\\\\"; break;
            case '\b': escape = @"\\b"; break;
            case '\f': escape = @"\\f"; break;
            case '\n': escape = @"\\n"; break;
            case '\r': escape = @"\\r"; break;
            case '\t': escape = @"\\t"; break;
            default:
                if (c < 0x20) {
                    escape = [NSString stringWithFormat:@"\\u%04x", c];
                }
                break;
        }
        if (escape != nil) {
            CFStringAppendCharacters((CFMutableStringRef)result, chars + start, i - start);
            [result appendString:escape];
            start = i + 1;
        }
    }
    CFStringAppendCharacters((CFMutableStringRef)result, chars + start, length - start);
    free(chars);
    return result;
}

static inline BOOL writeString(_NSJSONWriter *writer, NSString *object, NSJSONWritingOptions opts, NSUInteger depth) {
    NSString *escaped = escapeString(object);
    if (escaped != nil) {
        [writer appendString:[NSString stringWithFormat:@"\"%@\"", escaped] range:NSMakeRange(0, 0)];
        return YES;
    }
    return NO;
}

static inline BOOL writeDictionary(_NSJSONWriter *writer, NSDictionary *object, NSJSONWritingOptions opts, NSUInteger depth) {
    BOOL pretty = (opts & NSJSONWritingPrettyPrinted) != 0;
    if (pretty) {
        [writer appendString:@"{\n" range:NSMakeRange(0, 0)];
    } else {
        [writer appendString:@"{" range:NSMakeRange(0, 0)];
    }
    NSUInteger count = [object count];
    NSUInteger idx = 0;

    for (id key in object) {
        id value = [object objectForKey:key];
        if (pretty) {
            for (NSUInteger i = 0; i < depth; i++) {
                [writer appendString:@"\t" range:NSMakeRange(0, 0)];
            }
        }

        if (!writeObject(writer, key, (opts | ~(NSJSONWritingPrettyPrinted)), depth)) {
            return NO;
        }

        [writer appendString:@":" range:NSMakeRange(0, 0)];
        if (!writeObject(writer, value, opts, depth)) {
            return NO;
        }

        if (idx + 1 < count) {
            [writer appendString:@"," range:NSMakeRange(0, 0)];
        }
        if (pretty) {
            [writer appendString:@"\n" range:NSMakeRange(0, 0)];
        }
        idx++;
    }

    [writer appendString:@"}" range:NSMakeRange(0, 0)];
    return YES;
}

static inline BOOL writeArray(_NSJSONWriter *writer, id object, NSJSONWritingOptions opts, NSUInteger depth) {
    BOOL pretty = (opts & NSJSONWritingPrettyPrinted) != 0;
    if (pretty) {
        [writer appendString:@"[\n" range:NSMakeRange(0, 0)];
    } else {
        [writer appendString:@"[" range:NSMakeRange(0, 0)];
    }
    NSUInteger count = [object count];
    NSUInteger idx = 0;

    for (id value in object) {
        if (pretty) {
            for (NSUInteger i = 0; i < depth; i++) {
                [writer appendString:@"\t" range:NSMakeRange(0, 0)];
            }
        }

        if (!writeObject(writer, value, opts, depth)) {
            return NO;
        }

        if (idx + 1 < count) {
            [writer appendString:@"," range:NSMakeRange(0, 0)];
        }
        if (pretty) {
            [writer appendString:@"\n" range:NSMakeRange(0, 0)];
        }
        idx++;
    }

    [writer appendString:@"]" range:NSMakeRange(0, 0)];
    return YES;
}

static inline BOOL writeNull(_NSJSONWriter *writer, NSNull *object, NSJSONWritingOptions opts, NSUInteger depth) {
    [writer appendString:@"null" range:NSMakeRange(0, 0)];
    return YES;
}

static inline BOOL writeBoolean(_NSJSONWriter *writer, NSNumber *object, NSJSONWritingOptions opts, NSUInteger depth) {
    if ((CFBooleanRef)object == kCFBooleanTrue) {
        [writer appendString:@"true" range:NSMakeRange(0, 0)];
    } else if ((CFBooleanRef)object == kCFBooleanFalse) {
        [writer appendString:@"false" range:NSMakeRange(0, 0)];
    }
    return YES;
}

static inline BOOL writeNumber(_NSJSONWriter *writer, NSNumber *object, NSJSONWritingOptions opts, NSUInteger depth) {
    NSString *value = [object stringValue];
    [writer appendString:value range:NSMakeRange(0, 0)];
    return YES;
}

static inline BOOL writeObject(_NSJSONWriter *writer, id object, NSJSONWritingOptions opts, NSUInteger depth) {
    BOOL allowFragments = (opts & NSJSONWritingFragmentsAllowed) != 0;
    if (![_NSJSONReader validForJSON:object depth:depth + 1 allowFragments:allowFragments]) {
        // TODO populate error here
        return NO;
    }

    if ([object isKindOfClass:[NSString class]]) {
        return writeString(writer, object, opts, depth + 1);
    } else if ([object isKindOfClass:[NSDictionary class]]) {
        return writeDictionary(writer, object, opts, depth + 1);
    } else if ([object isKindOfClass:[NSArray class]]) {
        return writeArray(writer, object, opts, depth + 1);
    } else if (object == [NSNull null]) {
        return writeNull(writer, object, opts, depth + 1);
    } else if ((CFBooleanRef)object == kCFBooleanTrue || (CFBooleanRef)object == kCFBooleanFalse) {
        return writeBoolean(writer, object, opts, depth + 1);
    } else if ([object isKindOfClass:[NSNumber class]]) {
        return writeNumber(writer, object, opts, depth + 1);
    } else {
        // TODO how did we even get to here?!
        return NO;
    }
}

@implementation _NSJSONWriter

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


- (id)init
{
    self = [super init];
    if (self)
    {

    }
    return self;
}

- (void)dealloc
{
    [outputStream release];
    [super dealloc];
}

- (NSInteger)appendString:(NSString *)string range:(NSRange)range
{
    const char *buffer = [string UTF8String];
    NSUInteger length = [string lengthOfBytesUsingEncoding:NSUTF8StringEncoding];

    NSInteger written = 0;
    while ([outputStream hasSpaceAvailable] && length > written) {
        written += [outputStream write:(const uint8_t *)(buffer + written) maxLength:length];
    }

    if (length < written) {
        #warning TODO: handle incomplete writes w/ buffering
    }
    totalDataWritten += written;
    return written;
}

- (void)resizeTemporaryBuffer:(size_t)size
{

}

- (NSInteger)writeRootObject:(id)object toStream:(NSOutputStream *)stream options:(NSJSONWritingOptions)opts error:(NSError **)error
{
    if (outputStream != stream)
    {
        [outputStream release];
        outputStream = [stream retain];
    }
    totalDataWritten = 0;
    writeObject(self, object, opts, 0);
    return totalDataWritten;
}

- (NSData *)dataWithRootObject:(id)object options:(NSJSONWritingOptions)options error:(NSError **)error
{
    NSOutputStream *stream = [[NSOutputStream alloc] initToMemory];
    [stream open];
    [self writeRootObject:object toStream:stream options:options error:error];
    NSData *data = [[stream propertyForKey:NSStreamDataWrittenToMemoryStreamKey] retain];
    [stream release];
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
    if (error && parsed == nil) {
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
    if (error != NULL)
    {
        *error = [[[reader error] retain] autorelease];
    }
    [reader release];
    return parsed;
}

@end
