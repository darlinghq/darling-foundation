#import <Foundation/NSObject.h>

@class NSMorphology;

NS_HEADER_AUDIT_BEGIN(nullability, sendability)

NS_REFINED_FOR_SWIFT
@interface NSInflectionRule: NSObject <NSCopying, NSSecureCoding>

- (id)init NS_UNAVAILABLE; // abstract: use +automaticRule or a subclass

@property (class, readonly) NSInflectionRule *automaticRule;

@end

NS_REFINED_FOR_SWIFT
@interface NSInflectionRuleExplicit: NSInflectionRule
{
@private
    NSMorphology *_morphology;
}

- (instancetype)initWithMorphology:(NSMorphology *)morphology NS_DESIGNATED_INITIALIZER;

@property (readonly, copy) NSMorphology *morphology;

@end

@interface NSInflectionRule (NSInflectionAvailability)

+ (BOOL)canInflectLanguage:(NSString *)language;
@property (class, readonly) BOOL canInflectPreferredLocalization;

@end

NS_HEADER_AUDIT_END(nullability, sendability)
