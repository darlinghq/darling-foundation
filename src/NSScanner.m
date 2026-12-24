//
//  NSScanner.m
//  Foundation
//
//  Copyright (c) 2014 Apportable. All rights reserved.
//

#include <limits.h>
#include <pthread.h>
#include <stdint.h>
#import <Foundation/NSScanner.h>
#import "NSConcreteScanner.h"
#import <Foundation/NSLocale.h>
#import "NSObjectInternal.h"
#import <Foundation/NSCharacterSet.h>
#import <Foundation/NSString.h>
#import <Foundation/NSDecimal.h>
#import <Foundation/NSDecimalNumber.h>

@interface NSScanner(Private)
- (id)_invertedSkipSet;
- (BOOL)_scanDecimal:(unsigned int)decimal into:(int *)addr;
- (id)_remainingString;
@end

@implementation NSScanner

#define SCAN_CHUNK_SIZE 128

static NSCharacterSet *sDefaultSkipSet = nil;
static pthread_once_t sDefaultSkipSetOnce = PTHREAD_ONCE_INIT;

static void _initDefaultSkipSet(void)
{
    sDefaultSkipSet = [[NSCharacterSet whitespaceAndNewlineCharacterSet] retain];
}

static inline NSCharacterSet *_defaultSkipSet(void)
{
    pthread_once(&sDefaultSkipSetOnce, _initDefaultSkipSet);
    return sDefaultSkipSet;
}

typedef struct {
    NSString *string;
    NSUInteger start;
    NSUInteger length;
    NSUInteger chunkStart;
    NSUInteger chunkLen;
    unichar buf[SCAN_CHUNK_SIZE];
} _NSScannerCursor;

static inline void _cursorInit(_NSScannerCursor *c, NSString *s, NSUInteger start, NSUInteger strLen)
{
    c->string = s;
    c->start = start;
    c->length = (start < strLen) ? (strLen - start) : 0;
    c->chunkStart = 0;
    c->chunkLen = 0;
}

static inline BOOL _cursorPeek(_NSScannerCursor *c, NSUInteger offset, unichar *out)
{
    if (offset >= c->length)
    {
        return NO;
    }
    if (offset < c->chunkStart || offset - c->chunkStart >= c->chunkLen)
    {
        NSUInteger remaining = c->length - offset;
        NSUInteger n = remaining < SCAN_CHUNK_SIZE ? remaining : SCAN_CHUNK_SIZE;
        [c->string getCharacters:c->buf range:NSMakeRange(c->start + offset, n)];
        c->chunkStart = offset;
        c->chunkLen = n;
    }
    *out = c->buf[offset - c->chunkStart];
    return YES;
}

static inline NSUInteger _cursorSkipLeading(_NSScannerCursor *c, NSUInteger offset, NSCharacterSet *skipSet)
{
    if (!skipSet)
    {
        return offset;
    }
    unichar ch = 0;
    while (_cursorPeek(c, offset, &ch) && [skipSet characterIsMember:ch])
    {
        offset++;
    }
    return offset;
}

static inline int _hexDigitValue(unichar ch)
{
    if (ch >= '0' && ch <= '9')
    {
        return ch - '0';
    }
    if (ch >= 'A' && ch <= 'F')
    {
        return ch - 'A' + 10;
    }
    if (ch >= 'a' && ch <= 'f')
    {
        return ch - 'a' + 10;
    }
    return -1;
}

static inline BOOL _scanDecimalDigits(_NSScannerCursor *c, NSUInteger *offset,
    unsigned long long limit, unsigned long long *outAcc, BOOL *outOverflow)
{
    unsigned long long acc = 0;
    BOOL found = NO;
    BOOL overflow = NO;
    unichar ch = 0;
    while (_cursorPeek(c, *offset, &ch) && ch >= '0' && ch <= '9')
    {
        found = YES;
        if (!overflow)
        {
            unsigned int digit = (unsigned int)(ch - '0');
            if (acc > limit / 10ULL || (acc == limit / 10ULL && digit > limit % 10ULL))
            {
                overflow = YES;
            }
            else
            {
                acc = acc * 10ULL + digit;
            }
        }
        (*offset)++;
    }
    *outAcc = acc;
    *outOverflow = overflow;
    return found;
}

