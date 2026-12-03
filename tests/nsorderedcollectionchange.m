// NSOrderedCollectionChange: fields, associated index, invalid type.
#import <Foundation/Foundation.h>
static int fails, checks;
#define CK(c, ...) do { checks++; if (!(c)) { fails++; printf("FAIL line %d: ", __LINE__); printf(__VA_ARGS__); printf("\n"); } } while (0)

static void test_change(void)
{
    NSOrderedCollectionChange *c = [NSOrderedCollectionChange changeWithObject:@"a" type:NSCollectionChangeInsert index:3];
    CK([c.object isEqual:@"a"] && c.changeType == NSCollectionChangeInsert && c.index == 3 && c.associatedIndex == NSNotFound, "plain change fields");
    NSOrderedCollectionChange *m = [NSOrderedCollectionChange changeWithObject:nil type:NSCollectionChangeRemove index:1 associatedIndex:7];
    CK(m.object == nil && m.associatedIndex == 7, "move half");
    BOOL raised = NO;
    @try { [[NSOrderedCollectionChange alloc] initWithObject:@"x" type:(NSCollectionChangeType)5 index:0]; } @catch (NSException *e) { raised = [e.name isEqual:NSInvalidArgumentException]; }
    CK(raised, "invalid change type raises");
}

int main(void)
{
    setvbuf(stdout, NULL, _IONBF, 0);
    @autoreleasepool {
        test_change();
    }
    printf("%s: %d checks, %d failures\n", fails ? "FAIL" : "PASS", checks, fails);
    return fails != 0;
}
