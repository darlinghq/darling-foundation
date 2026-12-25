#import <Foundation/Foundation.h>
#include <stdio.h>

// NSXPC-DELEGATE-MARKER
int main(void)
{
    @autoreleasepool {
        BOOL ok = NO;
        NSXPCConnection *c = nil;
        @try {
            c = [[NSXPCConnection alloc] initWithMachServiceName:@"com.example.nsxpc-delegate-test" options:0];
            id d = [[NSObject alloc] init];
            [c performSelector:NSSelectorFromString(@"setDelegate:") withObject:d];
            BOOL stored;
            @autoreleasepool {
                // objc_loadWeak autoreleases its result; drain it before releasing d
                stored = ([c performSelector:NSSelectorFromString(@"delegate")] == d);
            }
            [d release];
            // weak storage: the delegate must read back as nil once released
            BOOL cleared = ([c performSelector:NSSelectorFromString(@"delegate")] == nil);
            ok = stored && cleared;
            if (!ok) {
                printf("FAIL: NSXPC-DELEGATE-MARKER stored=%d cleared=%d\n", stored, cleared);
            }
        } @catch (NSException *e) {
            printf("FAIL: NSXPC-DELEGATE-MARKER exception %s\n", [[e description] UTF8String]);
        }
        [c release];
        if (ok) {
            printf("PASS: NSXPC-DELEGATE-MARKER NSXPCConnection delegate round-trips with weak storage\n");
            return 0;
        }
        return 1;
    }
}