static BOOL _scanHexCursor(NSScanner *self, unsigned long long limit,
    unsigned long long *outAcc, BOOL *outOverflow)
{
    NSString *scanString = [self string];
    NSUInteger strLen = [scanString length];
    NSUInteger scanLocation = [self scanLocation];
    _NSScannerCursor c;
    _cursorInit(&c, scanString, scanLocation, strLen);
    if (c.length == 0)
    {
        return NO;
    }

    NSUInteger offset = _cursorSkipLeading(&c, 0, [self charactersToBeSkipped]);
    unichar ch = 0;
    if (!_cursorPeek(&c, offset, &ch))
    {
        return NO;
    }

    unichar next = 0;
    if (ch == '0' && _cursorPeek(&c, offset + 1, &next) && (next == 'x' || next == 'X'))
    {
        offset += 2;
    }

    unsigned long long acc = 0;
    BOOL found = NO;
    BOOL overflow = NO;
    while (_cursorPeek(&c, offset, &ch))
    {
        int digit = _hexDigitValue(ch);
        if (digit < 0)
        {
            break;
        }
        found = YES;
        if (!overflow)
        {
            if (acc > limit / 16ULL || (acc == limit / 16ULL && (unsigned int)digit > limit % 16ULL))
            {
                overflow = YES;
            }
            else
            {
                acc = acc * 16ULL + (unsigned long long)digit;
            }
        }
        offset++;
    }
    if (found)
    {
        [self setScanLocation:scanLocation + offset];
        *outAcc = acc;
        *outOverflow = overflow;
    }
    return found;
}

+ (id)allocWithZone:(NSZone *)zone
{
    if (self == [NSScanner class]) {
        return [NSConcreteScanner allocWithZone:zone];
    }
    return [super allocWithZone:zone];
}

+ (id)scannerWithString:(NSString *)string
{
    return [[[NSConcreteScanner alloc] initWithString:string] autorelease];
}

+ (id)localizedScannerWithString:(NSString *)string
{
    NSScanner* scanner = [[NSScanner alloc] initWithString:string];
    [scanner setLocale:[NSLocale currentLocale]];
    return [scanner autorelease];
}

- (id)initWithString:(NSString *)string
{
    return [super init];
}

- (NSString *)string
{
    NSRequestConcreteImplementation();
    return nil;
}

- (NSUInteger)scanLocation
{
    NSRequestConcreteImplementation();
    return 0;
}

- (void)setScanLocation:(NSUInteger)pos
{
    NSRequestConcreteImplementation();
}

- (void)setCharactersToBeSkipped:(NSCharacterSet *)set
{
    NSRequestConcreteImplementation();
}

- (void)setCaseSensitive:(BOOL)flag
{
    NSRequestConcreteImplementation();
}

- (void)setLocale:(id)locale
{
    NSRequestConcreteImplementation();
}

- (NSCharacterSet *)charactersToBeSkipped
{
    return _defaultSkipSet();
}

- (BOOL)caseSensitive
{
    return NO;
}

- (id)locale
{
    return nil;
}

- (BOOL)scanInteger:(NSInteger *)value
{
    if (sizeof(NSInteger) == sizeof(int)) {
        return [self scanInt:(int*)value];
    } else if (sizeof(NSInteger) == sizeof(long long)) {
        return [self scanLongLong:(long long*)value];
    } else {
        DEBUG_BREAK(); // unimplemented
    }
}

- (BOOL)scanHexInt:(unsigned *)value
{
    unsigned long long acc = 0;
    BOOL overflow = NO;
    if (!_scanHexCursor(self, (unsigned long long)UINT_MAX, &acc, &overflow))
    {
        return NO;
    }
    if (value)
    {
        *value = overflow ? UINT_MAX : (unsigned)acc;
    }
    return YES;
}

- (BOOL)scanHexLongLong:(unsigned long long *)value
{
    unsigned long long acc = 0;
    BOOL overflow = NO;
    if (!_scanHexCursor(self, ULLONG_MAX, &acc, &overflow))
    {
        return NO;
    }
    if (value)
    {
        *value = overflow ? ULLONG_MAX : acc;
    }
    return YES;
}

