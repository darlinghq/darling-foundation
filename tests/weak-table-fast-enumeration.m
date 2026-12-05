// SPDX-License-Identifier: GPL-3.0-or-later
//
// Fast enumeration (for ... in) of a weak NSHashTable and of the keys of a weak-key NSMapTable returns each member
// that is still alive once, and nothing else. Documented: weak members are removed from the collection when they are
// deallocated (developer.apple.com/documentation/foundation/nshashtable/weakobjectshashtable, .../nsmaptable/
// weaktostrongobjectsmaptable), and NSFastEnumeration returns the number of objects it put in the buffer. The old code
// returned the count of all entries, including those of deallocated members, so the buffer held items that were never
// stored in it. Guest test. Built without ARC.
#import <Foundation/Foundation.h>
#include <stdio.h>

static int failures;

#define MEMBERS 40
#define MAX_LIVE 20

@interface Member : NSObject {
    int tag;
}
@end
@implementation Member
@end

// Returns the number of members found, or -1 when something that is not a live member (or a repeat) came out.
static int enumerateAndCheck(id<NSFastEnumeration> collection, Member **live, int liveCount)
{
    int found = 0;
    BOOL seen[MAX_LIVE] = {NO};
    for (id item in collection) {
        int index = -1;
        for (int i = 0; i < liveCount; i++)
            if (live[i] == item) index = i;
        if (index < 0 || seen[index])
            return -1;
        seen[index] = YES;
        found++;
    }
    return found;
}

static void report(const char *name, int found, int liveCount)
{
    BOOL ok = found == liveCount;
    printf("%s: %s (%d of %d live members enumerated%s)\n", ok ? "PASS" : "FAIL", name, found < 0 ? 0 : found, liveCount,
           found < 0 ? ", and something else" : "");
    if (!ok) failures++;
}

// MEMBERS members are added to a weak table and a weak-key map table, and every (MEMBERS / liveCount)-th one stays
// alive. A table with fewer live members than one buffer holds (16) must stop inside its first buffer; one with
// more must hand out the later buffers without padding.
static void scenario(const char *label, int liveCount)
{
    Member *live[MAX_LIVE];
    NSHashTable *hashTable = [NSHashTable weakObjectsHashTable];
    NSMapTable *mapTable = [NSMapTable weakToStrongObjectsMapTable];
    int kept = 0;
    @autoreleasepool {
        for (int i = 0; i < MEMBERS; i++) {
            Member *m = [[Member alloc] init];
            [hashTable addObject:m];
            [mapTable setObject:@"value" forKey:m];
            if (kept < liveCount && i % (MEMBERS / liveCount) == 0)
                live[kept++] = m;   // keeps the +1 of alloc
            else
                [m release];        // deallocated: its weak entries are left behind, zeroed
        }
    }
    char name[128];
    @autoreleasepool {
        snprintf(name, sizeof name, "weak NSHashTable fast enumeration, %s", label);
        report(name, enumerateAndCheck(hashTable, live, liveCount), liveCount);
        snprintf(name, sizeof name, "weak-key NSMapTable fast enumeration, %s", label);
        report(name, enumerateAndCheck(mapTable, live, liveCount), liveCount);
    }
    for (int i = 0; i < kept; i++)
        [live[i] release];
}

int main(void)
{
    @autoreleasepool {
        scenario("4 of 40 members alive", 4);
        scenario("20 of 40 members alive", 20);
    }
    printf("%s\n", failures ? "FAIL" : "PASS");
    return failures ? 1 : 0;
}
