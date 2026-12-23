// Declarations shared by the script suite classes; not installed.
#import <Foundation/NSScriptClassDescription.h>
#import <Foundation/NSScriptCommand.h>
#import <Foundation/NSScriptCommandDescription.h>
#import <Foundation/NSScriptObjectSpecifiers.h>
#import <Foundation/NSScriptSuiteRegistry.h>
#import <Foundation/NSScriptWhoseTests.h>
#import <Foundation/NSSet.h>

// The four Mac OS Roman bytes of a string as a code, first byte most significant; 0 means no code.
__attribute__((visibility("hidden")))
FourCharCode _NSScriptFourCharCode(id string);

// The selector the object implements for a scripting accessor pattern such as @"valueIn%@WithName:", or NULL.
__attribute__((visibility("hidden")))
SEL DarlingScriptingSelector(id object, NSString *format, NSString *key);

// Whether a value is of a declared type, or is a list of such values. A type that names no class takes anything.
__attribute__((visibility("hidden")))
BOOL _NSScriptValueConformsToType(id value, NSString *type);

// The objects of a value that may be nested arrays with NSNull for nothing, one by one.
__attribute__((visibility("hidden")))
NSArray *_NSScriptFlatList(id value);

// Whether two lists hold the very same objects in the same order.
__attribute__((visibility("hidden")))
BOOL sameObjects(NSArray *a, NSArray *b);

// Whether a coerced value may be set on a property declared with the type.
__attribute__((visibility("hidden")))
BOOL _NSScriptValueFitsProperty(id value, NSString *type);

// The properties of an object with their values coerced to the declared types, or nil with the failure recorded on
// the command, or raised without one.
__attribute__((visibility("hidden")))
NSDictionary *_NSScriptCoercedProperties(id object, NSDictionary *properties, NSScriptCommand *command);

@interface NSScriptClassDescription (NSScriptSuitesPrivate)
// The receiver followed by its superclass descriptions, ending before the first repeat.
- (NSArray *)_superclassChain;
// A further code that -matchesAppleEventCode: accepts.
- (void)_addSynonymCode:(FourCharCode)code;
// The only to-many key of the receiver whose elements are of the class to insert, or of its closest superclass
// that has one; nil if there is none, or more than one.
- (NSString *)_toManyKeyForClass:(NSScriptClassDescription *)inserted;
@end

@interface NSScriptCommandDescription (NSScriptSuitesPrivate)
// The class code of a declaration that names none, unless it is already known.
- (void)_setDefaultEventClassCode:(FourCharCode)code;
@end

@interface NSScriptSuiteRegistry (NSScriptSuitesPrivate)
// The latest registered description of a class name in any suite, other than the excluded one.
- (NSScriptClassDescription *)_latestClassDescriptionNamed:(NSString *)name excluding:(NSScriptClassDescription *)excluded;
// Resolves "Suite.Class" or an unqualified name as written in a declaration of the given suite.
- (NSScriptClassDescription *)_classDescriptionNamed:(NSString *)name inSuite:(NSString *)suiteName
                                           excluding:(NSScriptClassDescription *)excluded;
@end

// Whether the receiver is the target or refers to it, directly or through other specifiers and tests.
@interface NSScriptObjectSpecifier (NSScriptSuitesPrivate)
- (BOOL)_refersTo:(id)target seen:(NSMutableSet *)seen;
// The containers the receiver is evaluated in, one by one; nil if they cannot all be found.
- (NSArray *)_containers;
// The places among the elements under the receiver's key of what it names in a container; nil if it names
// nothing there.
- (NSIndexSet *)_placesInElements:(NSArray *)elements ofContainer:(id)container;
// What -objectsByEvaluatingWithContainers: gives without sending the container -scriptingValueForSpecifier:.
- (id)_objectsWithoutAskingContainer:(id)container;
@end

@interface NSScriptWhoseTest (NSScriptSuitesPrivate)
- (BOOL)_refersTo:(id)target seen:(NSMutableSet *)seen;
@end

@interface NSScriptCommand (NSScriptSuitesPrivate)
// The part of the specifier given to a standard command that names what it works on in the receivers.
- (NSScriptObjectSpecifier *)_keySpecifier;
- (void)_setKeySpecifier:(NSScriptObjectSpecifier *)specifier;
// Records a failure unless the command has one.
- (void)_fail:(NSInteger)number reason:(NSString *)reason;
// YES where receivers that give nothing, with this specifier error, are an answer rather than a failure.
- (BOOL)_acceptsMissingReceivers:(NSInteger)specifierError;
@end