- (NSCharacterSet *)_invertedSkipSet
{
    return [[self charactersToBeSkipped] invertedSet];
}

static BOOL _scanSignedDecimalCursor(NSScanner *self, long long minVal, long long maxVal, long long *outVal)
{
    NSString *scanString = [self string];
    NSUInteger strLen = [scanString length];
    NSUInteger scanLocation = [self scanLocation];
    _NSScannerCursor c;
    _cursorInit(&c, scanString, scanLocation, strLen);
    if (c.length == 0)
    {
        return NO;
    }

    NSUInteger offset = _cursorSkipLeading(&c, 0, [self charactersToBeSkipped]);
    unichar ch = 0;
    if (!_cursorPeek(&c, offset, &ch))
    {
        return NO;
    }

    BOOL isNegative = NO;
    if (ch == '-')
    {
        isNegative = YES;
        offset++;
    }
    else if (ch == '+')
    {
        offset++;
    }

    unsigned long long negMag = (unsigned long long)(-(minVal + 1)) + 1ULL;
    unsigned long long limit = isNegative ? negMag : (unsigned long long)maxVal;
    unsigned long long acc = 0;
    BOOL overflow = NO;
    if (!_scanDecimalDigits(&c, &offset, limit, &acc, &overflow))
    {
        return NO;
    }
    [self setScanLocation:scanLocation + offset];
    if (overflow)
    {
        *outVal = isNegative ? minVal : maxVal;
    }
    else if (isNegative)
    {
        *outVal = (acc == negMag) ? minVal : -(long long)acc;
    }
    else
    {
        *outVal = (long long)acc;
    }
    return YES;
}

- (BOOL)scanLongLong:(long long *)value
{
    long long parsed = 0;
    if (!_scanSignedDecimalCursor(self, LLONG_MIN, LLONG_MAX, &parsed))
    {
        return NO;
    }
    if (value)
    {
        *value = parsed;
    }
    return YES;
}

// QUIRK: a leading "+" is accepted and a leading "-" is not (the scan fails and the location
// is unchanged); digits beyond the range clamp to ULLONG_MAX and are all consumed. The
// documentation only says the value is read from a decimal representation. Evidence:
// black-box observation on Mac OS X 10.14.4 and macOS 26.7.3 (tier 2), vd-upstream
// MC-NSSCANNER-ULL. Test: nsscanner-unsigned-longlong (sign and overflow cases).
- (BOOL)scanUnsignedLongLong:(unsigned long long *)value
{
    NSString *scanString = [self string];
    NSUInteger strLen = [scanString length];
    NSUInteger scanLocation = [self scanLocation];
    _NSScannerCursor c;
    _cursorInit(&c, scanString, scanLocation, strLen);
    if (c.length == 0)
    {
        return NO;
    }

    NSUInteger offset = _cursorSkipLeading(&c, 0, [self charactersToBeSkipped]);
    unichar ch = 0;
    if (!_cursorPeek(&c, offset, &ch))
    {
        return NO;
    }
    if (ch == '+')
    {
        offset++;
    }

    unsigned long long acc = 0;
    BOOL overflow = NO;
    if (!_scanDecimalDigits(&c, &offset, ULLONG_MAX, &acc, &overflow))
    {
        return NO;
    }
    [self setScanLocation:scanLocation + offset];
    if (value)
    {
        *value = overflow ? ULLONG_MAX : acc;
    }
    return YES;
}

- (BOOL)scanInt:(int *)value
{
    long long parsed = 0;
    if (!_scanSignedDecimalCursor(self, INT_MIN, INT_MAX, &parsed))
    {
        return NO;
    }
    if (value)
    {
        *value = (int)parsed;
    }
    return YES;
}

- (BOOL)scanDouble:(double *)value
{
#warning TODO : implement non-naive IEEE 754 implementation -- Issue #301
    NSDecimal decimal = { 0 };
    BOOL scanned = [self scanDecimal:&decimal];
    if (scanned && value)
    {
        NSDecimalNumber *number = [[NSDecimalNumber alloc] initWithDecimal:decimal];
        *value = [number doubleValue];
        [number release];
    }
    return scanned;
}

