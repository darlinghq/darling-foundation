// CFLAGS: -framework Foundation -fno-objc-arc
// Guest test: NSPushAutoreleasePool and NSPopAutoreleasePool are exported by Foundation and
// push/pop autorelease pools matching the runtime pool stack.
// Resolved via dlopen/dlsym so the test compiles before and after the change.
#import <Foundation/Foundation.h>
#include <dlfcn.h>
#include <stdio.h>

static int pass, total, deallocated;

static void expect(const char *label, int ok) {
    total++;
    pass += ok;
    printf("%s %s\n", ok ? "PASS" : "FAIL", label);
}

@interface PushPopProbe : NSObject
@end
@implementation PushPopProbe
- (void)dealloc {
    deallocated++;
    [super dealloc];
}
@end

typedef void *(*push_fn)(NSUInteger capacity);
typedef void (*pop_fn)(void *token);

int main(void) {
    void *lib = dlopen("/System/Library/Frameworks/Foundation.framework/Foundation", RTLD_NOW);
    if (!lib) {
        fprintf(stderr, "FAIL: dlopen Foundation: %s\n", dlerror());
        return 1;
    }

    push_fn push = (push_fn)dlsym(lib, "NSPushAutoreleasePool");
    pop_fn pop = (pop_fn)dlsym(lib, "NSPopAutoreleasePool");
    expect("NSPushAutoreleasePool is exported", push != NULL);
    expect("NSPopAutoreleasePool is exported", pop != NULL);
    if (!push || !pop) {
        printf("%d/%d passed\n", pass, total);
        dlclose(lib);
        return 1;
    }

    // Popping NULL with no enclosing pool open is a safe no-op
    pop(NULL);
    expect("pop(NULL) with no enclosing pool does not crash", deallocated == 0);

    // Empty pool (exercises EMPTY_POOL_PLACEHOLDER / unused pool path)
    void *empty = push(0);
    pop(empty);
    expect("empty pool push/pop does not crash", deallocated == 0);

    // Single pool with capacity 0
    void *single = push(0);
    [[[PushPopProbe alloc] init] autorelease];
    expect("object alive while single pool is open", deallocated == 0);
    pop(single);
    expect("single pool pop deallocates object", deallocated == 1);

    // Non-zero capacity hint behaves identically
    void *hinted = push(64);
    [[[PushPopProbe alloc] init] autorelease];
    expect("object alive while hinted pool is open", deallocated == 1);
    pop(hinted);
    expect("hinted pool pop deallocates object", deallocated == 2);

    // Nested pools: popping inner frees only inner objects
    void *outer = push(0);
    [[[PushPopProbe alloc] init] autorelease];
    void *inner = push(0);
    [[[PushPopProbe alloc] init] autorelease];
    expect("nested objects alive before inner pop", deallocated == 2);
    pop(inner);
    expect("inner pop frees only inner object", deallocated == 3);
    pop(outer);
    expect("outer pop frees outer object", deallocated == 4);

    // Popping outer drains an unpopped inner pool
    void *outer2 = push(0);
    [[[PushPopProbe alloc] init] autorelease];
    (void)push(0);
    [[[PushPopProbe alloc] init] autorelease];
    expect("unpopped inner objects alive before outer pop", deallocated == 4);
    pop(outer2);
    expect("outer pop drains unpopped inner pool", deallocated == 6);

    // Popping NULL is a safe no-op and does not disturb the enclosing pool
    void *guard = push(0);
    [[[PushPopProbe alloc] init] autorelease];
    pop(NULL);
    expect("pop(NULL) leaves enclosing pool open", deallocated == 6);
    pop(guard);
    expect("enclosing pool pop frees object after pop(NULL)", deallocated == 7);

    printf("%d/%d passed\n", pass, total);
    dlclose(lib);
    return pass == total ? 0 : 1;
}
