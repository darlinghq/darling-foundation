// Verifies that [NSIndexSet indexSet] and copies of empty NSIndexSet/NSMutableIndexSet
// return a shared immortal singleton, while mutableCopy and subclasses return distinct instances.
// Build with MRC (-fno-objc-arc) linked against Foundation.
#import <Foundation/Foundation.h>
#include <CoreFoundation/CoreFoundation.h>
#include <objc/runtime.h>
#include <stdio.h>

extern id objc_initWeak(id *location, id val);
extern id objc_loadWeakRetained(id *location);
extern void objc_destroyWeak(id *location);

@interface CustomTestIndexSet : NSIndexSet
@end
@implementation CustomTestIndexSet
@end

static int fails;
#define CHECK(c, ...) do { if (!(c)) { fails++; fprintf(stderr, "FAIL line %d: ", __LINE__); fprintf(stderr, __VA_ARGS__); fprintf(stderr, "\n"); } } while (0)

int main(void) {
    @autoreleasepool {
        NSIndexSet *a = [NSIndexSet indexSet];
        NSIndexSet *b = [NSIndexSet indexSet];
        CHECK(a != nil && a == b, "[NSIndexSet indexSet] must return a shared instance");
        CHECK([a count] == 0, "empty singleton count must be 0");
        CHECK([a isKindOfClass:[NSIndexSet class]], "singleton must be kind of NSIndexSet");
        CHECK(![a isKindOfClass:[NSMutableIndexSet class]], "singleton must be immutable");
        CHECK([a classForCoder] == [NSIndexSet class], "classForCoder must be NSIndexSet");
        CHECK([a retain] == a, "[a retain] must return self");
        CHECK([a autorelease] == a, "[a autorelease] must return self");
        // macOS 10.14 answers NSUIntegerMax; macOS 26 answers a different very large number
        // (it varies from run to run), so only "not an ordinary small count" is checked.
        CHECK([a retainCount] > 1000000, "[a retainCount] must be an immortal (very large) count");

        NSMutableIndexSet *m = [NSMutableIndexSet indexSet];
        CHECK(m != nil && m != a, "[NSMutableIndexSet indexSet] must return a distinct mutable instance");
        [m addIndex:3];
        CHECK([m count] == 1 && [a count] == 0, "mutating NSMutableIndexSet must not affect singleton");
        NSIndexSet *nonEmptyCopy = [m copy];
        CHECK(nonEmptyCopy != a && [nonEmptyCopy count] == 1 && [nonEmptyCopy containsIndex:3],
              "copy of non-empty NSMutableIndexSet must not return empty singleton");
        [nonEmptyCopy release];

        [m removeAllIndexes];
        CHECK([m count] == 0, "empty NSMutableIndexSet count must be 0");

        NSIndexSet *mCopy = [m copy];
        CHECK(mCopy == a, "copy of empty NSMutableIndexSet must return shared singleton");
        NSIndexSet *aCopy = [a copy];
        CHECK(aCopy == a, "copy of singleton must return same singleton");

        NSMutableIndexSet *mutCopy = [a mutableCopy];
        CHECK(mutCopy != nil && mutCopy != a, "mutableCopy of singleton must return distinct mutable instance");
        [mutCopy addIndex:7];
        CHECK([mutCopy containsIndex:7] && [mutCopy count] == 1 && [a count] == 0,
              "mutableCopy must be mutable without affecting singleton");
        [mutCopy release];

        CustomTestIndexSet *sub = [CustomTestIndexSet indexSet];
        CHECK(sub != nil && sub != a && [sub isKindOfClass:[CustomTestIndexSet class]],
              "subclass [CustomTestIndexSet indexSet] must return distinct subclass instance");
        NSIndexSet *subCopy = [sub copy];
        // Both macOS 10.14 and 26 answer the shared empty set for the copy of an empty subclass instance.
        CHECK(subCopy == a, "copy of an empty subclass instance must return the shared empty set");
        [subCopy release];

        // Not pinned: macOS hands out immortal instances from the singleton's own class
        // ([[a class] indexSetWithIndex:] and [[a class] alloc]); Darling's allocations
        // through that class are ordinary mortal instances.
        NSIndexSet *derived = [NSIndexSet indexSetWithIndex:42];
        CHECK(derived != nil && derived != a && [derived count] == 1 && [derived containsIndex:42],
              "[NSIndexSet indexSetWithIndex:42] must return a distinct non-empty NSIndexSet");
        CHECK([derived retainCount] != NSUIntegerMax,
              "[NSIndexSet indexSetWithIndex:42] must be mortal, not immortal");

        id weakRef = nil;
        objc_initWeak(&weakRef, a);
        id loaded = objc_loadWeakRetained(&weakRef);
        CHECK(loaded == a, "weak load of immortal singleton must return singleton");
        [loaded release];
        objc_destroyWeak(&weakRef);

        NSHashTable *weakTable = [NSHashTable weakObjectsHashTable];
        [weakTable addObject:a];
        CHECK([weakTable containsObject:a] && [weakTable count] == 1,
              "weak NSHashTable must hold immortal singleton");

        NSError *archErr = nil;
        NSData *archived = [NSKeyedArchiver archivedDataWithRootObject:a
                                                 requiringSecureCoding:YES
                                                                 error:&archErr];
        CHECK(archived != nil && archErr == nil, "secure archiving of singleton must succeed");
        NSError *unarchErr = nil;
        NSIndexSet *unarchived = [NSKeyedUnarchiver unarchivedObjectOfClass:[NSIndexSet class]
                                                                   fromData:archived
                                                                      error:&unarchErr];
        CHECK(unarchived != nil && unarchErr == nil && [unarchived isEqual:a],
              "secure unarchiving of singleton must round-trip an equal empty NSIndexSet");

        CHECK([a isEqual:[NSIndexSet indexSetWithIndexesInRange:NSMakeRange(0, 0)]],
              "singleton must equal empty NSIndexSet");

        // Survive 2000 extra releases (-release and CFRelease)
        NSUInteger rc0 = [a retainCount];
        for (int i = 0; i < 1000; i++) {
            [a release];
            CFRelease((CFTypeRef)a);
        }
        CHECK([NSIndexSet indexSet] == a, "singleton identity must survive 2000 extra releases");
        CHECK([a retainCount] == rc0, "singleton retainCount must be unchanged");
        CHECK([a count] == 0, "singleton count must still be 0");
    }

    fprintf(stderr, "%s fails=%d\n", fails ? "FAILED" : "PASSED", fails);
    return fails != 0;
}
