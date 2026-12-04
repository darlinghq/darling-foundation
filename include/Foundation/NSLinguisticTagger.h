#import <Foundation/NSObject.h>
#import <Foundation/NSString.h>

@class NSArray, NSOrthography;

FOUNDATION_EXPORT NSString *const NSLinguisticTagSchemeTokenType;
FOUNDATION_EXPORT NSString *const NSLinguisticTagSchemeLexicalClass;
FOUNDATION_EXPORT NSString *const NSLinguisticTagSchemeNameType;
FOUNDATION_EXPORT NSString *const NSLinguisticTagSchemeNameTypeOrLexicalClass;
FOUNDATION_EXPORT NSString *const NSLinguisticTagSchemeLemma;
FOUNDATION_EXPORT NSString *const NSLinguisticTagSchemeLanguage;
FOUNDATION_EXPORT NSString *const NSLinguisticTagSchemeScript;
FOUNDATION_EXPORT NSString *const NSLinguisticTagWord;
FOUNDATION_EXPORT NSString *const NSLinguisticTagPunctuation;
FOUNDATION_EXPORT NSString *const NSLinguisticTagWhitespace;
FOUNDATION_EXPORT NSString *const NSLinguisticTagOther;
FOUNDATION_EXPORT NSString *const NSLinguisticTagNoun;
FOUNDATION_EXPORT NSString *const NSLinguisticTagVerb;
FOUNDATION_EXPORT NSString *const NSLinguisticTagAdjective;
FOUNDATION_EXPORT NSString *const NSLinguisticTagAdverb;
FOUNDATION_EXPORT NSString *const NSLinguisticTagPronoun;
FOUNDATION_EXPORT NSString *const NSLinguisticTagDeterminer;
FOUNDATION_EXPORT NSString *const NSLinguisticTagParticle;
FOUNDATION_EXPORT NSString *const NSLinguisticTagPreposition;
FOUNDATION_EXPORT NSString *const NSLinguisticTagNumber;
FOUNDATION_EXPORT NSString *const NSLinguisticTagConjunction;
FOUNDATION_EXPORT NSString *const NSLinguisticTagInterjection;
FOUNDATION_EXPORT NSString *const NSLinguisticTagClassifier;
FOUNDATION_EXPORT NSString *const NSLinguisticTagIdiom;
FOUNDATION_EXPORT NSString *const NSLinguisticTagOtherWord;
FOUNDATION_EXPORT NSString *const NSLinguisticTagSentenceTerminator;
FOUNDATION_EXPORT NSString *const NSLinguisticTagOpenQuote;
FOUNDATION_EXPORT NSString *const NSLinguisticTagCloseQuote;
FOUNDATION_EXPORT NSString *const NSLinguisticTagOpenParenthesis;
FOUNDATION_EXPORT NSString *const NSLinguisticTagCloseParenthesis;
FOUNDATION_EXPORT NSString *const NSLinguisticTagWordJoiner;
FOUNDATION_EXPORT NSString *const NSLinguisticTagDash;
FOUNDATION_EXPORT NSString *const NSLinguisticTagOtherPunctuation;
FOUNDATION_EXPORT NSString *const NSLinguisticTagParagraphBreak;
FOUNDATION_EXPORT NSString *const NSLinguisticTagOtherWhitespace;
FOUNDATION_EXPORT NSString *const NSLinguisticTagPersonalName;
FOUNDATION_EXPORT NSString *const NSLinguisticTagPlaceName;
FOUNDATION_EXPORT NSString *const NSLinguisticTagOrganizationName;

typedef NS_OPTIONS(NSUInteger, NSLinguisticTaggerOptions) {
    NSLinguisticTaggerOmitWords       = 1 << 0,
    NSLinguisticTaggerOmitPunctuation = 1 << 1,
    NSLinguisticTaggerOmitWhitespace  = 1 << 2,
    NSLinguisticTaggerOmitOther       = 1 << 3,
    NSLinguisticTaggerJoinNames       = 1 << 4
};

typedef NS_ENUM(NSInteger, NSLinguisticTaggerUnit) {
    NSLinguisticTaggerUnitWord,
    NSLinguisticTaggerUnitSentence,
    NSLinguisticTaggerUnitParagraph,
    NSLinguisticTaggerUnitDocument
};

@interface NSLinguisticTagger : NSObject {
@private
    NSArray *_tagSchemes;
    NSUInteger _options;
    NSString *_string;
    NSOrthography *_orthography;
}

