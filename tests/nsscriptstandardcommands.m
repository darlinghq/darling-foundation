// Guest test: the standard suite commands, public API only. Build without ARC. Cases that the public
// documentation does not define expect the implementation's own conservative choice.
#import <Foundation/Foundation.h>
#include <stdio.h>

static int fails;
#define CHECK(c, what) do { if (!(c)) { fails++; printf("FAIL line %d: %s\n", __LINE__, [(what) UTF8String]); } } while (0)

// Whether a document makes its own objects, two at a time.
static BOOL makesTwo;

@interface STShape : NSObject
{
@public
    NSString *name;
    NSMutableArray *parts;
    NSNumber *sides;
    NSString *note;
}
@end
@implementation STShape
- (NSNumber *)sides { return sides; }
- (void)setSides:(NSNumber *)value { [sides autorelease]; sides = [value retain]; }
- (NSString *)note { return note; }
- (void)setNote:(NSString *)value { [note autorelease]; note = [value copy]; }
- (NSArray *)parts { return parts; }
- (id)copyWithZone:(NSZone *)zone
{
    STShape *copy = [[STShape allocWithZone:zone] init];
    copy->name = [[name uppercaseString] copy];
    return copy;
}
- (NSString *)name { return name; }
- (void)setName:(NSString *)value
{
    if ([value isEqual:@"boom"])
        [NSException raise:@"STRefused" format:@"boom"];
    [name autorelease];
    name = [value copy];
}
- (void)dealloc { [name release]; [parts release]; [sides release]; [note release]; [super dealloc]; }
@end

@interface STCircle : STShape
@end
@implementation STCircle
@end

@interface STDocument : NSObject
{
@public
    NSMutableArray *shapes, *locked, *circles;
    STShape *cover;
    // Counted down, 0 for none: the insertion that raises, and the one refused with an error number; the removal
    // refused with one, and the removal that raises after it was made.
    int failingInsertion, refusingInsertion, refusingRemoval, raisingAfterRemoval;
    // Likewise the insertion and the removal that do nothing.
    int ignoringInsertion, ignoringRemoval;
    // Whether a removal takes the first shape along.
    BOOL cascading;
}
@end
@implementation STDocument
- (NSArray *)shapes { return shapes; }
- (NSArray *)locked { return locked; }
- (NSArray *)circles { return circles; }
- (STShape *)cover { return cover; }
- (void)insertObject:(id)shape inShapesAtIndex:(NSUInteger)index
{
    if (failingInsertion != 0 && --failingInsertion == 0)
        [NSException raise:@"STRefused" format:@"refused"];
    if (refusingInsertion != 0 && --refusingInsertion == 0) {
        [[NSScriptCommand currentCommand] setScriptErrorNumber:NSInternalScriptError];
        return;
    }
    if (ignoringInsertion != 0 && --ignoringInsertion == 0)
        return;
    [shapes insertObject:shape atIndex:index];
}
- (id)newScriptingObjectOfClass:(Class)objectClass forValueForKey:(NSString *)key
    withContentsValue:(id)contents properties:(NSDictionary *)properties
{
    if (!makesTwo)
        return [super newScriptingObjectOfClass:objectClass forValueForKey:key withContentsValue:contents
                                     properties:properties];
    STShape *x = [[[objectClass alloc] init] autorelease], *y = [[[objectClass alloc] init] autorelease];
    x->name = @"x";
    y->name = @"y";
    return [[NSArray alloc] initWithObjects:x, y, nil];
}
// The shapes under a second key.
- (NSArray *)contents { return shapes; }
- (void)insertObject:(id)shape inContentsAtIndex:(NSUInteger)index { [shapes insertObject:shape atIndex:index]; }
- (void)removeObjectFromContentsAtIndex:(NSUInteger)index { [shapes removeObjectAtIndex:index]; }
- (void)removeObjectFromShapesAtIndex:(NSUInteger)index
{
    if (refusingRemoval != 0 && --refusingRemoval == 0) {
        [[NSScriptCommand currentCommand] setScriptErrorNumber:NSInternalScriptError];
        return;
    }
    if (ignoringRemoval != 0 && --ignoringRemoval == 0)
        return;
    [shapes removeObjectAtIndex:index];
    if (cascading && [shapes count] != 0) {
        cascading = NO;
        [shapes removeObjectAtIndex:0];
    }
    if (raisingAfterRemoval != 0 && --raisingAfterRemoval == 0)
        [NSException raise:@"STRefused" format:@"raised after removing"];
}
// Wrappers of the shapes, new at each read.
- (NSArray *)wraps
{
    NSMutableArray *result = [NSMutableArray array];
    for (STShape *each in shapes) {
        STShape *wrapper = [[[STShape alloc] init] autorelease];
        wrapper->name = [each->name copy];
        [result addObject:wrapper];
    }
    return result;
}
- (void)insertObject:(id)shape inWrapsAtIndex:(NSUInteger)index { [shapes insertObject:shape atIndex:index]; }
- (void)removeObjectFromWrapsAtIndex:(NSUInteger)index { [shapes removeObjectAtIndex:index]; }
- (void)dealloc { [shapes release]; [locked release]; [circles release]; [cover release]; [super dealloc]; }
@end

// Takes the first shape of a document away when its shapes change, once.
@interface STTrimmer : NSObject
{
@public
    BOOL done;
    // Whether it swaps the first two shapes rather than taking the first away.
    BOOL swaps;
}
@end
@implementation STTrimmer
- (void)observeValueForKeyPath:(NSString *)path ofObject:(id)object change:(NSDictionary *)change
    context:(void *)context
{
    if (!done) {
        done = YES;
        if (swaps)
            [((STDocument *)object)->shapes exchangeObjectAtIndex:0 withObjectAtIndex:1];
        else
            [((STDocument *)object)->shapes removeObjectAtIndex:0];
    }
}
@end

@interface STRoot : NSObject
{
@public
    NSMutableArray *documents;
}
@end
@implementation STRoot
- (NSArray *)documents { return documents; }
- (void)dealloc { [documents release]; [super dealloc]; }
@end

static STRoot *root;
static STDocument *first, *other;
static NSScriptClassDescription *rootClass, *documentClass;

static STShape *shape(NSString *name)
{
    STShape *result = [[[STShape alloc] init] autorelease];
    result->name = [name copy];
    return result;
}

static NSDictionary *property(NSString *type, NSString *code, NSString *readOnly)
{
    return [NSDictionary dictionaryWithObjectsAndKeys:type, @"Type", code, @"AppleEventCode", readOnly, @"ReadOnly",
        nil];
}

static NSScriptClassDescription *declare(NSString *name, NSString *code, NSDictionary *attributes,
                                         NSDictionary *toMany)
{
    NSDictionary *declaration = [NSDictionary dictionaryWithObjectsAndKeys:code, @"AppleEventCode", attributes,
        @"Attributes", toMany, @"ToManyRelationships", nil];
    return [[[NSScriptClassDescription alloc] initWithSuiteName:@"STSuite" className:name dictionary:declaration]
        autorelease];
}

