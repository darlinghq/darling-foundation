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
    CHECK(failed(title, NSNoTopLevelContainersSpecifierError, front), @"the container that failed");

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
          && failed(ninth, NSNoSpecifierError, nil), @"shape 9 of every document");
    NSPropertySpecifier *titled = property(ninth, @"title");
    CHECK([[titled objectsByEvaluatingSpecifier] isEqual:nulls]
          && failed(titled, NSNoSpecifierError, nil), @"title of shape 9 of every document");
    NSIndexSpecifier *second = atIndex(property(nil, @"documents"), @"shapes", 1);
    NSArray *partly = [NSArray arrayWithObjects:@"b", [NSNull null], nil];
    CHECK([[second objectsByEvaluatingSpecifier] isEqual:partly]
          && failed(second, NSNoSpecifierError, nil), @"only one document has a second shape");
    [context setTopLevelObject:nil];
}

// Elements found by their properties, and a container with the two scripting accessors.
@interface OSItem : NSObject
{
@public
    NSString *name;
    NSString *label;
    id uniqueID;
}
@end
@implementation OSItem
@end

@interface OSBin : NSObject
{
@public
    NSArray *items;
}
@end
@implementation OSBin
- (NSArray *)items { return items; }
@end

@interface OSAccessorBin : OSBin
{
@public
    NSArray *chosen;
}
@end
@implementation OSAccessorBin
- (id)valueInItemsWithName:(NSString *)name { return [name isEqual:@"made"] ? @"by name" : nil; }
- (id)valueInItemsWithUniqueID:(id)uniqueID { return [uniqueID isEqual:@"made"] ? @"by ID" : nil; }
- (NSArray *)indicesOfObjectsByEvaluatingObjectSpecifier:(NSScriptObjectSpecifier *)specifier
{
    return chosen;
}
@end

static void testNameAndUniqueID(void)
{
    OSItem *a = [[[OSItem alloc] init] autorelease], *b = [[[OSItem alloc] init] autorelease];
    a->name = @"first";
    a->uniqueID = [NSNumber numberWithInt:7];
    b->name = @"second";
    b->label = @"labelled";
    b->uniqueID = @"seven";
    OSBin *bin = [[[OSBin alloc] init] autorelease];
    bin->items = [NSArray arrayWithObjects:a, b, nil];
    declare(@"OSItem", [NSDictionary dictionary]);
    NSScriptClassDescription *plain = declare(@"OSBin", [NSDictionary dictionaryWithObject:@"OSItem" forKey:@"items"]);

    NSMutableString *wanted = [NSMutableString stringWithString:@"second"];
    NSNameSpecifier *byName = [[[NSNameSpecifier alloc] initWithContainerClassDescription:plain
        containerSpecifier:nil key:@"items" name:wanted] autorelease];
    [wanted setString:@"other"];
    CHECK([[byName name] isEqual:@"second"] && [byName objectsByEvaluatingWithContainers:bin] == b, @"by name");
    [byName setName:@"third"];
    CHECK([byName objectsByEvaluatingWithContainers:bin] == nil
          && failed(byName, NSInternalSpecifierError, byName), @"unknown name");
    [byName setName:nil];
    CHECK([byName name] == nil && [byName objectsByEvaluatingWithContainers:bin] == nil, @"nil name");
    [byName setKey:@"noSuchKey"];
    [byName setName:@"first"];
    CHECK([byName objectsByEvaluatingWithContainers:bin] == nil
          && failed(byName, NSUnknownKeySpecifierError, byName), @"unknown key");

    NSUniqueIDSpecifier *byID = [[[NSUniqueIDSpecifier alloc] initWithContainerClassDescription:plain
        containerSpecifier:nil key:@"items" uniqueID:[NSNumber numberWithInt:7]] autorelease];
    CHECK([byID objectsByEvaluatingWithContainers:bin] == a, @"by number");
    [byID setUniqueID:@"seven"];
    CHECK([[byID uniqueID] isEqual:@"seven"] && [byID objectsByEvaluatingWithContainers:bin] == b, @"by string");
    [byID setUniqueID:nil];
    CHECK([byID objectsByEvaluatingWithContainers:bin] == nil, @"nil unique ID");

    // The class description says which key holds the name.
    NSDictionary *label = [NSDictionary dictionaryWithObjectsAndKeys:@"NSString", @"Type", @"pnam", @"AppleEventCode", nil];
    NSDictionary *declaration = [NSDictionary dictionaryWithObjectsAndKeys:@"cite", @"AppleEventCode",
        [NSDictionary dictionaryWithObject:label forKey:@"label"], @"Attributes", nil];
    [[[NSScriptClassDescription alloc] initWithSuiteName:@"OSSuite" className:@"OSLabelled" dictionary:declaration] release];
    NSScriptClassDescription *binDescription = describe(@"OSLabelledBin", @"cbin", @"items", @"OSLabelled");
    byName = [[[NSNameSpecifier alloc] initWithContainerClassDescription:binDescription
        containerSpecifier:nil key:@"items" name:@"labelled"] autorelease];
    CHECK([byName objectsByEvaluatingWithContainers:bin] == b, @"the key declared with 'pnam'");

    OSAccessorBin *accessorBin = [[[OSAccessorBin alloc] init] autorelease];
    accessorBin->items = bin->items;
    NSNameSpecifier *asked = [[[NSNameSpecifier alloc] initWithContainerClassDescription:plain
        containerSpecifier:nil key:@"items" name:@"made"] autorelease];
    CHECK([[asked objectsByEvaluatingWithContainers:accessorBin] isEqual:@"by name"], @"the name accessor comes first");
    [asked setName:@"second"];
    CHECK([asked objectsByEvaluatingWithContainers:accessorBin] == b, @"a nil accessor goes on to the search");
    accessorBin->chosen = [NSArray arrayWithObject:[NSNumber numberWithInt:0]];
    CHECK([asked objectsByEvaluatingWithContainers:accessorBin] == a, @"with the container hook before it");
    accessorBin->chosen = [NSArray array];
    CHECK([asked objectsByEvaluatingWithContainers:accessorBin] == nil
          && failed(asked, NSInternalSpecifierError, asked), @"and nothing found at all");
    accessorBin->chosen = nil;
    [byID setUniqueID:@"made"];
    CHECK([[byID objectsByEvaluatingWithContainers:accessorBin] isEqual:@"by ID"], @"the unique ID accessor");
    [byID setUniqueID:@"seven"];
    CHECK([byID objectsByEvaluatingWithContainers:accessorBin] == b, @"by ID after a nil accessor");

    bin->items = [NSArray arrayWithObjects:[[[OSShape alloc] init] autorelease], a, nil];
    [asked setName:@"first"];
    CHECK([asked objectsByEvaluatingWithContainers:bin] == a, @"an element without the name key is passed over");
}

