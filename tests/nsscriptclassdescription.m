// Guest test: NSScriptClassDescription, public API only. Build without ARC. Cases that the public
// documentation does not define expect the implementation's own conservative choice.
#import <Foundation/Foundation.h>
#include <stdio.h>

@interface CDBase : NSObject
@end
@implementation CDBase
@end
@interface CDDerived : CDBase
@end
@implementation CDDerived
@end
@interface CDUndescribed : CDDerived
@end
@implementation CDUndescribed
@end
@interface CDPlain : CDBase
@end
@implementation CDPlain
@end
@interface CDElsewhere : CDBase
@end
@implementation CDElsewhere
@end
@interface CDBoth : CDBase
@end
@implementation CDBoth
@end

static int fails;
#define CHECK(c, what) do { if (!(c)) { fails++; printf("FAIL line %d: %s\n", __LINE__, [(what) UTF8String]); } } while (0)

static NSScriptClassDescription *describe(NSString *suite, NSString *name, id declaration)
{
    return [[[NSScriptClassDescription alloc] initWithSuiteName:suite className:name dictionary:declaration] autorelease];
}

// A declaration with every optional entry present and well typed, with one value replaced (nil removes it).
static NSDictionary *declarationWith(NSString *key, id value)
{
    NSDictionary *property = [NSDictionary dictionaryWithObjectsAndKeys:@"NSString", @"Type", @"pnam", @"AppleEventCode", nil];
    NSDictionary *properties = [NSDictionary dictionaryWithObject:property forKey:@"name"];
    NSMutableDictionary *declaration = [NSMutableDictionary dictionaryWithObjectsAndKeys:
        @"abcd", @"AppleEventCode", @"AbstractObject", @"Superclass", @"name", @"DefaultSubcontainerAttribute",
        properties, @"Attributes", properties, @"ToOneRelationships", properties, @"ToManyRelationships",
        [NSDictionary dictionaryWithObject:@"doIt:" forKey:@"doIt"], @"SupportedCommands", nil];
    if (value)
        [declaration setObject:value forKey:key];
    else
        [declaration removeObjectForKey:key];
    return declaration;
}

static void testAccessors(void)
{
    NSScriptClassDescription *d = describe(@"CDSuite", @"CDThing", declarationWith(@"AppleEventCode", @"abcd"));
    CHECK(d != nil, @"a well typed declaration is accepted");
    CHECK([[d suiteName] isEqual:@"CDSuite"], @"suiteName");
    CHECK([[d className] isEqual:@"CDThing"], @"className is the described class, not the receiver's");
    CHECK([[d implementationClassName] isEqual:@"CDThing"], @"implementationClassName");
    CHECK([d appleEventCode] == (FourCharCode)0x61626364, @"appleEventCode, first byte most significant");
    d = describe(@"CDSuite", @"CDRoman", declarationWith(@"AppleEventCode", @"abc\u00e9"));
    CHECK([d appleEventCode] == (FourCharCode)0x6162638e, @"a non-ASCII Mac OS Roman code");
    d = describe(@"CDSuite", @"CDMinimal", [NSDictionary dictionaryWithObject:@"abcd" forKey:@"AppleEventCode"]);
    CHECK([[d className] isEqual:@"CDMinimal"], @"only the code is required");
    NSDictionary *commands = [NSDictionary dictionaryWithObject:[NSNumber numberWithInt:1] forKey:@"x"];
    d = describe(@"CDSuite", @"CDCommands", declarationWith(@"SupportedCommands", commands));
    CHECK([[d className] isEqual:@"CDCommands"], @"init does not check supported command entries");
}

