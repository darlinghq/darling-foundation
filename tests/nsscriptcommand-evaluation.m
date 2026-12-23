// Guest test: script commands, public API only. Build without ARC. Cases that the public documentation does not
// define expect the implementation's own conservative choice.
#import <Foundation/Foundation.h>
#include <stdio.h>

static int fails;
#define CHECK(c, what) do { if (!(c)) { fails++; printf("FAIL line %d: %s\n", __LINE__, [(what) UTF8String]); } } while (0)

// Records that the default implementation ran, and what it saw.
@interface SCCommand : NSScriptCommand
{
@public
    int runs;
    NSScriptCommand *current;
    id received;
}
@end
@implementation SCCommand
- (id)performDefaultImplementation
{
    runs++;
    current = [NSScriptCommand currentCommand];
    [self suspendExecution];
    received = [self evaluatedReceivers];
    return @"default";
}
@end

@interface SCItem : NSObject
{
@public
    NSString *name;
    NSArray *parts;
    int calls, error;
    BOOL raises;
    NSScriptCommand *current;
}
@end
@implementation SCItem
- (NSString *)name { return name; }
- (NSArray *)parts { return parts; }
- (id)doIt:(NSScriptCommand *)command
{
    calls++;
    current = [NSScriptCommand currentCommand];
    if (raises)
        [NSException raise:@"SCRaise" format:@"raised by a handler"];
    if (error != 0)
        [command setScriptErrorNumber:error];
    return name;
}
- (void)nod:(NSScriptCommand *)command { calls++; }
- (oneway void)ping:(NSScriptCommand *)command { calls++; }
@end

@interface SCRoot : NSObject
{
@public
    NSArray *items;
}
@end
@implementation SCRoot
- (NSArray *)items { return items; }
@end

// Says that it has a handler and gives no signature for it.
@interface SCHollow : NSObject
@end
@implementation SCHollow
- (BOOL)respondsToSelector:(SEL)selector
{
    return selector == NSSelectorFromString(@"hollow:") || [super respondsToSelector:selector];
}
@end

// As the standard commands will, takes the container of the specifier it is given for its receivers.
@interface SCSplit : NSScriptCommand
@end
@implementation SCSplit
- (void)setReceiversSpecifier:(NSScriptObjectSpecifier *)specifier
{
    [super setReceiversSpecifier:[specifier containerSpecifier]];
}
@end

// Comes with a description of its own.
static NSScriptCommandDescription *presetDescription;
@interface SCPreset : NSScriptCommand
@end
@implementation SCPreset
- (instancetype)init
{
    return [super initWithCommandDescription:presetDescription];
}
@end

// Writes what a command's archive holds, with values of the test's choosing.
@interface SCForged : NSObject <NSCoding>
{
@public
    id receivers, arguments;
}
@end
@implementation SCForged
- (void)encodeWithCoder:(NSCoder *)coder
{
    // Encoding nil would still write the key.
    if (receivers != nil)
        [coder encodeObject:receivers forKey:@"DSReceivers"];
    [coder encodeObject:arguments forKey:@"DSArguments"];
}
- (instancetype)initWithCoder:(NSCoder *)coder
{
    return [self init];
}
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

static NSScriptClassDescription *declare(NSString *name, NSDictionary *commands, NSDictionary *toMany)
{
    NSDictionary *declaration = [NSDictionary dictionaryWithObjectsAndKeys:@"sccl", @"AppleEventCode", commands,
        @"SupportedCommands", toMany, @"ToManyRelationships", nil];
    return [[[NSScriptClassDescription alloc] initWithSuiteName:@"SCSuite" className:name dictionary:declaration]
        autorelease];
}

static SCItem *itemA, *itemB, *partP, *partQ;
static SCRoot *top;
static NSScriptClassDescription *rootClass;
// Every item, the second one, an item that is not there, and every part of every item.
static NSScriptObjectSpecifier *all, *second, *missing, *parts;
static NSDictionary *named;

static SCItem *item(NSString *name)
{
    SCItem *result = [[[SCItem alloc] init] autorelease];
    result->name = name;
    return result;
}

