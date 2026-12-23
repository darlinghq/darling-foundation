// Copyright (C) 2026 Darling Team
//
// Guest test: the scripting methods of NSObject. Build without ARC. Cases that the public documentation does not
// define expect the implementation's own conservative choice.
#import <Foundation/Foundation.h>
#include <stdio.h>

static int failures;

static void report(const char *name, BOOL ok)
{
    printf("%s: %s\n", ok ? "PASS" : "FAIL", name);
    if (!ok)
        failures++;
}

// Makes the shapes' setter of sides do nothing.
static BOOL ignoresSides;

@interface OSShape : NSObject
{
@public
    NSString *name;
    NSNumber *sides;
    NSDecimalNumber *price;
}
@end
@implementation OSShape
- (NSDecimalNumber *)price { return price; }
- (void)setPrice:(NSDecimalNumber *)value { [price autorelease]; price = [value retain]; }
- (NSString *)serial { return @"s1"; }
- (NSString *)name { return name; }
- (void)setName:(NSString *)value { [name autorelease]; name = [value copy]; }
- (NSNumber *)sides { return sides; }
- (void)setSides:(NSNumber *)value
{
    if (!ignoresSides) {
        [sides autorelease];
        sides = [value retain];
    }
}
- (void)dealloc { [name release]; [sides release]; [price release]; [super dealloc]; }
- (id)copyWithZone:(NSZone *)zone
{
    OSShape *copy = [[[self class] allocWithZone:zone] init];
    [copy setName:name];
    [copy setSides:sides];
    return copy;
}
@end

// A subclass without a description of its own.
@interface OSSquare : OSShape
@end
@implementation OSSquare
@end

// Overrides the setter of the record and keeps what it was given.
@interface OSRecorder : OSShape
{
@public
    NSDictionary *received;
}
@end
@implementation OSRecorder
- (void)setScriptingProperties:(NSDictionary *)properties { [received autorelease]; received = [properties retain]; }
- (void)dealloc { [received release]; [super dealloc]; }
@end

// A subclass with a description that adds a property.
@interface OSCircle : OSShape
{
@public
    NSNumber *radius;
}
@end
@implementation OSCircle
- (NSNumber *)radius { return radius; }
- (void)setRadius:(NSNumber *)value { [radius autorelease]; radius = [value retain]; }
- (void)dealloc { [radius release]; [super dealloc]; }
@end

// Coerces its names itself.
@interface OSLoud : OSShape
@end
@implementation OSLoud
- (id)coerceValueForName:(id)value { return [[value description] uppercaseString]; }
@end

// Its own coercion answers an object of another class than the declared one.
@interface OSWrong : OSShape
@end
@implementation OSWrong
- (id)coerceValueForPrice:(id)value { return @"not a number"; }
@end

static NSDictionary *property(NSString *type, NSString *code, NSString *readOnly)
{
    return [NSDictionary dictionaryWithObjectsAndKeys:type, @"Type", code, @"AppleEventCode", readOnly, @"ReadOnly",
        nil];
}

static void declareClasses(void)
{
    NSDictionary *attributes = [NSDictionary dictionaryWithObjectsAndKeys:property(@"NSString", @"pnam", nil),
        @"name", property(@"NSNumber", @"sdes", nil), @"sides", property(@"NSDecimalNumber", @"spri", nil), @"price",
        property(@"NSString", @"sser", @"Yes"), @"serial", nil];
    [[[NSScriptClassDescription alloc] initWithSuiteName:@"OSSuite" className:@"OSShape" dictionary:
        [NSDictionary dictionaryWithObjectsAndKeys:@"ossh", @"AppleEventCode", attributes, @"Attributes", nil]]
        autorelease];
    [[[NSScriptClassDescription alloc] initWithSuiteName:@"OSSuite" className:@"OSCircle" dictionary:
        [NSDictionary dictionaryWithObjectsAndKeys:@"osci", @"AppleEventCode", @"OSShape", @"Superclass",
            [NSDictionary dictionaryWithObject:property(@"NSNumber", @"srad", nil) forKey:@"radius"], @"Attributes",
            nil]] autorelease];
}

static OSShape *shape(NSString *name)
{
    OSShape *result = [[[OSShape alloc] init] autorelease];
    [result setName:name];
    return result;
}