// Writes what a damaged or hostile archive could hold under the implementation's own keys, so this part of
// the test does not run on macOS.
@interface OSForged : NSObject <NSCoding>
{
@public
    NSString *key;
    id value;
    BOOL positioned; // also write the position a relative specifier needs
}
@end
@implementation OSForged
- (id)initWithCoder:(NSCoder *)coder { return [self init]; }
- (void)encodeWithCoder:(NSCoder *)coder
{
    [coder encodeObject:value forKey:key];
    if (positioned)
        [coder encodeInteger:NSRelativeAfter forKey:@"DSPosition"];
}
@end

static id unarchived(id object)
{
    NSData *data = [NSKeyedArchiver archivedDataWithRootObject:object];
    return [NSKeyedUnarchiver unarchiveObjectWithData:data];
}

// Unarchives a forged object graph as the given specifier class.
static id unforged(NSString *className, OSForged *object)
{
    NSMutableData *data = [NSMutableData data];
    NSKeyedArchiver *archiver = [[[NSKeyedArchiver alloc] initForWritingWithMutableData:data] autorelease];
    [archiver setClassName:className forClass:[OSForged class]];
    [archiver encodeObject:object forKey:NSKeyedArchiveRootObjectKey];
    [archiver finishEncoding];
    @try {
        return [NSKeyedUnarchiver unarchiveObjectWithData:data];
    } @catch (NSException *e) {
        return nil; // a coder that enforces classes raises instead
    }
}

static id forged(NSString *className, NSString *key, id value)
{
    OSForged *object = [[[OSForged alloc] init] autorelease];
    object->key = key;
    object->value = value;
    return unforged(className, object);
}

