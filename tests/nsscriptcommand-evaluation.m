// Guest test: script commands, public API only. Build without ARC. Cases that the public documentation does not
// define expect the implementation's own conservative choice.
#import <Foundation/Foundation.h>
#include <stdio.h>

static int fails;
#define CHECK(c, what) do { if (!(c)) { fails++; printf("FAIL line %d: %s\n", __LINE__, [(what) UTF8String]); } } while (0)

@interface SCCommand : NSScriptCommand
@end
@implementation SCCommand
@end

static NSDictionary *argument(NSString *type, NSString *optional)
{
    return [NSDictionary dictionaryWithObjectsAndKeys:type, @"Type", @"argu", @"AppleEventCode", optional, @"Optional", nil];
}

// A command with a required string "name" and an optional number "count".
static NSScriptCommandDescription *describe(NSString *name, NSString *className)
{
    NSDictionary *arguments = [NSDictionary dictionaryWithObjectsAndKeys:argument(@"NSString", nil), @"name",
                                   argument(@"NSNumber<Int>", @"Yes"), @"count", nil];
    NSDictionary *declaration = [NSDictionary dictionaryWithObjectsAndKeys:className, @"CommandClass", @"scmd",
        @"AppleEventCode", arguments, @"Arguments", nil];
    return [[[NSScriptCommandDescription alloc] initWithSuiteName:@"SCSuite" commandName:name dictionary:declaration]
        autorelease];
}

static void testInstances(void)
{
    NSScriptCommandDescription *description = describe(@"Make", @"SCCommand");
    NSScriptCommand *command = [description createCommandInstance];
    CHECK([command isKindOfClass:[SCCommand class]] && [command commandDescription] == description, @"instance");
    CHECK([command retainCount] == 1 && [description createCommandInstance] != command, @"a new autoreleased one");
    CHECK([[description createCommandInstanceWithZone:NULL] isKindOfClass:[SCCommand class]], @"with a zone");
    CHECK([describe(@"Plain", @"NSScriptCommand") createCommandInstance] != nil, @"the base class");
    CHECK([describe(@"Gone", @"SCNoSuchClass") createCommandInstance] == nil, @"no such class");
    CHECK([describe(@"Wrong", @"NSString") createCommandInstance] == nil, @"not a command class");
}

static void testState(void)
{
    NSScriptCommand *command = [describe(@"State", @"NSScriptCommand") createCommandInstance];
    CHECK([command directParameter] == nil && [command receiversSpecifier] == nil && [command appleEvent] == nil,
          @"nothing set");
    CHECK([command arguments] != nil && [[command arguments] count] == 0, @"no arguments");
    CHECK([command scriptErrorNumber] == NSNoScriptError && [command scriptErrorString] == nil, @"no error");

    NSObject *object = [[[NSObject alloc] init] autorelease];
    [command setDirectParameter:object];
    CHECK([command directParameter] == object && [object retainCount] == 2, @"the direct parameter is retained");
    [command setDirectParameter:nil];
    CHECK([object retainCount] == 1, @"and released");
    NSMutableString *string = [NSMutableString stringWithString:@"oops"];
    [command setScriptErrorString:string];
    [command setScriptErrorNumber:42];
    [string appendString:@"!"];
    CHECK([[command scriptErrorString] isEqual:@"oops"] && [command scriptErrorNumber] == 42, @"error setters");
    CHECK(NSReceiverEvaluationScriptError == 1 && NSCannotCreateScriptCommandError == 10, @"error numbers");

    CHECK(![command isWellFormed], @"a required argument is missing");
    NSMutableDictionary *arguments = [NSMutableDictionary dictionaryWithObject:@"n" forKey:@"name"];
    [command setArguments:arguments];
    [arguments removeAllObjects];
    CHECK([[command arguments] count] == 1 && [command isWellFormed], @"arguments are copied");
    [command setArguments:[NSDictionary dictionaryWithObjectsAndKeys:@"n", @"name", @"2", @"count", nil]];
    CHECK(![command isWellFormed], @"wrong type");
    [command setArguments:[NSDictionary dictionaryWithObjectsAndKeys:@"n", @"name", @"x", @"other", nil]];
    CHECK(![command isWellFormed], @"undeclared argument");
    [command setArguments:[NSDictionary dictionaryWithObjectsAndKeys:@"n", @"name", object, @"", nil]];
    CHECK([command isWellFormed], @"the direct parameter is not declared");
    CHECK(![[[[NSScriptCommand alloc] init] autorelease] isWellFormed], @"no description");

    // Outside Apple event handling, both do nothing.
    [command suspendExecution];
    [command resumeExecutionWithResult:@"late"];
    [command resumeExecutionWithResult:@"again"];
    CHECK([command scriptErrorNumber] == 42 && [NSScriptCommand currentCommand] == nil, @"suspend and resume");

    // The classes no longer log what they do not implement.
    NSArray *objects = [NSArray arrayWithObjects:command, [command commandDescription],
        [[[NSScriptClassDescription alloc] initWithSuiteName:@"SCSuite" className:@"SCAny"
             dictionary:[NSDictionary dictionaryWithObject:@"scan" forKey:@"AppleEventCode"]] autorelease],
        [NSScriptSuiteRegistry sharedScriptSuiteRegistry], nil];
    CHECK([objects count] == 4, @"the four classes");
    for (id object in objects) {
        BOOL raised = NO;
        @try {
            [object performSelector:NSSelectorFromString(@"noSuchScriptingThing")];
        } @catch (NSException *exception) {
            raised = [[exception name] isEqual:NSInvalidArgumentException];
        }
        CHECK(raised, NSStringFromClass([object class]));
    }
}

int main(void)
{
    @autoreleasepool {
        @try {
            testInstances();
            testState();
        } @catch (id exception) {
            fails++;
            printf("FAIL raised: %s\n", [[exception description] UTF8String]);
        }
    }
    printf("%s fails=%d\n", fails ? "FAILED" : "PASSED", fails);
    return fails != 0;
}
