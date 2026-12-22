// Guest test: the standard suite commands, public API only. Build without ARC. Cases that the public
// documentation does not define expect the implementation's own conservative choice.
#import <Foundation/Foundation.h>
#include <stdio.h>

static int fails;
#define CHECK(c, what) do { if (!(c)) { fails++; printf("FAIL line %d: %s\n", __LINE__, [(what) UTF8String]); } } while (0)

@interface STShape : NSObject
{
@public
    NSString *name;
}
@end
@implementation STShape
- (NSString *)name { return name; }
- (void)dealloc { [name release]; [super dealloc]; }
@end

@interface STDocument : NSObject
{
@public
    NSMutableArray *shapes, *locked;
    STShape *cover;
    // The insertion that raises, counted down; 0 for none.
    int failingInsertion;
}
@end
@implementation STDocument
- (NSArray *)shapes { return shapes; }
- (NSArray *)locked { return locked; }
- (STShape *)cover { return cover; }
- (void)insertObject:(id)shape inShapesAtIndex:(NSUInteger)index
{
    if (failingInsertion != 0 && --failingInsertion == 0)
        [NSException raise:@"STRefused" format:@"refused"];
    [shapes insertObject:shape atIndex:index];
}
- (void)removeObjectFromShapesAtIndex:(NSUInteger)index { [shapes removeObjectAtIndex:index]; }
- (void)dealloc { [shapes release]; [locked release]; [cover release]; [super dealloc]; }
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
    declare(@"STShape", @"stsh", [NSDictionary dictionaryWithObject:property(@"NSString", @"pnam", nil)
        forKey:@"name"], [NSDictionary dictionary]);
    documentClass = declare(@"STDocument", @"stdo", [NSDictionary dictionaryWithObject:
        property(@"STShape", @"stco", nil) forKey:@"cover"], [NSDictionary dictionaryWithObjectsAndKeys:
        property(@"STShape", @"stsh", nil), @"shapes", property(@"STShape", @"stlk", @"Yes"), @"locked", nil]);
    rootClass = declare(@"STRoot", @"stro", [NSDictionary dictionary], [NSDictionary dictionaryWithObject:
        property(@"STDocument", @"stdo", nil) forKey:@"documents"]);
}

static STDocument *document(NSArray *names)
{
    STDocument *result = [[[STDocument alloc] init] autorelease];
    result->shapes = [[NSMutableArray alloc] init];
    result->locked = [[NSMutableArray alloc] initWithObjects:shape(@"l"), nil];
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

static NSScriptObjectSpecifier *documentAt(NSInteger index)
{
    return [[[NSIndexSpecifier alloc] initWithContainerClassDescription:rootClass containerSpecifier:nil
        key:@"documents" index:index] autorelease];
}

static NSScriptObjectSpecifier *shapeAt(NSScriptObjectSpecifier *container, NSInteger index)
{
    return [[[NSIndexSpecifier alloc] initWithContainerClassDescription:documentClass containerSpecifier:container
        key:@"shapes" index:index] autorelease];
}

static void testSplit(void)
{
    reset();
    NSScriptObjectSpecifier *document = documentAt(0);
    NSScriptObjectSpecifier *shape = shapeAt(document, 2);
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
        CHECK([[[[copy keySpecifier] objectsByEvaluatingSpecifier] name] isEqual:@"c"], name);

        [command setReceiversSpecifier:document];
        CHECK([command receiversSpecifier] == nil && [command keySpecifier] == document, name);
    }
}

int main(void)
{
    @autoreleasepool {
        @try {
            declareClasses();
            testSplit();
        } @catch (id exception) {
            fails++;
            printf("FAIL raised: %s\n", [[exception description] UTF8String]);
        }
    }
    printf("%s fails=%d\n", fails ? "FAILED" : "PASSED", fails);
    return fails != 0;
}
