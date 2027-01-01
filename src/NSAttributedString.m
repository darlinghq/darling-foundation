//
//  NSAttributedString.m
//  Foundation
//
//  Copyright (c) 2014 Apportable. All rights reserved.
//

#import <Foundation/NSAttributedString.h>
#import <Foundation/NSNull.h>
#include "CFOnce.h"
#import "NSAttributedStringInternal.h"
#import "NSStringInternal.h"
#import "CFInternal.h"
#import <Foundation/NSLocale.h>
#import <Foundation/NSValue.h>
#import <Foundation/NSPortCoder.h>
#if !DARLING_NO_LIBDISPATCH
#import <dispatch/dispatch.h>
#endif
#import <Foundation/NSArray.h>
#import <Foundation/NSCoder.h>
#import <Foundation/NSArchiver.h>
#import <Foundation/NSData.h>
#import <Foundation/NSDictionary.h>
#import <Foundation/NSSet.h>
#import <Foundation/NSURL.h>
#import <objc/runtime.h>

// The keys are stored in archives and AttributedString encodings, so they must match macOS.
// Sources: swift-foundation's LanguageIdentifierAttribute.name; OpenSwiftUI's non-Darwin shim.
NSAttributedStringKey const NSInlinePresentationIntentAttributeName = @"NSInlinePresentationIntent";
NSAttributedStringKey const NSLanguageIdentifierAttributeName = @"NSLanguage";
NSAttributedStringKey const NSInflectionRuleAttributeName = @"NSInflect";

@implementation NSAttributedString

@end

@implementation NSMutableAttributedString

@end
CF_PRIVATE
@interface NSMutableStringProxyForMutableAttributedString : NSMutableString
{
    NSMutableAttributedString *_owner;
}
- (id)initWithMutableAttributedString:(NSMutableAttributedString *)owner;
@end

@implementation NSAttributedString (NSAttributedString)

OBJC_PROTOCOL_IMPL_PUSH
- (NSString *)string
{
    NSRequestConcreteImplementation();
    return nil;
}

- (NSDictionary *)attributesAtIndex:(NSUInteger)location effectiveRange:(NSRangePointer)range
{
    NSRequestConcreteImplementation();
    return nil;
}
OBJC_PROTOCOL_IMPL_POP

@end

@implementation NSAttributedString (NSExtendedAttributedString)

+ (id)allocWithZone:(NSZone *)zone
{
    if (self == [NSMutableAttributedString class])
    {
        return [__NSPlaceholderAttributedString mutablePlaceholder];
    }
    else if (self == [NSAttributedString class])
    {
        return [__NSPlaceholderAttributedString immutablePlaceholder];
    }
    else
    {
        return [super allocWithZone:zone];
    }
}

- (id)initWithString:(NSString *)str
{
    return [self initWithString:str attributes:[NSDictionary dictionary]];
}

static inline BOOL _rangeOutOfBounds(NSRange range, NSUInteger length)
{
    return range.location > length || range.length > length - range.location;
}

- (NSAttributedString *)attributedSubstringFromRange:(NSRange)range
{
    NSString *s = [self string];
    NSUInteger length = [s length];
    if (_rangeOutOfBounds(range, length))
    {
        @throw [NSException exceptionWithName:NSRangeException reason:[NSString stringWithFormat:@"range (%lu,%lu) beyond NSAttributedString bounds (%lu)", (unsigned long)range.location, (unsigned long)range.length, (unsigned long)length] userInfo:nil];
    }
    NSString *substring = [s substringWithRange:range];
    NSMutableAttributedString *obj = [[[NSMutableAttributedString alloc] initWithString:substring] autorelease];

    NSUInteger delta = range.location;
    NSUInteger newLength;

    for (NSUInteger i = 0; i < range.length; i = i + newLength)
    {
        NSRange effRange;
        NSUInteger selfIndex = i + delta;
        NSDictionary *attrs = [self attributesAtIndex:selfIndex effectiveRange:&effRange];
        newLength = effRange.length;
        if (effRange.location < selfIndex)
        {
            newLength -= selfIndex - effRange.location;
        }
        if (newLength > range.length - i)
        {
            newLength = range.length - i;
        }
        [obj addAttributes:attrs range:NSMakeRange(i, newLength)];
    }
    return obj;
}

