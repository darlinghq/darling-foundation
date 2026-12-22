// Guest test: script execution context and object specifiers, public API only. Build without ARC. Cases that
// the public documentation does not define expect the implementation's own conservative choice.
#import <Foundation/Foundation.h>
#include <stdio.h>

static int fails;
#define CHECK(c, what) do { if (!(c)) { fails++; printf("FAIL line %d: %s\n", __LINE__, [(what) UTF8String]); } } while (0)

@interface OSShape : NSObject
@end
@implementation OSShape
@end
@interface OSDoc : NSObject
{
@public
    NSArray *shapes;
    NSString *title;
    NSArray *chosen; // what the container hook answers; nil leaves the choice to the specifier
}
@end
@implementation OSDoc
- (NSArray *)shapes { return shapes; }
- (NSString *)title { return title; }
- (NSArray *)indicesOfObjectsByEvaluatingObjectSpecifier:(NSScriptObjectSpecifier *)specifier { return chosen; }
@end

@interface OSRoot : NSObject
{
@public
    NSArray *documents;
    OSDoc *front;
}
@end
@implementation OSRoot
- (NSArray *)documents { return documents; }
- (OSDoc *)front { return front; }
@end

@interface OSOverride : NSPropertySpecifier
{
@public
    NSInteger answer[2];
    NSInteger answers;
}
@end
@implementation OSOverride
- (NSInteger *)indicesOfObjectsByEvaluatingWithContainer:(id)container count:(NSInteger *)count
{
    *count = answers;
    return answers > 0 ? answer : NULL;
}
@end

static NSScriptClassDescription *describe(NSString *name, NSString *code, NSString *elementKey, NSString *type)
{
    NSDictionary *element = [NSDictionary dictionaryWithObjectsAndKeys:type, @"Type", @"cshp", @"AppleEventCode", nil];
    NSDictionary *declaration = [NSDictionary dictionaryWithObjectsAndKeys:code, @"AppleEventCode",
        elementKey ? [NSDictionary dictionaryWithObject:element forKey:elementKey] : [NSDictionary dictionary],
        @"ToManyRelationships", nil];
    return [[[NSScriptClassDescription alloc] initWithSuiteName:@"OSSuite" className:name dictionary:declaration]
        autorelease];
}

static void testContainment(void)
{
    NSScriptClassDescription *shape = describe(@"OSShape", @"cshp", nil, nil);
    NSScriptClassDescription *doc = describe(@"OSDoc", @"docu", @"shapes", @"OSShape");
    NSScriptClassDescription *root = describe(@"OSRoot", @"capp", @"documents", @"OSDoc");

    NSScriptObjectSpecifier *outer = [[NSScriptObjectSpecifier alloc]
        initWithContainerClassDescription:root containerSpecifier:nil key:@"documents"];
    CHECK([outer containerSpecifier] == nil && [outer childSpecifier] == nil, @"a top level specifier");
    CHECK([outer containerClassDescription] == root && [[outer key] isEqual:@"documents"], @"accessors");
    CHECK([outer keyClassDescription] == doc, @"keyClassDescription");

    NSMutableString *key = [NSMutableString stringWithString:@"shapes"];
    NSPropertySpecifier *inner = [[NSPropertySpecifier alloc] initWithContainerSpecifier:outer key:key];
    [key setString:@"other"];
    CHECK([[inner key] isEqual:@"shapes"], @"the key is copied");
    CHECK([inner containerClassDescription] == doc && [inner keyClassDescription] == shape,
          @"the class description comes from the container");
    CHECK([inner containerSpecifier] == outer && [outer childSpecifier] == inner, @"container and child");
    CHECK([outer retainCount] == 2 && [inner retainCount] == 1, @"only the container is retained");

    [inner setContainerSpecifier:outer];
    CHECK([outer retainCount] == 2 && [outer childSpecifier] == inner, @"setting the same container again");
    [inner setContainerSpecifier:nil];
    CHECK([outer retainCount] == 1 && [outer childSpecifier] == nil, @"leaving a container");
    [inner setContainerSpecifier:outer];
    [inner release];
    CHECK([outer retainCount] == 1 && [outer childSpecifier] == nil, @"a dead child is forgotten");

    CHECK([outer containerIsObjectBeingTested] == NO && [outer containerIsRangeContainerObject] == NO, @"flags");
    [outer setContainerIsObjectBeingTested:YES];
    [outer setContainerIsRangeContainerObject:YES];
    CHECK([outer containerIsObjectBeingTested] && [outer containerIsRangeContainerObject], @"flags set");
    [outer setKey:@"nothing"];
    CHECK([outer keyClassDescription] == nil, @"unknown key");
    [outer setContainerClassDescription:nil];
    CHECK([outer containerClassDescription] == nil, @"no class description");
    [outer release];

    NSScriptObjectSpecifier *empty = [[[NSScriptObjectSpecifier alloc] init] autorelease];
    CHECK([empty key] == nil && [empty containerSpecifier] == nil && [empty keyClassDescription] == nil, @"init");
    CHECK([empty objectSpecifier] == nil && [empty indicesOfObjectsByEvaluatingObjectSpecifier:empty] == nil,
          @"NSObject answers nil");
}

