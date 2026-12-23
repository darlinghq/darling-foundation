#import <Foundation/NSObject.h>

@class NSArray, NSString;

FOUNDATION_EXPORT NSString * const NSNegateBooleanTransformerName;
FOUNDATION_EXPORT NSString * const NSIsNilTransformerName;
FOUNDATION_EXPORT NSString * const NSIsNotNilTransformerName;
FOUNDATION_EXPORT NSString * const NSUnarchiveFromDataTransformerName;
FOUNDATION_EXPORT NSString * const NSKeyedUnarchiveFromDataTransformerName;
FOUNDATION_EXPORT NSString * const NSSecureUnarchiveFromDataTransformerName;

@interface NSValueTransformer : NSObject

+ (void)setValueTransformer:(NSValueTransformer *)transformer forName:(NSString *)name;
+ (NSValueTransformer *)valueTransformerForName:(NSString *)name;
+ (NSArray *)valueTransformerNames;
+ (Class)transformedValueClass;
+ (BOOL)allowsReverseTransformation;
- (id)transformedValue:(id)value;
- (id)reverseTransformedValue:(id)value;

@end

// Reads and writes keyed archives with secure coding. The top-level object has to be a kind of one of
// +allowedTopLevelClasses; override that method to allow other NSSecureCoding classes.
// Both directions raise an exception for a value they refuse. Decoding also applies the list to nested objects
// that are archived with a class name. Plain strings and numbers are read whatever the list says, also at the top.
@interface NSSecureUnarchiveFromDataTransformer : NSValueTransformer

+ (NSArray *)allowedTopLevelClasses;

@end