static void testRejections(void)
{
    NSScriptSuiteRegistry *registry = [NSScriptSuiteRegistry sharedScriptSuiteRegistry];
    NSArray *before = [registry suiteNames];
    NSDictionary *good = declarationWith(@"AppleEventCode", @"abcd");
    CHECK(describe(nil, @"CDBad", good) == nil, @"nil suite name");
    CHECK(describe(@"CDRejected", nil, good) == nil, @"nil class name");
    CHECK(describe(@"CDRejected", @"CDBad", nil) == nil, @"nil declaration");
    CHECK(describe((NSString *)[NSNumber numberWithInt:1], @"CDBad", good) == nil, @"suite name that is not a string");
    CHECK(describe(@"CDRejected", (NSString *)[NSNumber numberWithInt:1], good) == nil, @"class name that is not a string");
    CHECK(describe(@"CDRejected", @"CDBad", @"text") == nil, @"declaration that is not a dictionary");

    NSNumber *number = [NSNumber numberWithInt:1];
    NSDictionary *badEntry = [NSDictionary dictionaryWithObject:number forKey:@"x"];
    NSArray *cases = [NSArray arrayWithObjects:
        [NSArray arrayWithObject:@"AppleEventCode"],
        [NSArray arrayWithObjects:@"AppleEventCode", number, nil],
        [NSArray arrayWithObjects:@"AppleEventCode", @"abc", nil],
        [NSArray arrayWithObjects:@"AppleEventCode", @"abcde", nil],
        [NSArray arrayWithObjects:@"AppleEventCode", @"abc\u4e00", nil],
        [NSArray arrayWithObjects:@"Superclass", number, nil],
        [NSArray arrayWithObjects:@"DefaultSubcontainerAttribute", number, nil],
        [NSArray arrayWithObjects:@"Attributes", @"text", nil],
        [NSArray arrayWithObjects:@"ToOneRelationships", @"text", nil],
        [NSArray arrayWithObjects:@"ToManyRelationships", @"text", nil],
        [NSArray arrayWithObjects:@"SupportedCommands", @"text", nil],
        [NSArray arrayWithObjects:@"Attributes", badEntry, nil],
        [NSArray arrayWithObjects:@"ToOneRelationships", badEntry, nil],
        [NSArray arrayWithObjects:@"ToManyRelationships", badEntry, nil], nil];
    for (NSArray *c in cases) {
        id value = [c count] > 1 ? [c objectAtIndex:1] : nil;
        CHECK(describe(@"CDRejected", @"CDBad", declarationWith([c objectAtIndex:0], value)) == nil,
              ([NSString stringWithFormat:@"%@ = %@ is rejected", [c objectAtIndex:0], value]));
    }
    CHECK([registry classDescriptionsInSuite:@"CDRejected"] == nil, @"nothing rejected is registered");
    CHECK([[registry suiteNames] isEqual:before], @"no suite appears for a rejected declaration");
}

// A description whose "Superclass" is the given name, or none.
static NSScriptClassDescription *subclassOf(NSString *suite, NSString *name, NSString *superclassName)
{
    NSMutableDictionary *declaration = [NSMutableDictionary dictionaryWithObject:@"cdSu" forKey:@"AppleEventCode"];
    if (superclassName)
        [declaration setObject:superclassName forKey:@"Superclass"];
    return describe(suite, name, declaration);
}

static void testSuperclass(void)
{
    NSScriptClassDescription *derived = subclassOf(@"CDApp", @"CDDerived", @"CDBase");
    CHECK([derived superclassDescription] == nil, @"an unregistered superclass");
    NSScriptClassDescription *base = subclassOf(@"CDApp", @"CDBase", nil);
    CHECK([derived superclassDescription] == base, @"resolved at call time");

    // The same name in two suites.
    NSScriptClassDescription *x = subclassOf(@"CDX", @"CDThing", nil);
    NSScriptClassDescription *y = subclassOf(@"CDY", @"CDThing", nil);
    CHECK([subclassOf(@"CDX", @"CDNear", @"CDThing") superclassDescription] == x, @"own suite first");
    CHECK([subclassOf(@"CDZ", @"CDFar", @"CDThing") superclassDescription] == y, @"else the latest of any suite");
    CHECK([subclassOf(@"CDY", @"CDQualified", @"CDX.CDThing") superclassDescription] == x, @"Suite.Class");
    CHECK([subclassOf(@"CDX", @"CDMissing", @"CDNone.CDThing") superclassDescription] == nil,
          @"a qualified name is looked up in that suite only");
    CHECK([subclassOf(@"CDW", @"CDThing", @"CDThing") superclassDescription] == y,
          @"a class naming its own name gets another suite's class");

    CHECK([subclassOf(@"CDApp", @"CDSelf", @"CDSelf") superclassDescription] == nil, @"a class naming itself");
    NSScriptClassDescription *first = subclassOf(@"CDApp", @"CDCycleA", @"CDCycleB");
    NSScriptClassDescription *second = subclassOf(@"CDApp", @"CDCycleB", @"CDCycleA");
    CHECK([first superclassDescription] == nil && [second superclassDescription] == nil, @"a two class cycle");
    CHECK([subclassOf(@"CDApp", @"CDBelowCycle", @"CDCycleA") superclassDescription] == first,
          @"a class below a cycle keeps its superclass");
}

