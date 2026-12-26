// CFLAGS: -framework Foundation
#import <Foundation/Foundation.h>
#include <stdio.h>

// NSXPC-DELEGATE-MARKER
static int deallocs;

@interface Delegate : NSObject
@end

@implementation Delegate
- (void)dealloc
{
    deallocs++;
    [super dealloc];
}
@end

int main(void)
{
    @autoreleasepool {
        BOOL ok = NO;
        NSXPCConnection *c = nil;
        @try {
            c = [[NSXPCConnection alloc] initWithMachServiceName:@"com.example.nsxpc-delegate-test" options:0];
            id d = [[Delegate alloc] init];
            [c performSelector:NSSelectorFromString(@"setDelegate:") withObject:d];
            BOOL stored;
            @autoreleasepool {
                // the getter may autorelease its result; drain it before releasing d
                stored = ([c performSelector:NSSelectorFromString(@"delegate")] == d);
            }
            [d release];
            // not read back after this: macOS returns the old pointer here, Darling nil
            BOOL released = (deallocs == 1);
            ok = stored && released;
            if (!ok) {
                printf("FAIL: NSXPC-DELEGATE-MARKER stored=%d released=%d\n", stored, released);
            }
        } @catch (NSException *e) {
            printf("FAIL: NSXPC-DELEGATE-MARKER exception %s\n", [[e description] UTF8String]);
        }
        [c release];
        if (ok) {
            printf("PASS: NSXPC-DELEGATE-MARKER NSXPCConnection delegate round-trips and is not retained\n");
            return 0;
        }
        return 1;
    }
}