static void testExecutionContext(void)
{
    NSScriptExecutionContext *context = [NSScriptExecutionContext sharedScriptExecutionContext];
    CHECK(context != nil && context == [NSScriptExecutionContext sharedScriptExecutionContext], @"one shared context");
    CHECK([context topLevelObject] == nil && [context objectBeingTested] == nil
          && [context rangeContainerObject] == nil, @"nothing is set at first");

    NSObject *object = [[NSObject alloc] init];
    [context setTopLevelObject:object];
    [context setObjectBeingTested:object];
    [context setRangeContainerObject:object];
    CHECK([object retainCount] == 4, @"the context retains its objects");
    [context setTopLevelObject:object];
    CHECK([object retainCount] == 4 && [context topLevelObject] == object, @"setting the same object again");
    CHECK([context objectBeingTested] == object && [context rangeContainerObject] == object, @"accessors");
    [context setTopLevelObject:nil];
    [context setObjectBeingTested:nil];
    [context setRangeContainerObject:nil];
    CHECK([object retainCount] == 1 && [context topLevelObject] == nil, @"nil releases the object");
    [object release];
}

static NSScriptClassDescription *rootDescription, *docDescription;

// A registered class description whose keys have the given types.
static NSScriptClassDescription *declare(NSString *name, NSDictionary *types)
{
    NSMutableDictionary *keys = [NSMutableDictionary dictionary];
    for (NSString *key in types)
        [keys setObject:[NSDictionary dictionaryWithObjectsAndKeys:[types objectForKey:key], @"Type", @"cshp",
                             @"AppleEventCode", nil] forKey:key];
    NSDictionary *declaration = [NSDictionary dictionaryWithObjectsAndKeys:@"cfix", @"AppleEventCode",
        keys, @"ToManyRelationships", nil];
    return [[[NSScriptClassDescription alloc] initWithSuiteName:@"OSSuite" className:name dictionary:declaration]
        autorelease];
}

static void declareFixtures(void)
{
    declare(@"OSShape", [NSDictionary dictionary]);
    docDescription = declare(@"OSDoc", [NSDictionary dictionaryWithObjectsAndKeys:
        @"OSShape", @"shapes", @"NSString", @"title", nil]);
    rootDescription = declare(@"OSRoot", [NSDictionary dictionaryWithObjectsAndKeys:
        @"OSDoc", @"documents", @"OSDoc", @"front", nil]);
}