static void testOwnEntries(void)
{
    NSScriptClassDescription *base = describe(@"CDOwn", @"CDOwnBase", declarationWith(@"Superclass", nil));
    CHECK([[base defaultSubcontainerAttributeKey] isEqual:@"name"], @"defaultSubcontainerAttributeKey");
    CHECK([subclassOf(@"CDOwn", @"CDOwnSub", @"CDOwnBase") defaultSubcontainerAttributeKey] == nil,
          @"defaultSubcontainerAttributeKey is not inherited");
    CHECK([base matchesAppleEventCode:'abcd'], @"matches its own code");
    CHECK(![base matchesAppleEventCode:'abce'], @"does not match another code");
    CHECK(![base matchesAppleEventCode:0], @"code 0 matches nothing");
}

static void testClassDescriptionForClass(void)
{
    NSScriptClassDescription *base = subclassOf(@"CDLookup", @"CDBase", nil);
    NSScriptClassDescription *derived = subclassOf(@"CDLookup", @"CDDerived", @"CDBase");
    CHECK([NSScriptClassDescription classDescriptionForClass:[CDDerived class]] == derived, @"the class's own");
    CHECK([NSScriptClassDescription classDescriptionForClass:[CDUndescribed class]] == derived,
          @"the first scriptable superclass");
    CHECK([NSScriptClassDescription classDescriptionForClass:[NSValue class]] == nil, @"no scriptable class");

    [NSClassDescription registerClassDescription:[[[NSClassDescription alloc] init] autorelease] forClass:[CDPlain class]];
    CHECK([NSScriptClassDescription classDescriptionForClass:[CDPlain class]] == base,
          @"a description that is not a script class description is passed over");
    NSScriptClassDescription *elsewhere = subclassOf(@"CDLookup", @"CDNotAClassName", nil);
    [NSClassDescription registerClassDescription:elsewhere forClass:[CDElsewhere class]];
    CHECK([NSScriptClassDescription classDescriptionForClass:[CDElsewhere class]] == elsewhere,
          @"one registered with NSClassDescription only");

    NSScriptClassDescription *older = subclassOf(@"CDLookup", @"CDNeitherAClassName", nil);
    NSScriptClassDescription *known = subclassOf(@"CDLookup", @"CDBoth", nil);
    [NSClassDescription registerClassDescription:older forClass:[CDBoth class]];
    CHECK([NSScriptClassDescription classDescriptionForClass:[CDBoth class]] == known,
          @"the registry's description comes before one registered with NSClassDescription");

    NSScriptClassDescription *later = subclassOf(@"CDLater", @"CDDerived", nil);
    CHECK([NSScriptClassDescription classDescriptionForClass:[CDDerived class]] == later, @"the latest registered");
    [[NSScriptSuiteRegistry sharedScriptSuiteRegistry] registerClassDescription:derived];
    CHECK([NSScriptClassDescription classDescriptionForClass:[CDDerived class]] == later,
          @"registering the same object again changes nothing");
}

int main(void)
{
    @autoreleasepool {
        @try {
            testAccessors();
            testRejections();
            testSuperclass();
            testOwnEntries();
            testClassDescriptionForClass();
        } @catch (NSException *e) {
            CHECK(NO, [e description]);
        }
    }
    printf("%s fails=%d\n", fails ? "FAILED" : "PASSED", fails);
    return fails != 0;
}
