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

static NSDictionary *property(NSString *type, NSString *code)
{
    return [NSDictionary dictionaryWithObjectsAndKeys:type, @"Type", code, @"AppleEventCode", nil];
}

// A class description with the given property sections; a nil section is left out.
static NSScriptClassDescription *withProperties(NSString *suite, NSString *name, NSString *superclassName,
                                                NSDictionary *attributes, NSDictionary *toOne, NSDictionary *toMany)
{
    NSMutableDictionary *declaration = [NSMutableDictionary dictionaryWithObject:@"cdPr" forKey:@"AppleEventCode"];
    if (superclassName)
        [declaration setObject:superclassName forKey:@"Superclass"];
    if (attributes)
        [declaration setObject:attributes forKey:@"Attributes"];
    if (toOne)
        [declaration setObject:toOne forKey:@"ToOneRelationships"];
    if (toMany)
        [declaration setObject:toMany forKey:@"ToManyRelationships"];
    return describe(suite, name, declaration);
}

static void testTypedLookups(void)
{
    NSScriptClassDescription *part = withProperties(@"CDP", @"CDPart", nil, nil, nil, nil);
    NSScriptClassDescription *otherPart = withProperties(@"CDQ", @"CDPart", nil, nil, nil, nil);
    NSScriptClassDescription *base = withProperties(@"CDP", @"CDHolder", nil,
        [NSDictionary dictionaryWithObjectsAndKeys:property(@"NSNumber<Bool>", @"cdFl"), @"flag",
            property(@"NSString", @"cdSm"), @"zeta", property(@"NSString", @"cdSm"), @"alpha",
            property(@"NSString", @"cdOv"), @"hidden", nil],
        [NSDictionary dictionaryWithObjectsAndKeys:property(@"CDPart<Extra>", @"cdOn"), @"one",
            property(@"CDQ.CDPart", @"cdQu"), @"qualified", property(@"CDHolder", @"cdSm"), @"again",
            property(@"CDNothing", @"cdNo"), @"unknown", nil],
        [NSDictionary dictionaryWithObject:property(@"CDPart", @"cdMa") forKey:@"many"]);
    CHECK([[base typeForKey:@"flag"] isEqual:@"NSNumber<Bool>"], @"the declared type, unchanged");
    CHECK([[base typeForKey:@"many"] isEqual:@"CDPart"], @"the type of a to-many key");
    CHECK([base appleEventCodeForKey:@"one"] == 'cdOn' && [base appleEventCodeForKey:@"many"] == 'cdMa', @"codes");
    CHECK([[base keyWithAppleEventCode:'cdFl'] isEqual:@"flag"], @"the key of an attribute");
    CHECK([[base keyWithAppleEventCode:'cdMa'] isEqual:@"many"], @"the key of a to-many relationship");
    CHECK([[base keyWithAppleEventCode:'cdSm'] isEqual:@"alpha"], @"one code: attributes first, keys in order");
    CHECK([base typeForKey:@"none"] == nil && [base appleEventCodeForKey:@"none"] == 0, @"unknown key");
    CHECK([base keyWithAppleEventCode:'cdXX'] == nil, @"unknown code");
    CHECK([base classDescriptionForKey:@"one"] == part, @"own suite first, without what follows <");
    CHECK([base classDescriptionForKey:@"qualified"] == otherPart, @"Suite.Class");
    CHECK([base classDescriptionForKey:@"again"] == base, @"a key may have the class's own type");
    CHECK([base classDescriptionForKey:@"unknown"] == nil && [base classDescriptionForKey:@"none"] == nil,
          @"no class description");

    NSScriptClassDescription *twice = withProperties(@"CDP", @"CDTwice", nil,
        [NSDictionary dictionaryWithObject:property(@"NSString", @"cdAt") forKey:@"both"], nil,
        [NSDictionary dictionaryWithObject:property(@"CDPart", @"cdTm") forKey:@"both"]);
    CHECK([[twice typeForKey:@"both"] isEqual:@"NSString"] && [twice appleEventCodeForKey:@"both"] == 'cdAt',
          @"a key in two sections counts as the attribute");
    CHECK([twice keyWithAppleEventCode:'cdTm'] == nil, @"the other entry's code is not found");

    NSScriptClassDescription *sub = withProperties(@"CDQ", @"CDSubHolder", @"CDP.CDHolder",
        [NSDictionary dictionaryWithObject:property(@"NSDate", @"cdNw") forKey:@"hidden"], nil, nil);
    CHECK([[sub typeForKey:@"flag"] isEqual:@"NSNumber<Bool>"], @"an inherited key");
    CHECK([[sub keyWithAppleEventCode:'cdOn'] isEqual:@"one"], @"an inherited code");
    CHECK([[sub typeForKey:@"hidden"] isEqual:@"NSDate"] && [sub appleEventCodeForKey:@"hidden"] == 'cdNw',
          @"a subclass entry hides the inherited one");
    CHECK([sub keyWithAppleEventCode:'cdOv'] == nil, @"the hidden code is gone");
    CHECK([sub classDescriptionForKey:@"one"] == part, @"an inherited type is read in the declaring suite");
}