static void testCoercion(void)
{
    OSShape *a = shape(@"a");
    report("class code", [a classCode] == 'ossh');
    report("the class code of a subclass", [[[[OSSquare alloc] init] autorelease] classCode] == 'ossh');
    report("no class code", [[[[NSObject alloc] init] autorelease] classCode] == 0);
    NSNumber *five = [NSNumber numberWithInt:5];
    report("a number for a text property stays a number", [a coerceValue:five forKey:@"name"] == five);
    report("a value of the declared class", [a coerceValue:@"b" forKey:@"name"] != nil
        && [[a coerceValue:@"b" forKey:@"name"] isEqual:@"b"]);
    NSData *data = [NSData data];
    report("no conversion", [a coerceValue:data forKey:@"name"] == data);
    report("a key without a type", [a coerceValue:data forKey:@"other"] == data);
    OSLoud *loud = [[[OSLoud alloc] init] autorelease];
    report("coerceValueFor<Key>:", [[loud coerceValue:@"q" forKey:@"name"] isEqual:@"Q"]);
}

// Whether setting the properties raises and leaves the name alone.
static BOOL refused(OSShape *target, NSString *key)
{
    BOOL raised = NO;
    @try {
        [target setScriptingProperties:[NSDictionary dictionaryWithObjectsAndKeys:@"z", @"name", @"x", key, nil]];
    } @catch (NSException *exception) {
        raised = [[exception name] isEqualToString:NSInvalidArgumentException];
    }
    return raised && [[target name] isEqual:@"a"];
}

static void testProperties(void)
{
    OSShape *a = shape(@"a");
    report("scripting properties", [[a scriptingProperties] isEqual:[NSDictionary dictionaryWithObjectsAndKeys:@"a",
        @"name", [NSNull null], @"sides", [NSNull null], @"price", @"s1", @"serial", nil]]);
    report("no description, no properties", [[[[[NSObject alloc] init] autorelease] scriptingProperties] count] == 0);
    report("an unknown key sets nothing", refused(a, @"nope"));
    report("a read-only key sets nothing", refused(a, @"serial"));
    [a setScriptingProperties:[NSDictionary dictionaryWithObject:@"4" forKey:@"sides"]];
    report("the setter coerces nothing", [(id)[a sides] isKindOfClass:[NSString class]]);
    [a setScriptingProperties:[NSDictionary dictionaryWithObject:[NSNull null] forKey:@"sides"]];
    report("NSNull sets nil", [a sides] == nil);

    OSCircle *circle = [[[OSCircle alloc] init] autorelease];
    [circle setScriptingProperties:[NSDictionary dictionaryWithObjectsAndKeys:@"c", @"name",
        [NSNumber numberWithInt:2], @"radius", nil]];
    NSDictionary *all = [circle scriptingProperties];
    report("inherited properties", [[circle name] isEqual:@"c"] && [[all objectForKey:@"name"] isEqual:@"c"]
        && [[all objectForKey:@"radius"] intValue] == 2);
}

// Sets the properties of the first shape through a set command and answers its error number.
static NSInteger setProperties(OSShape *target, NSDictionary *properties)
{
    [[NSScriptExecutionContext sharedScriptExecutionContext] setTopLevelObject:
        [NSDictionary dictionaryWithObject:[NSArray arrayWithObject:target] forKey:@"shapes"]];
    NSIndexSpecifier *first = [[[NSIndexSpecifier alloc] initWithContainerClassDescription:nil
        containerSpecifier:nil key:@"shapes" index:0] autorelease];
    NSPropertySpecifier *all = [[[NSPropertySpecifier alloc] initWithContainerClassDescription:nil
        containerSpecifier:first key:@"scriptingProperties"] autorelease];
    NSDictionary *argument = [NSDictionary dictionaryWithObjectsAndKeys:@"NSObject", @"Type", @"data",
        @"AppleEventCode", @"Yes", @"Optional", nil];
    NSDictionary *declaration = [NSDictionary dictionaryWithObjectsAndKeys:@"NSSetCommand", @"CommandClass",
        @"stcm", @"AppleEventCode", [NSDictionary dictionaryWithObject:argument forKey:@"Value"], @"Arguments", nil];
    NSScriptCommand *command = [[[[NSScriptCommandDescription alloc] initWithSuiteName:@"OSSuite"
        commandName:@"set" dictionary:declaration] autorelease] createCommandInstance];
    [command setArguments:[NSDictionary dictionaryWithObject:properties forKey:@"Value"]];
    [command setReceiversSpecifier:all];
    [command executeCommand];
    return [command scriptErrorNumber];
}

static NSDictionary *record(NSString *key, id value)
{
    return [NSDictionary dictionaryWithObject:value forKey:key];
}