#if __BLOCKS__
- (void)enumerateAttributesInRange:(NSRange)enumerationRange options:(NSAttributedStringEnumerationOptions)opts usingBlock:(void (NS_NOESCAPE ^)(NSDictionary<NSAttributedStringKey, id> * _Nonnull attrs, NSRange range, BOOL *stop))block
{
    NSUInteger totalLength = [self length];
    if (_rangeOutOfBounds(enumerationRange, totalLength))
    {
        @throw [NSException exceptionWithName:NSRangeException reason:[NSString stringWithFormat:@"range (%lu,%lu) beyond NSAttributedString bounds (%lu)", (unsigned long)enumerationRange.location, (unsigned long)enumerationRange.length, (unsigned long)totalLength] userInfo:nil];
    }
    if (enumerationRange.length == 0)
    {
        return;
    }
    // A mutable string's block may change the text of the range it was given: `remaining` follows it.
    BOOL reverse = (opts & NSAttributedStringEnumerationReverse) != 0;
    NSRange remaining = enumerationRange;
    while (remaining.length > 0)
    {
        NSUInteger i = reverse ? NSMaxRange(remaining) - 1 : remaining.location;
        NSRange effRange;
        BOOL stop = NO;
        NSDictionary *dict;
        if (opts & NSAttributedStringEnumerationLongestEffectiveRangeNotRequired)
        {
            dict = [self attributesAtIndex:i effectiveRange:&effRange];
            effRange = NSIntersectionRange(effRange, remaining);
        }
        else
        {
            dict = [self attributesAtIndex:i longestEffectiveRange:&effRange inRange:remaining];
        }
        if (effRange.length == 0)
        {
            break;
        }
        NSUInteger oldLength = [self length];
        block(dict, effRange, &stop);
        if (stop)
        {
            return;
        }
        if (reverse)
        {
            // The text before the range is untouched.
            remaining.length = effRange.location - remaining.location;
        }
        else
        {
            NSInteger change = (NSInteger)([self length] - oldLength);
            NSInteger next = MAX((NSInteger)NSMaxRange(effRange) + change, (NSInteger)effRange.location);
            NSInteger end = MIN((NSInteger)NSMaxRange(remaining) + change, (NSInteger)[self length]);
            remaining = NSMakeRange(next, end > next ? end - next : 0);
        }
    }
}
#endif /* __BLOCKS__ */

#if __BLOCKS__
- (void)enumerateAttribute:(NSString *)attrName inRange:(NSRange)enumerationRange options:(NSAttributedStringEnumerationOptions)opts usingBlock:(void (NS_NOESCAPE ^)(id value, NSRange range, BOOL *stop))block
{
    NSUInteger totalLength = [self length];
    if (_rangeOutOfBounds(enumerationRange, totalLength))
    {
        @throw [NSException exceptionWithName:NSRangeException reason:[NSString stringWithFormat:@"range (%lu,%lu) beyond NSAttributedString bounds (%lu)", (unsigned long)enumerationRange.location, (unsigned long)enumerationRange.length, (unsigned long)totalLength] userInfo:nil];
    }
    if (enumerationRange.length == 0)
    {
        return;
    }
    // A mutable string's block may change the text of the range it was given: `remaining` follows it.
    BOOL reverse = (opts & NSAttributedStringEnumerationReverse) != 0;
    NSRange remaining = enumerationRange;
    while (remaining.length > 0)
    {
        NSUInteger i = reverse ? NSMaxRange(remaining) - 1 : remaining.location;
        NSRange effRange;
        BOOL stop = NO;
        id obj;
        if (opts & NSAttributedStringEnumerationLongestEffectiveRangeNotRequired)
        {
            obj = [self attribute:attrName atIndex:i effectiveRange:&effRange];
            effRange = NSIntersectionRange(effRange, remaining);
        }
        else
        {
            obj = [self attribute:attrName atIndex:i longestEffectiveRange:&effRange inRange:remaining];
        }
        if (effRange.length == 0)
        {
            break;
        }
        NSUInteger oldLength = [self length];
        block(obj, effRange, &stop);
        if (stop)
        {
            return;
        }
        if (reverse)
        {
            // The text before the range is untouched.
            remaining.length = effRange.location - remaining.location;
        }
        else
        {
            NSInteger change = (NSInteger)([self length] - oldLength);
            NSInteger next = MAX((NSInteger)NSMaxRange(effRange) + change, (NSInteger)effRange.location);
            NSInteger end = MIN((NSInteger)NSMaxRange(remaining) + change, (NSInteger)[self length]);
            remaining = NSMakeRange(next, end > next ? end - next : 0);
        }
    }
}
#endif /* __BLOCKS__ */

- (NSAttributedString *)copyWithZone:(NSZone *)zone
{
    return [[NSAttributedString allocWithZone:zone] initWithAttributedString:self];
}

- (NSMutableAttributedString *)mutableCopyWithZone:(NSZone *)zone
{
    NSMutableAttributedString *retVal = [[NSMutableAttributedString alloc] initWithString:@""];
    [retVal setAttributedString:self];
    return retVal;
}

static inline BOOL _NSAttrValuesEqual(id val1, id val2) {
    if (val1 == val2)
        return YES;
    if (val1 == nil || val2 == nil)
        return NO;
    return [val1 isEqual:val2];
}

- (NSDictionary *)attributesAtIndex:(NSUInteger)index longestEffectiveRange:(NSRangePointer)aRange inRange:(NSRange)rangeLimit
{
    NSDictionary *retVal = [self attributesAtIndex:index effectiveRange:aRange];
    if (aRange == nil)
    {
        return retVal;
    }
    NSUInteger totalLength = [self length];
    NSUInteger limitMin = MIN(rangeLimit.location, totalLength);
    NSUInteger limitMax = limitMin + MIN(rangeLimit.length, totalLength - limitMin);
    NSRange clampedLimit = NSMakeRange(limitMin, limitMax - limitMin);
    if (clampedLimit.length == 0)
    {
        *aRange = NSMakeRange(0, 0);
        return retVal;
    }
    NSUInteger min = aRange->location;  // inclusive end
    NSUInteger max = aRange->location + aRange->length;  // exclusive end
    NSRange tempRange;
    while (min > limitMin)
    {
        NSDictionary *compareVal = [self attributesAtIndex:min - 1 effectiveRange:&tempRange];
        if (!_NSAttrValuesEqual(retVal, compareVal) || tempRange.length == 0 || tempRange.location >= min)
            break;
        min = tempRange.location;
    }
    while (max < limitMax)
    {
        NSDictionary *compareVal = [self attributesAtIndex:max effectiveRange:&tempRange];
        if (!_NSAttrValuesEqual(retVal, compareVal) || tempRange.length == 0 || tempRange.location + tempRange.length <= max)
            break;
        max = tempRange.location + tempRange.length;
    }
    aRange->location = min;
    aRange->length = max - min;
    *aRange = NSIntersectionRange(clampedLimit, *aRange);
    return retVal;
}