static void testCoding(void)
{
    NSScriptClassDescription *doc = describe(@"OSCoded", @"docu", @"shapes", @"OSShape");
    CHECK([NSIndexSpecifier supportsSecureCoding] && [NSNameSpecifier supportsSecureCoding]
          && [NSUniqueIDSpecifier supportsSecureCoding] && [NSPropertySpecifier supportsSecureCoding], @"secure");

    NSNameSpecifier *outer = [[[NSNameSpecifier alloc] initWithContainerClassDescription:doc
        containerSpecifier:nil key:@"documents" name:@"letter"] autorelease];
    NSIndexSpecifier *inner = [[[NSIndexSpecifier alloc] initWithContainerClassDescription:doc
        containerSpecifier:outer key:@"shapes" index:-2] autorelease];
    [inner setContainerIsObjectBeingTested:YES];
    NSIndexSpecifier *copy = unarchived(inner);
    CHECK([copy isKindOfClass:[NSIndexSpecifier class]] && [copy index] == -2, @"index");
    CHECK([[copy key] isEqual:@"shapes"] && [copy containerClassDescription] == doc, @"key and class description");
    CHECK([copy containerIsObjectBeingTested] && ![copy containerIsRangeContainerObject], @"flags");
    NSNameSpecifier *container = (NSNameSpecifier *)[copy containerSpecifier];
    CHECK([container isKindOfClass:[NSNameSpecifier class]] && [[container name] isEqual:@"letter"], @"container");
    CHECK([container childSpecifier] == copy && [container containerSpecifier] == nil, @"the child link");

    NSUniqueIDSpecifier *byID = [[[NSUniqueIDSpecifier alloc] initWithContainerClassDescription:nil
        containerSpecifier:nil key:@"items" uniqueID:[NSNumber numberWithInt:7]] autorelease];
    [byID setContainerIsRangeContainerObject:YES];
    NSUniqueIDSpecifier *decoded = unarchived(byID);
    CHECK([[decoded uniqueID] isEqual:[NSNumber numberWithInt:7]] && [decoded containerClassDescription] == nil,
          @"number ID");
    CHECK([decoded containerIsRangeContainerObject], @"range flag");
    [byID setUniqueID:@"seven"];
    CHECK([[(NSUniqueIDSpecifier *)unarchived(byID) uniqueID] isEqual:@"seven"], @"string ID");
    [byID setUniqueID:nil];
    CHECK([(NSUniqueIDSpecifier *)unarchived(byID) uniqueID] == nil, @"nil ID");
    CHECK([[(NSPropertySpecifier *)unarchived(property(nil, @"front")) key] isEqual:@"front"], @"property");

    NSArray *wrong = [NSArray arrayWithObject:@"wrong"];
    CHECK(forged(@"NSNameSpecifier", @"DSName", wrong) == nil, @"a name that is not a string");
    CHECK(forged(@"NSUniqueIDSpecifier", @"DSUniqueID", wrong) == nil, @"an ID of the wrong class");
    CHECK(forged(@"NSPropertySpecifier", @"DSKey", wrong) == nil, @"a key that is not a string");
    CHECK(forged(@"NSPropertySpecifier", @"DSContainer", @"text") == nil, @"a container that is no specifier");
    CHECK(forged(@"NSPropertySpecifier", @"DSClassName", @"OSNotRegistered") == nil, @"unknown class description");
    CHECK(forged(@"NSRelativeSpecifier", @"DSKey", @"shapes") == nil, @"a relative specifier without a position");
}

// An element that fails leaves NSNull in its place, and no error is reported.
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
    CHECK(failed(shapes, NSNoSpecifierError, nil), @"a result without an error");
    NSPropertySpecifier *outer = property(shapes, @"description");
    CHECK([outer objectsByEvaluatingSpecifier] != nil && failed(outer, NSNoSpecifierError, nil),
          @"nor does the outer specifier report one");

    // Two different failures in one evaluation.
    NSObject *keyless = [[[NSObject alloc] init] autorelease];
    NSArray *nulls = [NSArray arrayWithObjects:[NSNull null], [NSNull null], nil];
    NSPropertySpecifier *both = property(property(nil, @"front"), @"shapes");
    CHECK(([[both objectsByEvaluatingWithContainers:[NSArray arrayWithObjects:keyless, bare, nil]] isEqual:nulls]
          && failed(both, NSNoSpecifierError, nil)), @"an unknown key and an empty answer");
    CHECK(([[both objectsByEvaluatingWithContainers:[NSArray arrayWithObjects:bare, keyless, nil]] isEqual:nulls]
          && failed(both, NSNoSpecifierError, nil)), @"an empty answer and an unknown key");

    NSPropertySpecifier *unknown = property(shapes, @"noSuchKey");
    NSArray *lost = [NSArray arrayWithObjects:[NSNull null], [NSArray arrayWithObject:[NSNull null]], nil];
    CHECK([[unknown objectsByEvaluatingSpecifier] isEqual:lost], @"an unknown key after a partial failure");
    CHECK(failed(unknown, NSNoSpecifierError, nil), @"an unknown key in every container");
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

