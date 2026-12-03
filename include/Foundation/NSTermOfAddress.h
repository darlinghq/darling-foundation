#import <Foundation/NSString.h>
#import <Foundation/NSMorphology.h>
#import <Foundation/NSArray.h>
#import <Foundation/NSCoder.h>

NS_HEADER_AUDIT_BEGIN(nullability, sendability)

NS_REFINED_FOR_SWIFT
@interface NSTermOfAddress : NSObject <NSCopying, NSSecureCoding>
{
@private
    NSInteger _kind;
    NSString * _Nullable _languageIdentifier;
    NSArray * _Nullable _pronouns;
}

+ (instancetype)neutral;
+ (instancetype)feminine;
+ (instancetype)masculine;
+ (instancetype)currentUser;
+ (instancetype)localizedForLanguageIdentifier:(NSString*)language
                                  withPronouns:(NSArray<NSMorphologyPronoun*>*)pronouns;

+ (instancetype)new NS_UNAVAILABLE;
- (instancetype)init NS_UNAVAILABLE;

@property(nullable, readonly, copy) NSString* languageIdentifier;
@property(nullable, readonly, copy) NSArray<NSMorphologyPronoun*>* pronouns;

@end

NS_HEADER_AUDIT_END(nullability, sendability)
