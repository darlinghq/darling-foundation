#import <Foundation/Foundation.h>
#include <stdio.h>

int main(void)
{
    int failures = 0;
    @autoreleasepool {
        NSPredicate *p = [NSPredicate predicateWithValue:YES];
        NSCompoundPredicate *and = [NSCompoundPredicate andPredicateWithSubpredicates:@[p, p]];
        NSCompoundPredicate *not = [NSCompoundPredicate notPredicateWithSubpredicate:p];
        /* the factories return the class; the accessors are properties usable with both syntaxes */
        BOOL ok = and.compoundPredicateType == NSAndPredicateType && [and subpredicates].count == 2
            && not.compoundPredicateType == NSNotPredicateType && not.subpredicates.count == 1
            && [[NSCompoundPredicate orPredicateWithSubpredicates:@[p]] compoundPredicateType] == NSOrPredicateType;
        printf("%s NSCompoundPredicate factories and accessors\n", ok ? "PASS" : "FAIL");
        failures += !ok;
    }
    return failures;
}