static NSScriptObjectSpecifier *atIndex(NSInteger index)
{
    return [[[NSIndexSpecifier alloc] initWithContainerClassDescription:rootClass containerSpecifier:nil key:@"items"
        index:index] autorelease];
}

static void setUp(void)
{
    NSDictionary *items = [NSDictionary dictionaryWithObject:[NSDictionary dictionaryWithObjectsAndKeys:@"SCItem",
        @"Type", @"scit", @"AppleEventCode", nil] forKey:@"items"];
    rootClass = declare(@"SCRoot", [NSDictionary dictionary], items);
    NSScriptClassDescription *itemClass = declare(@"SCItem", [NSDictionary dictionaryWithObjectsAndKeys:@"doIt:",
        @"Run", @"nod:", @"Nod", @"gone:", @"Gone", @"ping:", @"Ping", nil], [NSDictionary dictionary]);
    itemA = item(@"a");
    itemB = item(@"b");
    partP = item(@"p");
    partQ = item(@"q");
    // One item has two parts, and the other no collection of them.
    itemA->parts = [NSArray arrayWithObjects:partP, partQ, nil];
    top = [[[SCRoot alloc] init] autorelease];
    top->items = [NSArray arrayWithObjects:itemA, itemB, nil];
    [[NSScriptExecutionContext sharedScriptExecutionContext] setTopLevelObject:top];
    all = [[[NSPropertySpecifier alloc] initWithContainerClassDescription:rootClass containerSpecifier:nil
        key:@"items"] autorelease];
    second = atIndex(1);
    missing = atIndex(7);
    // Its own container: a specifier knows one child.
    parts = [[[NSPropertySpecifier alloc] initWithContainerClassDescription:itemClass containerSpecifier:
        [[[NSPropertySpecifier alloc] initWithContainerClassDescription:rootClass containerSpecifier:nil
              key:@"items"] autorelease] key:@"parts"] autorelease];
    named = [NSDictionary dictionaryWithObject:@"n" forKey:@"name"];
}

static NSScriptCommand *make(NSString *name, NSString *className, NSDictionary *arguments,
                             NSScriptObjectSpecifier *receivers)
{
    NSScriptCommand *command = [describe(name, className) createCommandInstance];
    [command setArguments:arguments];
    [command setReceiversSpecifier:receivers];
    return command;
}

static void testEvaluation(void)
{
    NSScriptCommand *command = make(@"Run", @"NSScriptCommand", named, second);
    CHECK([command evaluatedReceivers] == itemB && [command scriptErrorNumber] == 0, @"accepted receivers");
    command = make(@"Other", @"NSScriptCommand", named, second);
    CHECK([command evaluatedReceivers] == nil
          && [command scriptErrorNumber] == NSReceiversCantHandleCommandScriptError, @"refused receivers");
    SCCommand *own = (SCCommand *)make(@"Other", @"SCCommand", named, second);
    CHECK([[own executeCommand] isEqual:@"default"] && own->runs == 1 && own->received == itemB,
          @"an override reads receivers that no class lists");
    CHECK([own evaluatedReceivers] == itemB && [own scriptErrorNumber] == 0, @"and outside it");
    command = make(@"Run", @"NSScriptCommand", named, missing);
    CHECK([command evaluatedReceivers] == nil && [command scriptErrorNumber] == NSReceiverEvaluationScriptError,
          @"receivers not found");
    command = make(@"Run", @"NSScriptCommand", named, parts);
    NSArray *nested = [NSArray arrayWithObjects:[NSArray arrayWithObjects:partP, partQ, nil], [NSNull null], nil];
    CHECK([[command evaluatedReceivers] isEqual:nested] && [command scriptErrorNumber] == 0, @"nested receivers");

    command = make(@"Run", @"NSScriptCommand", nil, nil);
    CHECK([command evaluatedArguments] == nil
          && [command scriptErrorNumber] == NSRequiredArgumentsMissingScriptError, @"missing argument");
    CHECK([[command scriptErrorString] length] != 0, @"with a message");

    NSScriptObjectSpecifier *nameOfSecond = [[[NSPropertySpecifier alloc] initWithContainerClassDescription:
        [second keyClassDescription] containerSpecifier:second key:@"name"] autorelease];
    command = make(@"Run", @"NSScriptCommand", [NSDictionary dictionaryWithObject:nameOfSecond forKey:@"name"], nil);
    CHECK([[[command evaluatedArguments] objectForKey:@"name"] isEqual:@"b"], @"specifier argument");
    itemB->name = @"changed";
    CHECK([[[command evaluatedArguments] objectForKey:@"name"] isEqual:@"b"], @"evaluated once");
    CHECK([[command arguments] objectForKey:@"name"] == nameOfSecond, @"the argument itself is kept");
    itemB->name = @"b";

    command = make(@"Run", @"NSScriptCommand", [NSDictionary dictionaryWithObject:missing forKey:@"name"], nil);
    CHECK([command evaluatedArguments] == nil && [command scriptErrorNumber] == NSArgumentEvaluationScriptError,
          @"argument not found");
    command = make(@"Run", @"NSScriptCommand", [NSDictionary dictionaryWithObject:second forKey:@"name"], nil);
    CHECK([command evaluatedArguments] == nil && [command scriptErrorNumber] == NSArgumentsWrongScriptError,
          @"argument of the wrong class once evaluated");
}