- (BOOL)scanFloat:(float *)value
{
    double d = 0.0;
    BOOL scanned = [self scanDouble:&d];
    if (scanned && value)
    {
        *value = (float)d;
    }
    return scanned;
}

static inline NSUInteger skipSkipSet(NSScanner *self, NSString *s)
{
    NSUInteger strLength = [s length];
    if (![self charactersToBeSkipped])
    {
        return [self scanLocation];
    }
    NSCharacterSet* inverted = [self _invertedSkipSet];
    if (!inverted)
    {
        return [self scanLocation];
    }
    NSUInteger location = [self scanLocation];
    NSUInteger length = strLength - location;
    NSRange skipRange = [s rangeOfCharacterFromSet:inverted options:0 range:NSMakeRange(location, length)];
    return skipRange.location == NSNotFound ? strLength : skipRange.location;
}

- (BOOL)scanUpToCharactersFromSet:(NSCharacterSet *)set intoString:(NSString **)value
{
    NSString *s = [self string];
    NSUInteger location = skipSkipSet(self, s);
    NSUInteger length = [[self string] length] - location;
    if (length == 0)
    {
        return NO;
    }
    NSRange foundRange = [s rangeOfCharacterFromSet:set options:([self caseSensitive] ? 0 : NSCaseInsensitiveSearch)
        range:NSMakeRange(location, length)];
    if (foundRange.location == location)
    {
        return NO;
    }

    NSUInteger newLocation = foundRange.location == NSNotFound ? (location + length) : foundRange.location;
    if (value)
    {
        *value = [s substringWithRange:NSMakeRange(location, newLocation - location)];
    }
    [self setScanLocation:newLocation];
    return YES;
}

- (BOOL)scanCharactersFromSet:(NSCharacterSet *)set intoString:(NSString **)value
{
    NSString *s = [self string];
    NSUInteger location = skipSkipSet(self, s);
    NSUInteger length = [[self string] length] - location;
    if (length == 0)
    {
        return NO;
    }
    NSRange foundRange = [s rangeOfCharacterFromSet:[set invertedSet] options:([self caseSensitive] ? 0 : NSCaseInsensitiveSearch)
        range:NSMakeRange(location, length)];
    if (foundRange.location == location)
    {
        return NO;
    }

    NSUInteger newLocation = foundRange.location == NSNotFound ? (location + length) : foundRange.location;
    if (value)
    {
        *value = [s substringWithRange:NSMakeRange(location, newLocation - location)];
    }
    [self setScanLocation:newLocation];
    return YES;
}

- (BOOL)scanUpToString:(NSString *)string intoString:(NSString **)value
{
    NSString *s = [self string];
    NSUInteger location = skipSkipSet(self, s);
    NSUInteger length = [[self string] length] - location;
    if (length == 0)
    {
        return NO;
    }
    NSRange foundRange = [s rangeOfString:string options:([self caseSensitive] ? 0 : NSCaseInsensitiveSearch)
        range:NSMakeRange(location, length)];

    if (foundRange.location == location)
    {
        return NO;
    }
    NSUInteger newLocation = foundRange.location == NSNotFound ? (location + length) : foundRange.location;
    if (value)
    {
        *value = [s substringWithRange:NSMakeRange(location, newLocation - location)];
    }
    [self setScanLocation:newLocation];
    return YES;
}

- (BOOL)scanString:(NSString *)string intoString:(NSString **)value
{
    NSString *s = [self string];
    NSUInteger location = skipSkipSet(self, s);
    NSUInteger length = [[self string] length] - location;
    if (length == 0)
    {
        return NO;
    }
    NSRange foundRange = [s rangeOfString:string options:(([self caseSensitive] ? 0 : NSCaseInsensitiveSearch) | NSAnchoredSearch)
        range:NSMakeRange(location, length)];

    if (foundRange.location != location)
    {
        return NO;
    }
    NSUInteger newLocation = foundRange.location + foundRange.length;
    if (value)
    {
        *value = [s substringWithRange:NSMakeRange(location, newLocation - location)];
    }
    [self setScanLocation:newLocation];
    return YES;
}

- (BOOL)isAtEnd
{
    NSString *s = [self string];
    NSUInteger length = [s length];
    return [self scanLocation] == length || skipSkipSet(self, s) == length;
}