+ (NSArray *)availableTagSchemesForLanguage:(NSString *)language;
- (id)initWithTagSchemes:(NSArray *)tagSchemes options:(NSUInteger)opts;
- (NSArray *)tagSchemes;
- (void)setString:(NSString *)string;
- (NSString *)string;
- (void)setOrthography:(NSOrthography *)orthography range:(NSRange)range;
- (NSOrthography *)orthographyAtIndex:(NSUInteger)charIndex effectiveRange:(NSRangePointer)effectiveRange;
- (void)stringEditedInRange:(NSRange)newRange changeInLength:(NSInteger)delta;
#if NS_BLOCKS_AVAILABLE
#if __BLOCKS__
- (void)enumerateTagsInRange:(NSRange)range scheme:(NSString *)tagScheme options:(NSLinguisticTaggerOptions)opts usingBlock:(void (^)(NSString *tag, NSRange tokenRange, NSRange sentenceRange, BOOL *stop))block;
#endif /* __BLOCKS__ */
#endif
- (NSRange)sentenceRangeForRange:(NSRange)range;
- (NSString *)tagAtIndex:(NSUInteger)charIndex scheme:(NSString *)tagScheme tokenRange:(NSRangePointer)tokenRange sentenceRange:(NSRangePointer)sentenceRange;
- (NSArray *)tagsInRange:(NSRange)range scheme:(NSString *)tagScheme options:(NSLinguisticTaggerOptions)opts tokenRanges:(NSArray **)tokenRanges;
- (NSArray *)possibleTagsAtIndex:(NSUInteger)charIndex scheme:(NSString *)tagScheme tokenRange:(NSRangePointer)tokenRange sentenceRange:(NSRangePointer)sentenceRange scores:(NSArray **)scores;
- (NSString *)dominantLanguage;
+ (NSString *)dominantLanguageForString:(NSString *)string;
+ (NSArray *)availableTagSchemesForUnit:(NSLinguisticTaggerUnit)unit language:(NSString *)language;
- (NSRange)tokenRangeAtIndex:(NSUInteger)charIndex unit:(NSLinguisticTaggerUnit)unit;
#if __BLOCKS__
- (void)enumerateTagsInRange:(NSRange)range unit:(NSLinguisticTaggerUnit)unit scheme:(NSString *)scheme options:(NSLinguisticTaggerOptions)options usingBlock:(void (^)(NSString *tag, NSRange tokenRange, BOOL *stop))block;
#endif /* __BLOCKS__ */
- (NSString *)tagAtIndex:(NSUInteger)charIndex unit:(NSLinguisticTaggerUnit)unit scheme:(NSString *)scheme tokenRange:(NSRangePointer)tokenRange;
- (NSArray *)tagsInRange:(NSRange)range unit:(NSLinguisticTaggerUnit)unit scheme:(NSString *)scheme options:(NSLinguisticTaggerOptions)options tokenRanges:(NSArray **)tokenRanges;
+ (NSString *)tagForString:(NSString *)string atIndex:(NSUInteger)charIndex unit:(NSLinguisticTaggerUnit)unit scheme:(NSString *)scheme orthography:(NSOrthography *)orthography tokenRange:(NSRangePointer)tokenRange;
+ (NSArray *)tagsForString:(NSString *)string range:(NSRange)range unit:(NSLinguisticTaggerUnit)unit scheme:(NSString *)scheme options:(NSLinguisticTaggerOptions)options orthography:(NSOrthography *)orthography tokenRanges:(NSArray **)tokenRanges;
#if __BLOCKS__
+ (void)enumerateTagsForString:(NSString *)string range:(NSRange)range unit:(NSLinguisticTaggerUnit)unit scheme:(NSString *)scheme options:(NSLinguisticTaggerOptions)options orthography:(NSOrthography *)orthography usingBlock:(void (^)(NSString *tag, NSRange tokenRange, BOOL *stop))block;
#endif /* __BLOCKS__ */

@end

@interface NSString (NSLinguisticAnalysis)

- (NSArray *)linguisticTagsInRange:(NSRange)range scheme:(NSString *)tagScheme options:(NSLinguisticTaggerOptions)opts orthography:(NSOrthography *)orthography tokenRanges:(NSArray **)tokenRanges;
#if NS_BLOCKS_AVAILABLE
#if __BLOCKS__
- (void)enumerateLinguisticTagsInRange:(NSRange)range scheme:(NSString *)tagScheme options:(NSLinguisticTaggerOptions)opts orthography:(NSOrthography *)orthography usingBlock:(void (^)(NSString *tag, NSRange tokenRange, NSRange sentenceRange, BOOL *stop))block;
#endif /* __BLOCKS__ */
#endif

@end