- (id)attribute:(NSString *)attrName atIndex:(NSUInteger)index longestEffectiveRange:(NSRangePointer)aRange inRange:(NSRange)rangeLimit
{
    id retVal = [self attribute:attrName atIndex:index effectiveRange:aRange];
    if (aRange == nil)
    {
        return retVal;
    }
    NSUInteger totalLength = [self length];
    NSUInteger limitMin = MIN(rangeLimit.location, totalLength);
    NSUInteger limitMax = limitMin + MIN(rangeLimit.length, totalLength - limitMin);
    NSRange clampedLimit = NSMakeRange(limitMin, limitMax - limitMin);
    if (clampedLimit.length == 0)
    {
        *aRange = NSMakeRange(0, 0);
        return retVal;
    }
    NSUInteger min = aRange->location;  // inclusive end
    NSUInteger max = aRange->location + aRange->length;  // exclusive end
    NSRange tempRange;
    while (min > limitMin)
    {
        id compareVal = [self attribute:attrName atIndex:min - 1 effectiveRange:&tempRange];
        if (!_NSAttrValuesEqual(retVal, compareVal) || tempRange.length == 0 || tempRange.location >= min)
            break;
        min = tempRange.location;
    }
    while (max < limitMax)
    {
        id compareVal = [self attribute:attrName atIndex:max effectiveRange:&tempRange];
        if (!_NSAttrValuesEqual(retVal, compareVal) || tempRange.length == 0 || tempRange.location + tempRange.length <= max)
            break;
        max = tempRange.location + tempRange.length;
    }
    aRange->location = min;
    aRange->length = max - min;
    *aRange = NSIntersectionRange(clampedLimit, *aRange);
    return retVal;
}

- (Class)classForCoder
{
    return [NSAttributedString self];
}

- (NSUInteger)length
{
    return [[self string] length];
}

- (id)attribute:(NSString *)attrName atIndex:(NSUInteger)location effectiveRange:(NSRangePointer)range
{
    NSDictionary *dict = [self attributesAtIndex:location effectiveRange:range];
    return [dict objectForKey:attrName];
}

- (BOOL)isEqualToAttributedString:(NSAttributedString *)other
{
    if (self == other)
    {
        return YES;
    }
    if (other == nil)
    {
        return NO;
    }
    NSUInteger len = [self length];
    if (len != [other length])
    {
        return NO;
    }
    if (![[self string] isEqualToString:[other string]])
    {
        return NO;
    }
    for (NSUInteger next, i = 0; i < len; i = next)
    {
        NSRange r1, r2;
        NSDictionary *d1 = [self attributesAtIndex:i effectiveRange:&r1];
        NSDictionary *d2 = [other attributesAtIndex:i effectiveRange:&r2];
        if (d1 != d2)
        {
            NSDictionary *e1 = d1 != nil ? d1 : [NSDictionary dictionary];
            NSDictionary *e2 = d2 != nil ? d2 : [NSDictionary dictionary];
            if (![e1 isEqualToDictionary:e2])
            {
                return NO;
            }
        }
        NSUInteger limit1 = r1.location + r1.length;
        NSUInteger limit2 = r2.location + r2.length;
        NSUInteger nextR = MIN(limit1, limit2);
        if (nextR > i)
        {
            next = nextR;
        }
        else
        {
            next = i + 1;
        }
    }
    return YES;
}

- (BOOL)isEqual:(id)other
{
    if (![other isKindOfClass:[NSAttributedString class]])
    {
        return NO;
    }
    return [self isEqualToAttributedString:other];
}

#warning implement NSAttributeString coding

#if __BLOCKS__
- (NSString *)description
{
    NSMutableString *out = [[[NSMutableString alloc] init] autorelease];
    NSString *s = [self string];
    NSUInteger len = [s length];
    [self enumerateAttributesInRange:NSMakeRange(0, len) options:NSAttributedStringEnumerationLongestEffectiveRangeNotRequired usingBlock:^(NSDictionary *attrs, NSRange range, BOOL *stop) {
        [out appendString:[s substringWithRange:range]];
        [out appendString:[attrs description]];
    }];
    return out;
}
#else
- (NSString *)description
{
    NSMutableString *out = [[[NSMutableString alloc] init] autorelease];
    NSString *s = [self string];
    NSUInteger len = [s length];
    NSRange whole = NSMakeRange(0, len);
    NSUInteger pos = 0;
    while (pos < len)
    {
        NSRange range;
        NSDictionary *attrs = [self attributesAtIndex:pos longestEffectiveRange:&range inRange:whole];
        [out appendString:[s substringWithRange:range]];
        [out appendString:[attrs description]];
        pos = NSMaxRange(range);
    }
    return out;
}
#endif /* __BLOCKS__ */

- (NSUInteger)hash
{
    return [[self string] hash];
}

- (NSUInteger)_cfTypeID
{
    return CFAttributedStringGetTypeID();
}

@end

