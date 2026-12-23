// Guest test: script command descriptions and the registry, public API only. Build without ARC. Cases that the
// public documentation does not define expect the implementation's own conservative choice.
#import <Foundation/Foundation.h>
#include <stdio.h>

static int fails;
#define CHECK(c, what) do { if (!(c)) { fails++; printf("FAIL line %d: %s\n", __LINE__, [(what) UTF8String]); } } while (0)

static NSDictionary *argument(NSString *type, NSString *code, NSString *optional)
{
    return [NSDictionary dictionaryWithObjectsAndKeys:type, @"Type", code, @"AppleEventCode", optional, @"Optional", nil];
}

// A complete declaration with one entry replaced, or removed if the value is nil.
static NSDictionary *declaration(NSString *key, id value)
{
    NSDictionary *arguments = [NSDictionary dictionaryWithObjectsAndKeys:argument(@"NSString", @"name", nil), @"name",
                                   argument(@"NSNumber", @"cnt ", @"Yes"), @"count", nil];
    NSMutableDictionary *result = [NSMutableDictionary dictionaryWithObjectsAndKeys:@"NSScriptCommand", @"CommandClass",
        @"doit", @"AppleEventCode", @"NSNumber", @"Type", @"long", @"ResultAppleEventCode", arguments, @"Arguments", nil];
    if (value != nil)
        [result setObject:value forKey:key];
    else if (key != nil)
        [result removeObjectForKey:key];
    return result;
}

static NSScriptCommandDescription *describe(NSString *suite, NSString *name, NSDictionary *dictionary)
{
    return [[[NSScriptCommandDescription alloc] initWithSuiteName:suite commandName:name dictionary:dictionary]
        autorelease];
}

static void testAccessors(void)
{
    NSScriptSuiteRegistry *registry = [NSScriptSuiteRegistry sharedScriptSuiteRegistry];
    NSScriptCommandDescription *command = describe(@"CDSuite", @"DoIt", declaration(@"AppleEventClassCode", @"cdcl"));
    CHECK([[command suiteName] isEqual:@"CDSuite"] && [[command commandName] isEqual:@"DoIt"], @"names");
    CHECK([[command commandClassName] isEqual:@"NSScriptCommand"], @"class name");
    CHECK([command appleEventClassCode] == 'cdcl' && [command appleEventCode] == 'doit', @"event codes");
    CHECK([[command returnType] isEqual:@"NSNumber"] && [command appleEventCodeForReturnType] == 'long', @"result");
    CHECK(([[command argumentNames] isEqual:[NSArray arrayWithObjects:@"count", @"name", nil]]), @"argument names");
    CHECK([[command typeForArgumentWithName:@"name"] isEqual:@"NSString"], @"argument type");
    CHECK([command appleEventCodeForArgumentWithName:@"count"] == 'cnt ', @"argument code");
    CHECK([command isOptionalArgumentWithName:@"count"] && ![command isOptionalArgumentWithName:@"name"], @"optional");
    CHECK([command typeForArgumentWithName:@"other"] == nil && ![command isOptionalArgumentWithName:@"other"]
          && [command appleEventCodeForArgumentWithName:@"other"] == 0, @"unknown argument");
    CHECK([[registry commandDescriptionsInSuite:@"CDSuite"] objectForKey:@"DoIt"] == command, @"registered by init");
    CHECK([[registry suiteNames] containsObject:@"CDSuite"], @"the suite is listed");
    CHECK([registry commandDescriptionWithAppleEventClass:'cdcl' andAppleEventCode:'doit'] == command, @"by codes");
    CHECK([registry commandDescriptionWithAppleEventClass:'cdcl' andAppleEventCode:'none'] == nil, @"unknown code");
    CHECK([registry commandDescriptionsInSuite:@"CDNone"] == nil, @"unknown suite");

    NSScriptCommandDescription *again = describe(@"CDSuite", @"DoIt", declaration(@"AppleEventClassCode", @"cdcl"));
    CHECK([[registry commandDescriptionsInSuite:@"CDSuite"] objectForKey:@"DoIt"] == again
          && [registry commandDescriptionWithAppleEventClass:'cdcl' andAppleEventCode:'doit'] == again, @"replaced");

    NSMutableDictionary *bare = [NSMutableDictionary dictionaryWithObjectsAndKeys:@"NSScriptCommand", @"CommandClass",
        @"bare", @"AppleEventCode", @"", @"Type", nil];
    NSScriptCommandDescription *plain = describe(@"CDSuite", @"Bare", bare);
    CHECK(plain != nil && [plain returnType] == nil && [plain appleEventCodeForReturnType] == 0, @"no result");
    CHECK([plain argumentNames] != nil && [[plain argumentNames] count] == 0, @"no arguments");
    CHECK([plain appleEventClassCode] == 0, @"a suite without a code");

    NSDictionary *suite = [NSDictionary dictionaryWithObjectsAndKeys:@"CDLoaded", @"Name", @"cdld", @"AppleEventCode", nil];
    [registry loadSuiteWithDictionary:suite fromBundle:nil];
    CHECK([describe(@"CDLoaded", @"Bare", bare) appleEventClassCode] == 'cdld', @"the class code is the suite's");
}

