// CFLAGS: -framework Foundation
// Test for -[NSNotificationCenter _addObserver:selector:name:object:options:].
// Covers selector presence, matching/filtering with options:0, wildcard
// name/object, observer:nil, non-zero options delegation, removal, and
// non-retaining observer lifetime.
#import <Foundation/Foundation.h>
#include <stdio.h>
#include <stdlib.h>

@interface NSNotificationCenter (PrivateAddObserverOptionsTest)
- (void)_addObserver:(id)observer selector:(SEL)aSelector name:(NSString *)aName object:(id)anObject options:(NSUInteger)options;
@end

static int gFailures = 0;

static void assertCheck(int cond, const char *msg)
{
    if (!cond)
    {
        fprintf(stderr, "FAIL: %s\n", msg);
        gFailures++;
    }
}

static int gDeallocCount = 0;

@interface OptionsObserver : NSObject
{
@public
    int count;
    NSString *lastName;
    id lastObject;
}
- (void)handleNote:(NSNotification *)note;
@end

@implementation OptionsObserver

- (void)handleNote:(NSNotification *)note
{
    count++;
    [lastName release];
    lastName = [[note name] copy];
    lastObject = [note object];
}

- (void)dealloc
{
    gDeallocCount++;
    [lastName release];
    [super dealloc];
}

@end

int main(void)
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    NSNotificationCenter *nc = [[NSNotificationCenter alloc] init];
    NSString *nameA = @"TestAddObserverOptionsA";
    NSString *nameB = @"TestAddObserverOptionsB";
    NSObject *senderA = [[NSObject alloc] init];
    NSObject *senderB = [[NSObject alloc] init];

    SEL privSel = @selector(_addObserver:selector:name:object:options:);
    assertCheck([nc respondsToSelector:privSel],
          "NSNotificationCenter responds to _addObserver:selector:name:object:options:");

    if ([nc respondsToSelector:privSel])
    {
        // Matching name + object with options:0; filtering mismatched name/object.
        OptionsObserver *obs = [[OptionsObserver alloc] init];
        [nc _addObserver:obs selector:@selector(handleNote:) name:nameA object:senderA options:0];
        [nc postNotificationName:nameB object:senderA];
        [nc postNotificationName:nameA object:senderB];
        assertCheck(obs->count == 0, "mismatched name or object not delivered");
        [nc postNotificationName:nameA object:senderA];
        assertCheck(obs->count == 1, "matching name and object delivered");
        assertCheck([obs->lastName isEqualToString:nameA], "delivered notification name matches");
        assertCheck(obs->lastObject == senderA, "delivered notification object matches");

        [nc removeObserver:obs];
        [nc postNotificationName:nameA object:senderA];
        assertCheck(obs->count == 1, "removed observer receives no further notifications");
        [obs release];

        // Wildcard name:nil object:nil options:0.
        OptionsObserver *wild = [[OptionsObserver alloc] init];
        [nc _addObserver:wild selector:@selector(handleNote:) name:nil object:nil options:0];
        [nc postNotificationName:nameA object:senderA];
        [nc postNotificationName:nameB object:senderB];
        assertCheck(wild->count == 2, "wildcard registration receives all notifications");
        [nc removeObserver:wild];
        [nc postNotificationName:nameA object:senderA];
        assertCheck(wild->count == 2, "removed wildcard observer stops receiving");
        [wild release];

        // Safe no-op for observer:nil.
        BOOL nilRaised = NO;
        @try
        {
            [nc _addObserver:nil selector:@selector(handleNote:) name:nameA object:nil options:0];
            [nc postNotificationName:nameA object:senderA];
        }
        @catch (NSException *ex)
        {
            fprintf(stderr, "FAIL: observer:nil raised %s: %s\n",
                    [[ex name] UTF8String] ?: "", [[ex reason] UTF8String] ?: "");
            nilRaised = YES;
        }
        assertCheck(!nilRaised, "observer:nil is a safe no-op");

        // Non-zero option bits are unprobed on macOS; verify no raise and clean removal.
        OptionsObserver *nonzero = [[OptionsObserver alloc] init];
        BOOL nzRaised = NO;
        @try
        {
            [nc _addObserver:nonzero selector:@selector(handleNote:) name:nameA object:senderA options:1];
            [nc postNotificationName:nameA object:senderA];
        }
        @catch (NSException *ex)
        {
            fprintf(stderr, "FAIL: options:1 raised %s: %s\n",
                    [[ex name] UTF8String] ?: "", [[ex reason] UTF8String] ?: "");
            nzRaised = YES;
        }
        assertCheck(!nzRaised, "non-zero options does not raise");
        int countAfterRemove = nonzero->count;
        [nc removeObserver:nonzero];
        [nc postNotificationName:nameA object:senderA];
        assertCheck(nonzero->count == countAfterRemove, "non-zero options observer removes cleanly");
        [nonzero release];

        // Non-retaining (weak) observer lifetime: deallocates cleanly and subsequent post does not crash.
        int beforeDealloc = gDeallocCount;
        OptionsObserver *ephemeral = [[OptionsObserver alloc] init];
        [nc _addObserver:ephemeral selector:@selector(handleNote:) name:nameA object:nil options:0];
        [nc postNotificationName:nameA object:senderA];
        assertCheck(ephemeral->count == 1, "ephemeral observer receives while alive");
        [ephemeral release];
        assertCheck(gDeallocCount == beforeDealloc + 1, "observer is not retained by center");
        [nc postNotificationName:nameA object:senderA];
    }

    [senderA release];
    [senderB release];
    [nc release];
    [pool drain];

    if (gFailures != 0)
    {
        fprintf(stderr, "FAIL (%d failures)\n", gFailures);
        return 1;
    }
    printf("PASS_NOTIF_ADD_OBSERVER_OPTIONS\n");
    return 0;
}