static void testExecution(void)
{
    NSScriptCommand *command = make(@"Run", @"SCCommand", named, all);
    CHECK(([[command executeCommand] isEqual:[NSArray arrayWithObjects:@"a", @"b", nil]]
          && itemA->calls == 1 && itemB->calls == 1 && ((SCCommand *)command)->runs == 0), @"each receiver's handler");
    CHECK(itemA->current == command && [NSScriptCommand currentCommand] == nil, @"current in a handler");
    CHECK([[make(@"Run", @"SCCommand", named, second) executeCommand] isEqual:@"b"], @"one receiver");

    itemA->error = 9;
    command = make(@"Run", @"SCCommand", named, all);
    [command executeCommand];
    CHECK(itemA->calls == 2 && itemB->calls == 2 && [command scriptErrorNumber] == 9, @"an error stops the rest");
    itemA->error = 0;

    command = make(@"Run", @"SCCommand", nil, all);
    CHECK([command executeCommand] == nil && [command scriptErrorNumber] == NSRequiredArgumentsMissingScriptError
          && itemA->calls == 2 && ((SCCommand *)command)->runs == 0, @"missing argument stops execution");
    [command setArguments:named];
    [command setScriptErrorOffendingObjectDescriptor:[NSAppleEventDescriptor nullDescriptor]];
    [command setScriptErrorExpectedTypeDescriptor:[NSAppleEventDescriptor nullDescriptor]];
    [command executeCommand];
    CHECK(itemA->calls == 3 && itemB->calls == 3 && [command scriptErrorNumber] == 0, @"run again");
    CHECK([command scriptErrorString] == nil && [command scriptErrorOffendingObjectDescriptor] == nil
          && [command scriptErrorExpectedTypeDescriptor] == nil, @"nothing of the earlier error is left");

    top->items = [NSArray arrayWithObject:top];
    command = make(@"Run", @"NSScriptCommand", named, all);
    CHECK([command evaluatedReceivers] == nil && [command scriptErrorNumber] != 0, @"refused");
    top->items = [NSArray arrayWithObjects:itemA, itemB, nil];
    [command setReceiversSpecifier:all];
    [command executeCommand];
    CHECK(itemA->calls == 4 && itemB->calls == 4 && [command scriptErrorNumber] == 0, @"run after a refusal");

    SCCommand *other = (SCCommand *)make(@"Other", @"SCCommand", named, second);
    CHECK([[other executeCommand] isEqual:@"default"] && other->current == other && other->received == itemB
          && [other scriptErrorNumber] == 0, @"the default implementation of a command no class lists");
    CHECK([NSScriptCommand currentCommand] == nil, @"after it");

    itemB->raises = YES;
    BOOL caught = NO;
    @try {
        [make(@"Run", @"NSScriptCommand", named, second) executeCommand];
    } @catch (NSException *exception) {
        caught = [[exception name] isEqual:@"SCRaise"];
    }
    CHECK(caught && [NSScriptCommand currentCommand] == nil, @"a handler that raises");
    itemB->raises = NO;

    command = make(@"Run", @"SCCommand", named, missing);
    CHECK([command executeCommand] == nil && [command scriptErrorNumber] == NSReceiverEvaluationScriptError
          && ((SCCommand *)command)->runs == 0, @"receivers not found stop execution");
    int calls = itemB->calls;
    command = make(@"Nod", @"SCCommand", named, second);
    CHECK([command executeCommand] == nil && itemB->calls == calls + 1 && [command scriptErrorNumber] == 0,
          @"a void handler");
    command = make(@"Ping", @"SCCommand", named, second);
    CHECK([command executeCommand] == nil && itemB->calls == calls + 2 && [command scriptErrorNumber] == 0,
          @"a oneway handler");
    command = make(@"Gone", @"SCCommand", named, second);
    CHECK([command executeCommand] == nil && [command scriptErrorNumber] == NSReceiversCantHandleCommandScriptError
          && ((SCCommand *)command)->runs == 0, @"a handler that is not implemented");

    command = make(@"Run", @"NSScriptCommand", named, parts);
    CHECK(([[command executeCommand] isEqual:[NSArray arrayWithObjects:@"p", @"q", nil]]
          && partP->calls == 1 && partQ->calls == 1 && [command scriptErrorNumber] == 0), @"every part of every item");

    declare(@"SCHollow", [NSDictionary dictionaryWithObject:@"hollow:" forKey:@"Run"], [NSDictionary dictionary]);
    top->items = [NSArray arrayWithObject:[[[SCHollow alloc] init] autorelease]];
    command = make(@"Run", @"SCCommand", named, all);
    CHECK([command executeCommand] == nil && [command scriptErrorNumber] == NSReceiversCantHandleCommandScriptError,
          @"a handler without a signature");
    calls = itemB->calls;
    top->items = [NSArray arrayWithObjects:itemB, top, nil];
    command = make(@"Run", @"SCCommand", named, all);
    CHECK([command executeCommand] == nil && [command scriptErrorNumber] == NSReceiversCantHandleCommandScriptError
          && itemB->calls == calls, @"only some receivers have a handler");
    top->items = [NSArray arrayWithObject:itemB];
    command = make(@"Other", @"NSScriptCommand", named, all);
    CHECK([command executeCommand] == nil && [command scriptErrorNumber] == 0,
          @"a plain command that the receivers do not list");
    CHECK([command evaluatedReceivers] == nil && [command scriptErrorNumber] == NSReceiversCantHandleCommandScriptError,
          @"asked for, the receivers cannot handle it");
    top->items = nil;
}