static void declareClasses(void)
{
    declare(@"STShape", @"stsh", [NSDictionary dictionaryWithObjectsAndKeys:property(@"NSString", @"pnam", nil),
        @"name", property(@"NSNumber", @"sdes", nil), @"sides", property(@"NSString", @"note", nil), @"note", nil], [NSDictionary dictionaryWithObject:property(@"STShape", @"stpa", nil) forKey:@"parts"]);
    [[[NSScriptClassDescription alloc] initWithSuiteName:@"STSuite" className:@"STCircle" dictionary:
        [NSDictionary dictionaryWithObjectsAndKeys:@"stci", @"AppleEventCode", @"STShape", @"Superclass", nil]]
        autorelease];
    documentClass = declare(@"STDocument", @"stdo", [NSDictionary dictionaryWithObject:
        property(@"STShape", @"stco", nil) forKey:@"cover"], [NSDictionary dictionaryWithObjectsAndKeys:
        [NSDictionary dictionaryWithObjectsAndKeys:@"STShape", @"Type", @"stsh", @"AppleEventCode", @"No",
            @"LocationRequiredToCreate", nil], @"shapes",
        property(@"STCircle", @"stci", nil), @"circles", property(@"STLock", @"stlk", @"Yes"), @"locked", nil]);
    rootClass = declare(@"STRoot", @"stro", [NSDictionary dictionary], [NSDictionary dictionaryWithObject:
        property(@"STDocument", @"stdo", nil) forKey:@"documents"]);
}

static STDocument *document(NSArray *names)
{
    STDocument *result = [[[STDocument alloc] init] autorelease];
    result->shapes = [[NSMutableArray alloc] init];
    result->locked = [[NSMutableArray alloc] initWithObjects:shape(@"l"), nil];
    result->circles = [[NSMutableArray alloc] initWithObjects:[[[STCircle alloc] init] autorelease], nil];
    for (NSString *name in names)
        [result->shapes addObject:shape(name)];
    return result;
}

// Two documents, of the shapes a, b, c and d, e.
static void reset(void)
{
    [root release];
    root = [[STRoot alloc] init];
    first = document([NSArray arrayWithObjects:@"a", @"b", @"c", nil]);
    other = document([NSArray arrayWithObjects:@"d", @"e", nil]);
    root->documents = [[NSMutableArray alloc] initWithObjects:first, other, nil];
    [[NSScriptExecutionContext sharedScriptExecutionContext] setTopLevelObject:root];
}

static NSString *names(STDocument *of)
{
    return [[of->shapes valueForKey:@"name"] componentsJoinedByString:@""];
}

static NSScriptObjectSpecifier *documentAt(NSInteger index)
{
    return [[[NSIndexSpecifier alloc] initWithContainerClassDescription:rootClass containerSpecifier:nil
        key:@"documents" index:index] autorelease];
}

static NSScriptObjectSpecifier *everyDocument(void)
{
    return [[[NSPropertySpecifier alloc] initWithContainerClassDescription:rootClass containerSpecifier:nil
        key:@"documents"] autorelease];
}

static NSScriptObjectSpecifier *under(NSScriptObjectSpecifier *container, NSString *key)
{
    return [[[NSPropertySpecifier alloc] initWithContainerClassDescription:documentClass
        containerSpecifier:container key:key] autorelease];
}

static NSScriptObjectSpecifier *shapeAt(NSScriptObjectSpecifier *container, NSInteger index)
{
    return [[[NSIndexSpecifier alloc] initWithContainerClassDescription:documentClass containerSpecifier:container
        key:@"shapes" index:index] autorelease];
}

// Arguments are declared by name, with the given type and four character code.
static NSDictionary *argument(NSString *type, NSString *code)
{
    return [NSDictionary dictionaryWithObjectsAndKeys:type, @"Type", code, @"AppleEventCode", @"Yes", @"Optional", nil];
}

static id make(NSString *className, NSDictionary *arguments, NSScriptObjectSpecifier *specifier)
{
    NSDictionary *declared = [NSDictionary dictionaryWithObjectsAndKeys:
        argument(@"NSPositionalSpecifier", @"insh"), @"ToLocation", argument(@"NSNumber", @"kocl"), @"ObjectClass",
        argument(@"NSDictionary", @"prdt"), @"KeyDictionary", argument(@"NSObject", @"data"), @"Value",
        argument(@"NSNumber", @"savo"), @"SaveOptions", nil];
    NSDictionary *declaration = [NSDictionary dictionaryWithObjectsAndKeys:className, @"CommandClass", @"stcm",
        @"AppleEventCode", declared, @"Arguments", nil];
    NSScriptCommandDescription *description = [[[NSScriptCommandDescription alloc] initWithSuiteName:@"STSuite"
        commandName:className dictionary:declaration] autorelease];
    NSScriptCommand *command = [description createCommandInstance];
    [command setArguments:arguments];
    [command setReceiversSpecifier:specifier];
    return command;
}

// The shapes of a name among those of a document.
static NSScriptObjectSpecifier *named(NSScriptObjectSpecifier *container, NSString *wanted)
{
    NSScriptObjectSpecifier *tested = [[[NSPropertySpecifier alloc] initWithContainerClassDescription:nil
        containerSpecifier:nil key:@"name"] autorelease];
    [tested setContainerIsObjectBeingTested:YES];
    NSScriptWhoseTest *test = [[[NSSpecifierTest alloc] initWithObjectSpecifier:tested
        comparisonOperator:NSEqualToComparison testObject:wanted] autorelease];
    return [[[NSWhoseSpecifier alloc] initWithContainerClassDescription:documentClass containerSpecifier:container
        key:@"shapes" test:test] autorelease];
}

static BOOL says(id command, NSString *part)
{
    NSString *message = [command scriptErrorString];
    return message != nil && [message rangeOfString:part].location != NSNotFound;
}

static void testDelete(void)
{
    reset();
    id command = make(@"NSDeleteCommand", nil, shapeAt(documentAt(0), 1));
    [command executeCommand];
    CHECK([command scriptErrorNumber] == 0 && [names(first) isEqual:@"ac"], @"one by index");

    reset();
    command = make(@"NSDeleteCommand", nil, under(everyDocument(), @"shapes"));
    [command executeCommand];
    CHECK([command scriptErrorNumber] == 0 && [names(first) isEqual:@""] && [names(other) isEqual:@""],
          @"every shape of every document");

    reset();
    command = make(@"NSDeleteCommand", nil, shapeAt(everyDocument(), 2));
    [command executeCommand];
    CHECK([command scriptErrorNumber] != 0 && [names(first) isEqual:@"abc"], @"nothing goes if one is missing");

    reset();
    command = make(@"NSDeleteCommand", nil, under(documentAt(0), @"locked"));
    [command executeCommand];
    CHECK([command scriptErrorNumber] == NSOperationNotSupportedForKeyScriptError && [first->locked count] == 1,
          @"a read-only collection");
}

static NSPositionalSpecifier *location(NSInsertionPosition position, NSScriptObjectSpecifier *specifier)
{
    return [[[NSPositionalSpecifier alloc] initWithPosition:position objectSpecifier:specifier] autorelease];
}

static NSDictionary *at(NSInsertionPosition position, NSScriptObjectSpecifier *specifier)
{
    return [NSDictionary dictionaryWithObject:location(position, specifier) forKey:@"ToLocation"];
}

