#import <Foundation/NSPersonNameComponents.h>
#import <Foundation/NSFormatter.h>
#import <Foundation/NSLegacyIvarLayout.h>

@class NSLocale, NSAttributedString;

NS_HEADER_AUDIT_BEGIN(nullability, sendability)

typedef NS_ENUM(NSInteger, NSPersonNameComponentsFormatterStyle) {
    NSPersonNameComponentsFormatterStyleDefault = 0,
    NSPersonNameComponentsFormatterStyleShort,
    NSPersonNameComponentsFormatterStyleMedium,
    NSPersonNameComponentsFormatterStyleLong,
    NSPersonNameComponentsFormatterStyleAbbreviated
};

typedef NS_OPTIONS (NSUInteger, NSPersonNameComponentsFormatterOptions) {
    // Format the components' phoneticRepresentation instead of the components themselves.
    NSPersonNameComponentsFormatterPhonetic = (1UL << 1)
};

NS_SWIFT_SENDABLE
@interface NSPersonNameComponentsFormatter : NSFormatter
{
@private
    NS_EXTRA_IVARS_BEGIN(NSPersonNameComponentsFormatter)
    NSPersonNameComponentsFormatterStyle _style;
    BOOL _phonetic;
    NSLocale * _Nullable _locale;
    NS_EXTRA_IVARS_END(NSPersonNameComponentsFormatter)
}

@property NSPersonNameComponentsFormatterStyle style;
@property (getter=isPhonetic) BOOL phonetic;
@property (null_resettable, copy) NSLocale *locale;

+ (NSString *)localizedStringFromPersonNameComponents:(NSPersonNameComponents *)components
                                                style:(NSPersonNameComponentsFormatterStyle)nameFormatStyle
                                              options:(NSPersonNameComponentsFormatterOptions)nameOptions;

- (NSString *)stringFromPersonNameComponents:(NSPersonNameComponents *)components;
- (NSAttributedString *)annotatedStringFromPersonNameComponents:(NSPersonNameComponents *)components;
- (nullable NSPersonNameComponents *)personNameComponentsFromString:(nonnull NSString *)string;
- (BOOL)getObjectValue:(out id _Nullable * _Nullable)obj forString:(NSString *)string errorDescription:(out NSString * _Nullable * _Nullable)error;

@end

// Attribute key of the annotated string; its value is one of the NSPersonNameComponent* constants.
FOUNDATION_EXPORT NSString * const NSPersonNameComponentKey;
FOUNDATION_EXPORT NSString * const NSPersonNameComponentGivenName;
FOUNDATION_EXPORT NSString * const NSPersonNameComponentFamilyName;
FOUNDATION_EXPORT NSString * const NSPersonNameComponentMiddleName;
FOUNDATION_EXPORT NSString * const NSPersonNameComponentPrefix;
FOUNDATION_EXPORT NSString * const NSPersonNameComponentSuffix;
FOUNDATION_EXPORT NSString * const NSPersonNameComponentNickname;
// The delimiter between components; for CJK languages there is none.
FOUNDATION_EXPORT NSString * const NSPersonNameComponentDelimiter;

NS_HEADER_AUDIT_END(nullability, sendability)
