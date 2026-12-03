#import <Foundation/NSObject.h>
#import <Foundation/NSString.h>
#import <Foundation/NSArray.h>
#import <Foundation/NSError.h>

@class NSMutableDictionary;

NS_HEADER_AUDIT_BEGIN(nullability, sendability)

typedef NS_ENUM(NSInteger, NSGrammaticalGender) {
    NSGrammaticalGenderNotSet = 0,
    NSGrammaticalGenderFeminine,
    NSGrammaticalGenderMasculine,
    NSGrammaticalGenderNeuter,
};

typedef NS_ENUM(NSInteger, NSGrammaticalPartOfSpeech) {
    NSGrammaticalPartOfSpeechNotSet = 0,
    NSGrammaticalPartOfSpeechDeterminer,
    NSGrammaticalPartOfSpeechPronoun,
    NSGrammaticalPartOfSpeechLetter,
    NSGrammaticalPartOfSpeechAdverb,
    NSGrammaticalPartOfSpeechParticle,
    NSGrammaticalPartOfSpeechAdjective,
    NSGrammaticalPartOfSpeechAdposition,
    NSGrammaticalPartOfSpeechVerb,
    NSGrammaticalPartOfSpeechNoun,
    NSGrammaticalPartOfSpeechConjunction,
    NSGrammaticalPartOfSpeechNumeral,
    NSGrammaticalPartOfSpeechInterjection,
    NSGrammaticalPartOfSpeechPreposition,
    NSGrammaticalPartOfSpeechAbbreviation,
};

typedef NS_ENUM(NSInteger, NSGrammaticalNumber) {
    NSGrammaticalNumberNotSet = 0,
    NSGrammaticalNumberSingular,
    NSGrammaticalNumberZero,
    NSGrammaticalNumberPlural,
    NSGrammaticalNumberPluralTwo,
    NSGrammaticalNumberPluralFew,
    NSGrammaticalNumberPluralMany,
};

typedef NS_ENUM(NSInteger, NSGrammaticalCase) {
    NSGrammaticalCaseNotSet = 0,
    NSGrammaticalCaseNominative,
    NSGrammaticalCaseAccusative,
    NSGrammaticalCaseDative,
    NSGrammaticalCaseGenitive,
    NSGrammaticalCasePrepositional,
    NSGrammaticalCaseAblative,
    NSGrammaticalCaseAdessive,
    NSGrammaticalCaseAllative,
    NSGrammaticalCaseElative,
    NSGrammaticalCaseIllative,
    NSGrammaticalCaseEssive,
    NSGrammaticalCaseInessive,
    NSGrammaticalCaseLocative,
    NSGrammaticalCaseTranslative
};

typedef NS_ENUM(NSInteger, NSGrammaticalPronounType) {
    NSGrammaticalPronounTypeNotSet = 0,
    NSGrammaticalPronounTypePersonal,
    NSGrammaticalPronounTypeReflexive,
    NSGrammaticalPronounTypePossessive
};

typedef NS_ENUM(NSInteger, NSGrammaticalPerson) {
    NSGrammaticalPersonNotSet = 0,
    NSGrammaticalPersonFirst,
    NSGrammaticalPersonSecond,
    NSGrammaticalPersonThird
};

typedef NS_ENUM(NSInteger, NSGrammaticalDetermination) {
    NSGrammaticalDeterminationNotSet = 0,
    NSGrammaticalDeterminationIndependent,
    NSGrammaticalDeterminationDependent
};

typedef NS_ENUM(NSInteger, NSGrammaticalDefiniteness) {
    NSGrammaticalDefinitenessNotSet = 0,
    NSGrammaticalDefinitenessIndefinite,
    NSGrammaticalDefinitenessDefinite
};

NS_REFINED_FOR_SWIFT
@interface NSMorphology: NSObject <NSCopying, NSSecureCoding>
{
@private
    NSGrammaticalGender _grammaticalGender;
    NSGrammaticalPartOfSpeech _partOfSpeech;
    NSGrammaticalNumber _number;
    NSGrammaticalCase _grammaticalCase;
    NSGrammaticalDetermination _determination;
    NSGrammaticalPerson _grammaticalPerson;
    NSGrammaticalPronounType _pronounType;
    NSGrammaticalDefiniteness _definiteness;
    NSMutableDictionary * _Nullable _customPronouns;
}

@property (nonatomic) NSGrammaticalGender grammaticalGender;
@property (nonatomic) NSGrammaticalPartOfSpeech partOfSpeech;
@property (nonatomic) NSGrammaticalNumber number;
@property (nonatomic) NSGrammaticalCase grammaticalCase;
@property (nonatomic) NSGrammaticalDetermination determination;
@property (nonatomic) NSGrammaticalPerson grammaticalPerson;
@property (nonatomic) NSGrammaticalPronounType pronounType;
@property (nonatomic) NSGrammaticalDefiniteness definiteness;

@end

NS_REFINED_FOR_SWIFT
@interface NSMorphologyPronoun : NSObject <NSCopying, NSSecureCoding>
{
@private
    NSString *_pronoun;
    NSMorphology *_morphology;
    NSMorphology * _Nullable _dependentMorphology;
}

+ (instancetype)new NS_UNAVAILABLE;
- (instancetype)init NS_UNAVAILABLE;
- (instancetype)initWithPronoun:(NSString*)pronoun
                     morphology:(NSMorphology*)morphology
            dependentMorphology:(nullable NSMorphology*)dependentMorphology;

@property (readonly, copy) NSString* pronoun;
@property (readonly, copy) NSMorphology* morphology;
@property (readonly, copy, nullable) NSMorphology* dependentMorphology;

@end

@class NSMorphologyCustomPronoun;

@interface NSMorphology (NSCustomPronouns)

- (nullable NSMorphologyCustomPronoun *)customPronounForLanguage:(NSString *)language;
- (BOOL)setCustomPronoun:(nullable NSMorphologyCustomPronoun *)features forLanguage:(NSString *)language error:(NSError **)error;

@end

NS_REFINED_FOR_SWIFT
@interface NSMorphologyCustomPronoun: NSObject <NSCopying, NSSecureCoding>
{
@private
    NSString * _Nullable _subjectForm;
    NSString * _Nullable _objectForm;
    NSString * _Nullable _possessiveForm;
    NSString * _Nullable _possessiveAdjectiveForm;
    NSString * _Nullable _reflexiveForm;
}

+ (BOOL)isSupportedForLanguage:(NSString *)language;
+ (NSArray<NSString *> *)requiredKeysForLanguage:(NSString *)language;

@property(nullable, copy, nonatomic) NSString *subjectForm;
@property(nullable, copy, nonatomic) NSString *objectForm;
@property(nullable, copy, nonatomic) NSString *possessiveForm;
@property(nullable, copy, nonatomic) NSString *possessiveAdjectiveForm;
@property(nullable, copy, nonatomic) NSString *reflexiveForm;

@end

@interface NSMorphology (NSMorphologyUserSettings)

@property (readonly, getter=isUnspecified) BOOL unspecified;
@property (class, readonly) NSMorphology *userMorphology;

@end

NS_HEADER_AUDIT_END(nullability, sendability)