static void testMiddleAndRandom(void)
{
    OSDoc *doc = [[[OSDoc alloc] init] autorelease];
    doc->shapes = [NSArray arrayWithObjects:@"a", @"b", @"c", nil];
    doc->title = @"one";
    NSMiddleSpecifier *middle = [[[NSMiddleSpecifier alloc] initWithContainerClassDescription:docDescription
        containerSpecifier:nil key:@"shapes"] autorelease];
    CHECK([[middle objectsByEvaluatingWithContainers:doc] isEqual:@"b"], @"the middle of three");
    doc->shapes = [NSArray arrayWithObjects:@"a", @"b", @"c", @"d", nil];
    CHECK([[middle objectsByEvaluatingWithContainers:doc] isEqual:@"b"], @"the middle of four");

    NSRandomSpecifier *any = [[[NSRandomSpecifier alloc] initWithContainerClassDescription:docDescription
        containerSpecifier:nil key:@"shapes"] autorelease];
    NSMutableSet *seen = [NSMutableSet set];
    for (int i = 0; i < 1000; i++)
        [seen addObject:[any objectsByEvaluatingWithContainers:doc]];
    CHECK([seen isEqual:[NSSet setWithArray:doc->shapes]], @"every element can be picked, and nothing else");

    doc->shapes = [NSArray array];
    CHECK([middle objectsByEvaluatingWithContainers:doc] == nil
          && failed(middle, -1730, middle), @"no middle of nothing");
    CHECK([any objectsByEvaluatingWithContainers:doc] == nil && failed(any, -1730, any),
          @"nothing to pick");
    [middle setKey:@"title"];
    [any setKey:@"title"];
    CHECK([[middle objectsByEvaluatingWithContainers:doc] isEqual:@"one"], @"the middle of a sole object");
    CHECK([[any objectsByEvaluatingWithContainers:doc] isEqual:@"one"], @"a sole object at random");
    [any setKey:@"noSuchKey"];
    CHECK([any objectsByEvaluatingWithContainers:doc] == nil && failed(any, NSUnknownKeySpecifierError, any),
          @"unknown key");
}

static id securelyUnarchived(id object);

// An end of a range, naming an element of the range's own container.
static NSIndexSpecifier *rangeEnd(NSInteger index)
{
    NSIndexSpecifier *end = [[[NSIndexSpecifier alloc] initWithContainerClassDescription:docDescription
        containerSpecifier:nil key:@"shapes" index:index] autorelease];
    [end setContainerIsRangeContainerObject:YES];
    return end;
}

static void testRange(void)
{
    NSScriptExecutionContext *context = [NSScriptExecutionContext sharedScriptExecutionContext];
    OSDoc *doc = [[[OSDoc alloc] init] autorelease];
    doc->shapes = [NSArray arrayWithObjects:@"a", @"b", @"c", @"d", nil];
    doc->title = @"one";
    NSIndexSpecifier *start = rangeEnd(1), *end = rangeEnd(2);
    NSRangeSpecifier *range = [[[NSRangeSpecifier alloc] initWithContainerClassDescription:docDescription
        containerSpecifier:nil key:@"shapes" startSpecifier:start endSpecifier:end] autorelease];
    CHECK([range startSpecifier] == start && [range endSpecifier] == end, @"the ends");
    NSArray *middle = [NSArray arrayWithObjects:@"b", @"c", nil];
    CHECK([[range objectsByEvaluatingWithContainers:doc] isEqual:middle], @"from one end to the other");
    CHECK([context rangeContainerObject] == nil, @"the context is put back");
    [range setStartSpecifier:end];
    [range setEndSpecifier:start];
    CHECK([[range objectsByEvaluatingWithContainers:doc] isEqual:middle], @"reversed ends");
    [range setEndSpecifier:end];
    CHECK([[range objectsByEvaluatingWithContainers:doc] isEqual:@"c"], @"equal ends give the object");

    [range setStartSpecifier:start];
    [range setEndSpecifier:nil];
    CHECK([range objectsByEvaluatingWithContainers:doc] == nil
          && failed(range, NSInternalSpecifierError, range), @"a missing end");
    NSIndexSpecifier *ninth = rangeEnd(9);
    [range setEndSpecifier:ninth];
    CHECK([range objectsByEvaluatingWithContainers:doc] == nil
          && failed(range, NSInvalidIndexSpecifierError, ninth), @"an end out of range");
    [ninth setKey:@"noSuchKey"];
    CHECK([range objectsByEvaluatingWithContainers:doc] == nil
          && failed(range, NSUnknownKeySpecifierError, ninth), @"an end that fails to evaluate");
    CHECK([context rangeContainerObject] == nil, @"also after a failure");
    NSIndexSpecifier *title = rangeEnd(0);
    [title setKey:@"title"];
    [range setEndSpecifier:title];
    CHECK([range objectsByEvaluatingWithContainers:doc] == nil
          && failed(range, NSInvalidIndexSpecifierError, range), @"an end that is not among the elements");

    NSIndexSpecifier *tested = rangeEnd(3);
    [tested setContainerIsRangeContainerObject:NO];
    [tested setContainerIsObjectBeingTested:YES];
    [context setObjectBeingTested:doc];
    [range setEndSpecifier:tested];
    CHECK(([[range objectsByEvaluatingWithContainers:doc] isEqual:[NSArray arrayWithObjects:@"b", @"c", @"d", nil]]),
          @"an end in the object being tested");
    [context setObjectBeingTested:nil];

    OSRoot *root = [[[OSRoot alloc] init] autorelease];
    root->front = doc;
    [context setTopLevelObject:root];
    [context setRangeContainerObject:root];
    [range setEndSpecifier:atIndex(property(nil, @"front"), @"shapes", 2)];
    CHECK([[range objectsByEvaluatingWithContainers:doc] isEqual:middle], @"an end with its own container");
    CHECK([context rangeContainerObject] == root, @"the outer range container is put back");
    [context setRangeContainerObject:nil];
    [context setTopLevelObject:nil];

    [range setEndSpecifier:end];
    [range setKey:@"noSuchKey"];
    CHECK([range objectsByEvaluatingWithContainers:doc] == nil
          && failed(range, NSUnknownKeySpecifierError, range), @"unknown key");
    [range setKey:@"shapes"];
    CHECK([NSRangeSpecifier supportsSecureCoding], @"secure");
    CHECK([[securelyUnarchived(range) objectsByEvaluatingWithContainers:doc] isEqual:middle], @"an archived range");
}