static void testRejections(void)
{
    NSScriptSuiteRegistry *registry = [NSScriptSuiteRegistry sharedScriptSuiteRegistry];
    NSDictionary *noCode = [NSDictionary dictionaryWithObject:[NSDictionary dictionaryWithObject:@"NSString"
        forKey:@"Type"] forKey:@"a"];
    NSDictionary *badFlag = [NSDictionary dictionaryWithObject:[NSDictionary dictionaryWithObjectsAndKeys:@"NSString",
        @"Type", @"aaaa", @"AppleEventCode", [NSArray array], @"Optional", nil] forKey:@"a"];
    NSArray *cases = [NSArray arrayWithObjects:
        declaration(@"CommandClass", nil), declaration(@"AppleEventCode", nil), declaration(@"AppleEventCode", @"abc"),
        declaration(@"AppleEventClassCode", @"abcde"), declaration(@"Type", [NSArray array]),
        declaration(@"ResultAppleEventCode", @"ab"), declaration(@"Arguments", [NSArray array]),
        declaration(@"Arguments", noCode), declaration(@"Arguments", badFlag), nil];
    for (NSDictionary *bad in cases)
        CHECK(describe(@"CDBad", @"Bad", bad) == nil, [bad description]);
    CHECK(describe(@"CDBad", nil, declaration(nil, nil)) == nil, @"no command name");
    CHECK([registry commandDescriptionsInSuite:@"CDBad"] == nil, @"nothing rejected is registered");
}

static NSScriptClassDescription *declare(NSString *suite, NSString *name, NSString *superclass, NSDictionary *commands)
{
    NSDictionary *dictionary = [NSDictionary dictionaryWithObjectsAndKeys:@"cdcs", @"AppleEventCode", commands,
        @"SupportedCommands", superclass, @"Superclass", nil];
    return [[[NSScriptClassDescription alloc] initWithSuiteName:suite className:name dictionary:dictionary] autorelease];
}

static void testSupportedCommands(void)
{
    NSScriptSuiteRegistry *registry = [NSScriptSuiteRegistry sharedScriptSuiteRegistry];
    NSDictionary *commands = [NSDictionary dictionaryWithObjectsAndKeys:
        [NSDictionary dictionaryWithObjectsAndKeys:@"NSScriptCommand", @"CommandClass", @"spin", @"AppleEventCode", nil], @"Spin",
        [NSDictionary dictionaryWithObjectsAndKeys:@"NSScriptCommand", @"CommandClass", @"flip", @"AppleEventCode", nil], @"Flip", nil];
    [registry loadSuiteWithDictionary:[NSDictionary dictionaryWithObjectsAndKeys:@"CDCmds", @"Name", @"cdcm",
        @"AppleEventCode", commands, @"Commands", nil] fromBundle:nil];
    NSScriptCommandDescription *spin = [[registry commandDescriptionsInSuite:@"CDCmds"] objectForKey:@"Spin"];
    NSScriptCommandDescription *flip = [[registry commandDescriptionsInSuite:@"CDCmds"] objectForKey:@"Flip"];
    CHECK(spin != nil && [spin appleEventClassCode] == 'cdcm' && flip != nil, @"commands of a suite");

    NSScriptClassDescription *base = declare(@"CDCmds", @"CDBase", nil,
        [NSDictionary dictionaryWithObjectsAndKeys:@"spin:", @"Spin", [NSNumber numberWithInt:1], @"Flip", nil]);
    NSScriptClassDescription *sub = declare(@"CDOther", @"CDSub", @"CDCmds.CDBase",
        [NSDictionary dictionaryWithObject:@"" forKey:@"CDCmds.Flip"]);
    CHECK([base supportsCommand:spin] && [base selectorForCommand:spin] == @selector(spin:), @"own command");
    CHECK(![base supportsCommand:flip] && [base selectorForCommand:flip] == NULL, @"a mistyped entry is skipped");
    CHECK([sub supportsCommand:spin] && [sub selectorForCommand:spin] == @selector(spin:), @"inherited");
    CHECK([sub supportsCommand:flip] && [sub selectorForCommand:flip] == NULL, @"the default implementation");
    CHECK(![declare(@"CDOther", @"CDLone", nil, [NSDictionary dictionaryWithObject:@"spin:" forKey:@"Spin"])
              supportsCommand:spin], @"another suite's command needs its suite name");

    NSScriptSuiteRegistry *own = [[[NSScriptSuiteRegistry alloc] init] autorelease];
    [own loadSuiteWithDictionary:[NSDictionary dictionaryWithObjectsAndKeys:@"CDOwn", @"Name", @"cdow",
        @"AppleEventCode", commands, @"Commands", nil] fromBundle:nil];
    CHECK([[own commandDescriptionWithAppleEventClass:'cdow' andAppleEventCode:'spin'] appleEventClassCode] == 'cdow',
          @"a registry of its own");
}

int main(void)
{
    @autoreleasepool {
        @try {
            testAccessors();
            testRejections();
            testSupportedCommands();
        } @catch (id exception) {
            fails++;
            printf("FAIL raised: %s\n", [[exception description] UTF8String]);
        }
    }
    printf("%s fails=%d\n", fails ? "FAILED" : "PASSED", fails);
    return fails != 0;
}
