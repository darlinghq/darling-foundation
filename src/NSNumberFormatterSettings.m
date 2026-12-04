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

// NSNumberFormatter settings the public header declares: attributed strings for nil, zero and not-a-number, the
// formatting context, minimum grouping digits, partial string validation and the rounding behavior.
//
// The three attributed strings are views of the formatter's existing symbols: setting one sets -nilSymbol,
// -zeroSymbol or -notANumberSymbol to its string and the matching -textAttributesFor... to the attributes of its
// first character, and the getters rebuild the attributed string from them, so the formatted output follows the
// setting (macOS 26.7.3, black-box probe, evidence tier 2: each symbol setter changes the attributed string and
// the other way round; a fresh formatter has an empty attributed string for nil, "NaN" for not-a-number and none
// for zero; after the zero string is set, -stringFromNumber:0 returns it).
//
// QUIRK: the other settings are only stored (returned by the getters, copied with the formatter): the grouping digits
// and the rounding behavior do not change the output here (macOS: 1234 with a minimum of 2 is "1234", and a
// round-down handler gives 1.23 for 1.239 with two fraction digits), and partial-string validation is not performed
// by this class. A fresh formatter answers what macOS 26.7.3 does for en_US: minimum grouping digits 1 and the
// default decimal number handler as rounding behavior. Evidence tier: 2 (probe) for the defaults and the effects
// listed, the missing effects are a known limit. Test: tests/nsnumberformatter-settings.m

#import <Foundation/Foundation.h>

@implementation NSNumberFormatter (NSNumberFormatterStoredSettings)

static NSAttributedString *DarlingAttributedSymbol(NSString *symbol, NSDictionary *attributes)
{
    return [[[NSAttributedString alloc] initWithString:symbol attributes:attributes] autorelease];
}

static NSDictionary *DarlingFirstAttributes(NSAttributedString *string)
{
    return [string length] ? [string attributesAtIndex:0 effectiveRange:NULL] : nil;
}

- (NSAttributedString *)attributedStringForZero
{
    NSString *symbol = [self zeroSymbol];
    return symbol ? DarlingAttributedSymbol(symbol, [self textAttributesForZero]) : nil;
}

- (void)setAttributedStringForZero:(NSAttributedString *)string
{
    [self setZeroSymbol:[[[string string] copy] autorelease]];
    [self setTextAttributesForZero:DarlingFirstAttributes(string)];
}

- (NSAttributedString *)attributedStringForNil
{
    return DarlingAttributedSymbol([self nilSymbol] ?: @"", [self textAttributesForNil]);
}

- (void)setAttributedStringForNil:(NSAttributedString *)string
{
    [self setNilSymbol:[[[string string] copy] autorelease]];
    [self setTextAttributesForNil:DarlingFirstAttributes(string)];
}

- (NSAttributedString *)attributedStringForNotANumber
{
    NSString *symbol = [self notANumberSymbol];
    return symbol ? DarlingAttributedSymbol(symbol, [self textAttributesForNotANumber]) : nil;
}

- (void)setAttributedStringForNotANumber:(NSAttributedString *)string
{
    [self setNotANumberSymbol:[[[string string] copy] autorelease]];
    [self setTextAttributesForNotANumber:DarlingFirstAttributes(string)];
}

- (id)roundingBehavior
{
    return [_attributes objectForKey:@"roundingBehavior"] ?: [NSDecimalNumberHandler defaultDecimalNumberHandler];
}

- (void)setRoundingBehavior:(id)behavior
{
    if (behavior)
        [_attributes setObject:behavior forKeyedSubscript:@"roundingBehavior"];
    else
        [_attributes removeObjectForKey:@"roundingBehavior"];
}

- (NSFormattingContext)formattingContext
{
    return (NSFormattingContext)[[_attributes objectForKey:@"formattingContext"] integerValue];
}

- (void)setFormattingContext:(NSFormattingContext)context
{
    [_attributes setObject:[NSNumber numberWithInt:context] forKeyedSubscript:@"formattingContext"];
}

- (BOOL)isPartialStringValidationEnabled
{
    return [[_attributes objectForKey:@"partialStringValidationEnabled"] boolValue];
}

- (void)setPartialStringValidationEnabled:(BOOL)enabled
{
    [_attributes setObject:[NSNumber numberWithBool:enabled] forKeyedSubscript:@"partialStringValidationEnabled"];
}

- (NSUInteger)minimumGroupingDigits
{
    NSNumber *digits = [_attributes objectForKey:@"minimumGroupingDigits"];
    return digits ? [digits unsignedIntegerValue] : 1;
}

- (void)setMinimumGroupingDigits:(NSUInteger)digits
{
    [_attributes setObject:[NSNumber numberWithUnsignedInteger:digits] forKeyedSubscript:@"minimumGroupingDigits"];
}

@end