// Answers with new objects on each call, as accessors for words and paragraphs do.
@interface OSFresh : OSDoc
@end
@implementation OSFresh
- (NSArray *)shapes
{
    return [NSArray arrayWithObjects:[[@"a" mutableCopy] autorelease], [[@"b" mutableCopy] autorelease], [[@"c" mutableCopy] autorelease], nil];
}
@end

@interface OSRaising : NSIndexSpecifier
@end
@implementation OSRaising
- (NSInteger *)indicesOfObjectsByEvaluatingWithContainer:(id)container count:(NSInteger *)count
{
    [NSException raise:NSGenericException format:@"no answer"];
    return NULL;
}
@end

static void testRangePlaces(void)
{
    NSScriptExecutionContext *context = [NSScriptExecutionContext sharedScriptExecutionContext];
    OSDoc *doc = [[[OSDoc alloc] init] autorelease];
    doc->shapes = [NSArray arrayWithObjects:@"a", @"b", @"a", nil];
    NSRangeSpecifier *range = [[[NSRangeSpecifier alloc] initWithContainerClassDescription:docDescription
        containerSpecifier:nil key:@"shapes" startSpecifier:rangeEnd(1) endSpecifier:rangeEnd(2)] autorelease];
    CHECK(([[range objectsByEvaluatingWithContainers:doc] isEqual:[NSArray arrayWithObjects:@"b", @"a", nil]]),
          @"an object that is there twice keeps its place");
    NSArray *all = [NSArray arrayWithObjects:@"a", @"b", @"c", nil];
    OSFresh *fresh = [[[OSFresh alloc] init] autorelease];
    [range setStartSpecifier:rangeEnd(0)];
    CHECK([[range objectsByEvaluatingWithContainers:fresh] isEqual:all], @"new objects on each call");
    NSRangeSpecifier *start = [[[NSRangeSpecifier alloc] initWithContainerClassDescription:docDescription
        containerSpecifier:nil key:@"shapes" startSpecifier:rangeEnd(0) endSpecifier:rangeEnd(1)] autorelease];
    [start setContainerIsRangeContainerObject:YES];
    [range setStartSpecifier:start];
    CHECK([[range objectsByEvaluatingWithContainers:fresh] isEqual:all], @"a range inside a range");
    CHECK([context rangeContainerObject] == nil, @"both put the context back");
    OSRaising *raising = [[[OSRaising alloc] initWithContainerClassDescription:docDescription
        containerSpecifier:nil key:@"shapes" index:0] autorelease];
    [raising setContainerIsRangeContainerObject:YES];
    [range setEndSpecifier:raising];
    [context setRangeContainerObject:context];
    BOOL raised = NO;
    @try {
        [range objectsByEvaluatingWithContainers:fresh];
    } @catch (NSException *e) {
        raised = YES;
    }
    CHECK(raised && [context rangeContainerObject] == context, @"an end that raises");
    [context setRangeContainerObject:nil];
}