static id roundTrip(id object)
{
    return [NSKeyedUnarchiver unarchiveObjectWithData:[NSKeyedArchiver archivedDataWithRootObject:object]];
}

// What decoding gives for an archive of a command holding these.
static id decodeForged(id receivers, id arguments)
{
    SCForged *forged = [[[SCForged alloc] init] autorelease];
    forged->receivers = receivers;
    forged->arguments = arguments;
    NSMutableData *data = [NSMutableData data];
    NSKeyedArchiver *archiver = [[[NSKeyedArchiver alloc] initForWritingWithMutableData:data] autorelease];
    [archiver setClassName:@"NSScriptCommand" forClass:[SCForged class]];
    [archiver encodeObject:forged forKey:@"command"];
    [archiver finishEncoding];
    NSKeyedUnarchiver *unarchiver = [[[NSKeyedUnarchiver alloc] initForReadingWithData:data] autorelease];
    return [unarchiver decodeObjectForKey:@"command"];
}

static BOOL refusesCoder(void (*use)(id), id object)
{
    @try {
        use(object);
    } @catch (NSException *exception) {
        return [[exception name] isEqual:NSInvalidArgumentException];
    }
    return NO;
}

static void archiveUnkeyed(id object)
{
    [NSArchiver archivedDataWithRootObject:object];
}