static void testParsing(void)
{
    NSMutableString *type = [NSMutableString stringWithString:@"NSString"];
    NSMutableDictionary *entry = [NSMutableDictionary dictionaryWithObjectsAndKeys:type, @"Type", @"cdKp", @"AppleEventCode", nil];
    NSMutableDictionary *attributes = [NSMutableDictionary dictionaryWithObjectsAndKeys:entry, @"kept",
        [NSDictionary dictionaryWithObject:@"cdB1" forKey:@"AppleEventCode"], @"noType",
        [NSDictionary dictionaryWithObject:@"NSString" forKey:@"Type"], @"noCode",
        property(@"NSString", @"cd"), @"shortCode",
        [NSDictionary dictionaryWithObjectsAndKeys:[NSNumber numberWithInt:1], @"Type", @"cdB2", @"AppleEventCode", nil], @"badType",
        property(@"NSString", @"cdB3"), [NSNumber numberWithInt:7], nil];
    NSScriptClassDescription *d = withProperties(@"CDP", @"CDParsed", nil, attributes, nil, nil);
    CHECK(d != nil, @"bad entries do not fail init");
    CHECK([d typeForKey:@"noType"] == nil && [d typeForKey:@"noCode"] == nil && [d typeForKey:@"shortCode"] == nil
          && [d typeForKey:@"badType"] == nil, @"incomplete entries are skipped");
    CHECK([d keyWithAppleEventCode:'cdB3'] == nil, @"a key that is not a string is skipped");

    [type setString:@"NSDate"];
    [entry setObject:@"cdCh" forKey:@"AppleEventCode"];
    [attributes setObject:property(@"NSString", @"cdAd") forKey:@"added"];
    CHECK([[d typeForKey:@"kept"] isEqual:@"NSString"] && [d appleEventCodeForKey:@"kept"] == 'cdKp',
          @"later changes of the entry have no effect");
    CHECK([d typeForKey:@"added"] == nil, @"nor do later entries");
}

static NSDictionary *flagged(NSString *flag, id value)
{
    NSMutableDictionary *entry = [NSMutableDictionary dictionaryWithDictionary:property(@"NSString", @"cdFg")];
    [entry setObject:value forKey:flag];
    return entry;
}