static void testRelative(void)
{
    NSScriptExecutionContext *context = [NSScriptExecutionContext sharedScriptExecutionContext];
    OSDoc *doc = [[[OSDoc alloc] init] autorelease];
    doc->shapes = [NSArray arrayWithObjects:@"a", @"b", @"c", nil];
    doc->title = @"one";
    OSRoot *root = [[[OSRoot alloc] init] autorelease];
    root->front = doc;
    [context setTopLevelObject:root];
    NSPropertySpecifier *front = property(nil, @"front");
    NSIndexSpecifier *base = atIndex(front, @"shapes", 1);
    NSRelativeSpecifier *relative = [[[NSRelativeSpecifier alloc] initWithContainerClassDescription:docDescription
        containerSpecifier:front key:@"shapes" relativePosition:NSRelativeBefore baseSpecifier:base] autorelease];
    doc->shapes = [NSArray arrayWithObjects:@"a", @"b", @"a", nil];
    [base setIndex:2];
    CHECK([[relative objectsByEvaluatingSpecifier] isEqual:@"b"], @"the base at its own place, not the first");
    [relative setBaseSpecifier:atIndex(property(nil, @"front"), @"shapes", 2)];
    CHECK([[relative objectsByEvaluatingSpecifier] isEqual:@"b"], @"another specifier for the same container");
    root->front = [[[OSFresh alloc] init] autorelease];
    CHECK([[relative objectsByEvaluatingSpecifier] isEqual:@"b"], @"new objects on each call");
    root->front = doc;
    doc->shapes = [NSArray arrayWithObjects:@"a", @"b", @"c", nil];
    NSRangeSpecifier *run = [[[NSRangeSpecifier alloc] initWithContainerClassDescription:docDescription
        containerSpecifier:front key:@"shapes" startSpecifier:rangeEnd(1) endSpecifier:rangeEnd(2)] autorelease];
    [relative setBaseSpecifier:run];
    CHECK([[relative objectsByEvaluatingSpecifier] isEqual:@"a"], @"before the first of several");
    [relative setBaseSpecifier:base];
    [base setIndex:1];
    CHECK([relative relativePosition] == NSRelativeBefore && [relative baseSpecifier] == base, @"accessors");
    CHECK([[relative objectsByEvaluatingSpecifier] isEqual:@"a"], @"the one before");
    [relative setRelativePosition:NSRelativeAfter];
    CHECK([[relative objectsByEvaluatingSpecifier] isEqual:@"c"], @"the one after");
    CHECK([[securelyUnarchived(relative) objectsByEvaluatingSpecifier] isEqual:@"c"], @"archived");

    [base setIndex:2];
    CHECK([relative objectsByEvaluatingSpecifier] == nil
          && failed(relative, NSInvalidIndexSpecifierError, relative), @"nothing after the last");
    [base setIndex:0];
    [relative setRelativePosition:NSRelativeBefore];
    CHECK([relative objectsByEvaluatingSpecifier] == nil
          && failed(relative, NSInvalidIndexSpecifierError, relative), @"nothing before the first");
    [base setIndex:9];
    CHECK([relative objectsByEvaluatingSpecifier] == nil && failed(relative, NSInvalidIndexSpecifierError, base),
          @"a base that fails to evaluate");
    [relative setBaseSpecifier:property(front, @"title")];
    CHECK([relative objectsByEvaluatingSpecifier] == nil
          && failed(relative, NSInvalidIndexSpecifierError, relative), @"a base under another key");
    [relative setBaseSpecifier:nil];
    CHECK([relative objectsByEvaluatingSpecifier] == nil
          && failed(relative, NSInternalSpecifierError, relative), @"no base");

    [relative setBaseSpecifier:property(front, @"shapes")];
    [relative setRelativePosition:NSRelativeAfter];
    CHECK([relative objectsByEvaluatingSpecifier] == nil, @"after several means after the last of them");
    [relative setBaseSpecifier:atIndex(front, @"shapes", 1)];
    [relative setRelativePosition:(NSRelativePosition)7];
    CHECK([relative objectsByEvaluatingSpecifier] == nil
          && failed(relative, NSInternalSpecifierError, relative), @"no such position");
    [context setTopLevelObject:nil];
}

// A container that refuses to be unarchived.
@interface OSRefusing : NSPropertySpecifier
@end
@implementation OSRefusing
- (id)initWithCoder:(NSCoder *)coder { [self release]; return nil; }
+ (BOOL)supportsSecureCoding { return YES; }
@end

static id securelyUnarchived(id object)
{
    NSData *data = [NSKeyedArchiver archivedDataWithRootObject:object requiringSecureCoding:YES error:NULL];
    return [NSKeyedUnarchiver unarchivedObjectOfClass:[NSScriptObjectSpecifier class] fromData:data error:NULL];
}

