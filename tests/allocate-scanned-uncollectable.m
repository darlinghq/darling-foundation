// NSAllocateScannedUncollectable, which Contacts imports, returns zeroed memory that free() takes back.
// Build: clang allocate-scanned-uncollectable.m -framework Foundation
#import <Foundation/Foundation.h>
#include <malloc/malloc.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

extern void *NSAllocateScannedUncollectable(size_t bytes);

int main(void)
{
    const size_t sizes[] = {0, 1, 100, 4096, 100000};
    int failures = 0;

    for (int i = 0; i < 5; i++) {
        // Leave used blocks of this size behind, so that memory that is not cleared shows.
        void *used[32];
        for (int k = 0; k < 32; k++) {
            used[k] = malloc(sizes[i] + 1);
            memset(used[k], 0xAA, sizes[i] + 1);
        }
        for (int k = 0; k < 32; k++)
            free(used[k]);
        for (int k = 0; k < 32; k++) {
            unsigned char *bytes = NSAllocateScannedUncollectable(sizes[i]);
            used[k] = bytes;
            if (bytes == NULL || malloc_size(bytes) < sizes[i]) {
                printf("FAIL %zu bytes: %p\n", sizes[i], bytes);
                failures++;
                continue;
            }
            for (size_t b = 0; b < sizes[i]; b++)
                if (bytes[b] != 0) {
                    printf("FAIL %zu bytes: not cleared\n", sizes[i]);
                    failures++;
                    break;
                }
        }
        for (int k = 0; k < 32; k++)
            free(used[k]);
    }
    if (NSAllocateScannedUncollectable((size_t) -1) != NULL) {
        printf("FAIL an impossible size\n");
        failures++;
    }
    if (failures == 0)
        printf("PASS\n");
    return failures != 0;
}
