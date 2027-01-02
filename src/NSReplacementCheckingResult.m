//
//  NSReplacementCheckingResult.m
//  Foundation
//
//  Copyright (c) 2014 Apportable. All rights reserved.
//

#import "NSReplacementCheckingResult.h"
#import <Foundation/NSString.h>

#import "NSTextCheckingResultCoding.h"
#import <Foundation/NSCoder.h>
#import <Foundation/NSArray.h>
#import <Foundation/NSSet.h>

@implementation NSReplacementCheckingResult

+ (BOOL)supportsSecureCoding
{
    return YES;
}

- (id)initWithRange:(NSRange)range replacementString:(NSString *)replacementString
{
    self = [super init];
    if (self)
    {
        _range = range;
        _replacementString = [replacementString copy];
    }
    return self;
}

- (void)dealloc
{
    [_replacementString release];
    [super dealloc];
}

- (NSString *)replacementString
{
    return _replacementString;
}

- (NSRange)range
{
    return _range;
}

- (id)resultByAdjustingRangesWithOffset:(NSInteger)offset
{
    return [[[[self class] alloc] initWithRange:NSTextCheckingResultAdjustRange(self, _cmd, _range, offset) replacementString:_replacementString] autorelease];
}

- (NSTextCheckingType)resultType
{
    return NSTextCheckingTypeReplacement;
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    NSTextCheckingResultEncodeRange(coder, _range);
    [coder encodeObject:_replacementString forKey:@"NSReplacementString"];
}

- (id)initWithCoder:(NSCoder *)coder
{
    NSRange range;
    id stored = [coder decodeObjectOfClasses:NSTextCheckingResultLenientClasses([NSString class]) forKey:@"NSReplacementString"];
    NSString *replacement = [stored isKindOfClass:[NSString class]] ? stored : nil;
    if (!NSTextCheckingResultDecodeRange(coder, &range) || stored == nil)
    {
        [self release];
        return nil;
    }
    return [self initWithRange:range replacementString:replacement];
}

@end

@implementation NSCorrectionCheckingResult

// A class with its own -initWithCoder: has to say this itself.
+ (BOOL)supportsSecureCoding
{
    return YES;
}

- (id)initWithRange:(NSRange)range replacementString:(NSString *)replacementString alternativeStrings:(NSArray *)alternatives
{
    self = [super initWithRange:range replacementString:replacementString];
    if (self != nil && alternatives != nil)
        _alternativeStrings = [[NSArray alloc] initWithArray:alternatives copyItems:YES];
    return self;
}

- (void)dealloc
{
    [_alternativeStrings release];
    [super dealloc];
}

- (NSArray *)alternativeStrings
{
    return _alternativeStrings;
}

- (id)resultByAdjustingRangesWithOffset:(NSInteger)offset
{
    NSRange range = NSTextCheckingResultAdjustRange(self, _cmd, _range, offset);
    return [[[[self class] alloc] initWithRange:range replacementString:_replacementString
                            alternativeStrings:_alternativeStrings] autorelease];
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    [super encodeWithCoder:coder];
    if (_alternativeStrings != nil)
        [coder encodeObject:_alternativeStrings forKey:@"NSAlternativeStrings"];
}

- (id)initWithCoder:(NSCoder *)coder
{
    self = [super initWithCoder:coder];
    if (self != nil && [coder containsValueForKey:@"NSAlternativeStrings"])
    {
        NSSet *classes = [NSSet setWithObjects:[NSArray class], [NSString class], nil];
        NSArray *alternatives = [coder decodeObjectOfClasses:classes forKey:@"NSAlternativeStrings"];
        if (![alternatives isKindOfClass:[NSArray class]])
        {
            [self release];
            return nil;
        }
        for (id alternative in alternatives)
        {
            if (![alternative isKindOfClass:[NSString class]])
            {
                [self release];
                return nil;
            }
        }
        _alternativeStrings = [[NSArray alloc] initWithArray:alternatives copyItems:YES];
    }
    return self;
}

- (NSTextCheckingType)resultType
{
    return NSTextCheckingTypeCorrection;
}

@end

@implementation NSDashCheckingResult

- (NSTextCheckingType)resultType
{
    return NSTextCheckingTypeDash;
}

@end

@implementation NSQuoteCheckingResult

- (NSTextCheckingType)resultType
{
    return NSTextCheckingTypeQuote;
}

@end
