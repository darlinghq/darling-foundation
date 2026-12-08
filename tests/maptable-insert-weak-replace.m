// Copyright (C) 2026 Darling Team
//
// NSMapInsert replacing the value of a key in a table that holds its values weakly (NSPointerFunctionsWeakMemory): the old value is unregistered from the table's slot and the new value is
// registered there once, exactly as -setObject:forKey: does. A replacement that unregisters the old value from a
// copy of the slot leaves the slot registered for it, and the runtime then prints "__weak variable" complaints on
// stderr (an unknown referrer at replace time, a slot that "holds ... instead of ..." when the old value dies). The
// test captures stderr and requires no such message, and checks that the replaced and the replacing values behave
// as weak members: not retained, readable while alive, NULL after they die. No ARC.
//
// Darling only: the runtime complaints belong to its objc runtime, and the liveObjects checks assume that a weak value
// dies at its last release. On macOS 26.7.3 a weak value that NSMapRemove or the table's dealloc loads stays alive
// until the autorelease pool drains, so those two checks fail there; the other map table tests of this change pass
// on macOS 26.7.3 and 10.14.4.
#import <Foundation/Foundation.h>
#include <fcntl.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>

static int failures;
static int liveObjects;
// Each check runs in its own pool: reading a weak slot returns an autoreleased strong reference, which would
// otherwise keep the referent alive until the outer pool drains.
#define CHECK(cond) do { @autoreleasepool { if (!(cond)) { printf("FAIL line %d: %s\n", __LINE__, #cond); failures++; } } } while (0)

@interface Tracked : NSObject
@end
@implementation Tracked
- (instancetype)init { if ((self = [super init])) liveObjects++; return self; }
- (void)dealloc { liveObjects--; [super dealloc]; }
@end

static int savedStderr = -1;
static char capturePath[] = "/tmp/maptable-insert-weak-replace.XXXXXX";

static void beginCapture(void)
{
    int fd = mkstemp(capturePath);
    savedStderr = dup(2);
    if (fd < 0 || savedStderr < 0 || dup2(fd, 2) < 0)
    {
        printf("FAIL: cannot capture stderr\n");
        failures++;
    }
    if (fd >= 0)
    {
        close(fd);
    }
}

// Returns the number of runtime weak-variable complaints written to stderr since beginCapture.
static int endCapture(void)
{
    fflush(stderr);
    dup2(savedStderr, 2);
    close(savedStderr);
    FILE *f = fopen(capturePath, "r");
    char line[512];
    int complaints = f == NULL ? -1 : 0;
    while (f != NULL && fgets(line, sizeof line, f) != NULL)
    {
        if (strstr(line, "__weak variable") != NULL)
        {
            complaints++;
        }
    }
    if (f != NULL)
    {
        fclose(f);
    }
    unlink(capturePath);
    return complaints;
}

static void checkReplace(const char *kind, NSPointerFunctionsOptions memory)
{
    printf("-- %s values\n", kind);
    NSMapTable *table = [[NSMapTable alloc] initWithKeyOptions:NSPointerFunctionsStrongMemory | NSPointerFunctionsObjectPersonality
                                                  valueOptions:memory | NSPointerFunctionsObjectPersonality
                                                      capacity:0];
    NSString *key = @"key";

    id first = [[Tracked alloc] init];
    id second = [[Tracked alloc] init];
    id third = [[Tracked alloc] init];

    NSMapInsert(table, key, first);
    CHECK(NSMapGet(table, key) == first);
    NSMapInsert(table, key, second);
    CHECK(NSMapGet(table, key) == second);
    CHECK([table count] == 1);

    // The replaced value dies: the slot now holds the second value and must stay that way.
    [first release];
    CHECK(liveObjects == 2);
    CHECK(NSMapGet(table, key) == second);

    // Replace again, then kill the value that was just replaced and the one that replaced it.
    NSMapInsert(table, key, third);
    CHECK(NSMapGet(table, key) == third);
    [second release];
    CHECK(liveObjects == 1);
    CHECK(NSMapGet(table, key) == third);
    [third release];
    CHECK(liveObjects == 0);
    CHECK(NSMapGet(table, key) == NULL);

    // A dead slot can be replaced, and replacing a value by itself leaves the slot consistent.
    id fourth = [[Tracked alloc] init];
    NSMapInsert(table, key, fourth);
    CHECK(NSMapGet(table, key) == fourth);
    NSMapInsert(table, key, fourth);
    CHECK(NSMapGet(table, key) == fourth);
    [fourth release];
    CHECK(liveObjects == 0);

    // Replace many times so that the same slot is registered and unregistered repeatedly, then drop the table
    // before the last value dies: a registration left behind would point into freed table memory.
    id values[6];
    for (int i = 0; i < 6; i++)
    {
        values[i] = [[Tracked alloc] init];
        NSMapInsert(table, key, values[i]);
    }
    CHECK(NSMapGet(table, key) == values[5]);
    [table release];
    for (int i = 0; i < 6; i++)
    {
        [values[i] release];
    }
    CHECK(liveObjects == 0);
}

// The other insertion functions only add; they must register the new value in a slot that held no value.
static void checkAdd(const char *kind, NSPointerFunctionsOptions memory)
{
    printf("-- %s values, adding\n", kind);
    NSMapTable *table = [[NSMapTable alloc] initWithKeyOptions:NSPointerFunctionsStrongMemory | NSPointerFunctionsObjectPersonality
                                                  valueOptions:memory | NSPointerFunctionsObjectPersonality
                                                      capacity:0];
    id a = [[Tracked alloc] init], b = [[Tracked alloc] init], c = [[Tracked alloc] init];

    CHECK(NSMapInsertIfAbsent(table, @"a", a) == NULL);
    CHECK(NSMapInsertIfAbsent(table, @"a", b) != NULL);
    // Walking past a weak node in the one-bucket table loads its value, which autoreleases it: keep that out of the
    // outer pool, or the values outlive their releases below.
    @autoreleasepool
    {
        NSMapInsertKnownAbsent(table, @"b", b);
        NSMapRemove(table, @"a");
        // The freed node of "a" is reused for "c".
        NSMapInsert(table, @"c", c);
    }
    CHECK(NSMapGet(table, @"a") == NULL && NSMapGet(table, @"b") == b && NSMapGet(table, @"c") == c);
    [a release];
    [b release];
    CHECK(NSMapGet(table, @"b") == NULL && NSMapGet(table, @"c") == c);
    [c release];
    CHECK(liveObjects == 0);
    CHECK(NSMapGet(table, @"c") == NULL);
    [table release];
}

int main(void)
{
    @autoreleasepool
    {
        beginCapture();
        checkReplace("weak", NSPointerFunctionsWeakMemory);
        checkAdd("weak", NSPointerFunctionsWeakMemory);
        int complaints = endCapture();
        printf("runtime weak-variable complaints: %d\n", complaints);
        CHECK(complaints == 0);
    }
    printf("%s\n", failures ? "FAILED" : "PASS");
    return failures != 0;
}