// Must match macOS: the key is stored in archives. Source: swift-foundation ReplacementIndexAttribute.name.
NSAttributedStringKey const NSReplacementIndexAttributeName = @"NSReplacementIndex";

static CFStringRef _NSAttributedFormatCopyDescription(void *value, const void *formatOptions)
{
    if ([(id)value isKindOfClass:[NSAttributedString class]])
    {
        return (CFStringRef)[[(NSAttributedString *)value string] copy];
    }
    return _NSCFCopyDescription2(value, formatOptions);
}

static NSUInteger _NSFormatMetadataValue(NSDictionary *entry, CFStringRef key)
{
    return [[entry objectForKey:(NSString *)key] unsignedIntegerValue];
}

#if __BLOCKS__
static void _NSCopyFormatAttributes(NSAttributedString *format, NSRange formatRange, NSMutableAttributedString *result, NSUInteger resultLocation)
{
    [format enumerateAttributesInRange:formatRange options:0 usingBlock:^(NSDictionary *attrs, NSRange range, BOOL *stop) {
        [result setAttributes:attrs range:NSMakeRange(resultLocation + range.location - formatRange.location, range.length)];
    }];
}
#endif /* __BLOCKS__ */

static void _NSRaiseFormatMismatch(NSAttributedString *format)
{
    [NSException raise:NSInvalidArgumentException format:@"arguments could not be applied to attributed format string \"%@\"", [format string]];
}

// The archive holds the string (mutable for a mutable attributed string) and
// its attribute runs: for one run the attribute dictionary under
// NSAttributes, for several runs an array of dictionaries under NSAttributes
// and under NSAttributeInfo the run table as unsigned base-128 varints, low
// group first: the length of each run followed by its index in the array.

static void appendAttributeInfoVarint(NSMutableData *data, NSUInteger value)
{
    uint8_t byte;
    do
    {
        byte = value & 0x7f;
        value >>= 7;
        if (value != 0)
        {
            byte |= 0x80;
        }
        [data appendBytes:&byte length:1];
    }
    while (value != 0);
}

static BOOL readAttributeInfoVarint(const uint8_t *bytes, NSUInteger length, NSUInteger *position, NSUInteger *value)
{
    NSUInteger result = 0;
    unsigned shift = 0;
    while (*position < length)
    {
        uint8_t byte = bytes[(*position)++];
        if (shift >= sizeof(NSUInteger) * 8 || (shift > 0 && ((NSUInteger)(byte & 0x7f) << shift) >> shift != (byte & 0x7f)))
        {
            return NO;
        }
        result |= (NSUInteger)(byte & 0x7f) << shift;
        if ((byte & 0x80) == 0)
        {
            *value = result;
            return YES;
        }
        shift += 7;
    }
    return NO;
}

// The classes attribute values may have when an attributed string is decoded
// securely: property-list values, URLs and attributed strings, plus the text
// styling classes of the application framework when it is loaded.
static NSSet *attributeValueClasses(void)
{
    NSMutableSet *classes = [NSMutableSet setWithObjects:[NSDictionary class], [NSArray class], [NSString class], [NSNumber class], [NSURL class], [NSData class], [NSAttributedString class], nil];
    static const char *const styleClassNames[] = { "NSColor", "NSFont", "NSParagraphStyle", "NSShadow", "NSTextAttachment" };
    for (size_t i = 0; i < sizeof(styleClassNames) / sizeof(styleClassNames[0]); i++)
    {
        Class styleClass = objc_getClass(styleClassNames[i]);
        if (styleClass != Nil)
        {
            [classes addObject:styleClass];
        }
    }
    return classes;
}

@interface NSUnarchiver (NSAttributedStringLegacyDecoding)
- (BOOL)_atEndOfObject;
@end

@implementation NSAttributedString (NSAttributedStringKeyedCoding)

+ (BOOL)supportsSecureCoding
{
    return YES;
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    if (![coder allowsKeyedCoding])
    {
        // NSArchiver (typedstream): the string, then one entry per run holding the 1-based number
        // of the run's attribute dictionary and the run length; a dictionary is written after the
        // first entry that uses it (see -initWithCoder:). Nothing follows an empty string.
        NSString *string = [self string];
        BOOL mutableAttributed = [[self classForCoder] isSubclassOfClass:[NSMutableAttributedString class]];
        [coder encodeObject:mutableAttributed ? (NSString *)[NSMutableString stringWithString:string] : string];
        NSUInteger length = [string length];
        NSMutableArray *dictionaries = [NSMutableArray array];
        NSUInteger location = 0;
        while (location < length)
        {
            NSRange run;
            NSDictionary *attributes = [self attributesAtIndex:location effectiveRange:&run];
            if (run.length == 0)
            {
                break;
            }
            if (attributes == nil)
            {
                attributes = [NSDictionary dictionary];
            }
            NSUInteger index = [dictionaries indexOfObject:attributes];
            BOOL isNew = index == NSNotFound;
            if (isNew)
            {
                index = [dictionaries count];
                [dictionaries addObject:attributes];
            }
            int number = (int)index + 1;
            unsigned int runLength = (unsigned int)run.length;
            [coder encodeValuesOfObjCTypes:"iI", &number, &runLength];
            if (isNew)
            {
                [coder encodeObject:attributes];
            }
            location = NSMaxRange(run);
        }
        return;
    }
    BOOL mutableString = [[self classForCoder] isSubclassOfClass:[NSMutableAttributedString class]];
    NSString *string = [self string];
    [coder encodeObject:mutableString ? (NSString *)[NSMutableString stringWithString:string] : string forKey:@"NSString"];
    NSUInteger length = [string length];
    if (length == 0)
    {
        return;
    }

    NSMutableArray *runAttributes = [NSMutableArray array];
    NSMutableData *info = [NSMutableData data];
    NSUInteger location = 0;
    while (location < length)
    {
        NSRange run;
        NSDictionary *attributes = [self attributesAtIndex:location effectiveRange:&run];
        if (run.length == 0)
        {
            break;
        }
        appendAttributeInfoVarint(info, run.length);
        appendAttributeInfoVarint(info, [runAttributes count]);
        [runAttributes addObject:attributes != nil ? attributes : [NSDictionary dictionary]];
        location = NSMaxRange(run);
    }
    if ([runAttributes count] == 1)
    {
        [coder encodeObject:[runAttributes objectAtIndex:0] forKey:@"NSAttributes"];
    }
    else
    {
        [coder encodeObject:runAttributes forKey:@"NSAttributes"];
        [coder encodeObject:info forKey:@"NSAttributeInfo"];
    }
}

