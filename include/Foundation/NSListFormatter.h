#import <Foundation/NSFormatter.h>
#import <Foundation/NSObject.h>
#import <Foundation/NSArray.h>

@class NSLocale;

NS_HEADER_AUDIT_BEGIN(nullability, sendability)

@interface NSListFormatter : NSFormatter
{
@private
    NSLocale * _Nullable _locale;
    NSFormatter * _Nullable _itemFormatter;
}

@property (null_resettable, copy) NSLocale *locale;
@property (nullable, copy) NSFormatter *itemFormatter;

+ (NSString *)localizedStringByJoiningStrings:(NSArray<NSString *> *)strings;

// Returns nil if `items` is nil or if the list formatter cannot generate a string for every item.
- (nullable NSString *)stringFromItems:(NSArray *)items;
- (nullable NSString *)stringForObjectValue:(nullable id)obj;

@end

NS_HEADER_AUDIT_END(nullability, sendability)
