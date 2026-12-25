// Guest test: positional specifiers, public API only. Build without ARC. Cases that the public documentation
// does not define expect the implementation's own conservative choice.
#import <Foundation/Foundation.h>
#include <stdio.h>

static int fails;
#define CHECK(c, what) do { if (!(c)) { fails++; printf("FAIL line %d: %s\n", __LINE__, [(what) UTF8String]); } } while (0)

@interface PSShape : NSObject
@end
@implementation PSShape
@end

@interface PSDoc : NSObject
{
@public
    NSArray *shapes;
}
@end
@implementation PSDoc
- (NSArray *)shapes { return shapes; }
@end

@interface PSRoot : NSObject
{
@public
    NSArray *documents;
    PSDoc *front;
}
@end
@implementation PSRoot
- (NSArray *)documents { return documents; }
- (PSDoc *)front { return front; }
@end

// Answers with new objects on each call.
@interface PSFresh : PSDoc
@end
@implementation PSFresh
- (NSArray *)shapes
{
    return [NSArray arrayWithObjects:[[@"a" mutableCopy] autorelease], [[@"b" mutableCopy] autorelease], nil];
}
@end

// Declared with two collections of shapes, and with one that it does not have.
@interface PSPair : NSObject
@end
@implementation PSPair
- (NSArray *)shapes { return [NSArray array]; }
- (NSArray *)others { return [NSArray array]; }
@end
@interface PSBare : NSObject
@end
@implementation PSBare
@end

static NSScriptClassDescription *shapeDescription, *docDescription, *rootDescription;

// A registered class description; the keys of each section have the given types.
static NSScriptClassDescription *declare(NSString *name, NSDictionary *toOne, NSDictionary *toMany)
{
    NSMutableDictionary *declaration = [NSMutableDictionary dictionaryWithObject:@"cfix" forKey:@"AppleEventCode"];
    NSArray *sections = [NSArray arrayWithObjects:toOne, toMany, nil];
    NSArray *names = [NSArray arrayWithObjects:@"ToOneRelationships", @"ToManyRelationships", nil];
    for (NSUInteger i = 0; i < 2; i++) {
        NSMutableDictionary *keys = [NSMutableDictionary dictionary];
        for (NSString *key in [sections objectAtIndex:i])
            [keys setObject:[NSDictionary dictionaryWithObjectsAndKeys:[[sections objectAtIndex:i] objectForKey:key],
                                 @"Type", @"cshp", @"AppleEventCode", nil] forKey:key];
        [declaration setObject:keys forKey:[names objectAtIndex:i]];
    }
    return [[[NSScriptClassDescription alloc] initWithSuiteName:@"PSSuite" className:name dictionary:declaration]
        autorelease];
}

static NSPropertySpecifier *property(NSScriptClassDescription *description, NSScriptObjectSpecifier *container,
                                     NSString *key)
{
    return [[[NSPropertySpecifier alloc] initWithContainerClassDescription:description containerSpecifier:container
                                                                       key:key] autorelease];
}

static NSIndexSpecifier *shapeAt(NSInteger index)
{
    return [[[NSIndexSpecifier alloc] initWithContainerClassDescription:docDescription
        containerSpecifier:property(rootDescription, nil, @"front") key:@"shapes" index:index] autorelease];
}

static NSPositionalSpecifier *positional(NSInsertionPosition position, NSScriptObjectSpecifier *specifier)
{
    return [[[NSPositionalSpecifier alloc] initWithPosition:position objectSpecifier:specifier] autorelease];
}

static BOOL points(NSPositionalSpecifier *place, id container, NSString *key, NSInteger index, BOOL replaces)
{
    return [place insertionContainer] == container && [[place insertionKey] isEqual:key]
        && [place insertionIndex] == index && [place insertionReplaces] == replaces;
}

static BOOL nowhere(NSPositionalSpecifier *place)
{
    return [place insertionContainer] == nil && [place insertionKey] == nil && [place insertionIndex] == -1
        && ![place insertionReplaces];
}