@end

@implementation NSScanner (NSDecimalNumberScanning)

- (BOOL)scanDecimal:(NSDecimal *)dcm
{
    NSString *s = [self string];
    NSUInteger location = skipSkipSet(self, s);
    NSUInteger length = [[self string] length] - location;
    if (length == 0)
    {
        return NO;
    }
    NSLocale *locale = [self locale];
    NSString *separator = [locale objectForKey:NSLocaleDecimalSeparator] ?: @".";
    if ([separator length] > 1)
    {
        RELEASE_LOG("Unimplemented decimal separator length > 1");
        DEBUG_BREAK(); // TODO - handle bigger separators
    }
    unichar sepChar = [separator characterAtIndex:0];

    unichar *buf = malloc((length+1) * sizeof(unichar) );
    buf[length] = (unichar)0x0;
    unichar *ptr = buf;
    [s getCharacters:ptr range:NSMakeRange(location, length)];

    const int MIN_EXPONENT = -128;
    const int MAX_EXPONENT = 127;
    BOOL sawValue = NO;
    BOOL isNegative;
    if (*ptr == '-')
    {
        isNegative = YES;
        ptr++;
    }
    else
    {
        if (*ptr == '+')
        {
            ptr++;
            // FIXME: Single '+' is not a value in and of itself, but multiple +'s are. Go figure.
        }
        isNegative = NO;
    }
    BOOL sawDecimal = NO;
    BOOL valueIsNonZero = NO;
    
    int exponent = 0; // Both location of decimal separator, and explicit 'e'
    int valueDigitsScanned = 0;
    int totalDigitsScanned = 0;
    int exponentDigitsScanned = 0;
    
    // Go through the entire string in a first pass
    // to get the real start and end, as well as the
    // exponent. A second pass actually loads the mantissa.
    for (;*ptr != '\0'; ptr++)
    {
        if (*ptr == sepChar)
        {
            if (sawDecimal)
            {
                break; // Two decimal separators
            }
            sawDecimal = YES;
            totalDigitsScanned++;
            continue;
        }
        
        if (*ptr < '0' || *ptr > '9')
        {
            // Sub-scan: Scan for an explicit exponent
            if (*ptr == 'e' || *ptr == 'E')
            {
                ptr++;
                exponentDigitsScanned++;
                
                int explicitExponent = 0;
                int explicitExponentSign = +1;
                BOOL sawExponentSign = NO;
                BOOL sawExponentValue = NO;
                
                for (;*ptr != '\0'; ptr++, exponentDigitsScanned++)
                {
                    // Collect exponent sign
                    if (*ptr == '+' || *ptr == '-')
                    {
                        if (sawExponentSign || sawExponentValue)
                        {
                            break;
                        }
                        sawExponentSign = YES;
                        
                        if (*ptr == '-' )
                        {
                            explicitExponentSign = -1;
                        }
                    }
                    else if (*ptr >= '0' && *ptr <= '9')
                    {
                        sawExponentValue = YES;
                        // Collect exponent magnitude
                        unichar cDigit = *ptr;
                        explicitExponent *= 10;
                        explicitExponent += (cDigit - '0');
                    }
                    else
                    {
                        break; // Unrecognized character
                    }
                    
                    // Check for overflow
                    int tmpExponent = explicitExponentSign * explicitExponent + exponent;
                    if (tmpExponent < MIN_EXPONENT || tmpExponent > MAX_EXPONENT)
                    {
                        // FIXME exponent overflow should produce NaN
                        // break;
                    }
                }
                
                exponent += explicitExponentSign * explicitExponent;
            }
            
            break; // Unrecognized character, or exponent parsed
        }
        else
        {
            
            if (exponent <= MIN_EXPONENT)
            {
                totalDigitsScanned++;
                continue; // Scan but don't store any subsequent digits. Reached maximum precision.
            }
            
            sawValue = YES;
            valueDigitsScanned++;
            totalDigitsScanned++;
            
            if (*ptr - '0')
            {
                valueIsNonZero = YES;
            }
            
            // if we saw the decimal point, track the exponent that the
            // value will have.
            if (sawDecimal)
            {
                exponent--;
            }
        }
    }
    
    if (sawValue)
    {
        [self setScanLocation:location + (ptr - buf)];
        if (dcm)
        {
            NSDecimal tempDcm = {0};
            *dcm = tempDcm;
            int secondValueDigitsScanned = 0;
            dcm->_length = 0;
            // tempDcm will only have a value in the first
            // short of the mantissa, and only added if
            // non zero.
            tempDcm._length = 1;
            
            // restore ptr to the start of the number
            ptr = ptr - totalDigitsScanned - exponentDigitsScanned;
            
            for (int i = 0; i < totalDigitsScanned; i++)
            {
                unichar cDigit = ptr[i];
                if (cDigit == sepChar)
                {
                    continue;
                }
                
                // read in and append the digit to value
                tempDcm._mantissa[0] = (cDigit - '0');
                // store the 10's digit place - should be zero at the rightmost value
                tempDcm._exponent = valueDigitsScanned - (secondValueDigitsScanned + 1);
                secondValueDigitsScanned++;
                
                if (tempDcm._mantissa[0])
                {
                    NSDecimalAdd(dcm, dcm, &tempDcm, NSRoundPlain);
                }
            }
            // adjust for the decimal place as scanned
            // on the first pass.
            int tmpExponent = dcm->_exponent + exponent;
            // Clamp the exponent in order not to overflow the field.
            // Per comment above, this should actually produce a NaN, but
            // real existing NIBs use values like 1.79769e+308 (for positive
            // infinity), so just parse it as a positive infinity of our own.
            if (tmpExponent < MIN_EXPONENT)
            {
                tmpExponent = MIN_EXPONENT;
            }
            if (tmpExponent > MAX_EXPONENT)
            {
                tmpExponent = MAX_EXPONENT;
            }
            dcm->_exponent = tmpExponent;
            dcm->_isNegative = (valueIsNonZero && isNegative);
        }
    }

    free(buf);
    return sawValue;
}
@end