static void testMove(void)
{
    reset();
    id command = make(@"NSMoveCommand", at(NSPositionAfter, shapeAt(documentAt(0), 2)), shapeAt(documentAt(0), 0));
    [command executeCommand];
    CHECK([command scriptErrorNumber] == 0 && [names(first) isEqual:@"bca"], @"later in the same collection");

    reset();
    command = make(@"NSMoveCommand", at(NSPositionBefore, shapeAt(documentAt(1), 1)), shapeAt(documentAt(0), 1));
    CHECK([[[command executeCommand] name] isEqual:@"b"], @"the moved object");
    CHECK([names(first) isEqual:@"ac"] && [names(other) isEqual:@"dbe"], @"to another collection");

    reset();
    command = make(@"NSMoveCommand", at(NSPositionReplace, shapeAt(documentAt(1), 0)),
                   under(documentAt(0), @"shapes"));
    [command executeCommand];
    CHECK([names(first) isEqual:@""] && [names(other) isEqual:@"abce"], @"replacing");

    reset();
    other->failingInsertion = 2;
    command = make(@"NSMoveCommand", at(NSPositionReplace, shapeAt(documentAt(1), 0)),
                   under(documentAt(0), @"shapes"));
    CHECK([command executeCommand] == nil && [command scriptErrorNumber] != 0, @"a failing insertion");
    CHECK([names(first) isEqual:@"abc"] && [names(other) isEqual:@"de"], @"is undone");

    reset();
    command = make(@"NSMoveCommand", nil, shapeAt(documentAt(0), 0));
    [command executeCommand];
    CHECK([command scriptErrorNumber] == NSRequiredArgumentsMissingScriptError && [names(first) isEqual:@"abc"],
          @"no location");
}

static void testClone(void)
{
    reset();
    id command = make(@"NSCloneCommand", nil, under(everyDocument(), @"shapes"));
    CHECK([[command executeCommand] count] == 5, @"the copies");
    CHECK([names(first) isEqual:@"aAbBcC"] && [names(other) isEqual:@"dDeE"], @"each after its original");

    reset();
    command = make(@"NSCloneCommand", at(NSPositionBeginning, under(documentAt(1), @"shapes")),
                   shapeAt(documentAt(0), 1));
    [command executeCommand];
    CHECK([command scriptErrorNumber] == 0 && [names(other) isEqual:@"Bde"] && [names(first) isEqual:@"abc"],
          @"to a location");

    reset();
    NSDictionary *arguments = [NSDictionary dictionaryWithObject:
        [NSDictionary dictionaryWithObject:@"z" forKey:@"name"] forKey:@"KeyDictionary"];
    command = make(@"NSCloneCommand", arguments, shapeAt(documentAt(0), 0));
    [command executeCommand];
    CHECK(([command scriptErrorNumber] == 0 && [names(first) isEqual:@"azbc"]), @"with properties");

    reset();
    arguments = [NSDictionary dictionaryWithObject:
        [NSDictionary dictionaryWithObject:[NSData data] forKey:@"name"] forKey:@"KeyDictionary"];
    command = make(@"NSCloneCommand", arguments, shapeAt(documentAt(0), 0));
    [command executeCommand];
    CHECK(([command scriptErrorNumber] == NSArgumentsWrongScriptError && [names(first) isEqual:@"abc"]),
          @"a property value of the wrong class");

    reset();
    arguments = [NSDictionary dictionaryWithObject:
        [NSDictionary dictionaryWithObject:@"boom" forKey:@"name"] forKey:@"KeyDictionary"];
    command = make(@"NSCloneCommand", arguments, shapeAt(documentAt(0), 0));
    [command executeCommand];
    CHECK(([command scriptErrorNumber] == NSInternalScriptError && [names(first) isEqual:@"abc"]),
          @"a setter that raises");
}

static void testSet(void)
{
    reset();
    NSScriptObjectSpecifier *nameOfAll = [[[NSPropertySpecifier alloc] initWithContainerSpecifier:
        under(documentAt(0), @"shapes") key:@"name"] autorelease];
    id command = make(@"NSSetCommand", [NSDictionary dictionaryWithObject:@"x" forKey:@"Value"], nameOfAll);
    CHECK([[command executeCommand] isEqual:@"x"] && [names(first) isEqual:@"xxx"], @"a property of several");

    reset();
    nameOfAll = [[[NSPropertySpecifier alloc] initWithContainerSpecifier:shapeAt(documentAt(0), 0) key:@"name"]
        autorelease];
    command = make(@"NSSetCommand", [NSDictionary dictionaryWithObject:[NSData data] forKey:@"Value"], nameOfAll);
    [command executeCommand];
    CHECK([command scriptErrorNumber] == NSArgumentsWrongScriptError && [names(first) isEqual:@"abc"],
          @"a value of the wrong class");
    command = make(@"NSSetCommand", [NSDictionary dictionaryWithObject:[NSNumber numberWithInt:1] forKey:@"Value"],
                   nameOfAll);
    [command executeCommand];
    CHECK([command scriptErrorNumber] == 0 && [names(first) isEqual:@"1bc"], @"a value that can be coerced");

    NSArray *lists = [NSArray arrayWithObjects:[NSArray arrayWithObject:@"x"], [NSArray array],
        [[[NSWhoseSpecifier alloc] initWithContainerClassDescription:documentClass containerSpecifier:documentAt(0)
            key:@"shapes" test:nil] autorelease], nil];
    for (id list in lists) {
        reset();
        command = make(@"NSSetCommand", [NSDictionary dictionaryWithObject:list forKey:@"Value"], nameOfAll);
        [command executeCommand];
        CHECK([command scriptErrorNumber] == NSArgumentsWrongScriptError && [names(first) isEqual:@"abc"],
              @"a list, or every one of none, is no name");
    }

    reset();
    command = make(@"NSSetCommand", [NSDictionary dictionaryWithObject:shape(@"z") forKey:@"Value"],
                   shapeAt(documentAt(0), 1));
    [command executeCommand];
    CHECK([command scriptErrorNumber] == 0 && [names(first) isEqual:@"azc"], @"an element");

    reset();
    command = make(@"NSSetCommand", [NSDictionary dictionaryWithObject:shape(@"z") forKey:@"Value"],
                   under(documentAt(0), @"locked"));
    [command executeCommand];
    CHECK([command scriptErrorNumber] == NSOperationNotSupportedForKeyScriptError
          && [[[first->locked objectAtIndex:0] name] isEqual:@"l"], @"read-only");
}

static void testCreate(void)
{
    reset();
    NSDictionary *properties = [NSDictionary dictionaryWithObject:@"n"
                                                           forKey:[NSNumber numberWithUnsignedInt:'pnam']];
    NSMutableDictionary *arguments = [NSMutableDictionary dictionaryWithObjectsAndKeys:
        [NSNumber numberWithUnsignedInt:'stsh'], @"ObjectClass", properties, @"KeyDictionary", nil];
    id command = make(@"NSCreateCommand", arguments, documentAt(1));
    CHECK([[[command createClassDescription] className] isEqual:@"STShape"], @"the class");
    CHECK([[command resolvedKeyDictionary] isEqual:[NSDictionary dictionaryWithObject:@"n" forKey:@"name"]],
          @"the properties by key");
    CHECK([[[command executeCommand] name] isEqual:@"n"] && [names(other) isEqual:@"den"], @"without a location");

    [arguments setObject:location(NSPositionBeginning, documentAt(0)) forKey:@"ToLocation"];
    command = make(@"NSCreateCommand", arguments, nil);
    [command executeCommand];
    CHECK([command scriptErrorNumber] == 0 && [names(first) isEqual:@"nabc"], @"at a location");

    [arguments removeObjectForKey:@"ToLocation"];
    command = make(@"NSCreateCommand", arguments, nil);
    CHECK([command executeCommand] == nil && [command scriptErrorNumber] == NSRequiredArgumentsMissingScriptError,
          @"no collection of the top level object takes it");

    [arguments setObject:[NSDictionary dictionaryWithObject:[NSData data] forKey:@"name"] forKey:@"KeyDictionary"];
    command = make(@"NSCreateCommand", arguments, documentAt(1));
    [command executeCommand];
    CHECK(([command scriptErrorNumber] == NSArgumentsWrongScriptError && [names(other) isEqual:@"den"]),
          @"a property value of the wrong class");

    [arguments setObject:[NSDictionary dictionaryWithObject:@"boom" forKey:@"name"] forKey:@"KeyDictionary"];
    command = make(@"NSCreateCommand", arguments, documentAt(1));
    [command executeCommand];
    CHECK(([command scriptErrorNumber] == NSInternalScriptError && [names(other) isEqual:@"den"]),
          @"a setter that raises");
}