static void testBesideAnObject(PSDoc *doc)
{
    NSIndexSpecifier *second = shapeAt(1);
    NSPositionalSpecifier *before = positional(NSPositionBefore, second);
    CHECK([before position] == NSPositionBefore && [before objectSpecifier] == second, @"accessors");
    CHECK(points(before, doc, @"shapes", 1, NO), @"before");
    CHECK(points(positional(NSPositionAfter, second), doc, @"shapes", 2, NO), @"after");
    CHECK(points(positional(NSPositionReplace, second), doc, @"shapes", 1, YES), @"replace");

    NSPositionalSpecifier *evaluated = positional(NSPositionAfter, second);
    [evaluated evaluate];
    [second setIndex:0];
    CHECK([evaluated insertionIndex] == 2, @"the accessors evaluate once");
    [evaluated evaluate];
    CHECK([evaluated insertionIndex] == 1, @"evaluated again when told to");
    NSPositionalSpecifier *lazy = positional(NSPositionAfter, second);
    [second setIndex:2];
    CHECK([lazy insertionIndex] == 3, @"evaluated when first asked");

    NSPropertySpecifier *all = property(docDescription, property(rootDescription, nil, @"front"), @"shapes");
    CHECK(points(positional(NSPositionBefore, all), doc, @"shapes", 0, NO), @"before all of them");
    CHECK(points(positional(NSPositionAfter, all), doc, @"shapes", 3, NO), @"after all of them");
    CHECK(nowhere(positional(NSPositionReplace, all)), @"no single index for several");
}

static void testEnds(PSRoot *root, PSDoc *doc)
{
    NSPropertySpecifier *front = property(rootDescription, nil, @"front");
    NSPropertySpecifier *all = property(docDescription, front, @"shapes");
    CHECK(points(positional(NSPositionBeginning, all), doc, @"shapes", 0, NO), @"the beginning of a collection");
    CHECK(points(positional(NSPositionEnd, all), doc, @"shapes", 3, NO), @"the end of a collection");
    CHECK(points(positional(NSPositionEnd, property(rootDescription, nil, @"documents")), root, @"documents", 1, NO),
          @"a collection of the top level object");
}

// QUIRK test, see NSScriptObjectSpecifiers.m: observed on macOS 10.14.4 and 26.7.3.
static void testBeforeNothing(PSRoot *root, PSDoc *doc)
{
    NSPropertySpecifier *front = property(rootDescription, nil, @"front");
    NSPropertySpecifier *all = property(docDescription, front, @"shapes");
    NSArray *shapes = doc->shapes;
    doc->shapes = [NSArray array];
    CHECK(points(positional(NSPositionBefore, all), doc, @"shapes", 0, NO), @"before every one of none");
    doc->shapes = shapes;

    NSPositionalSpecifier *end = positional(NSPositionEnd, front);
    [end setInsertionClassDescription:shapeDescription];
    CHECK(points(end, doc, @"shapes", 3, NO), @"the class to insert names the collection");
    NSScriptClassDescription *circle = [[[NSScriptClassDescription alloc] initWithSuiteName:@"PSSuite"
        className:@"PSCircle" dictionary:[NSDictionary dictionaryWithObjectsAndKeys:@"circ", @"AppleEventCode",
                                             @"PSShape", @"Superclass", nil]] autorelease];
    NSPositionalSpecifier *beginning = positional(NSPositionBeginning, front);
    [beginning setInsertionClassDescription:circle];
    CHECK(points(beginning, doc, @"shapes", 0, NO), @"so does its superclass");

    NSPositionalSpecifier *unnamed = positional(NSPositionEnd, front);
    CHECK(nowhere(unnamed), @"no class to insert");
    [unnamed setInsertionClassDescription:shapeDescription];
    CHECK(nowhere(unnamed), @"too late after the evaluation");
    NSPositionalSpecifier *unfit = positional(NSPositionEnd, front);
    [unfit setInsertionClassDescription:rootDescription];
    CHECK(nowhere(unfit), @"no collection of that class");
}