static void testPredicates(void)
{
    NSDictionary *plain = property(@"NSString", @"cdPl");
    NSScriptClassDescription *base = withProperties(@"CDR", @"CDKeys", nil,
        [NSDictionary dictionaryWithObjectsAndKeys:plain, @"open", flagged(@"ReadOnly", @"YES"), @"locked",
            flagged(@"ReadOnly", @"No"), @"writable", flagged(@"ReadOnly", [NSArray array]), @"badReadOnly",
            flagged(@"LocationRequiredToCreate", [NSArray array]), @"badLocation", nil],
        [NSDictionary dictionaryWithObject:plain forKey:@"one"],
        [NSDictionary dictionaryWithObjectsAndKeys:plain, @"many",
            flagged(@"LocationRequiredToCreate", [NSNumber numberWithBool:NO]), @"anywhere",
            flagged(@"ReadOnly", [NSNumber numberWithBool:YES]), @"fixed", nil]);

    CHECK([base hasPropertyForKey:@"open"] && [base hasPropertyForKey:@"one"] && [base hasPropertyForKey:@"many"],
          @"every listed key is a property");
    CHECK([base hasReadablePropertyForKey:@"locked"] && [base hasReadablePropertyForKey:@"many"], @"readable");
    CHECK([base hasWritablePropertyForKey:@"open"] && [base hasWritablePropertyForKey:@"writable"]
          && [base hasWritablePropertyForKey:@"many"], @"writable");
    CHECK([base isReadOnlyKey:@"locked"] && [base isReadOnlyKey:@"fixed"], @"read only");
    CHECK(![base isReadOnlyKey:@"open"] && ![base isReadOnlyKey:@"writable"], @"not read only");
    CHECK(![base hasWritablePropertyForKey:@"locked"] && ![base hasWritablePropertyForKey:@"fixed"], @"not writable");
    CHECK(![base hasPropertyForKey:@"none"] && ![base hasReadablePropertyForKey:@"none"]
          && ![base hasWritablePropertyForKey:@"none"] && ![base isReadOnlyKey:@"none"], @"unknown key");
    CHECK(![base hasPropertyForKey:@"badReadOnly"] && ![base hasPropertyForKey:@"badLocation"],
          @"an entry with a flag that has no truth value is skipped");
    CHECK([base hasOrderedToManyRelationshipForKey:@"many"], @"ordered to-many");
    CHECK(![base hasOrderedToManyRelationshipForKey:@"one"] && ![base hasOrderedToManyRelationshipForKey:@"open"]
          && ![base hasOrderedToManyRelationshipForKey:@"none"], @"only to-many keys are ordered to-many");
    CHECK([base isLocationRequiredToCreateForKey:@"many"], @"a location is required unless said otherwise");
    CHECK(![base isLocationRequiredToCreateForKey:@"anywhere"], @"not when the entry says no");
    CHECK(![base isLocationRequiredToCreateForKey:@"open"] && ![base isLocationRequiredToCreateForKey:@"none"],
          @"not for other keys");

    // "open" is redeclared, "one" becomes a to-many relationship.
    NSScriptClassDescription *sub = withProperties(@"CDR", @"CDSubKeys", @"CDKeys",
        [NSDictionary dictionaryWithObjectsAndKeys:flagged(@"ReadOnly", @"YES"), @"open", plain, @"extra", nil], nil,
        [NSDictionary dictionaryWithObject:plain forKey:@"one"]);
    CHECK([sub hasPropertyForKey:@"locked"] && [sub isReadOnlyKey:@"locked"]
          && [sub hasOrderedToManyRelationshipForKey:@"many"] && [sub isLocationRequiredToCreateForKey:@"many"],
          @"inherited keys");
    CHECK([sub isReadOnlyKey:@"open"] && [sub hasOrderedToManyRelationshipForKey:@"one"], @"the nearer entry counts");
    NSArray *attributes = [sub attributeKeys];
    CHECK([attributes count] == 4 && [[attributes lastObject] isEqual:@"extra"],
          @"attribute keys once each, inherited ones first");
    CHECK(([[NSSet setWithArray:attributes] isEqual:[NSSet setWithObjects:@"open", @"locked", @"writable", @"extra", nil]]),
          @"attribute keys");
    CHECK([[sub toOneRelationshipKeys] isEqual:[NSArray array]], @"a moved key leaves its old list; empty, not nil");
    CHECK(([[NSSet setWithArray:[sub toManyRelationshipKeys]]
              isEqual:[NSSet setWithObjects:@"many", @"anywhere", @"fixed", @"one", nil]]), @"to-many keys");
    CHECK([[base toOneRelationshipKeys] isEqual:[NSArray arrayWithObject:@"one"]], @"to-one keys");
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
            testTypedLookups();
            testParsing();
            testPredicates();
        } @catch (NSException *e) {
            CHECK(NO, [e description]);
        }
    }
    printf("%s fails=%d\n", fails ? "FAILED" : "PASSED", fails);
    return fails != 0;
}
