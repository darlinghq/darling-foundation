#import <Foundation/Foundation.h>
#include <stdio.h>

/* A key path applied to a non-key-path expression (here a variable) is a key path expression whose
 * operand is that expression. Parsing such formats used to raise because the parser asked the
 * variable expression for its key path. */

static int failures;

#define CHECK(...) do { if (!(__VA_ARGS__)) { printf("FAIL line %d: %s\n", __LINE__, #__VA_ARGS__); failures++; } } while (0)

int main(void)
{
    @autoreleasepool {
        NSDictionary *inner = @{@"name": @"a", @"owner": @{@"name": @"deep"}};

        NSPredicate *p = [NSPredicate predicateWithFormat:@"$x.name == 'a'"];
        CHECK([[p predicateFormat] isEqualToString:@"$x.name == \"a\""]);
        CHECK([p evaluateWithObject:nil substitutionVariables:@{@"x": inner}]);
        CHECK(![p evaluateWithObject:nil substitutionVariables:@{@"x": @{@"name": @"b"}}]);

        NSPredicate *nested = [NSPredicate predicateWithFormat:@"$x.owner.name == 'deep'"];
        CHECK([[nested predicateFormat] isEqualToString:@"$x.owner.name == \"deep\""]);
        CHECK([nested evaluateWithObject:nil substitutionVariables:@{@"x": inner}]);

        NSPredicate *count = [NSPredicate predicateWithFormat:@"$x.@count == 2"];
        CHECK([count evaluateWithObject:nil substitutionVariables:@{@"x": @[@1, @2]}]);

        NSPredicate *selfCount = [NSPredicate predicateWithFormat:@"@count == 2"];
        CHECK([selfCount evaluateWithObject:@[@1, @2]]);

        NSPredicate *sub = [p predicateWithSubstitutionVariables:@{@"x": inner}];
        CHECK([sub evaluateWithObject:nil]);

        NSPredicate *plain = [NSPredicate predicateWithFormat:@"owner.name == 'deep'"];
        CHECK([plain evaluateWithObject:inner]);
    }
    puts(failures ? "FAILED" : "PASS");
    return failures != 0;
}
