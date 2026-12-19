#import <Foundation/Foundation.h>
#include <malloc/malloc.h>
#include <stdio.h>

/* -standardizedURL left its CFURLComponentsRFC1808 uninitialised. When decomposition fails (mailto:,
 * data:) the cleanup CFReleased stack garbage. The stack is poisoned with a pointer to a live CF
 * object: on the old code that object is over-released (retain count drops, later a crash), and a
 * non-pointer garbage value corrupts the heap. */

#define POISON_SLOTS 512

static int failures;

static void expect(BOOL ok, const char *what)
{
    printf("%s %s\n", ok ? "PASS" : "FAIL", what);
    if (!ok) failures++;
}

__attribute__((noinline)) static void poison_stack(CFTypeRef obj)
{
    volatile CFTypeRef slots[POISON_SLOTS];
    for (int i = 0; i < POISON_SLOTS; i++) slots[i] = obj;
}

int main(void)
{
    @autoreleasepool {
        CFTypeRef victim = CFStringCreateMutable(kCFAllocatorDefault, 0);
        CFIndex before = CFGetRetainCount(victim);

        NSArray *inputs = @[@"mailto:a@b.c", @"data:,x", @"urn:isbn:0451450523", @"file:///a/./b/../c", @"http://h/a/../b"];
        for (NSString *s in inputs) {
            NSURL *url = [NSURL URLWithString:s];
            poison_stack(victim);
            NSURL *std = [url standardizedURL];
            expect(std != nil, [[NSString stringWithFormat:@"standardizedURL non-nil for %@", s] UTF8String]);
            if ([s hasPrefix:@"http:"])
                expect([[std absoluteString] isEqualToString:@"http://h/b"], "http://h/a/../b standardizes to http://h/b");
            else if ([s hasPrefix:@"file:"])
                expect([[std absoluteString] isEqualToString:@"file:///a/c"], "file:///a/./b/../c standardizes to file:///a/c");
            else
                expect(std == url, "unstandardizable URL is returned as the same object (as on macOS 26.1)");
        }

        expect(CFGetRetainCount(victim) == before, "poisoned CF object retain count unchanged");
        expect(malloc_zone_check(NULL), "malloc_zone_check passes");
        CFRelease(victim);
    }
    if (!failures) printf("PASS\n");
    return failures != 0;
}
