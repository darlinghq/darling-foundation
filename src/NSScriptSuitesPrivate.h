// Declarations shared by the script suite classes; not installed.
#import <Foundation/NSScriptClassDescription.h>
#import <Foundation/NSScriptSuiteRegistry.h>

// The four Mac OS Roman bytes of a string as a code, first byte most significant; 0 means no code.
__attribute__((visibility("hidden")))
FourCharCode _NSScriptFourCharCode(id string);

@interface NSScriptClassDescription (NSScriptSuitesPrivate)
// The receiver followed by its superclass descriptions, ending before the first repeat.
- (NSArray *)_superclassChain;
@end

@interface NSScriptSuiteRegistry (NSScriptSuitesPrivate)
// The latest registered description of a class name in any suite, other than the excluded one.
- (NSScriptClassDescription *)_latestClassDescriptionNamed:(NSString *)name excluding:(NSScriptClassDescription *)excluded;
// Resolves "Suite.Class" or an unqualified name as written in the referrer's declaration.
- (NSScriptClassDescription *)_classDescriptionNamed:(NSString *)name referrer:(NSScriptClassDescription *)referrer
                                           excluding:(NSScriptClassDescription *)excluded;
@end
