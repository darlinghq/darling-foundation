#import <Foundation/Foundation.h>
#include <stdio.h>

/* A format that fails to parse raises NSInvalidArgumentException whose reason names the format. */

static int failures;

#define CHECK(...) do { if (!(__VA_ARGS__)) { printf("FAIL line %d: %s\n", __LINE__, #__VA_ARGS__); failures++; } } while (0)

static void expectParseFailure(NSString *format)
{
    BOOL raised = NO;
    @try {
        [NSPredicate predicateWithFormat:format];
    } @catch (NSException *e) {
        raised = YES;
        NSString *expected = [NSString stringWithFormat:@"Unable to parse the format string \"%@\"", format];
        CHECK([e.name isEqualToString:NSInvalidArgumentException]);
        CHECK([e.reason isEqualToString:expected]);
        CHECK([e.userInfo[@"_NSPredicateParserErrorDescription"] length] > 0);
    }
    CHECK(raised);
}

int main(void)
{
    @autoreleasepool {
        expectParseFailure(@"a ==");
        expectParseFailure(@"name == 'unterminated");
        CHECK([NSPredicate predicateWithFormat:@"a == 1"] != nil);
    }
    puts(failures ? "FAILED" : "PASS");
    return failures != 0;
}