// The class description of what a container specifier names, or the root's at the top.
static NSScriptClassDescription *containerDescription(NSScriptObjectSpecifier *container)
{
    if (container == nil)
        return rootDescription;
    NSScriptClassDescription *description = [container keyClassDescription];
    return description != nil ? description : docDescription;
}

static NSPropertySpecifier *property(NSScriptObjectSpecifier *container, NSString *key)
{
    return [[[NSPropertySpecifier alloc] initWithContainerClassDescription:containerDescription(container)
                                                        containerSpecifier:container key:key] autorelease];
}

static BOOL failed(NSScriptObjectSpecifier *specifier, NSInteger number, NSScriptObjectSpecifier *where)
{
    return [specifier evaluationErrorNumber] == number && [specifier evaluationErrorSpecifier] == where;
}

static void testEvaluation(void)
{
    NSScriptExecutionContext *context = [NSScriptExecutionContext sharedScriptExecutionContext];
    OSDoc *doc = [[[OSDoc alloc] init] autorelease];
    doc->shapes = [NSArray arrayWithObjects:@"a", @"b", @"c", nil];
    doc->title = @"one";
    OSDoc *other = [[[OSDoc alloc] init] autorelease];
    OSRoot *root = [[[OSRoot alloc] init] autorelease];
    root->documents = [NSArray arrayWithObjects:doc, other, nil];
    root->front = doc;

    NSPropertySpecifier *front = property(nil, @"front");
    NSPropertySpecifier *title = property(front, @"title");
    CHECK([title objectsByEvaluatingSpecifier] == nil, @"no top level object");
    CHECK(failed(front, NSNoTopLevelContainersSpecifierError, front), @"the top specifier's error");
    CHECK(failed(title, NSContainerSpecifierError, front), @"the container that failed");

    [context setTopLevelObject:root];
    CHECK([[title objectsByEvaluatingSpecifier] isEqual:@"one"], @"nested specifiers");
    CHECK(failed(title, NSNoSpecifierError, nil) && failed(front, NSNoSpecifierError, nil), @"errors are cleared");
    CHECK([property(front, @"shapes") objectsByEvaluatingSpecifier] == doc->shapes, @"every element");

    NSPropertySpecifier *unknown = property(front, @"noSuchKey");
    CHECK([unknown objectsByEvaluatingSpecifier] == nil, @"unknown key");
    CHECK(failed(unknown, NSUnknownKeySpecifierError, unknown), @"unknown key error");
    CHECK([property(front, nil) objectsByEvaluatingSpecifier] == nil, @"nil key");
    CHECK([property(unknown, @"title") objectsByEvaluatingSpecifier] == nil, @"failed container");

    root->front = nil;
    CHECK([title objectsByEvaluatingSpecifier] == nil && failed(title, NSContainerSpecifierError, front),
          @"a container without a value");
    root->front = doc;

    CHECK([title objectsByEvaluatingWithContainers:nil] == nil
          && failed(title, NSNoTopLevelContainersSpecifierError, title), @"nil containers");
    NSArray *nested = [NSArray arrayWithObjects:doc, [NSArray arrayWithObjects:other, [NSNull null], nil], nil];
    NSArray *titles = [NSArray arrayWithObjects:@"one", [NSArray arrayWithObjects:[NSNull null], [NSNull null], nil], nil];
    CHECK([[title objectsByEvaluatingWithContainers:nested] isEqual:titles], @"nested arrays, NSNull for nil");

    NSScriptObjectSpecifier *tested = [[[NSPropertySpecifier alloc] initWithContainerClassDescription:docDescription
        containerSpecifier:nil key:@"title"] autorelease];
    [tested setContainerIsObjectBeingTested:YES];
    [context setObjectBeingTested:doc];
    CHECK([[tested objectsByEvaluatingSpecifier] isEqual:@"one"], @"object being tested");
    [tested setContainerIsObjectBeingTested:NO];
    [tested setContainerIsRangeContainerObject:YES];
    [context setRangeContainerObject:doc];
    CHECK([[tested objectsByEvaluatingSpecifier] isEqual:@"one"], @"range container object");
    [context setObjectBeingTested:nil];
    [context setRangeContainerObject:nil];

    NSPropertySpecifier *shapes = property(front, @"shapes");
    NSNumber *zero = [NSNumber numberWithInt:0], *two = [NSNumber numberWithInt:2];
    doc->chosen = [NSArray arrayWithObject:two];
    CHECK([[shapes objectsByEvaluatingSpecifier] isEqual:@"c"], @"one chosen element");
    doc->chosen = [NSArray arrayWithObjects:two, zero, nil];
    CHECK(([[shapes objectsByEvaluatingSpecifier] isEqual:[NSArray arrayWithObjects:@"c", @"a", nil]]), @"two");
    doc->chosen = [NSArray arrayWithObject:[NSNumber numberWithInt:-1]];
    CHECK([shapes objectsByEvaluatingSpecifier] == doc->shapes, @"-1 is every element");
    doc->chosen = [NSArray array];
    CHECK([shapes objectsByEvaluatingSpecifier] == nil && failed(shapes, NSInvalidIndexSpecifierError, shapes),
          @"no element chosen");
    doc->chosen = [NSArray arrayWithObject:[NSNumber numberWithInt:3]];
    CHECK([shapes objectsByEvaluatingSpecifier] == nil && failed(shapes, NSInternalSpecifierError, shapes),
          @"a chosen index outside the collection");
    doc->chosen = nil;

    OSOverride *override = [[[OSOverride alloc] initWithContainerSpecifier:front key:@"shapes"] autorelease];
    override->answers = 2;
    override->answer[0] = 1;
    override->answer[1] = 2;
    CHECK(([[override objectsByEvaluatingSpecifier] isEqual:[NSArray arrayWithObjects:@"b", @"c", nil]]),
          @"an override of the primitive method");
    override->answers = 0;
    CHECK([override objectsByEvaluatingSpecifier] == nil, @"the override matches nothing");

    [title setEvaluationErrorNumber:NSOperationNotSupportedForKeySpecifierError];
    CHECK(failed(title, NSOperationNotSupportedForKeySpecifierError, title), @"a set error number");
    [context setTopLevelObject:nil];
}

