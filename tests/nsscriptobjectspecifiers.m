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
@end
@implementation OSDoc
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

int main(void)
{
    @autoreleasepool {
        @try {
            testExecutionContext();
            testContainment();
        } @catch (NSException *e) {
            CHECK(NO, [e description]);
        }
    }
    printf("%s fails=%d\n", fails ? "FAILED" : "PASSED", fails);
    return fails != 0;
}
