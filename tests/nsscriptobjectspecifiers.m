// Guest test: script execution context and object specifiers, public API only. Build without ARC. Cases that
// the public documentation does not define expect the implementation's own conservative choice.
#import <Foundation/Foundation.h>
#include <stdio.h>

static int fails;
#define CHECK(c, what) do { if (!(c)) { fails++; printf("FAIL line %d: %s\n", __LINE__, [(what) UTF8String]); } } while (0)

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
        } @catch (NSException *e) {
            CHECK(NO, [e description]);
        }
    }
    printf("%s fails=%d\n", fails ? "FAILED" : "PASSED", fails);
    return fails != 0;
}
