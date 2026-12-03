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
// QUIRK: the values are kept in the formatter's attribute dictionary, returned by the getters and copied with the
// formatter (the copy-declared ones are copied when set), but the string and number conversion paths do not consult
// them: -attributedStringForObjectValue:withDefaultAttributes: is not driven by the attributed-string settings, the
// grouping digits and the rounding behavior do not change the output, and partial-string validation is not performed
// by this class. Evidence tier: inference (the header documents what each setting is for, not how it composes with the
// number formatting backend). Test: tests/nsnumberformatter-settings.m

#import <Foundation/Foundation.h>

@implementation NSNumberFormatter (NSNumberFormatterStoredSettings)

#define DARLING_NF_COPIED_OBJECT(getter, setter, key) \
- (id)getter { return _attributes[key]; } \
- (void)setter:(id)value { if (value) _attributes[key] = [[value copy] autorelease]; else [_attributes removeObjectForKey:key]; }

DARLING_NF_COPIED_OBJECT(attributedStringForNil, setAttributedStringForNil, @"attributedStringForNil")
DARLING_NF_COPIED_OBJECT(attributedStringForNotANumber, setAttributedStringForNotANumber, @"attributedStringForNotANumber")
DARLING_NF_COPIED_OBJECT(attributedStringForZero, setAttributedStringForZero, @"attributedStringForZero")
#undef DARLING_NF_COPIED_OBJECT

- (id)roundingBehavior
{
    return _attributes[@"roundingBehavior"];
}

- (void)setRoundingBehavior:(id)behavior
{
    if (behavior)
        _attributes[@"roundingBehavior"] = behavior;
    else
        [_attributes removeObjectForKey:@"roundingBehavior"];
}

- (NSFormattingContext)formattingContext
{
    return (NSFormattingContext)[_attributes[@"formattingContext"] integerValue];
}

- (void)setFormattingContext:(NSFormattingContext)context
{
    _attributes[@"formattingContext"] = @(context);
}

- (BOOL)isPartialStringValidationEnabled
{
    return [_attributes[@"partialStringValidationEnabled"] boolValue];
}

- (void)setPartialStringValidationEnabled:(BOOL)enabled
{
    _attributes[@"partialStringValidationEnabled"] = @(enabled);
}

- (NSUInteger)minimumGroupingDigits
{
    return [_attributes[@"minimumGroupingDigits"] unsignedIntegerValue];
}

- (void)setMinimumGroupingDigits:(NSUInteger)digits
{
    _attributes[@"minimumGroupingDigits"] = @(digits);
}

@end