- (id)initWithCoder:(NSCoder *)coder
{
    if (![coder allowsKeyedCoding])
    {
        // NSArchiver (typedstream) data: the string, then one entry per attribute run in text
        // order. An entry is the 1-based number of the run's attribute dictionary and the run's
        // length. The dictionary object follows the entry that first uses its number; later runs
        // with the same attributes carry only the number. A string without runs (an empty one)
        // is archived as the string alone.
        // Layout established by archiving attributed strings with NSArchiver on macOS 10.14.4
        // (black-box, tests/src/typedstream_attributedstring.m).
        NSString *string = [coder decodeObject];
        if (string == nil)
        {
            [self release];
            return nil;
        }

        NSMutableAttributedString *result = [[NSMutableAttributedString alloc] initWithString:string];
        NSMutableArray *dictionaries = [[NSMutableArray alloc] init];
        NSUInteger location = 0;
        BOOL valid = YES;
        while (valid && ![(NSUnarchiver *)coder _atEndOfObject])
        {
            int number = 0;
            unsigned int runLength = 0;
            [coder decodeValuesOfObjCTypes:"iI", &number, &runLength];
            if (number < 1 || (NSUInteger)number > [dictionaries count] + 1)
            {
                valid = NO;
                break;
            }
            if ((NSUInteger)number == [dictionaries count] + 1)
            {
                id attributes = [coder decodeObject];
                [dictionaries addObject:attributes != nil ? attributes : [NSNull null]];
            }
            NSDictionary *attributes = [dictionaries objectAtIndex:number - 1];
            if (runLength > [string length] - location)
            {
                runLength = (unsigned int)([string length] - location);
            }
            if ([attributes isKindOfClass:[NSDictionary class]] && runLength > 0)
            {
                [result setAttributes:attributes range:NSMakeRange(location, runLength)];
            }
            location += runLength;
        }
        [dictionaries release];
        if (!valid)
        {
            [result release];
            [self release];
            return nil;
        }

        id decoded = [self initWithAttributedString:result];
        [result release];
        return decoded;
    }
    NSString *string = [coder decodeObjectOfClass:[NSString class] forKey:@"NSString"];
    id attributes = [coder decodeObjectOfClasses:attributeValueClasses() forKey:@"NSAttributes"];
    NSData *info = [coder decodeObjectOfClass:[NSData class] forKey:@"NSAttributeInfo"];
    if (string == nil)
    {
        [self release];
        return nil;
    }

    NSMutableAttributedString *result = [[NSMutableAttributedString alloc] initWithString:string];
    NSUInteger length = [string length];
    BOOL valid = YES;
    if (length > 0 && [attributes isKindOfClass:[NSDictionary class]])
    {
        [result setAttributes:attributes range:NSMakeRange(0, length)];
    }
    else if (length > 0 && [attributes isKindOfClass:[NSArray class]])
    {
        const uint8_t *bytes = [info bytes];
        NSUInteger infoLength = [info length];
        NSUInteger position = 0;
        NSUInteger location = 0;
        while (valid && location < length)
        {
            NSUInteger runLength, index;
            if (!readAttributeInfoVarint(bytes, infoLength, &position, &runLength) ||
                !readAttributeInfoVarint(bytes, infoLength, &position, &index) ||
                runLength == 0 || runLength > length - location || index >= [attributes count] ||
                ![[attributes objectAtIndex:index] isKindOfClass:[NSDictionary class]])
            {
                valid = NO;
                break;
            }
            [result setAttributes:[attributes objectAtIndex:index] range:NSMakeRange(location, runLength)];
            location += runLength;
        }
    }
    else if (attributes != nil && length > 0)
    {
        valid = NO;
    }
    if (valid)
    {
        for (id key in [attributes isKindOfClass:[NSDictionary class]] ? [attributes allKeys] : [NSArray array])
        {
            if (![key isKindOfClass:[NSString class]])
            {
                valid = NO;
            }
        }
    }
    if (!valid)
    {
        [result release];
        [self release];
        return nil;
    }

    // self is the placeholder for the immutable or the mutable class.
    id decoded = [self initWithAttributedString:result];
    [result release];
    return decoded;
}

@end

@implementation NSAttributedString (NSAttributedStringFormatting)

