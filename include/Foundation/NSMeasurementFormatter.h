#import <Foundation/NSFormatter.h>
#import <Foundation/NSMeasurement.h>
#import <Foundation/NSLegacyIvarLayout.h>

@class NSLocale, NSNumberFormatter;

NS_ASSUME_NONNULL_BEGIN

typedef NS_OPTIONS(NSUInteger, NSMeasurementFormatterUnitOptions) {
    NSMeasurementFormatterUnitOptionsProvidedUnit = (1UL << 0),
    NSMeasurementFormatterUnitOptionsNaturalScale = (1UL << 1),
    NSMeasurementFormatterUnitOptionsTemperatureWithoutUnit = (1UL << 2),
};

@interface NSMeasurementFormatter : NSFormatter <NSSecureCoding>
{
    NS_EXTRA_IVARS_BEGIN(NSMeasurementFormatter)
    NSMeasurementFormatterUnitOptions _unitOptions;
    NSFormattingUnitStyle _unitStyle;
    NSLocale *_locale;
    NSNumberFormatter *_numberFormatter;
    BOOL _usesDefaultNumberFormatter;
    NS_EXTRA_IVARS_END(NSMeasurementFormatter)
}

@property NSMeasurementFormatterUnitOptions unitOptions;
@property NSFormattingUnitStyle unitStyle;
@property (null_resettable, copy) NSLocale *locale;
@property (null_resettable, copy) NSNumberFormatter *numberFormatter;

- (NSString *)stringFromMeasurement:(NSMeasurement *)measurement;
- (NSString *)stringFromUnit:(NSUnit *)unit;

@end

NS_ASSUME_NONNULL_END
