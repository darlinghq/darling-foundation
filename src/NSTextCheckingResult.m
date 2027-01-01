//
//  NSTextCheckingResult.m
//  Foundation
//
//  Copyright (c) 2014 Apportable. All rights reserved.
//

#import "NSTransitInformationCheckingResult.h"
#import "NSPhoneNumberCheckingResult.h"
#import "NSRegularExpressionCheckingResult.h"
#import "NSReplacementCheckingResult.h"
#import "NSLinkCheckingResult.h"
#import "NSDateCheckingResult.h"
#import "NSGrammarCheckingResult.h"
#import "NSSpellCheckingResult.h"
#import "NSOrthographyCheckingResult.h"
#import "NSAddressCheckingResult.h"
#import "NSTextCheckingResultCoding.h"
#import "NSObjectInternal.h"
#import <Foundation/NSRegularExpression.h>
#import <Foundation/NSException.h>

@interface NSRegularExpression (NSNamedCaptureGroupLookup)
- (NSUInteger)_captureGroupIndexWithName:(NSString *)name;
@end

NSString * const NSTextCheckingNameKey = @"Name";
NSString * const NSTextCheckingJobTitleKey = @"JobTitle";
NSString * const NSTextCheckingOrganizationKey = @"Organization";
NSString * const NSTextCheckingStreetKey = @"Street";
NSString * const NSTextCheckingCityKey = @"City";
NSString * const NSTextCheckingStateKey = @"State";
NSString * const NSTextCheckingZIPKey = @"ZIP";
NSString * const NSTextCheckingCountryKey = @"Country";
NSString * const NSTextCheckingPhoneKey = @"Phone";
NSString * const NSTextCheckingAirlineKey = @"Airline";
NSString * const NSTextCheckingFlightKey = @"Flight";

// QUIRK: a range that was not found stays as it is, and an offset that would move a range to before 0 raises
// NSInvalidArgumentException. Not documented. Evidence: black-box observation on macOS 26.7.3 (tier 2).
// Test: tests/text-checking-result-adjust-ranges.m
NSRange NSTextCheckingResultAdjustRange(NSTextCheckingResult *result, SEL selector, NSRange range, NSInteger offset)
{
    if (range.location == NSNotFound)
        return range;
    if (offset < 0 && range.location < 0 - (NSUInteger)offset)
        [NSException raise:NSInvalidArgumentException format:@"%@: %ld invalid offset for range %@", _NSFullMethodName(result, selector), (long)offset, NSStringFromRange(range)];
    range.location += offset;
    return range;
}

@implementation NSTextCheckingResult

+ (BOOL)supportsSecureCoding
{
    return YES;
}

+ (void)initialize
{

}

// The base class keeps no state in an archive: a subclass of its own calls this and decodes what it
// added. Observed on macOS 26.7.3. Test: tests/text-checking-result-subclass-coding.m
- (instancetype)initWithCoder:(NSCoder *)coder
{
    return [super init];
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    NSRequestConcreteImplementation();
}

+ (NSTextCheckingResult *)transitInformationCheckingResultWithRange:(NSRange)range components:(NSDictionary *)components
{
    return [[[NSTransitInformationCheckingResult alloc] initWithRange:range components:components] autorelease];
}

+ (NSTextCheckingResult *)phoneNumberCheckingResultWithRange:(NSRange)range phoneNumber:(NSString *)phoneNumber
{
    return [[[NSPhoneNumberCheckingResult alloc] initWithRange:range phoneNumber:phoneNumber] autorelease];
}

+ (NSTextCheckingResult *)regularExpressionCheckingResultWithRanges:(NSRangePointer)ranges count:(NSUInteger)count regularExpression:(NSRegularExpression *)regularExpression
{
    if (count <= 3)
    {
        return [[[NSSimpleRegularExpressionCheckingResult alloc] initWithRanges:ranges count:count regularExpression:regularExpression] autorelease];    
    }
    else if (count <= 7)
    {
        return [[[NSExtendedRegularExpressionCheckingResult alloc] initWithRanges:ranges count:count regularExpression:regularExpression] autorelease];    
    }
    else
    {
        return [[[NSComplexRegularExpressionCheckingResult alloc] initWithRanges:ranges count:count regularExpression:regularExpression] autorelease];       
    }
}

+ (NSTextCheckingResult *)correctionCheckingResultWithRange:(NSRange)range replacementString:(NSString *)replacementString
{
    return [[[NSCorrectionCheckingResult alloc] initWithRange:range replacementString:replacementString] autorelease];
}