static void decodeUnkeyed(id object)
{
    [[object initWithCoder:[[[NSCoder alloc] init] autorelease]] release];
}

static void testCodingOfSubclasses(void)
{
    NSScriptObjectSpecifier *container = [[[NSIndexSpecifier alloc] initWithContainerClassDescription:nil
        containerSpecifier:nil key:@"items" index:1] autorelease];
    NSScriptObjectSpecifier *whole = [[[NSIndexSpecifier alloc] initWithContainerClassDescription:nil
        containerSpecifier:container key:@"parts" index:0] autorelease];
    NSScriptCommand *split = [describe(@"Split", @"SCSplit") createCommandInstance];
    [split setReceiversSpecifier:whole];
    NSScriptCommand *copy = roundTrip(split);
    CHECK([[[copy receiversSpecifier] key] isEqual:@"items"], @"the receivers are not split again");

    presetDescription = [describe(@"Preset", @"SCPreset") retain];
    NSScriptCommandDescription *chosen = describe(@"Chosen", @"SCPreset");
    NSScriptCommand *preset = [[[SCPreset alloc] initWithCommandDescription:chosen] autorelease];
    NSData *data = [NSKeyedArchiver archivedDataWithRootObject:preset];
    NSUInteger retains = [presetDescription retainCount];
    @autoreleasepool {
        CHECK([[NSKeyedUnarchiver unarchiveObjectWithData:data] commandDescription] == chosen,
              @"the archived description replaces that of -init");
    }
    CHECK([presetDescription retainCount] == retains, @"and the one of -init is released");

    CHECK(decodeForged(nil, [NSDictionary dictionary]) != nil, @"a sound archive");
    CHECK(decodeForged(nil, @"text") == nil, @"arguments that are no dictionary");
    CHECK(decodeForged(@"text", [NSDictionary dictionary]) == nil, @"receivers that are no specifier");
    CHECK(refusesCoder(archiveUnkeyed, split) && refusesCoder(archiveUnkeyed, chosen), @"encoding without keys");
    CHECK(refusesCoder(decodeUnkeyed, [NSScriptCommand alloc])
          && refusesCoder(decodeUnkeyed, [NSScriptCommandDescription alloc]), @"decoding without keys");
}

static void testCoding(void)
{
    NSScriptCommandDescription *description = describe(@"Coded", @"SCCommand");
    CHECK(roundTrip(description) == description, @"the registered description");

    NSScriptCommand *command = [description createCommandInstance];
    [command setDirectParameter:@"direct"];
    [command setArguments:[NSDictionary dictionaryWithObject:@"n" forKey:@"name"]];
    [command setReceiversSpecifier:[[[NSIndexSpecifier alloc] initWithContainerClassDescription:nil
        containerSpecifier:nil key:@"items" index:1] autorelease]];
    [command setScriptErrorNumber:3];
    NSScriptCommand *copy = roundTrip(command);
    CHECK([copy isKindOfClass:[SCCommand class]] && [copy commandDescription] == description, @"class");
    CHECK([[copy directParameter] isEqual:@"direct"] && [[copy arguments] isEqual:[command arguments]], @"values");
    CHECK([(NSIndexSpecifier *)[copy receiversSpecifier] index] == 1 && [copy scriptErrorNumber] == 0, @"receivers");

    [command setDirectParameter:command];
    CHECK(roundTrip(command) == nil, @"a command holding itself");
    [command setDirectParameter:nil];
    [command setArguments:[NSDictionary dictionaryWithObject:command forKey:@"name"]];
    CHECK(roundTrip(command) == nil, @"as an argument");
    [command setArguments:nil];
}

int main(void)
{
    @autoreleasepool {
        @try {
            testInstances();
            testState();
            setUp();
            testEvaluation();
            testExecution();
            testCoding();
            testCodingOfSubclasses();
        } @catch (id exception) {
            fails++;
            printf("FAIL raised: %s\n", [[exception description] UTF8String]);
        }
    }
    printf("%s fails=%d\n", fails ? "FAILED" : "PASSED", fails);
    return fails != 0;
}
