#import <Foundation/NSObject.h>

@class NSString;

FOUNDATION_EXPORT NSString * const NSOperationNotSupportedForKeyException;

// -coerceValue:forKey: is not declared: it is not implemented.
@interface NSObject (NSScriptKeyValueCoding)
- (id)valueAtIndex:(NSUInteger)index inPropertyWithKey:(NSString *)key;
- (id)valueWithName:(NSString *)name inPropertyWithKey:(NSString *)key;
- (id)valueWithUniqueID:(id)uniqueID inPropertyWithKey:(NSString *)key;
- (void)insertValue:(id)value atIndex:(NSUInteger)index inPropertyWithKey:(NSString *)key;
- (void)removeValueAtIndex:(NSUInteger)index fromPropertyWithKey:(NSString *)key;
- (void)replaceValueAtIndex:(NSUInteger)index inPropertyWithKey:(NSString *)key withValue:(id)value;
- (void)insertValue:(id)value inPropertyWithKey:(NSString *)key;
@end