+ (NSTextCheckingResult *)correctionCheckingResultWithRange:(NSRange)range replacementString:(NSString *)replacementString alternativeStrings:(NSArray *)alternativeStrings
{
    return [[[NSCorrectionCheckingResult alloc] initWithRange:range replacementString:replacementString alternativeStrings:alternativeStrings] autorelease];
}

+ (NSTextCheckingResult *)replacementCheckingResultWithRange:(NSRange)range replacementString:(NSString *)replacementString
{
    return [[[NSReplacementCheckingResult alloc] initWithRange:range replacementString:replacementString] autorelease];
}

+ (NSTextCheckingResult *)dashCheckingResultWithRange:(NSRange)range replacementString:(NSString *)replacementString
{
    return [[[NSDashCheckingResult alloc] initWithRange:range replacementString:replacementString] autorelease];
}

+ (NSTextCheckingResult *)quoteCheckingResultWithRange:(NSRange)range replacementString:(NSString *)replacementString
{
    return [[[NSQuoteCheckingResult alloc] initWithRange:range replacementString:replacementString] autorelease];
}

+ (NSTextCheckingResult *)linkCheckingResultWithRange:(NSRange)range URL:(NSURL *)url
{
    return [[[NSLinkCheckingResult alloc] initWithRange:range URL:url] autorelease];
}

+ (NSTextCheckingResult *)addressCheckingResultWithRange:(NSRange)range components:(NSDictionary *)components
{
    return [[[NSAddressCheckingResult alloc] initWithRange:range components:components] autorelease];
}

+ (NSTextCheckingResult *)dateCheckingResultWithRange:(NSRange)range date:(NSDate *)date timeZone:(NSTimeZone *)timeZone duration:(NSTimeInterval)duration
{
    return [[[NSDateCheckingResult alloc] initWithRange:range date:date timeZone:timeZone duration:duration] autorelease];
}

+ (NSTextCheckingResult *)dateCheckingResultWithRange:(NSRange)range date:(NSDate *)date
{
    return [[[NSDateCheckingResult alloc] initWithRange:range date:date] autorelease];   
}

+ (NSTextCheckingResult *)grammarCheckingResultWithRange:(NSRange)range details:(NSArray *)details
{
    return [[[NSGrammarCheckingResult alloc] initWithRange:range details:details] autorelease];
}

+ (NSTextCheckingResult *)spellCheckingResultWithRange:(NSRange)range
{
    return [[[NSSpellCheckingResult alloc] initWithRange:range] autorelease];
}

+ (NSTextCheckingResult *)orthographyCheckingResultWithRange:(NSRange)range orthography:(NSOrthography *)orthography
{
    return [[[NSOrthographyCheckingResult alloc] initWithRange:range orthography:orthography] autorelease];
}

- (NSRange)rangeWithName:(NSString *)name
{
    if (self.resultType == NSTextCheckingTypeRegularExpression)
    {
        NSRegularExpression *expression = self.regularExpression;
        if (expression != nil)
        {
            NSUInteger index = [expression _captureGroupIndexWithName:name];
            if (index < self.numberOfRanges)
            {
                return [self rangeAtIndex:index];
            }
        }
    }
    return NSMakeRange(NSNotFound, 0);
}

- (id)copyWithZone:(NSZone *)zone
{
    return [self retain];
}

// The properties of the other kinds of result are declared on NSTextCheckingResult itself. A result that is not of
// their kind answers nil or zero, and has the one range that it covers.

- (NSOrthography *)orthography
{
    return nil;
}

- (NSArray *)grammarDetails
{
    return nil;
}

- (NSDate *)date
{
    return nil;
}

- (NSTimeZone *)timeZone
{
    return nil;
}

- (NSTimeInterval)duration
{
    return 0;
}

- (NSDictionary *)components
{
    return nil;
}

- (NSURL *)URL
{
    return nil;
}

- (NSString *)replacementString
{
    return nil;
}

- (NSArray *)alternativeStrings
{
    return nil;
}

- (NSRegularExpression *)regularExpression
{
    return nil;
}

- (NSString *)phoneNumber
{
    return nil;
}

- (NSDictionary *)addressComponents
{
    return nil;
}

- (NSUInteger)numberOfRanges
{
    return 1;
}

// QUIRK: the documentation only promises the range at index 0. A result without capture groups (a link
// result, for example) raises NSRangeException for any other index. Evidence: black-box observation on
// macOS 26.7.3 (tier 2). Test: tests/text-checking-result-optional-properties.m
- (NSRange)rangeAtIndex:(NSUInteger)idx
{
    if (idx != 0)
        [NSException raise:NSRangeException format:@"-[%@ rangeAtIndex:]: index %lu is beyond the only range", [self class], (unsigned long)idx];
    return [self range];
}


@end