@implementation NSConcreteScanner

- (void)dealloc
{
    [locale release];
    [scanString release];
    [skipSet release];
    [invertedSkipSet release];
    [super dealloc];
}

- (id)locale
{
    return locale;
}

- (void)setLocale:(id)loc
{
    // TODO: Check if locale is just retained or copied
    if (locale != loc)
    {
        loc = [loc retain];
        [locale release];
        locale = loc;
    }
}

- (BOOL)caseSensitive
{
    return flags.caseSensitive;
}

- (void)setCaseSensitive:(BOOL)flag
{
    flags.caseSensitive = flag;
}

- (NSCharacterSet *)charactersToBeSkipped
{
    return skipSet;
}

- (void)setCharactersToBeSkipped:(NSCharacterSet *)set
{
    if (![skipSet isEqual:set])
    {
        [skipSet release];
        skipSet = [set copy];
        [invertedSkipSet release];
        invertedSkipSet = nil;
    }
}

- (NSUInteger)scanLocation
{
    return scanLocation;
}

- (void)setScanLocation:(NSUInteger)pos
{
    if (pos > [[self string] length])
    {
        [NSException raise:NSRangeException format:@"Cannot set ScanLocation (%lu) beyond NSScanner string length (%lu)", (unsigned long)pos, (unsigned long)[[self string] length]];
        return;
    }
    scanLocation = pos;
}

- (NSCharacterSet *)_invertedSkipSet
{
    if (!invertedSkipSet)
    {
        invertedSkipSet = [[skipSet invertedSet] retain];
    }
    return invertedSkipSet;
}

- (NSString *)string
{
    return scanString;
}

- (id)initWithString:(NSString *)string
{
    if (string == nil)
    {
        NSLog(@"NSScanner: nil string argument");
        string = @"";
    }
    self = [super init];
    if (self)
    {
        static NSCharacterSet *singletonSaveSkipSet = nil;
        scanLocation = 0;
        scanString = [string copy];
        if (!singletonSaveSkipSet)
        {
            singletonSaveSkipSet = [[NSCharacterSet whitespaceAndNewlineCharacterSet] retain];
        }
        skipSet = [singletonSaveSkipSet retain];
    }
    return self;
}

@end