static void testSecureCodingAndRefusals(void)
{
    declareFixtures();
    NSNameSpecifier *outer = [[[NSNameSpecifier alloc] initWithContainerClassDescription:rootDescription
        containerSpecifier:nil key:@"documents" name:@"letter"] autorelease];
    NSIndexSpecifier *middle = [[[NSIndexSpecifier alloc] initWithContainerClassDescription:docDescription
        containerSpecifier:outer key:@"shapes" index:3] autorelease];
    NSUniqueIDSpecifier *inner = [[[NSUniqueIDSpecifier alloc] initWithContainerClassDescription:docDescription
        containerSpecifier:middle key:@"shapes" uniqueID:[NSNumber numberWithInt:7]] autorelease];
    NSUniqueIDSpecifier *copy = securelyUnarchived(inner);
    CHECK([copy isKindOfClass:[NSUniqueIDSpecifier class]] && [[copy uniqueID] intValue] == 7, @"secure ID");
    CHECK([(NSIndexSpecifier *)[copy containerSpecifier] index] == 3, @"secure index");
    CHECK([[(NSNameSpecifier *)[[copy containerSpecifier] containerSpecifier] name] isEqual:@"letter"], @"secure name");
    CHECK([[[copy containerSpecifier] containerSpecifier] containerClassDescription] == rootDescription,
          @"secure class description");

    OSRefusing *refusing = [[[OSRefusing alloc] initWithContainerClassDescription:rootDescription
        containerSpecifier:nil key:@"front"] autorelease];
    NSPropertySpecifier *within = property(refusing, @"title");
    CHECK(unarchived(within) == nil, @"not a top level specifier in place of a lost container");
    CHECK(securelyUnarchived(within) == nil, @"the same with secure coding");
}

// Containers that lead back to where they started. Private keys, so not for macOS.
static void testCycles(void)
{
    for (int length = 1; length <= 3; length++) {
        NSMutableArray *loop = [NSMutableArray array];
        for (int i = 0; i < length; i++) {
            OSForged *object = [[[OSForged alloc] init] autorelease];
            object->key = @"DSContainer";
            [loop addObject:object];
        }
        for (int i = 0; i < length; i++)
            ((OSForged *)[loop objectAtIndex:i])->value = [loop objectAtIndex:(i + 1) % length];
        CHECK(unforged(@"NSPropertySpecifier", [loop objectAtIndex:0]) == nil,
              ([NSString stringWithFormat:@"a loop of %d containers", length]));
    }
    OSForged *ends = [[[OSForged alloc] init] autorelease];
    ends->value = ends;
    for (NSString *key in [NSArray arrayWithObjects:@"DSStart", @"DSEnd", nil]) {
        ends->key = key;
        CHECK(unforged(@"NSRangeSpecifier", ends) == nil, key);
    }
    ends->key = @"DSBase";
    ends->positioned = YES;
    CHECK(unforged(@"NSRelativeSpecifier", ends) == nil, @"a relative specifier that is its own base");
}

@interface OSNamed : NSObject
{
@public
    NSString *name;
}
@end
@implementation OSNamed
- (NSString *)name { return name; }
@end

static NSArray *named(NSString *names)
{
    NSMutableArray *list = [NSMutableArray array];
    for (NSUInteger i = 0; i < [names length]; i++) {
        OSNamed *object = [[[OSNamed alloc] init] autorelease];
        object->name = [names substringWithRange:NSMakeRange(i, 1)];
        [list addObject:object];
    }
    return list;
}

// Two documents, the first with shapes a and b, the second with none.
static OSRoot *twoDocuments(void)
{
    OSDoc *first = [[[OSDoc alloc] init] autorelease], *second = [[[OSDoc alloc] init] autorelease];
    first->shapes = [named(@"ab") retain];
    second->shapes = [[NSArray array] retain];
    OSRoot *root = [[[OSRoot alloc] init] autorelease];
    root->documents = [[NSArray arrayWithObjects:first, second, nil] retain];
    root->front = first;
    [[NSScriptExecutionContext sharedScriptExecutionContext] setTopLevelObject:root];
    return root;
}

static NSScriptObjectSpecifier *document(NSInteger index)
{
    return [[[NSIndexSpecifier alloc] initWithContainerClassDescription:rootDescription containerSpecifier:nil
                                                                    key:@"documents" index:index] autorelease];
}

static NSScriptObjectSpecifier *shapeAt(NSScriptObjectSpecifier *container, NSInteger index)
{
    return [[[NSIndexSpecifier alloc] initWithContainerClassDescription:docDescription containerSpecifier:container
                                                                    key:@"shapes" index:index] autorelease];
}

static NSScriptObjectSpecifier *shapeNamed(NSScriptObjectSpecifier *container, NSString *name)
{
    return [[[NSNameSpecifier alloc] initWithContainerClassDescription:docDescription containerSpecifier:container
                                                                   key:@"shapes" name:name] autorelease];
}

