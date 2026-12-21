#import <Foundation/Foundation.h>
#include <stdio.h>

static int failures;
#define expect(cond, what) do { if (!(cond)) { printf("FAIL: %s\n", what); failures++; } } while (0)

int main(void)
{
    @autoreleasepool {
        NSSortDescriptor *sd = [NSSortDescriptor sortDescriptorWithKey:@"name" ascending:NO selector:@selector(caseInsensitiveCompare:)];
        expect([sd.key isEqualToString:@"name"], "key property");
        expect(sd.ascending == NO, "ascending property");
        expect(sd.selector == @selector(caseInsensitiveCompare:), "selector property");

        NSSortDescriptor *plain = [NSSortDescriptor sortDescriptorWithKey:nil ascending:YES];
        expect(plain.key == nil, "nil key property");
        expect(plain.ascending == YES, "ascending YES property");
        expect(plain.selector == @selector(compare:), "default selector property");

        NSSortDescriptor *rev = sd.reversedSortDescriptor;
        expect(rev.ascending == YES, "reversedSortDescriptor property flips ascending");
    }
    if (failures) return 1;
    printf("PASS\n");
    return 0;
}
