// Copyright (C) 2026 Darling Team
//
// NSMapInsertIfAbsent and NSMapInsertKnownAbsent on an NSMapTable subclass (anything but the concrete class) add the
// pair by sending -setObject:forKey: to the table. The message must carry the key the caller passed. A table that is
// sent a nil key ignores the pair, as the concrete table does, so the pair is silently lost. No ARC.
#import <Foundation/Foundation.h>
#include <stdio.h>

static int failures;
#define CHECK(cond) do { @autoreleasepool { if (!(cond)) { printf("FAIL line %d: %s\n", __LINE__, #cond); failures++; } } } while (0)

// A minimal map table: a dictionary behind the primitive methods, ignoring a nil key like the concrete table.
@interface DictionaryMapTable : NSMapTable
{
@public
    NSMutableDictionary *store;
    int setCalls;
    id lastKey;
}
@end
@implementation DictionaryMapTable
- (instancetype)init
{
    if ((self = [super init]))
    {
        store = [[NSMutableDictionary alloc] init];
    }
    return self;
}
- (void)dealloc { [store release]; [super dealloc]; }
- (id)objectForKey:(id)aKey { return aKey == nil ? nil : [store objectForKey:aKey]; }
- (void)removeObjectForKey:(id)aKey { if (aKey != nil) [store removeObjectForKey:aKey]; }
- (NSUInteger)count { return [store count]; }
- (void)setObject:(id)anObject forKey:(id)aKey
{
    setCalls++;
    lastKey = aKey;
    if (aKey != nil && anObject != nil)
    {
        [store setObject:anObject forKey:aKey];
    }
}
@end

int main(void)
{
    setvbuf(stdout, NULL, _IONBF, 0);
    @autoreleasepool
    {
        DictionaryMapTable *table = [[DictionaryMapTable alloc] init];
        CHECK(object_getClass(table) == [DictionaryMapTable class]);

        printf("-- NSMapInsertIfAbsent\n");
        CHECK(NSMapInsertIfAbsent(table, @"a", @"first") == NULL);
        CHECK(table->setCalls == 1);
        CHECK([table->lastKey isEqual:@"a"]);
        CHECK([[table objectForKey:@"a"] isEqual:@"first"]);
        // Only "not NULL" is checked: the non-concrete branch returns the existing value, where the concrete branch
        // returns the existing key.
        CHECK(NSMapInsertIfAbsent(table, @"a", @"second") != NULL);
        CHECK(table->setCalls == 1);
        CHECK([[table objectForKey:@"a"] isEqual:@"first"]);

        printf("-- NSMapInsertKnownAbsent\n");
        NSMapInsertKnownAbsent(table, @"b", @"third");
        CHECK(table->setCalls == 2);
        CHECK([table->lastKey isEqual:@"b"]);
        CHECK([[table objectForKey:@"b"] isEqual:@"third"]);
        BOOL raised = NO;
        @try
        {
            NSMapInsertKnownAbsent(table, @"b", @"fourth");
        }
        @catch (NSException *e)
        {
            raised = [[e name] isEqual:NSInvalidArgumentException];
        }
        CHECK(raised);
        CHECK(table->setCalls == 2);
        CHECK([table count] == 2);
        [table release];
    }
    printf("%s\n", failures ? "FAILED" : "PASS");
    return failures != 0;
}