- (instancetype)initWithFormat:(NSAttributedString *)format options:(NSAttributedStringFormattingOptions)options locale:(NSLocale *)locale, ...
{
    va_list args;
    va_start(args, locale);
    self = [self initWithFormat:format options:options locale:locale arguments:args];
    va_end(args);
    return self;
}

#if __BLOCKS__
- (instancetype)initWithFormat:(NSAttributedString *)format options:(NSAttributedStringFormattingOptions)options locale:(NSLocale *)locale arguments:(va_list)arguments
{
    if (format == nil)
    {
        [self release];
        [NSException raise:NSInvalidArgumentException format:@"nil format"];
        return nil;
    }

    CFArrayRef metadata = NULL;
    NSString *string = (NSString *)_CFStringCreateWithFormatAndArgumentsReturningMetadata(kCFAllocatorDefault, &_NSAttributedFormatCopyDescription, NULL, (CFDictionaryRef)(CFLocaleRef)locale, NULL, (CFStringRef)[format string], &metadata, arguments);
    NSMutableAttributedString *result = [[NSMutableAttributedString alloc] initWithString:string];
    [string release];
    [(id)metadata autorelease];

    // Text between specifiers is copied verbatim, so it maps 1:1 onto the format.
    NSUInteger formatLocation = 0;
    NSUInteger resultLocation = 0;
    for (NSDictionary *entry in (NSArray *)metadata)
    {
        NSRange spec = NSMakeRange(_NSFormatMetadataValue(entry, _kCFStringFormatMetadataSpecifierRangeLocationInFormatStringKey),
                                   _NSFormatMetadataValue(entry, _kCFStringFormatMetadataSpecifierRangeLengthInFormatStringKey));
        NSRange replacement = NSMakeRange(_NSFormatMetadataValue(entry, _kCFStringFormatMetadataReplacementRangeLocationKey),
                                          _NSFormatMetadataValue(entry, _kCFStringFormatMetadataReplacementRangeLengthKey));
        if (spec.location - formatLocation != replacement.location - resultLocation)
        {
            [result release];
            [self release];
            _NSRaiseFormatMismatch(format);
            return nil;
        }
        _NSCopyFormatAttributes(format, NSMakeRange(formatLocation, spec.location - formatLocation), result, resultLocation);

        if (replacement.length > 0)
        {
            NSDictionary *specAttributes = [format attributesAtIndex:spec.location effectiveRange:NULL];
            id argument = [entry objectForKey:(NSString *)_kCFStringFormatMetadataArgumentObjectKey];
            if ([argument isKindOfClass:[NSAttributedString class]])
            {
                BOOL argumentWins = (options & NSAttributedStringFormattingInsertArgumentAttributesWithoutMerging) != 0;
                [argument enumerateAttributesInRange:NSMakeRange(0, MIN(replacement.length, [argument length])) options:0 usingBlock:^(NSDictionary *argumentAttributes, NSRange range, BOOL *stop) {
                    NSMutableDictionary *merged = [(argumentWins ? specAttributes : argumentAttributes) mutableCopy];
                    [merged addEntriesFromDictionary:argumentWins ? argumentAttributes : specAttributes];
                    [result setAttributes:merged range:NSMakeRange(replacement.location + range.location, range.length)];
                    [merged release];
                }];
            }
            else
            {
                [result setAttributes:specAttributes range:replacement];
            }
            NSNumber *index = [entry objectForKey:(NSString *)_kCFStringFormatMetadataReplacementIndexKey];
            if ((options & NSAttributedStringFormattingApplyReplacementIndexAttribute) && index != nil)
            {
                [result addAttribute:NSReplacementIndexAttributeName value:index range:replacement];
            }
        }
        formatLocation = NSMaxRange(spec);
        resultLocation = NSMaxRange(replacement);
    }

    NSUInteger trailing = [format length] - formatLocation;
    if (trailing != [result length] - resultLocation)
    {
        [result release];
        [self release];
        _NSRaiseFormatMismatch(format);
        return nil;
    }
    _NSCopyFormatAttributes(format, NSMakeRange(formatLocation, trailing), result, resultLocation);

    self = [self initWithAttributedString:result];
    [result release];
    return self;
}
#endif /* __BLOCKS__ */

+ (instancetype)localizedAttributedStringWithFormat:(NSAttributedString *)format, ...
{
    va_list args;
    va_start(args, format);
    NSAttributedString *result = [[self alloc] initWithFormat:format options:0 locale:[NSLocale currentLocale] arguments:args];
    va_end(args);
    return [result autorelease];
}

+ (instancetype)localizedAttributedStringWithFormat:(NSAttributedString *)format options:(NSAttributedStringFormattingOptions)options, ...
{
    va_list args;
    va_start(args, options);
    NSAttributedString *result = [[self alloc] initWithFormat:format options:options locale:[NSLocale currentLocale] arguments:args];
    va_end(args);
    return [result autorelease];
}

// Known gap, not macOS behaviour: the context is for the inflection of the result only, which is not done.
- (instancetype)initWithFormat:(NSAttributedString *)format options:(NSAttributedStringFormattingOptions)options locale:(NSLocale *)locale context:(NSDictionary *)context arguments:(va_list)arguments
{
    return [self initWithFormat:format options:options locale:locale arguments:arguments];
}

- (instancetype)initWithFormat:(NSAttributedString *)format options:(NSAttributedStringFormattingOptions)options locale:(NSLocale *)locale context:(NSDictionary *)context, ...
{
    va_list args;
    va_start(args, context);
    self = [self initWithFormat:format options:options locale:locale context:context arguments:args];
    va_end(args);
    return self;
}

