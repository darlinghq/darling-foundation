// CFLAGS: -framework Foundation
// Which observers get a notification that is posted without a sender, with their sender and with another one.
#import <Foundation/Foundation.h>
#include <stdio.h>

static int calls, failures;

@interface SenderObserver : NSObject
@end

@implementation SenderObserver
- (void)handle:(NSNotification *)note
{
    calls++;
}
@end

int main(void)
{
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
    id senders[] = { nil, [[NSObject new] autorelease], [[NSObject new] autorelease] };
    const char *labels[] = { "no sender", "sender 1", "sender 2" };

    for (int named = 0; named < 2; named++)
        for (int wanted = 0; wanted < 3; wanted++)
            for (int posted = 0; posted < 3; posted++)
                for (int block = 0; block < 2; block++)
                {
                    NSString *name = named ? @"DarlingWithoutSender" : nil;
                    id observer;
                    if (block)
                        observer = [center addObserverForName:name object:senders[wanted] queue:nil usingBlock:^(NSNotification *note) { calls++; }];
                    else
                    {
                        observer = [[SenderObserver new] autorelease];
                        [center addObserver:observer selector:@selector(handle:) name:name object:senders[wanted]];
                    }
                    calls = 0;
                    [center postNotificationName:@"DarlingWithoutSender" object:senders[posted]];
                    [center removeObserver:observer];

                    int expected = wanted == 0 || wanted == posted;
                    if (calls != expected)
                    {
                        printf("FAIL: %s observer %s a name for %s, posted with %s: %d calls instead of %d\n", block ? "block" : "selector",
                            named ? "with" : "without", labels[wanted], labels[posted], calls, expected);
                        failures++;
                    }
                }
    puts(failures ? "FAILED" : "PASS");
    [pool release];
    return failures != 0;
}