static NSIndexSpecifier *atIndex(NSScriptObjectSpecifier *container, NSString *key, NSInteger index)
{
    return [[[NSIndexSpecifier alloc] initWithContainerClassDescription:containerDescription(container)
        containerSpecifier:container key:key index:index] autorelease];
}

static void testIndex(void)
{
    NSScriptExecutionContext *context = [NSScriptExecutionContext sharedScriptExecutionContext];
    OSDoc *doc = [[[OSDoc alloc] init] autorelease];
    doc->shapes = [NSArray arrayWithObjects:@"a", @"b", @"c", nil];
    doc->title = @"one";
    OSRoot *root = [[[OSRoot alloc] init] autorelease];
    root->documents = [NSArray arrayWithObject:doc];
    [context setTopLevelObject:root];

    NSIndexSpecifier *first = atIndex(nil, @"documents", 0);
    CHECK([first index] == 0 && [first objectsByEvaluatingSpecifier] == doc, @"the first element");
    NSIndexSpecifier *shape = atIndex(first, @"shapes", 1);
    CHECK([[shape objectsByEvaluatingSpecifier] isEqual:@"b"] && [first childSpecifier] == shape, @"nested");
    [shape setIndex:-1];
    CHECK([shape index] == -1 && [[shape objectsByEvaluatingSpecifier] isEqual:@"c"], @"the last element");
    [shape setIndex:-3];
    CHECK([[shape objectsByEvaluatingSpecifier] isEqual:@"a"], @"the first from the end");

    NSInteger indices[] = { 3, -4 };
    for (int i = 0; i < 2; i++) {
        [shape setIndex:indices[i]];
        CHECK([shape objectsByEvaluatingSpecifier] == nil && failed(shape, NSInvalidIndexSpecifierError, shape),
              @"out of range");
    }
    NSIndexSpecifier *unknown = atIndex(nil, @"noSuchKey", 0);
    CHECK([unknown objectsByEvaluatingSpecifier] == nil && failed(unknown, NSUnknownKeySpecifierError, unknown),
          @"unknown key");
    CHECK([[atIndex(first, @"title", 0) objectsByEvaluatingSpecifier] isEqual:@"one"], @"a sole object");
    CHECK([atIndex(first, @"title", 1) objectsByEvaluatingSpecifier] == nil, @"past a sole object");

    doc->chosen = [NSArray arrayWithObject:[NSNumber numberWithInt:2]];
    [shape setIndex:0];
    CHECK([[shape objectsByEvaluatingSpecifier] isEqual:@"c"], @"the container's choice comes first");
    doc->chosen = nil;

    OSDoc *empty = [[[OSDoc alloc] init] autorelease];
    root->documents = [NSArray arrayWithObjects:doc, empty, nil];
    NSArray *nulls = [NSArray arrayWithObjects:[NSNull null], [NSNull null], nil];
    NSIndexSpecifier *ninth = atIndex(property(nil, @"documents"), @"shapes", 9);
    CHECK([[ninth objectsByEvaluatingSpecifier] isEqual:nulls]
          && failed(ninth, NSInvalidIndexSpecifierError, ninth), @"shape 9 of every document");
    NSPropertySpecifier *titled = property(ninth, @"title");
    CHECK([[titled objectsByEvaluatingSpecifier] isEqual:nulls]
          && failed(titled, NSInvalidIndexSpecifierError, ninth), @"title of shape 9 of every document");
    NSIndexSpecifier *second = atIndex(property(nil, @"documents"), @"shapes", 1);
    NSArray *partly = [NSArray arrayWithObjects:@"b", [NSNull null], nil];
    CHECK([[second objectsByEvaluatingSpecifier] isEqual:partly]
          && failed(second, NSInvalidIndexSpecifierError, second), @"only one document has a second shape");
    [context setTopLevelObject:nil];
}

