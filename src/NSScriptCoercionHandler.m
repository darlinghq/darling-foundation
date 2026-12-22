#import <Foundation/NSScriptCoercionHandler.h>
#include "CFOnce.h"
#import <Foundation/NSMethodSignature.h>
#import <Foundation/NSInvocation.h>

#import <Foundation/NSDictionary.h>
#import <Foundation/NSValue.h>
#import <Foundation/NSString.h>
#import <Foundation/NSCharacterSet.h>
#include <errno.h>
#include <math.h>
#include <stdlib.h>
#include <xlocale.h>
#if !DARLING_NO_LIBDISPATCH
#include <dispatch/dispatch.h>
#endif
#include <objc/message.h>

// The number that a text is, or nil if it is not wholly one or is out of the range of a double: the page says nil
// for an error. GUESS for what counts, which the page leaves open: decimal digits with an optional sign, "."
// and exponent, white space around them, no locale; no hexadecimal, infinity or NaN. An integer keeps every digit
// if it fits long long or unsigned long long, else it is rounded to the nearest double.
// https://developer.apple.com/documentation/foundation/nsscriptcoercionhandler/coercevalue(_:to:)
static NSNumber *numberFromText(NSString *string)
{
    NSString *text = [string stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSCharacterSet *other = [[NSCharacterSet characterSetWithCharactersInString:@"0123456789+-.eE"] invertedSet];
    if ([text length] == 0 || [text rangeOfCharacterFromSet:other].location != NSNotFound)
        return nil;
    const char *chars = [text UTF8String];
    if (chars == NULL)
        return nil;
    char *end = NULL;
    errno = 0;
    long long integer = strtoll(chars, &end, 10);
    if (*end == '\0') {
        if (errno != ERANGE)
            return [NSNumber numberWithLongLong:integer];
        // strtoull takes a minus sign and negates, so it gets no negative text.
        if (chars[0] != '-') {
            errno = 0;
            unsigned long long big = strtoull(chars, &end, 10);
            if (errno != ERANGE)
                return [NSNumber numberWithUnsignedLongLong:big];
        }
    }
    errno = 0;
    // A NULL locale is the C locale.
    double number = strtod_l(chars, &end, NULL);
    if (*end != '\0' || errno == ERANGE || !isfinite(number))
        return nil;
    return [NSNumber numberWithDouble:number];
}

@implementation NSScriptCoercionHandler

struct NSScriptCoercer {
    id coercer;
    SEL selector;
};

+ (NSScriptCoercionHandler *)sharedCoercionHandler
{
    static NSScriptCoercionHandler *shared;
    static __CFOnceToken once;
    CF_ONCE_BEGIN(once)
        shared = [[NSScriptCoercionHandler alloc] init];
    CF_ONCE_END(once);
    return shared;
}

- (instancetype)init
{
    if ((self = [super init])) {
        _coercers = [[NSMutableDictionary alloc] init];
    }
    return self;
}

- (void)dealloc
{
    [_coercers release];
    [super dealloc];
}

- (void)registerCoercer:(id)coercer selector:(SEL)selector toConvertFromClass:(Class)fromClass toClass:(Class)toClass
{
    struct NSScriptCoercer entry = { coercer, selector };
    NSValue *value = [NSValue valueWithBytes:&entry objCType:@encode(struct NSScriptCoercer)];
    NSValue *fromKey = [NSValue valueWithPointer:fromClass];
    @synchronized (self) {
        NSMutableDictionary *targets = [_coercers objectForKey:fromKey];
        if (targets == nil) {
            targets = [NSMutableDictionary dictionary];
            [_coercers setObject:targets forKey:fromKey];
        }
        [targets setObject:value forKey:[NSValue valueWithPointer:toClass]];
    }
}

- (id)coerceValue:(id)value toClass:(Class)toClass
{
    if (value == nil || toClass == Nil || [value isKindOfClass:toClass]) {
        return value;
    }

    NSValue *found = nil;
    NSValue *toKey = [NSValue valueWithPointer:toClass];
    @synchronized (self) {
        for (Class cls = [value class]; cls != Nil && found == nil; cls = [cls superclass]) {
            found = [[_coercers objectForKey:[NSValue valueWithPointer:cls]] objectForKey:toKey];
        }
    }
    if (found != nil) {
        struct NSScriptCoercer entry;
        [found getValue:&entry];
        return ((id (*)(id, SEL, id, Class))objc_msgSend)(entry.coercer, entry.selector, value, toClass);
    }

    // Built-in string and number conversions.
    if ([toClass isSubclassOfClass:[NSString class]] && [value respondsToSelector:@selector(stringValue)]) {
        return [value stringValue];
    }
    if ([toClass isSubclassOfClass:[NSNumber class]] && [value isKindOfClass:[NSString class]]) {
        return numberFromText(value);
    }
    return nil;
}

@end