static void testQuestions(void)
{
    reset();
    NSScriptObjectSpecifier *every = under(everyDocument(), @"shapes");
    id command = make(@"NSCountCommand", nil, every);
    CHECK([[command executeCommand] integerValue] == 5, @"every shape of every document");
    command = make(@"NSCountCommand", [NSDictionary dictionaryWithObject:[NSNumber numberWithUnsignedInt:'stsh']
        forKey:@"ObjectClass"], documentAt(0));
    CHECK([[command executeCommand] integerValue] == 3, @"shapes in a document");
    command = make(@"NSCountCommand", nil, shapeAt(documentAt(0), 9));
    CHECK([command executeCommand] == nil && [command scriptErrorNumber] != 0, @"counting what is not there");

    command = make(@"NSExistsCommand", nil, shapeAt(documentAt(0), 2));
    CHECK([[command executeCommand] isEqual:[NSNumber numberWithBool:YES]], @"exists");
    command = make(@"NSExistsCommand", nil, shapeAt(documentAt(0), 9));
    CHECK([[command executeCommand] isEqual:[NSNumber numberWithBool:NO]] && [command scriptErrorNumber] == 0,
          @"does not exist");
    command = make(@"NSExistsCommand", nil, shapeAt(everyDocument(), 2));
    CHECK([[command executeCommand] isEqual:[NSNumber numberWithBool:YES]], @"in one of two containers");
    command = make(@"NSExistsCommand", nil, under(documentAt(0), @"nope"));
    CHECK([command executeCommand] == nil && [command scriptErrorNumber] != 0, @"an unknown key");

    command = make(@"NSCountCommand", [NSDictionary dictionaryWithObject:[NSNumber numberWithUnsignedInt:'stci']
        forKey:@"ObjectClass"], documentAt(0));
    CHECK([[command executeCommand] integerValue] == 1, @"the collection of a subclass");

    command = make(@"NSCountCommand", nil, named(documentAt(0), @"z"));
    CHECK([[command executeCommand] integerValue] == 0 && [command scriptErrorNumber] == 0, @"count of none");
    command = make(@"NSExistsCommand", nil, named(documentAt(0), @"z"));
    CHECK([[command executeCommand] isEqual:[NSNumber numberWithBool:NO]] && [command scriptErrorNumber] == 0,
          @"none exists");
    command = make(@"NSGetCommand", nil, named(documentAt(0), @"z"));
    CHECK([[command executeCommand] isEqual:[NSArray array]] && [command scriptErrorNumber] == 0, @"get of none");

    command = make(@"NSGetCommand", nil, shapeAt(documentAt(1), 0));
    CHECK([[[command executeCommand] name] isEqual:@"d"], @"get");
    command = make(@"NSGetCommand", nil, under(documentAt(0), @"cover"));
    CHECK([command executeCommand] == nil && [command scriptErrorNumber] == 0, @"a property without a value");
    command = make(@"NSGetCommand", nil, shapeAt(documentAt(0), 9));
    CHECK([command executeCommand] == nil && [command scriptErrorNumber] == NSReceiverEvaluationScriptError,
          @"an object that is not there");
    command = make(@"NSGetCommand", nil, nil);
    CHECK([command executeCommand] == nil && [command scriptErrorNumber] != 0, @"no receivers");
}

static void testCloseAndQuit(void)
{
    reset();
    for (NSString *className in [NSArray arrayWithObjects:@"NSCloseCommand", @"NSQuitCommand", nil]) {
        id command = make(className, nil, documentAt(0));
        CHECK([command saveOptions] == NSSaveOptionsAsk, @"asking is the default");
        [command setArguments:[NSDictionary dictionaryWithObject:[NSNumber numberWithUnsignedInt:'no  ']
                                                          forKey:@"SaveOptions"]];
        CHECK([command saveOptions] == NSSaveOptionsNo, @"a code");
        [command setArguments:[NSDictionary dictionaryWithObject:[NSNumber numberWithInt:NSSaveOptionsYes]
                                                          forKey:@"SaveOptions"]];
        CHECK([command saveOptions] == NSSaveOptionsYes, @"a number");
        [command executeCommand];
        CHECK([command scriptErrorNumber] == NSReceiversCantHandleCommandScriptError && [root->documents count] == 2,
              @"nothing is claimed to be done");
    }
}

static void testDeleteFailures(void)
{
    for (int raises = 0; raises < 2; raises++) {
        reset();
        if (raises)
            first->raisingAfterRemoval = 1;
        else
            first->refusingRemoval = 2;
        id command = make(@"NSDeleteCommand", nil, under(documentAt(0), @"shapes"));
        [command executeCommand];
        CHECK([command scriptErrorNumber] != 0 && [names(first) isEqual:@"ab"], @"the first removal stays");
        CHECK(says(command, @"1 of 3 changes"), @"and the message says so");
    }

    reset();
    STTrimmer *trimmer = [[[STTrimmer alloc] init] autorelease];
    [first addObserver:trimmer forKeyPath:@"shapes" options:0 context:NULL];
    id command = make(@"NSDeleteCommand", nil, under(documentAt(0), @"shapes"));
    [command executeCommand];
    [first removeObserver:trimmer forKeyPath:@"shapes"];
    CHECK([command scriptErrorNumber] != 0 && [names(first) isEqual:@"b"], @"no other object goes");

    reset();
    command = make(@"NSDeleteCommand", nil, named(documentAt(0), @"z"));
    [command executeCommand];
    CHECK([command scriptErrorNumber] == 0 && [names(first) isEqual:@"abc"], @"every one of none");

    reset();
    first->ignoringRemoval = 2;
    command = make(@"NSDeleteCommand", nil, under(documentAt(0), @"shapes"));
    [command executeCommand];
    CHECK([command scriptErrorNumber] != 0 && [names(first) isEqual:@"ab"] && says(command, @"1 of 3 changes"),
          @"an ignored removal");

    reset();
    command = make(@"NSDeleteCommand", nil, under(documentAt(0), @"wraps"));
    [command executeCommand];
    CHECK([command scriptErrorNumber] == 0 && [names(first) isEqual:@""], @"a collection of wrappers");
}

static NSScriptObjectSpecifier *elementAt(NSScriptObjectSpecifier *container, NSString *key, NSInteger index)
{
    return [[[NSIndexSpecifier alloc] initWithContainerClassDescription:nil containerSpecifier:container key:key
        index:index] autorelease];
}