// An element that fails leaves NSNull in its place, and the first failure is reported all the way out.
static void testPartialFailure(void)
{
    NSScriptExecutionContext *context = [NSScriptExecutionContext sharedScriptExecutionContext];
    OSDoc *doc = [[[OSDoc alloc] init] autorelease];
    doc->shapes = [NSArray arrayWithObject:@"a"];
    OSDoc *bare = [[[OSDoc alloc] init] autorelease];
    bare->chosen = [NSArray array];
    OSRoot *root = [[[OSRoot alloc] init] autorelease];
    root->documents = [NSArray arrayWithObjects:bare, doc, nil];
    [context setTopLevelObject:root];

    NSPropertySpecifier *shapes = property(property(nil, @"documents"), @"shapes");
    NSArray *expected = [NSArray arrayWithObjects:[NSNull null], doc->shapes, nil];
    CHECK([[shapes objectsByEvaluatingSpecifier] isEqual:expected], @"NSNull for the element that failed");
    CHECK(failed(shapes, NSInvalidIndexSpecifierError, shapes), @"a result with an error");
    NSPropertySpecifier *outer = property(shapes, @"description");
    CHECK([outer objectsByEvaluatingSpecifier] != nil && failed(outer, NSInvalidIndexSpecifierError, shapes),
          @"the outer specifier keeps the first failure");

    // Two different failures in one evaluation: the first one is kept.
    NSObject *keyless = [[[NSObject alloc] init] autorelease];
    NSArray *nulls = [NSArray arrayWithObjects:[NSNull null], [NSNull null], nil];
    NSPropertySpecifier *both = property(property(nil, @"front"), @"shapes");
    CHECK(([[both objectsByEvaluatingWithContainers:[NSArray arrayWithObjects:keyless, bare, nil]] isEqual:nulls]
          && failed(both, NSUnknownKeySpecifierError, both)), @"the unknown key came first");
    CHECK(([[both objectsByEvaluatingWithContainers:[NSArray arrayWithObjects:bare, keyless, nil]] isEqual:nulls]
          && failed(both, NSInvalidIndexSpecifierError, both)), @"the empty answer came first");

    NSPropertySpecifier *unknown = property(shapes, @"noSuchKey");
    NSArray *lost = [NSArray arrayWithObjects:[NSNull null], [NSArray arrayWithObject:[NSNull null]], nil];
    CHECK([[unknown objectsByEvaluatingSpecifier] isEqual:lost], @"an unknown key after a partial failure");
    CHECK(failed(unknown, NSInvalidIndexSpecifierError, shapes), @"the container failed before the unknown key");
    [context setTopLevelObject:nil];
}