// QUIRK tests, see NSScriptObjectSpecifiers.m: observed on macOS 10.14.4 and 26.7.3.
static void testFailedContainer(void)
{
    twoDocuments();
    NSScriptObjectSpecifier *container = document(7), *child = shapeAt(container, 0);
    CHECK([child objectsByEvaluatingSpecifier] == nil && failed(child, NSInvalidIndexSpecifierError, container),
          @"the container's own error number");
}

static void testSeveralContainers(void)
{
    twoDocuments();
    NSScriptObjectSpecifier *all = property(nil, @"documents");
    NSScriptObjectSpecifier *first = shapeAt(all, 0);
    NSArray *result = [first objectsByEvaluatingSpecifier];
    CHECK([result count] == 2 && [result objectAtIndex:1] == [NSNull null] && [first evaluationErrorNumber] == 0,
          @"an index leaves NSNull and no error");
    NSScriptObjectSpecifier *a = shapeNamed(all, @"a");
    CHECK([a objectsByEvaluatingSpecifier] == nil && [a evaluationErrorNumber] == NSInternalSpecifierError,
          @"a name fails as a whole");
}

static void testWhoseForms(void)
{
    OSRoot *root = twoDocuments();
    NSArray *shapes = [[root->documents objectAtIndex:0] shapes];
    NSPropertySpecifier *shapeName = [[[NSPropertySpecifier alloc]
        initWithContainerClassDescription:docDescription containerSpecifier:nil key:@"name"] autorelease];
    [shapeName setContainerIsObjectBeingTested:YES];
    NSScriptWhoseTest *test = [[[NSSpecifierTest alloc] initWithObjectSpecifier:shapeName
        comparisonOperator:NSEqualToComparison testObject:@"B"] autorelease];
    NSWhoseSpecifier *every = [[[NSWhoseSpecifier alloc] initWithContainerClassDescription:docDescription
        containerSpecifier:document(0) key:@"shapes" test:test] autorelease];
    CHECK([[every objectsByEvaluatingSpecifier] isEqual:[NSArray arrayWithObject:[shapes objectAtIndex:1]]],
          @"every one is a list, also a single one");
    NSScriptWhoseTest *any = [[[NSSpecifierTest alloc] initWithObjectSpecifier:shapeName
        comparisonOperator:NSGreaterThanOrEqualToComparison testObject:@"a"] autorelease];
    NSWhoseSpecifier *first = [[[NSWhoseSpecifier alloc] initWithContainerClassDescription:docDescription
        containerSpecifier:document(0) key:@"shapes" test:any] autorelease];
    [first setStartSubelementIdentifier:NSIndexSubelement];
    CHECK([first objectsByEvaluatingSpecifier] == [shapes objectAtIndex:0], @"a start without an end");
}

static void testNothingNamed(void)
{
    OSRoot *root = twoDocuments();
    NSScriptObjectSpecifier *missing = shapeNamed(document(0), @"z");
    CHECK([missing objectsByEvaluatingSpecifier] == nil && failed(missing, NSInternalSpecifierError, missing),
          @"an unknown name");
    NSScriptObjectSpecifier *upper = shapeNamed(document(0), @"B");
    CHECK([upper objectsByEvaluatingSpecifier] == [[[root->documents objectAtIndex:0] shapes] objectAtIndex:1],
          @"names ignore case");
    NSScriptObjectSpecifier *middle = [[[NSMiddleSpecifier alloc] initWithContainerClassDescription:docDescription
        containerSpecifier:document(1) key:@"shapes"] autorelease];
    CHECK([middle objectsByEvaluatingSpecifier] == nil && [middle evaluationErrorNumber] == -1730,
          @"no middle of nothing");
    NSScriptObjectSpecifier *range = [[[NSRangeSpecifier alloc] initWithContainerClassDescription:docDescription
        containerSpecifier:document(0) key:@"shapes" startSpecifier:nil endSpecifier:nil] autorelease];
    CHECK([range objectsByEvaluatingSpecifier] == nil && [range evaluationErrorNumber] == NSInternalSpecifierError,
          @"a range without ends");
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
            testIndex();
            testNameAndUniqueID();
            testMiddleAndRandom();
            testRange();
            testRangePlaces();
            testRelative();
            testCoding();
            testSecureCodingAndRefusals();
            testCycles();
            testFailedContainer();
            testSeveralContainers();
            testNothingNamed();
            testWhoseForms();
        } @catch (NSException *e) {
            CHECK(NO, [e description]);
        }
    }
    printf("%s fails=%d\n", fails ? "FAILED" : "PASSED", fails);
    return fails != 0;
}