static void testMoveFailures(void)
{
    NSDictionary *toEnd;
    for (int way = 0; way < 2; way++) {
        reset();
        if (way == 0)
            other->refusingInsertion = 1;
        else
            first->raisingAfterRemoval = 2;
        toEnd = at(NSPositionEnd, under(documentAt(1), @"shapes"));
        id command = make(@"NSMoveCommand", toEnd, under(documentAt(0), @"shapes"));
        [command executeCommand];
        CHECK([command scriptErrorNumber] != 0 && [names(first) isEqual:@"abc"] && [names(other) isEqual:@"de"],
              @"refused, or raised after the change: all put back");
        CHECK(says(command, @"were put back"), @"as the message says");
    }

    reset();
    other->failingInsertion = 1;
    first->failingInsertion = 1;
    toEnd = at(NSPositionEnd, under(documentAt(1), @"shapes"));
    id command = make(@"NSMoveCommand", toEnd, under(documentAt(0), @"shapes"));
    [command executeCommand];
    CHECK([names(first) isEqual:@"bc"] && says(command, @"missing a"), @"the rest goes back");

    reset();
    other->refusingInsertion = 1;
    first->refusingInsertion = 1;
    command = make(@"NSMoveCommand", at(NSPositionEnd, under(documentAt(1), @"shapes")), under(documentAt(0), @"shapes"));
    [command executeCommand];
    CHECK([names(first) isEqual:@"bc"] && says(command, @"Could not be put back: missing a"),
          @"a refused step back");

    for (int way = 0; way < 2; way++) {
        reset();
        if (way == 0)
            first->ignoringRemoval = 2;
        else
            other->ignoringInsertion = 1;
        command = make(@"NSMoveCommand", at(NSPositionEnd, under(documentAt(1), @"shapes")), under(documentAt(0), @"shapes"));
        [command executeCommand];
        CHECK([command scriptErrorNumber] != 0 && [names(first) isEqual:@"abc"] && [names(other) isEqual:@"de"]
              && says(command, @"were put back"), @"an ignored removal or insertion");
    }

    reset();
    command = make(@"NSMoveCommand", at(NSPositionEnd, under(documentAt(1), @"shapes")), under(documentAt(0), @"wraps"));
    [command executeCommand];
    CHECK([command scriptErrorNumber] != 0 && [names(first) isEqual:@"abc"] && [names(other) isEqual:@"de"],
          @"no move out of a collection of wrappers");

    for (int way = 0; way < 2; way++) {
        reset();
        // The third shape is the first one again, and a fourth follows.
        [first->shapes replaceObjectAtIndex:2 withObject:[first->shapes objectAtIndex:0]];
        [first->shapes addObject:shape(@"c")];
        command = make(@"NSMoveCommand",
                       at(way == 0 ? NSPositionBefore : NSPositionReplace, shapeAt(documentAt(0), 2)),
                       shapeAt(documentAt(0), 3));
        [command executeCommand];
        CHECK([command scriptErrorNumber] == 0 && [names(first) isEqual:way == 0 ? @"abca" : @"abc"],
              @"at the third, not at the first that is the same object");

        reset();
        command = make(@"NSMoveCommand", at(way == 0 ? NSPositionBefore : NSPositionReplace,
                       elementAt(documentAt(0), @"contents", 2)), shapeAt(documentAt(0), 0));
        [command executeCommand];
        CHECK([command scriptErrorNumber] == 0 && [names(first) isEqual:way == 0 ? @"bac" : @"ba"],
              @"before and in place of an element under another key");
    }

    reset();
    command = make(@"NSMoveCommand", at(NSPositionAfter, elementAt(documentAt(0), @"contents", 2)),
                   shapeAt(documentAt(0), 0));
    [command executeCommand];
    CHECK([command scriptErrorNumber] == 0 && [names(first) isEqual:@"bca"], @"two keys for one collection");

    reset();
    [first->shapes addObject:[first->shapes objectAtIndex:0]];
    toEnd = at(NSPositionEnd, under(documentAt(1), @"shapes"));
    command = make(@"NSMoveCommand", toEnd, under(documentAt(0), @"shapes"));
    [command executeCommand];
    CHECK([names(first) isEqual:@""] && [names(other) isEqual:@"deabc"], @"an object there twice goes in once");

    reset();
    STShape *holder = [first->shapes objectAtIndex:0];
    STShape *part = shape(@"p");
    part->parts = [[NSMutableArray alloc] initWithObjects:shape(@"q"), nil];
    holder->parts = [[NSMutableArray alloc] initWithObjects:part, nil];
    NSScriptObjectSpecifier *inner = elementAt(elementAt(shapeAt(documentAt(0), 0), @"parts", 0), @"parts", 0);
    command = make(@"NSMoveCommand", at(NSPositionBefore, inner), shapeAt(documentAt(0), 0));
    [command executeCommand];
    CHECK([command scriptErrorNumber] == NSArgumentsWrongScriptError && [names(first) isEqual:@"abc"]
          && [part->parts count] == 1, @"into a descendant of a descendant");
}

static void testCloneFailures(void)
{
    reset();
    first->failingInsertion = 2;
    id command = make(@"NSCloneCommand", nil, under(documentAt(0), @"shapes"));
    [command executeCommand];
    CHECK([names(first) isEqual:@"abcC"] && says(command, @"1 of 3 changes"), @"what was inserted stays");

    reset();
    NSDictionary *unknown = [NSDictionary dictionaryWithObject:
        [NSDictionary dictionaryWithObject:@"z" forKey:@"nope"] forKey:@"KeyDictionary"];
    command = make(@"NSCloneCommand", unknown, shapeAt(documentAt(0), 0));
    [command executeCommand];
    CHECK([command scriptErrorNumber] == NSArgumentsWrongScriptError && [names(first) isEqual:@"abc"],
          @"an unknown property");

    reset();
    command = [[[NSCloneCommand alloc] initWithCommandDescription:nil] autorelease];
    [command setReceiversSpecifier:shapeAt(documentAt(0), 0)];
    [command performDefaultImplementation];
    CHECK([command scriptErrorNumber] != 0 && [names(first) isEqual:@"abc"], @"no description");
}

static void testCreateSeveral(void)
{
    reset();
    makesTwo = YES;
    NSDictionary *arguments = [NSDictionary dictionaryWithObject:[NSNumber numberWithUnsignedInt:'stsh']
                                                          forKey:@"ObjectClass"];
    id command = make(@"NSCreateCommand", arguments, documentAt(0));
    CHECK([[command executeCommand] count] == 2 && [names(first) isEqual:@"abcxy"], @"several objects");

    reset();
    first->failingInsertion = 2;
    command = make(@"NSCreateCommand", arguments, documentAt(0));
    [command executeCommand];
    CHECK([names(first) isEqual:@"abcx"] && says(command, @"1 of 2 changes"), @"the first stays");
    makesTwo = NO;

    reset();
    first->ignoringInsertion = 1;
    command = make(@"NSCreateCommand", arguments, documentAt(0));
    [command executeCommand];
    CHECK([names(first) isEqual:@"abc"] && says(command, @"0 of 1 changes"), @"an ignored insertion");
}

static void testDeleteCascade(void)
{
    reset();
    first->cascading = YES;
    id command = make(@"NSDeleteCommand", nil, shapeAt(documentAt(0), 2));
    [command executeCommand];
    CHECK([command scriptErrorNumber] != 0 && [names(first) isEqual:@"b"]
          && says(command, @"0 of 1 changes") && says(command, @"in another way"), @"a removal that cascades");
}