// The failing container is retained for as long as the receiver reports it.
static void testErrorLifetime(void)
{
    NSScriptExecutionContext *context = [NSScriptExecutionContext sharedScriptExecutionContext];
    [context setTopLevelObject:[[[OSRoot alloc] init] autorelease]];
    NSPropertySpecifier *bad = property(nil, @"noSuchKey");
    CHECK([bad objectsByEvaluatingSpecifier] == nil && [bad retainCount] == 1, @"its own error retains nothing");
    NSPropertySpecifier *inner = property(bad, @"title");
    CHECK([inner objectsByEvaluatingSpecifier] == nil && [bad retainCount] == 3, @"container and error");
    [inner setContainerSpecifier:nil];
    CHECK([bad retainCount] == 2 && [inner evaluationErrorSpecifier] == bad, @"still reported");
    [inner objectsByEvaluatingSpecifier];
    CHECK([bad retainCount] == 1, @"released by the next evaluation");

    inner = [[NSPropertySpecifier alloc] initWithContainerClassDescription:docDescription
        containerSpecifier:bad key:@"title"];
    [inner objectsByEvaluatingSpecifier];
    [inner release];
    CHECK([bad retainCount] == 1, @"released with the receiver");
    [context setTopLevelObject:nil];
}

// The forms Darling has not written yet, so not for macOS.
static void testUnfinishedForms(void)
{
    OSDoc *doc = [[[OSDoc alloc] init] autorelease];
    doc->shapes = [NSArray arrayWithObject:@"a"];
    NSArray *classes = [NSArray arrayWithObjects:[NSMiddleSpecifier class], [NSRandomSpecifier class],
        [NSRangeSpecifier class], [NSRelativeSpecifier class], [NSWhoseSpecifier class], nil];
    for (Class class in classes) {
        NSScriptObjectSpecifier *specifier = [[[class alloc] initWithContainerClassDescription:docDescription
            containerSpecifier:nil key:@"shapes"] autorelease];
        CHECK([specifier objectsByEvaluatingWithContainers:doc] == nil
              && failed(specifier, NSInternalSpecifierError, specifier), NSStringFromClass(class));
    }
    CHECK([NSPositionalSpecifier instanceMethodForSelector:@selector(objectSpecifier)]
          != [NSObject instanceMethodForSelector:@selector(objectSpecifier)], @"positional keeps its own stub");
    CHECK([[[[NSPositionalSpecifier alloc] init] autorelease] objectSpecifier] == nil, @"and answers nil");
}

int main(void)
{
    @autoreleasepool {
        @try {
            testExecutionContext();
            testContainment();
            declareFixtures();
            testEvaluation();
            testPartialFailure();
            testErrorLifetime();
            testUnfinishedForms();
            testIndex();
        } @catch (NSException *e) {
            CHECK(NO, [e description]);
        }
    }
    printf("%s fails=%d\n", fails ? "FAILED" : "PASSED", fails);
    return fails != 0;
}
