// Guest test: NSScriptClassDescription, public API only. Build without ARC. Cases that the public
// documentation does not define expect the implementation's own conservative choice.
#import <Foundation/Foundation.h>
#include <stdio.h>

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

int main(void)
{
    @autoreleasepool {
        @try {
            testAccessors();
            testRejections();
        } @catch (NSException *e) {
            CHECK(NO, [e description]);
        }
    }
    printf("%s fails=%d\n", fails ? "FAILED" : "PASSED", fails);
    return fails != 0;
}