static void testMoveCascades(void)
{
    reset();
    first->cascading = YES;
    id command = make(@"NSMoveCommand", at(NSPositionEnd, under(documentAt(1), @"shapes")), shapeAt(documentAt(0), 2));
    [command executeCommand];
    CHECK([command scriptErrorNumber] != 0 && [names(first) isEqual:@"bc"] && [names(other) isEqual:@"de"]
          && says(command, @"missing a"), @"the object moved is put back though the removal did more");

    reset();
    STTrimmer *trimmer = [[[STTrimmer alloc] init] autorelease];
    [other addObserver:trimmer forKeyPath:@"shapes" options:0 context:NULL];
    command = make(@"NSMoveCommand", at(NSPositionEnd, under(documentAt(1), @"shapes")), shapeAt(documentAt(0), 2));
    [command executeCommand];
    [other removeObserver:trimmer forKeyPath:@"shapes"];
    CHECK([command scriptErrorNumber] != 0 && [names(first) isEqual:@"abc"] && [names(other) isEqual:@"e"]
          && says(command, @"missing d"), @"an observer during the insertion");

    reset();
    STShape *large = [first->shapes objectAtIndex:0];
    large->parts = [[NSMutableArray alloc] init];
    for (int i = 0; i < 10000; i++)
        [large->parts addObject:shape(@"q")];
    command = make(@"NSMoveCommand", at(NSPositionEnd, under(documentAt(1), @"shapes")), shapeAt(documentAt(0), 0));
    [command executeCommand];
    CHECK([names(first) isEqual:@"abc"] && [names(other) isEqual:@"de"] && says(command, @"could not be told"),
          @"more to look through than the bound");
}

// A duplicate without a location goes right after its original, which must still be where it was.
static void testCloneMoved(void)
{
    reset();
    STTrimmer *swapper = [[[STTrimmer alloc] init] autorelease];
    swapper->swaps = YES;
    [first addObserver:swapper forKeyPath:@"shapes" options:0 context:NULL];
    id command = make(@"NSCloneCommand", nil, under(documentAt(0), @"shapes"));
    [command executeCommand];
    [first removeObserver:swapper forKeyPath:@"shapes"];
    CHECK([names(first) isEqual:@"bacC"] && says(command, @"1 of 3 changes"), @"an original that was moved");
}

// A string, a number and a property without a value, each over its old value.
static void testSetKinds(void)
{
    reset();
    STShape *target = [first->shapes objectAtIndex:0];
    [target setSides:[NSNumber numberWithInt:3]];
    NSArray *keys = [NSArray arrayWithObjects:@"name", @"sides", @"sides", @"note", nil];
    NSArray *values = [NSArray arrayWithObjects:@"x", [NSNumber numberWithInt:4], [NSNumber numberWithInt:4],
        @"y", nil];
    for (NSUInteger i = 0; i < [keys count]; i++) {
        NSString *key = [keys objectAtIndex:i];
        NSScriptObjectSpecifier *property = [[[NSPropertySpecifier alloc]
            initWithContainerSpecifier:shapeAt(documentAt(0), 0) key:key] autorelease];
        id command = make(@"NSSetCommand",
                          [NSDictionary dictionaryWithObject:[values objectAtIndex:i] forKey:@"Value"], property);
        [command executeCommand];
        CHECK([command scriptErrorNumber] == 0 && [[target valueForKey:key] isEqual:[values objectAtIndex:i]],
              @"a value set over the old one");
    }
}

static void testSplit(void)
{
    NSScriptObjectSpecifier *document = [[[NSIndexSpecifier alloc] initWithContainerClassDescription:nil
        containerSpecifier:nil key:@"documents" index:0] autorelease];
    NSScriptObjectSpecifier *shape = [[[NSIndexSpecifier alloc] initWithContainerClassDescription:nil
        containerSpecifier:document key:@"shapes" index:2] autorelease];
    for (NSString *name in [NSArray arrayWithObjects:@"NSCloneCommand", @"NSDeleteCommand", @"NSMoveCommand",
                               @"NSSetCommand", nil]) {
        Class commandClass = NSClassFromString(name);
        id command = [[[commandClass alloc] initWithCommandDescription:nil] autorelease];
        [command setReceiversSpecifier:shape];
        CHECK([command receiversSpecifier] == document, name);
        CHECK([command keySpecifier] == shape && [shape containerSpecifier] == document, name);

        NSData *data = [NSKeyedArchiver archivedDataWithRootObject:command];
        id copy = [NSKeyedUnarchiver unarchiveObjectWithData:data];
        CHECK([(NSIndexSpecifier *)[copy keySpecifier] index] == 2, name);
        CHECK([[copy keySpecifier] containerSpecifier] == [copy receiversSpecifier], name);

        [command setReceiversSpecifier:document];
        CHECK([command receiversSpecifier] == nil && [command keySpecifier] == document, name);
    }
}

// The run of a document between two ends.
static NSScriptObjectSpecifier *run(NSInteger document, NSString *key, NSScriptObjectSpecifier *start,
                                    NSScriptObjectSpecifier *end)
{
    return [[[NSRangeSpecifier alloc] initWithContainerClassDescription:documentClass
        containerSpecifier:documentAt(document) key:key startSpecifier:start endSpecifier:end] autorelease];
}

// The shapes t, c, s, t again (the same object) and d.
static void repeat(STDocument *of)
{
    STShape *t = shape(@"t");
    [of->shapes setArray:[NSArray arrayWithObjects:t, shape(@"c"), shape(@"s"), t, shape(@"d"), nil]];
}

static void testRangeEnds(void)
{
    reset();
    repeat(first);
    id command = make(@"NSDeleteCommand", nil,
                      run(0, @"shapes", shapeAt(documentAt(0), 3), shapeAt(documentAt(0), 4)));
    [command executeCommand];
    CHECK([command scriptErrorNumber] == 0 && [names(first) isEqual:@"tcs"], @"ends that name their container");

    reset();
    repeat(other);
    [first->shapes replaceObjectAtIndex:0 withObject:[other->shapes objectAtIndex:0]];
    command = make(@"NSDeleteCommand", nil, run(1, @"shapes", shapeAt(documentAt(1), 4), shapeAt(documentAt(0), 0)));
    [command executeCommand];
    CHECK([command scriptErrorNumber] != 0 && [names(other) isEqual:@"tcstd"], @"an end from another document");
    NSScriptObjectSpecifier *after = [[[NSRelativeSpecifier alloc] initWithContainerClassDescription:documentClass
        containerSpecifier:documentAt(1) key:@"shapes" relativePosition:NSRelativeAfter
        baseSpecifier:shapeAt(documentAt(0), 0)] autorelease];
    command = make(@"NSDeleteCommand", nil, after);
    [command executeCommand];
    CHECK([command scriptErrorNumber] != 0 && [names(other) isEqual:@"tcstd"], @"a base from another document");

    // The third shape of every document is found in the first only.
    reset();
    command = make(@"NSDeleteCommand", nil, run(0, @"shapes", shapeAt(everyDocument(), 2), shapeAt(documentAt(0), 2)));
    [command executeCommand];
    CHECK([command scriptErrorNumber] != 0 && [names(first) isEqual:@"abc"], @"an end that is only partly found");
}