static void testPlaces(PSRoot *root, PSDoc *doc)
{
    doc->shapes = [NSArray arrayWithObjects:@"a", @"b", @"a", nil];
    CHECK(points(positional(NSPositionBefore, shapeAt(2)), doc, @"shapes", 2, NO), @"the second of the same object");
    NSIndexSpecifier *start = shapeAt(1), *end = shapeAt(2);
    for (NSIndexSpecifier *each in [NSArray arrayWithObjects:start, end, nil]) {
        [each setContainerSpecifier:nil];
        [each setContainerIsRangeContainerObject:YES];
    }
    NSRangeSpecifier *range = [[[NSRangeSpecifier alloc] initWithContainerClassDescription:docDescription
        containerSpecifier:property(rootDescription, nil, @"front") key:@"shapes"
        startSpecifier:start endSpecifier:end] autorelease];
    CHECK(points(positional(NSPositionBefore, range), doc, @"shapes", 1, NO), @"before a range");
    CHECK(points(positional(NSPositionAfter, range), doc, @"shapes", 3, NO), @"after a range");

    PSFresh *fresh = [[[PSFresh alloc] init] autorelease];
    root->front = fresh;
    CHECK(points(positional(NSPositionAfter, shapeAt(1)), fresh, @"shapes", 2, NO), @"new objects on each call");

    declare(@"PSPair", [NSDictionary dictionary],
            [NSDictionary dictionaryWithObjectsAndKeys:@"PSShape", @"shapes", @"PSShape", @"others", nil]);
    declare(@"PSBare", [NSDictionary dictionary], [NSDictionary dictionaryWithObject:@"PSShape" forKey:@"shapes"]);
    NSArray *unfit = [NSArray arrayWithObjects:[[[PSPair alloc] init] autorelease],
        [[[PSBare alloc] init] autorelease], nil];
    for (id object in unfit) {
        root->front = object;
        NSPositionalSpecifier *place = positional(NSPositionEnd, property(rootDescription, nil, @"front"));
        [place setInsertionClassDescription:shapeDescription];
        CHECK(nowhere(place), NSStringFromClass([object class]));
    }
    root->front = doc;
}

static void testFailures(PSRoot *root)
{
    CHECK(nowhere(positional(NSPositionBefore, shapeAt(9))), @"out of range");
    CHECK(nowhere(positional(NSPositionBefore, nil)), @"no specifier");
    CHECK(nowhere(positional((NSInsertionPosition)9, shapeAt(0))), @"no such position");
    NSPropertySpecifier *every = property(rootDescription, nil, @"documents");
    CHECK(nowhere(positional(NSPositionEnd, property(docDescription, every, @"shapes"))), @"several containers");
    NSIndexSpecifier *stale = shapeAt(9);
    CHECK(nowhere(positional(NSPositionBefore, stale))
          && [stale evaluationErrorNumber] == NSInvalidIndexSpecifierError, @"the error of the specifier");
    [stale setKey:@"noSuchKey"];
    CHECK(nowhere(positional(NSPositionBefore, stale))
          && [stale evaluationErrorNumber] == NSUnknownKeySpecifierError, @"an old error is not kept");
    NSIndexSpecifier *missing = shapeAt(9);
    NSPropertySpecifier *within = property(docDescription, missing, @"shapes");
    CHECK(nowhere(positional(NSPositionBefore, within)) && [within evaluationErrorNumber] == NSContainerSpecifierError
          && [within evaluationErrorSpecifier] == missing, @"a container that yields nothing");
    [[NSScriptExecutionContext sharedScriptExecutionContext] setTopLevelObject:nil];
    CHECK(nowhere(positional(NSPositionBefore, shapeAt(0))), @"no top level object");
}

int main(void)
{
    @autoreleasepool {
        @try {
            shapeDescription = declare(@"PSShape", [NSDictionary dictionary], [NSDictionary dictionary]);
            docDescription = declare(@"PSDoc", [NSDictionary dictionary],
                                     [NSDictionary dictionaryWithObject:@"PSShape" forKey:@"shapes"]);
            rootDescription = declare(@"PSRoot", [NSDictionary dictionaryWithObject:@"PSDoc" forKey:@"front"],
                                      [NSDictionary dictionaryWithObject:@"PSDoc" forKey:@"documents"]);
            PSDoc *doc = [[[PSDoc alloc] init] autorelease];
            doc->shapes = [NSArray arrayWithObjects:@"a", @"b", @"c", nil];
            PSRoot *root = [[[PSRoot alloc] init] autorelease];
            root->documents = [NSArray arrayWithObject:doc];
            root->front = doc;
            [[NSScriptExecutionContext sharedScriptExecutionContext] setTopLevelObject:root];
            testBesideAnObject(doc);
            testEnds(root, doc);
            testBeforeNothing(root, doc);
            testPlaces(root, doc);
            testFailures(root);
        } @catch (NSException *e) {
            CHECK(NO, [e description]);
        }
    }
    printf("%s fails=%d\n", fails ? "FAILED" : "PASSED", fails);
    return fails != 0;
}