+ (instancetype)localizedAttributedStringWithFormat:(NSAttributedString *)format context:(NSDictionary *)context, ...
{
    va_list args;
    va_start(args, context);
    NSAttributedString *result = [[self alloc] initWithFormat:format options:0 locale:[NSLocale currentLocale] context:context arguments:args];
    va_end(args);
    return [result autorelease];
}

+ (instancetype)localizedAttributedStringWithFormat:(NSAttributedString *)format options:(NSAttributedStringFormattingOptions)options context:(NSDictionary *)context, ...
{
    va_list args;
    va_start(args, context);
    NSAttributedString *result = [[self alloc] initWithFormat:format options:options locale:[NSLocale currentLocale] context:context arguments:args];
    va_end(args);
    return [result autorelease];
}

@end

@implementation NSAttributedString (NSMorphology)

// The result has no inflection rules. Known gap, not macOS behaviour: the words keep their form, like words that macOS knows
// no other form of.
- (NSAttributedString *)attributedStringByInflectingString
{
    NSMutableAttributedString *result = [[NSMutableAttributedString alloc] initWithAttributedString:self];
    [result removeAttribute:NSInflectionRuleAttributeName range:NSMakeRange(0, [result length])];
    NSAttributedString *inflected = [[result copy] autorelease];
    [result release];
    return inflected;
}

@end

@implementation NSAttributedString (NSAttributedStringPortCoding)

- (id) replacementObjectForPortCoder: (NSPortCoder *) portCoder {
    return self;
}

@end

@implementation NSMutableAttributedString (NSMutableAttributedString)

OBJC_PROTOCOL_IMPL_PUSH
- (void)replaceCharactersInRange:(NSRange)range withString:(NSString *)str
{
    NSRequestConcreteImplementation();
}

- (void)setAttributes:(NSDictionary *)attrs range:(NSRange)range
{
    NSRequestConcreteImplementation();
}
OBJC_PROTOCOL_IMPL_POP

@end


@implementation NSMutableAttributedString (NSExtendedMutableAttributedString)

- (NSMutableString *)mutableString
{
    return [[[NSMutableStringProxyForMutableAttributedString alloc] initWithMutableAttributedString:self] autorelease];
}

- (void)addAttribute:(NSString *)name value:(id)value range:(NSRange)range
{
    NSDictionary *d = [NSDictionary dictionaryWithObjects:(id[]){ value } forKeys:(id[]){ name } count:1];
    [self addAttributes:d range:range];
}

#if __BLOCKS__
- (void)addAttributes:(NSDictionary *)attrs range:(NSRange)range
{
    [self enumerateAttributesInRange:range options:0 usingBlock:^(NSDictionary *innerAttrs, NSRange innerRange, BOOL *stop) {
        NSMutableDictionary *d = [innerAttrs mutableCopy];
        [d addEntriesFromDictionary:attrs];
        [self setAttributes:d range:innerRange];
        [d release];
    }];
}
#else
- (void)addAttributes:(NSDictionary *)attrs range:(NSRange)range
{
    NSUInteger totalLength = [self length];
    if (_rangeOutOfBounds(range, totalLength))
    {
        @throw [NSException exceptionWithName:NSRangeException reason:[NSString stringWithFormat:@"range (%lu,%lu) beyond NSAttributedString bounds (%lu)", (unsigned long)range.location, (unsigned long)range.length, (unsigned long)totalLength] userInfo:nil];
    }
    NSUInteger pos = range.location;
    NSUInteger end = range.location + range.length;
    while (pos < end)
    {
        NSRange innerRange;
        NSDictionary *innerAttrs = [self attributesAtIndex:pos longestEffectiveRange:&innerRange inRange:range];
        if (innerRange.length == 0)
        {
            break;
        }
        NSMutableDictionary *d = [innerAttrs mutableCopy];
        [d addEntriesFromDictionary:attrs];
        [self setAttributes:d range:innerRange];
        [d release];
        pos = NSMaxRange(innerRange);
    }
}
#endif /* __BLOCKS__ */

#if __BLOCKS__
- (void)removeAttribute:(NSString *)name range:(NSRange)range
{
    [self enumerateAttributesInRange:range options:0 usingBlock:^(NSDictionary *attrs, NSRange innerRange, BOOL *stop) {
        NSMutableDictionary *d = [attrs mutableCopy];
        [d removeObjectForKey:name];
        [self setAttributes:d range:innerRange];
        [d release];
    }];
}
#else
- (void)removeAttribute:(NSString *)name range:(NSRange)range
{
    NSUInteger totalLength = [self length];
    if (_rangeOutOfBounds(range, totalLength))
    {
        @throw [NSException exceptionWithName:NSRangeException reason:[NSString stringWithFormat:@"range (%lu,%lu) beyond NSAttributedString bounds (%lu)", (unsigned long)range.location, (unsigned long)range.length, (unsigned long)totalLength] userInfo:nil];
    }
    NSUInteger pos = range.location;
    NSUInteger end = range.location + range.length;
    while (pos < end)
    {
        NSRange innerRange;
        NSDictionary *attrs = [self attributesAtIndex:pos longestEffectiveRange:&innerRange inRange:range];
        if (innerRange.length == 0)
        {
            break;
        }
        NSMutableDictionary *d = [attrs mutableCopy];
        [d removeObjectForKey:name];
        [self setAttributes:d range:innerRange];
        [d release];
        pos = NSMaxRange(innerRange);
    }
}
#endif /* __BLOCKS__ */