// What a chooser does with a specifier for its shapes.
enum { STSuper, STAgain, STLast, STNothing, STRaise, STTwo, STStranger, STStrangers, STFlagged, STCommandError,
    STRepeated, STInserting, STFlaggedOne, STEmpty,
    STForeign, STOtherKey, STTrimmed };

// A document that evaluates specifiers itself.
@interface STChooser : STDocument
{
@public
    int mode, asked;
    STShape *stranger;
}
@end
@implementation STChooser
- (id)scriptingValueForSpecifier:(NSScriptObjectSpecifier *)specifier
{
    asked++;
    if (mode == STOtherKey) {
        // Evaluates the built-in way as if for the shapes, whatever it was asked for.
        NSString *key = [[[specifier key] retain] autorelease];
        [specifier setKey:@"shapes"];
        id result = [super scriptingValueForSpecifier:specifier];
        [specifier setKey:key];
        return result;
    }
    if (mode == STSuper || ![[specifier key] isEqual:@"shapes"])
        return [super scriptingValueForSpecifier:specifier];
    if (mode == STAgain)
        return [specifier objectsByEvaluatingWithContainers:self];
    if (mode == STLast)
        return [shapes lastObject];
    if (mode == STTwo)
        return [NSArray arrayWithObjects:[shapes lastObject], [shapes objectAtIndex:0], nil];
    if (mode == STStranger)
        return stranger;
    if (mode == STStrangers)
        return [NSArray arrayWithObjects:stranger, stranger, nil];
    if (mode == STFlagged) {
        [specifier setEvaluationErrorNumber:NSInternalSpecifierError];
        return shapes;
    }
    if (mode == STRepeated)
        return [shapes objectAtIndex:0];
    if (mode == STInserting) {
        [shapes insertObject:stranger atIndex:0];
        return [shapes objectAtIndex:2];
    }
    if (mode == STFlaggedOne) {
        if (![specifier isKindOfClass:[NSIndexSpecifier class]] || [specifier containerSpecifier] == nil)
            return [super scriptingValueForSpecifier:specifier];
        [specifier setEvaluationErrorNumber:NSInvalidIndexSpecifierError];
        return [other->shapes objectAtIndex:1];
    }
    if (mode == STForeign) {
        if (![specifier isKindOfClass:[NSIndexSpecifier class]] || [specifier containerSpecifier] == nil)
            return [super scriptingValueForSpecifier:specifier];
        return [other->shapes objectAtIndex:0];
    }
    if (mode == STTrimmed) {
        NSMutableArray *result = [super scriptingValueForSpecifier:specifier];
        if ([specifier isKindOfClass:[NSRangeSpecifier class]])
            [result removeLastObject];
        return result;
    }
    if (mode == STEmpty)
        return [NSArray array];
    if (mode == STRaise)
        [NSException raise:@"STRefused" format:@"refused"];
    if (mode == STCommandError) {
        [[NSScriptCommand currentCommand] setScriptErrorNumber:NSInternalScriptError];
        return [shapes objectAtIndex:0];
    }
    return nil;
}
@end

// The first document made a chooser of the shapes a, b and c.
static STChooser *chooser(int mode)
{
    reset();
    STChooser *result = [[[STChooser alloc] init] autorelease];
    result->shapes = [[NSMutableArray alloc] initWithArray:first->shapes];
    result->mode = mode;
    result->stranger = shape(@"z");
    [root->documents replaceObjectAtIndex:0 withObject:result];
    first = result;
    return result;
}

static void testOverrideEvaluation(void)
{
    STChooser *c = chooser(STSuper);
    NSScriptObjectSpecifier *one = shapeAt(documentAt(0), 0);
    CHECK([one objectsByEvaluatingSpecifier] == [c->shapes objectAtIndex:0] && c->asked == 1, @"super, asked once");
    c = chooser(STAgain);
    CHECK([one objectsByEvaluatingSpecifier] == [c->shapes objectAtIndex:0] && c->asked == 1,
          @"evaluating again for the same container");
    c = chooser(STLast);
    CHECK([one objectsByEvaluatingSpecifier] == [c->shapes lastObject], @"a substitute");
    c = chooser(STNothing);
    CHECK([one objectsByEvaluatingSpecifier] == nil && [one evaluationErrorNumber] == NSNoSpecifierError,
          @"nil is an answer");
    CHECK([under(one, @"name") objectsByEvaluatingSpecifier] == nil, @"nil container");
    c = chooser(STRaise);
    CHECK([one objectsByEvaluatingSpecifier] == nil && [one evaluationErrorNumber] == NSInternalSpecifierError,
          @"an exception");
    c = chooser(STTwo);
    NSArray *got = [shapeAt(everyDocument(), 0) objectsByEvaluatingSpecifier];
    NSArray *wanted = [NSArray arrayWithObjects:[NSArray arrayWithObjects:[c->shapes lastObject],
        [c->shapes objectAtIndex:0], nil], [other->shapes objectAtIndex:0], nil];
    CHECK([got isEqual:wanted], @"several, over several containers");

    chooser(STCommandError);
    id command = make(@"NSGetCommand", nil, one);
    [command executeCommand];
    CHECK([command scriptErrorNumber] == NSInternalScriptError
              && [one evaluationErrorNumber] == NSInternalSpecifierError, @"an error of the command");
}

static void testOverrideCommands(void)
{
    int modes[] = { STSuper, STLast, STTwo, STStranger, STNothing, STRaise };
    NSString *left[] = { @"bc", @"ab", @"b", @"abc", @"abc", @"abc" };
    for (int i = 0; i < 6; i++) {
        STChooser *c = chooser(modes[i]);
        id command = make(@"NSDeleteCommand", nil, shapeAt(documentAt(0), 0));
        [command executeCommand];
        CHECK(([names(first) isEqual:left[i]] && ([command scriptErrorNumber] != 0) == (i > 2) && c->asked != 0),
              ([NSString stringWithFormat:@"delete, mode %d", modes[i]]));
    }

    chooser(STLast);
    id command = make(@"NSMoveCommand", at(NSPositionEnd, under(documentAt(1), @"shapes")),
                      shapeAt(documentAt(0), 0));
    [command executeCommand];
    CHECK([names(first) isEqual:@"ab"] && [names(other) isEqual:@"dec"], @"move the substitute");

    chooser(STStranger);
    command = make(@"NSMoveCommand", at(NSPositionEnd, under(documentAt(1), @"shapes")), shapeAt(documentAt(0), 0));
    [command executeCommand];
    CHECK([command scriptErrorNumber] != 0 && [names(first) isEqual:@"abc"] && [names(other) isEqual:@"de"],
          @"move refused");

    chooser(STLast);
    command = make(@"NSMoveCommand", at(NSPositionBefore, shapeAt(documentAt(0), 0)), shapeAt(documentAt(1), 0));
    [command executeCommand];
    CHECK([names(first) isEqual:@"abdc"], @"before the substitute");

    chooser(STStranger);
    command = make(@"NSMoveCommand", at(NSPositionBefore, shapeAt(documentAt(0), 0)), shapeAt(documentAt(1), 0));
    [command executeCommand];
    CHECK([command scriptErrorNumber] != 0 && [names(first) isEqual:@"abc"], @"no place before a stranger");

    chooser(STLast);
    command = make(@"NSSetCommand", [NSDictionary dictionaryWithObject:shape(@"y") forKey:@"Value"],
                   shapeAt(documentAt(0), 0));
    [command executeCommand];
    CHECK([names(first) isEqual:@"aby"], @"set the substitute");

    chooser(STLast);
    command = make(@"NSSetCommand", [NSDictionary dictionaryWithObject:@"y" forKey:@"Value"],
                   under(shapeAt(documentAt(0), 0), @"name"));
    [command executeCommand];
    CHECK([names(first) isEqual:@"aby"], @"set a property of the substitute");

    chooser(STStranger);
    command = make(@"NSSetCommand", [NSDictionary dictionaryWithObject:shape(@"y") forKey:@"Value"],
                   shapeAt(documentAt(0), 0));
    [command executeCommand];
    CHECK([command scriptErrorNumber] != 0 && [names(first) isEqual:@"abc"], @"set refused");

    int unplaced[] = { STStrangers, STFlagged };
    for (int i = 0; i < 2; i++) {
        chooser(unplaced[i]);
        command = make(@"NSMoveCommand", at(NSPositionEnd, under(documentAt(0), @"shapes")),
                       shapeAt(documentAt(1), 0));
        [command executeCommand];
        CHECK(([command scriptErrorNumber] != 0 && [names(first) isEqual:@"abc"] && [names(other) isEqual:@"de"]),
              ([NSString stringWithFormat:@"no end, mode %d", unplaced[i]]));
    }

    chooser(STLast);
    command = make(@"NSCloneCommand", nil, shapeAt(documentAt(0), 0));
    [command executeCommand];
    CHECK([names(first) isEqual:@"abcC"], @"duplicate the substitute");
}

