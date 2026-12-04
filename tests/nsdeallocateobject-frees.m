// NSDeallocateObject destroys the object it is given and returns its memory, for
// objects made by NSAllocateObject and by NSCopyObject: deallocating a thousand
// objects of 4 KB each leaves no more than a few kilobytes in use. It returned at
// once for every object, so nothing deallocated through it was ever freed.
// Exits non-zero on failure.
#import <Foundation/Foundation.h>
#include <malloc/malloc.h>
#include <stdio.h>

static size_t bytesInUse(void)
{
    malloc_statistics_t statistics;
    malloc_zone_statistics(NULL, &statistics);
    return statistics.size_in_use;
}

int main(void)
{
    int failures = 0;
    const int count = 1000;
    const NSUInteger extraBytes = 4096;
    int i;

    @autoreleasepool {
        size_t before = bytesInUse();
        for (i = 0; i < count; i++)
        {
            id object = NSAllocateObject([NSObject class], extraBytes, NULL);
            NSDeallocateObject(object);
        }
        long kept = (long)(bytesInUse() - before);
        if (kept > 64 * 1024)
        {
            printf("FAIL NSAllocateObject: %d objects of %lu extra bytes keep %ld bytes "
                   "after NSDeallocateObject\n", count, (unsigned long)extraBytes, kept);
            failures++;
        }

        id original = NSAllocateObject([NSObject class], extraBytes, NULL);
        before = bytesInUse();
        for (i = 0; i < count; i++)
        {
            id copy = NSCopyObject(original, extraBytes, NULL);
            NSDeallocateObject(copy);
        }
        kept = (long)(bytesInUse() - before);
        if (kept > 64 * 1024)
        {
            printf("FAIL NSCopyObject: %d copies keep %ld bytes after "
                   "NSDeallocateObject\n", count, kept);
            failures++;
        }
        NSDeallocateObject(original);
    }

    printf(failures ? "FAIL\n" : "PASS\n");
    return failures ? 1 : 0;
}