static void testSetCommand(void)
{
    OSShape *a = shape(@"a");
    report("set properties of", setProperties(a, record(@"name", @"b")) == 0 && [[a name] isEqual:@"b"]);
    report("a record that changes nothing", setProperties(a, record(@"name", @"b")) == 0);
    NSNumber *five = [NSNumber numberWithInt:5];
    report("a number reaches the setter", setProperties(a, record(@"name", five)) == 0 && [[a name] isEqual:five]);
    NSData *data = [NSData data];
    report("a value nothing converts reaches the setter",
        setProperties(a, record(@"name", data)) == 0 && [[a name] isEqual:data]);
    OSShape *wrong = [[[OSWrong alloc] init] autorelease];
    report("a coerced value of another class", setProperties(wrong, [NSDictionary dictionaryWithObjectsAndKeys:@"w",
        @"name", @"5", @"price", nil]) == 0 && [[wrong name] isEqual:@"w"]);
    ignoresSides = YES;
    report("an ignored entry among changed ones", setProperties(a, [NSDictionary dictionaryWithObjectsAndKeys:@"new",
        @"name", [NSNumber numberWithInt:5], @"sides", nil]) != 0 && [a sides] == nil);
    ignoresSides = NO;
}

static void testValueForSpecifier(void)
{
    NSArray *list = [NSArray arrayWithObjects:shape(@"a"), shape(@"b"), nil];
    NSDictionary *box = [NSDictionary dictionaryWithObject:list forKey:@"shapes"];
    NSIndexSpecifier *second = [[[NSIndexSpecifier alloc] initWithContainerClassDescription:nil
        containerSpecifier:nil key:@"shapes" index:1] autorelease];
    report("the value for a specifier", [box scriptingValueForSpecifier:second] == [list objectAtIndex:1]);
    [second setIndex:5];
    report("a failure is the specifier's", [box scriptingValueForSpecifier:second] == nil
        && [second evaluationErrorNumber] != NSNoSpecifierError);
}

static void testCopyAndNew(void)
{
    OSShape *a = shape(@"a"), *b = shape(@"b");
    id box = [[[NSObject alloc] init] autorelease];
    NSDictionary *properties = record(@"sides", [NSNumber numberWithInt:2]);
    OSShape *copy = [box copyScriptingValue:a forKey:@"shapes" withProperties:properties];
    report("a copy with properties", copy != nil && copy != a && [[copy name] isEqual:@"a"]
        && [[copy sides] intValue] == 2 && [a sides] == nil);
    [copy release];
    NSArray *copies = [box copyScriptingValue:[NSArray arrayWithObjects:a, b, nil] forKey:@"shapes"
        withProperties:[NSDictionary dictionary]];
    report("copies of a list", [copies count] == 2 && [copies objectAtIndex:1] != b
        && [[[copies objectAtIndex:1] name] isEqual:@"b"]);
    [copies release];
    report("an object that cannot be copied", [box copyScriptingValue:box forKey:@"shapes"
        withProperties:[NSDictionary dictionary]] == nil);
    report("an object that is its own copy", [box copyScriptingValue:@"x" forKey:@"names"
        withProperties:properties] == nil);

    OSShape *made = [box newScriptingObjectOfClass:[OSShape class] forValueForKey:@"shapes" withContentsValue:nil
        properties:properties];
    report("a new object with properties", [made class] == [OSShape class] && [[made sides] intValue] == 2);
    [made release];
    id text = [box newScriptingObjectOfClass:[NSString class] forValueForKey:@"names"
        withContentsValue:[NSNumber numberWithInt:5] properties:[NSDictionary dictionary]];
    report("a new object from contents", [text isEqual:[NSNumber numberWithInt:5]]);
    [text release];
    NSData *data = [NSData data];
    id same = [box newScriptingObjectOfClass:[NSString class] forValueForKey:@"names" withContentsValue:data
        properties:[NSDictionary dictionary]];
    report("contents that cannot be converted", same == data);
    [same release];
    report("contents that are the object take no properties", [box newScriptingObjectOfClass:[OSShape class]
        forValueForKey:@"shapes" withContentsValue:a properties:record(@"name", @"z")] == nil
        && [[a name] isEqual:@"a"]);

    OSRecorder *given = [box newScriptingObjectOfClass:[OSRecorder class] forValueForKey:@"shapes"
        withContentsValue:nil properties:record(@"name", [NSNumber numberWithInt:5])];
    report("an override is given coerced values",
        [[given->received objectForKey:@"name"] isEqual:[NSNumber numberWithInt:5]]);
    [given release];
    BOOL raised = NO;
    @try {
        [box copyScriptingValue:a forKey:@"shapes" withProperties:record(@"sides", [NSData data])];
    } @catch (NSException *exception) {
        raised = [[exception name] isEqualToString:NSInvalidArgumentException];
    }
    report("a value of another class is no error", !raised);
}

int main(void)
{
    @autoreleasepool {
        @try {
            declareClasses();
            testCoercion();
            testProperties();
            testSetCommand();
            testValueForSpecifier();
            testCopyAndNew();
        } @catch (id exception) {
            failures++;
            printf("FAIL raised: %s\n", [[exception description] UTF8String]);
        }
    }
    printf("%s failures=%d\n", failures ? "FAILED" : "PASSED", failures);
    return failures != 0;
}