#if __BLOCKS__
- (void)replaceCharactersInRange:(NSRange)range withAttributedString:(NSAttributedString *)attrString
{
    NSAttributedString *source = (attrString == self) ? [attrString copy] : [attrString retain];
    @try
    {
        [self replaceCharactersInRange:range withString:[source string]];
        [source enumerateAttributesInRange:NSMakeRange(0, [source length]) options:0 usingBlock:^(NSDictionary *attrs, NSRange replaceRange, BOOL *stop) {
            (void)stop;
            [self setAttributes:attrs range:NSMakeRange(range.location + replaceRange.location, replaceRange.length)];
        }];
    }
    @finally
    {
        [source release];
    }
}
#else
- (void)replaceCharactersInRange:(NSRange)range withAttributedString:(NSAttributedString *)attrString
{
    NSAttributedString *source = (attrString == self) ? [attrString copy] : [attrString retain];
    @try
    {
        [self replaceCharactersInRange:range withString:[source string]];
        NSRange whole = NSMakeRange(0, [source length]);
        NSUInteger pos = 0;
        while (pos < whole.length)
        {
            NSRange replaceRange;
            NSDictionary *attrs = [source attributesAtIndex:pos longestEffectiveRange:&replaceRange inRange:whole];
            if (replaceRange.length == 0)
            {
                break;
            }
            [self setAttributes:attrs range:NSMakeRange(range.location + replaceRange.location, replaceRange.length)];
            pos = NSMaxRange(replaceRange);
        }
    }
    @finally
    {
        [source release];
    }
}
#endif /* __BLOCKS__ */

- (void)insertAttributedString:(NSAttributedString *)attrString atIndex:(NSUInteger)loc
{
    [self replaceCharactersInRange:NSMakeRange(loc, 0) withAttributedString:attrString];
}

- (void)appendAttributedString:(NSAttributedString *)attrString
{
    [self replaceCharactersInRange:NSMakeRange([self length], 0) withAttributedString:attrString];
}

- (void)deleteCharactersInRange:(NSRange)range
{
    [self replaceCharactersInRange:range withString:@""];
}

- (void)setAttributedString:(NSAttributedString *)attrString
{
    [self replaceCharactersInRange:NSMakeRange(0, [self length]) withAttributedString:attrString];
}

- (void)appendLocalizedFormat:(NSAttributedString *)format, ...
{
    va_list args;
    va_start(args, format);
    NSAttributedString *formatted = [[NSAttributedString alloc] initWithFormat:format options:0 locale:[NSLocale currentLocale] arguments:args];
    va_end(args);
    [self appendAttributedString:formatted];
    [formatted release];
}

- (void)beginEditing
{
// purposeful nop
}

- (void)endEditing
{
// purposeful nop
}
@end


@implementation __NSPlaceholderAttributedString

static __NSPlaceholderAttributedString *immutablePlaceholder = nil;
static __NSPlaceholderAttributedString *mutablePlaceholder = nil;

+ (id)immutablePlaceholder
{
    static __CFOnceToken once = 0L;
    CF_ONCE_BEGIN(once)
        immutablePlaceholder = [__NSPlaceholderAttributedString alloc];
    CF_ONCE_END(once);
    return immutablePlaceholder;
}

+ (id)mutablePlaceholder
{
    static __CFOnceToken once = 0L;
    CF_ONCE_BEGIN(once)
        mutablePlaceholder = [__NSPlaceholderAttributedString alloc];
    CF_ONCE_END(once);
    return mutablePlaceholder;
}

- (id)init {
    return [self initWithString:@"" attributes:[NSDictionary dictionary]];
}

- (id)initWithString:(NSString *)str attributes:(NSDictionary *)attrs
{
    CFAttributedStringRef string = CFAttributedStringCreate(kCFAllocatorDefault, (CFStringRef)str, (CFDictionaryRef)attrs);
    _CFAttributedStringSetMutable(string, self == mutablePlaceholder);
    return (id)string;
}

- (id)initWithAttributedString:(NSAttributedString *)attrStr
{
    if (self == mutablePlaceholder)
    {
        return (id)CFAttributedStringCreateMutableCopy(kCFAllocatorDefault, 0, (CFAttributedStringRef)attrStr);
    }
    else
    {
        return (id)CFAttributedStringCreateCopy(kCFAllocatorDefault, (CFAttributedStringRef)attrStr);
    }
}

SINGLETON_RR()

@end

@implementation NSMutableStringProxyForMutableAttributedString

- (id)initWithMutableAttributedString:(NSMutableAttributedString *)owner
{
    self = [super init];

    if (self)
    {
        _owner = [owner retain];
    }

    return self;
}

- (NSUInteger)length
{
    return [_owner length];
}

- (unichar)characterAtIndex:(NSUInteger)index
{
    return [[_owner string] characterAtIndex:index];
}

- (void)getCharacters:(unichar *)buffer range:(NSRange)aRange
{
    [[_owner string] getCharacters:buffer range:aRange];
}

- (void)replaceCharactersInRange:(NSRange)range withString:(NSString *)str
{
    [_owner replaceCharactersInRange:range withString:str];
}

- (void)dealloc
{
    [_owner release];
    [super dealloc];
}

@end