static NSScriptObjectSpecifier *rangeEnd(NSString *key, NSInteger index)
{
    NSScriptObjectSpecifier *end = elementAt(nil, key, index);
    [end setContainerIsRangeContainerObject:YES];
    return end;
}

// A chooser with the shapes t, c, s, t again (the same object) and d.
static void repeating(int mode)
{
    repeat(chooser(mode));
}

static void testOverridePlaces(void)
{
    repeating(STSuper);
    id command = make(@"NSDeleteCommand", nil, elementAt(documentAt(0), @"shapes", 3));
    [command executeCommand];
    CHECK([command scriptErrorNumber] == 0 && [names(first) isEqual:@"tcsd"], @"super, the second place");
    repeating(STSuper);
    command = make(@"NSDeleteCommand", nil, run(0, @"shapes", rangeEnd(@"shapes", 3), rangeEnd(@"shapes", 4)));
    [command executeCommand];
    CHECK([command scriptErrorNumber] == 0 && [names(first) isEqual:@"tcs"], @"super, a range");

    NSScriptObjectSpecifier *repeated[] = { elementAt(documentAt(0), @"shapes", 3),
        run(0, @"shapes", rangeEnd(@"shapes", 3), rangeEnd(@"shapes", 4)) };
    for (int i = 0; i < 2; i++) {
        repeating(STRepeated);
        command = make(@"NSDeleteCommand", nil, repeated[i]);
        [command executeCommand];
        CHECK([command scriptErrorNumber] != 0 && [names(first) isEqual:@"tcstd"], @"ambiguous");
    }

    chooser(STInserting);
    command = make(@"NSDeleteCommand", nil, elementAt(documentAt(0), @"shapes", 0));
    [command executeCommand];
    CHECK([command scriptErrorNumber] != 0 && [names(first) isEqual:@"zabc"], @"changed while asking");

    chooser(STFlaggedOne);
    command = make(@"NSDeleteCommand", nil,
                   run(1, @"shapes", rangeEnd(@"shapes", 0), elementAt(documentAt(0), @"shapes", 0)));
    [command executeCommand];
    CHECK([command scriptErrorNumber] != 0 && [names(other) isEqual:@"de"], @"an end with an error");
    command = make(@"NSExistsCommand", nil, elementAt(documentAt(0), @"shapes", 1));
    CHECK(![[command executeCommand] boolValue], @"nothing exists with an error");

    STChooser *foreign = chooser(STForeign);
    repeat(other);
    command = make(@"NSDeleteCommand", nil,
                   run(1, @"shapes", rangeEnd(@"shapes", 4), elementAt(documentAt(0), @"shapes", 0)));
    [command executeCommand];
    CHECK([command scriptErrorNumber] != 0 && [names(other) isEqual:@"tcstd"] && foreign->asked != 0,
          @"an end an override takes from another document");

    chooser(STTrimmed);
    command = make(@"NSDeleteCommand", nil, run(0, @"shapes", rangeEnd(@"shapes", 0), rangeEnd(@"shapes", 2)));
    [command executeCommand];
    CHECK([command scriptErrorNumber] == 0 && [names(first) isEqual:@"c"], @"a list the override shortens");

    chooser(STOtherKey);
    command = make(@"NSDeleteCommand", nil, elementAt(documentAt(0), @"wraps", 0));
    [command executeCommand];
    CHECK([command scriptErrorNumber] != 0 && [names(first) isEqual:@"abc"], @"places of another key");

    int none[] = { STSuper, STEmpty };
    for (int i = 0; i < 2; i++) {
        STChooser *c = chooser(none[i]);
        [c->shapes removeAllObjects];
        command = make(@"NSDeleteCommand", nil, under(documentAt(0), @"shapes"));
        [command executeCommand];
        CHECK([command scriptErrorNumber] == 0, @"every one of none");
    }

    STChooser *c = chooser(STLast);
    [c->shapes removeObjectsInRange:NSMakeRange(1, 2)];
    command = make(@"NSMoveCommand", at(NSPositionEnd, under(documentAt(0), @"shapes")), shapeAt(documentAt(1), 0));
    [command executeCommand];
    CHECK([command scriptErrorNumber] == 0 && [names(first) isEqual:@"ad"], @"the end, one object answered");

    chooser(STSuper);
    command = make(@"NSDeleteCommand", nil, elementAt(documentAt(0), @"wraps", 0));
    [command executeCommand];
    CHECK([command scriptErrorNumber] == 0 && [names(first) isEqual:@"bc"], @"delete a wrapper");
    chooser(STSuper);
    command = make(@"NSCloneCommand", nil, elementAt(documentAt(0), @"wraps", 0));
    [command executeCommand];
    CHECK([command scriptErrorNumber] == 0 && [names(first) isEqual:@"aAbc"], @"duplicate a wrapper");
    chooser(STSuper);
    command = make(@"NSGetCommand", nil, run(0, @"wraps", rangeEnd(@"wraps", 0), rangeEnd(@"wraps", 2)));
    NSArray *got = [command executeCommand];
    CHECK([[[got valueForKey:@"name"] componentsJoinedByString:@""] isEqual:@"abc"], @"get wrappers");
}

int main(void)
{
    @autoreleasepool {
        @try {
            declareClasses();
            testSplit();
            testDelete();
            testDeleteFailures();
            testDeleteCascade();
            testMove();
            testMoveFailures();
            testMoveCascades();
            testClone();
            testCloneFailures();
            testCloneMoved();
            testSet();
            testSetKinds();
            testCreate();
            testCreateSeveral();
            testQuestions();
            testCloseAndQuit();
            testRangeEnds();
            testOverrideEvaluation();
            testOverrideCommands();
            testOverridePlaces();
        } @catch (id exception) {
            fails++;
            printf("FAIL raised: %s\n", [[exception description] UTF8String]);
        }
    }
    printf("%s fails=%d\n", fails ? "FAILED" : "PASSED", fails);
    return fails != 0;
}
