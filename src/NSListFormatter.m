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

// NSListFormatter: joins items with the locale's list pattern (ICU list formatter).

#import <Foundation/NSListFormatter.h>
#import <Foundation/NSLocale.h>
#import <Foundation/NSNumberFormatter.h>
#import <Foundation/NSCoder.h>
#import <Foundation/NSError.h>
#import <Foundation/NSException.h>
#include <unicode/ulistformatter.h>
#include <unicode/uloc.h>
#include <stdlib.h>

@implementation NSListFormatter

+ (NSString *)localizedStringByJoiningStrings:(NSArray *)strings
{
    NSListFormatter *f = [[[NSListFormatter alloc] init] autorelease];
    return [f stringFromItems:strings];
}

- (instancetype)init
{
    return [super init];
}

- (void)dealloc
{
    [_locale release];
    [_itemFormatter release];
    [super dealloc];
}

- (NSLocale *)locale { return _locale ?: [NSLocale currentLocale]; }

- (void)setLocale:(NSLocale *)locale
{
    if (locale != _locale) { [_locale release]; _locale = [locale copy]; }
}

- (NSFormatter *)itemFormatter { return _itemFormatter; }

- (void)setItemFormatter:(NSFormatter *)formatter
{
    if (formatter != _itemFormatter) { [_itemFormatter release]; _itemFormatter = [formatter copy]; }
}

- (id)copyWithZone:(NSZone *)zone
{
    NSListFormatter *c = [[[self class] allocWithZone:zone] init];
    c->_locale = [_locale copy];
    c->_itemFormatter = [_itemFormatter copy];
    return c;
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    [coder encodeObject:_locale forKey:@"NS.locale"];
    [coder encodeObject:_itemFormatter forKey:@"NS.itemFormatter"];
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
    if (![coder allowsKeyedCoding]) { [self release]; return nil; }
    if ((self = [super initWithCoder:coder])) {
        NSLocale *loc = [coder decodeObjectOfClass:[NSLocale class] forKey:@"NS.locale"];
        NSFormatter *fmt = [coder decodeObjectOfClass:[NSFormatter class] forKey:@"NS.itemFormatter"];
        if ((loc && ![loc isKindOfClass:[NSLocale class]]) || (fmt && ![fmt isKindOfClass:[NSFormatter class]])) {
            [self release];
            return nil;
        }
        _locale = [loc copy];
        _itemFormatter = [fmt copy];
    }
    return self;
}

- (NSString *)stringForItem:(id)item
{
    if (_itemFormatter) {
        NSString *s = [_itemFormatter stringForObjectValue:item];
        if (s) return s;
    }
    if ([item isKindOfClass:[NSString class]]) return item;
    if ([item isKindOfClass:[NSNumber class]] && !_itemFormatter) {
        NSNumberFormatter *nf = [[[NSNumberFormatter alloc] init] autorelease];
        [nf setLocale:[self locale]];
        [nf setNumberStyle:NSNumberFormatterDecimalStyle];
        return [nf stringFromNumber:item];
    }
    if ([item respondsToSelector:@selector(descriptionWithLocale:)])
        return [item descriptionWithLocale:[self locale]];
    if ([item respondsToSelector:@selector(localizedDescription)])
        return [item localizedDescription];
    return [item description];
}

- (NSString *)stringFromItems:(NSArray *)items
{
    if (!items) return nil;
    NSMutableArray *strings = [NSMutableArray arrayWithCapacity:[items count]];
    for (id item in items) {
        NSString *s = [self stringForItem:item];
        if (!s) return nil;
        [strings addObject:s];
    }
    if (![strings count]) return @"";

    char loc[ULOC_FULLNAME_CAPACITY];
    const char *ident = [(NSString *)[[self locale] localeIdentifier] UTF8String];
    UErrorCode status = U_ZERO_ERROR;
    uloc_canonicalize(ident, loc, sizeof(loc), &status);
    if (U_FAILURE(status)) { status = U_ZERO_ERROR; strlcpy(loc, "en_US", sizeof(loc)); }
    UListFormatter *lf = ulistfmt_open(loc, &status);
    if (U_FAILURE(status)) return nil;

    NSUInteger n = [strings count];
    UChar **ptrs = calloc(n, sizeof(UChar *));
    int32_t *lens = calloc(n, sizeof(int32_t));
    for (NSUInteger i = 0; i < n; i++) {
        NSString *s = [strings objectAtIndex:i];
        lens[i] = (int32_t)[s length];
        ptrs[i] = malloc(([s length] + 1) * sizeof(UChar));
        [s getCharacters:ptrs[i] range:NSMakeRange(0, [s length])];
    }
    NSString *result = nil;
    int32_t cap = 256;
    for (int attempt = 0; attempt < 2 && !result; attempt++) {
        UChar *buf = malloc(cap * sizeof(UChar));
        status = U_ZERO_ERROR;
        int32_t len = ulistfmt_format(lf, (const UChar *const *)ptrs, lens, (int32_t)n, buf, cap, &status);
        if (status == U_BUFFER_OVERFLOW_ERROR) { cap = len + 1; free(buf); continue; }
        if (U_SUCCESS(status)) result = [NSString stringWithCharacters:buf length:len];
        free(buf);
        break;
    }
    for (NSUInteger i = 0; i < n; i++) free(ptrs[i]);
    free(ptrs); free(lens);
    ulistfmt_close(lf);
    return result;
}

- (NSString *)stringForObjectValue:(id)obj
{
    return [obj isKindOfClass:[NSArray class]] ? [self stringFromItems:obj] : nil;
}

- (BOOL)getObjectValue:(id *)obj forString:(NSString *)string errorDescription:(NSString **)error
{
    if (error) *error = @"NSListFormatter does not convert strings back to lists.";
    return NO;
}

@end
