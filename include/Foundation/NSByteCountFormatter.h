#import <Foundation/NSFormatter.h>
#import <Foundation/NSMeasurement.h>

typedef NS_OPTIONS(NSUInteger, NSByteCountFormatterUnits) {
    NSByteCountFormatterUseDefault      = 0,
    NSByteCountFormatterUseBytes        = 1UL << 0,
    NSByteCountFormatterUseKB           = 1UL << 1,
    NSByteCountFormatterUseMB           = 1UL << 2,
    NSByteCountFormatterUseGB           = 1UL << 3,
    NSByteCountFormatterUseTB           = 1UL << 4,
    NSByteCountFormatterUsePB           = 1UL << 5,
    NSByteCountFormatterUseEB           = 1UL << 6,
    NSByteCountFormatterUseZB           = 1UL << 7,
    NSByteCountFormatterUseYBOrHigher   = 0x0FFUL << 8,
    NSByteCountFormatterUseAll          = 0x0FFFFUL

};

typedef NS_ENUM(NSInteger, NSByteCountFormatterCountStyle) {
    NSByteCountFormatterCountStyleFile    = 0,
    NSByteCountFormatterCountStyleMemory  = 1,
    NSByteCountFormatterCountStyleDecimal = 2,
    NSByteCountFormatterCountStyleBinary  = 3
};

@interface NSByteCountFormatter : NSFormatter
{
    NSByteCountFormatterUnits _allowedUnits;
    char _countStyle;
    BOOL _allowsNonnumericFormatting;
    BOOL _includesUnit;
    BOOL _includesCount;
    BOOL _includesActualByteCount;
    BOOL _adaptive;
    BOOL _zeroPadsFractionDigits;
    NSFormattingContext _formattingContext;
}

@property NSByteCountFormatterUnits allowedUnits;
@property NSByteCountFormatterCountStyle countStyle;
@property BOOL allowsNonnumericFormatting;
@property BOOL includesUnit;
@property BOOL includesCount;
@property BOOL includesActualByteCount;
@property (getter=isAdaptive) BOOL adaptive;
@property BOOL zeroPadsFractionDigits;
@property NSFormattingContext formattingContext;

+ (NSString *)stringFromByteCount:(long long)byteCount countStyle:(NSByteCountFormatterCountStyle)style;
- (NSString *)stringFromByteCount:(long long)byteCount;

+ (NSString *)stringFromMeasurement:(NSMeasurement<NSUnitInformationStorage *> *)measurement countStyle:(NSByteCountFormatterCountStyle)countStyle API_AVAILABLE(macos(10.15), ios(13.0), watchos(6.0), tvos(13.0));
- (NSString *)stringFromMeasurement:(NSMeasurement<NSUnitInformationStorage *> *)measurement API_AVAILABLE(macos(10.15), ios(13.0), watchos(6.0), tvos(13.0));

@end
