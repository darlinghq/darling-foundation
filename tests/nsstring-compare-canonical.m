// -compare: and -caseInsensitiveCompare: treat canonically equivalent strings as equal and order by the decomposed
// form unless NSLiteralSearch is given. Results observed on macOS 26.7.3.
#import <Foundation/Foundation.h>
#include <stdio.h>

static int failures;
#define CHECK(c) do { if (!(c)) { printf("FAIL line %d: %s\n", __LINE__, #c); failures++; } } while (0)

int main(void)
{
    @autoreleasepool {
        NSString *composed = @"\u00e9", *decomposed = @"e\u0301";
        CHECK([composed compare:decomposed] == NSOrderedSame);
        CHECK([composed caseInsensitiveCompare:decomposed] == NSOrderedSame);
        CHECK([composed compare:decomposed options:NSLiteralSearch] != NSOrderedSame);
        CHECK([composed compare:@"z"] == NSOrderedAscending);
        CHECK([composed compare:@"f"] == NSOrderedAscending);
        CHECK([composed compare:@"e"] == NSOrderedDescending);
        CHECK([composed compare:@"z" options:NSLiteralSearch] == NSOrderedDescending);
        CHECK([@"\u00c9" caseInsensitiveCompare:@"z"] == NSOrderedAscending);
    }
    if (failures == 0)
        printf("PASS: canonical comparison\n");
    return failures != 0;
}
