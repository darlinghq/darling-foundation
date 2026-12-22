#import <Foundation/NSObject.h>

@class NSArray, NSString;

FOUNDATION_EXPORT NSString * const NSNegateBooleanTransformerName;
FOUNDATION_EXPORT NSString * const NSIsNilTransformerName;
FOUNDATION_EXPORT NSString * const NSIsNotNilTransformerName;
FOUNDATION_EXPORT NSString * const NSUnarchiveFromDataTransformerName;
FOUNDATION_EXPORT NSString * const NSKeyedUnarchiveFromDataTransformerName;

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
// GUESS: the list also applies to nested objects that are archived with a class name (an NSDate in an
// NSArray), as decoding does, although the documentation speaks of the top-level object only.
// -reverseTransformedValue: answers nil for an object whose archive could not be read back.
// NSSecureUnarchiveFromDataTransformerName is not defined, as its string is not public: a program
// that imports it still fails at load.
@interface NSSecureUnarchiveFromDataTransformer : NSValueTransformer

+ (NSArray *)allowedTopLevelClasses;

@end
