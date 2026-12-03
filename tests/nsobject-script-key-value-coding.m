// Copyright (C) 2026 Darling Team
//
// Guest test: NSObject scripting key-value coding (index, name and unique ID access, insertion, removal, replacement),
// through the mutable array proxy and through the scripting accessors a class may implement.
#import <Foundation/Foundation.h>

static int failures;

static void report(const char *name, BOOL ok)
{
    printf("%s: %s\n", ok ? "PASS" : "FAIL", name);
    if (!ok)
        failures++;
}

@interface Item : NSObject { NSString *name; NSString *uniqueID; }
@property (copy) NSString *name;
@property (copy) NSString *uniqueID;
@end
@implementation Item
@synthesize name, uniqueID;
@end

@interface Box : NSObject { NSMutableArray *items; }
@property (retain) NSMutableArray *items;
@end
@implementation Box
@synthesize items;
@end

@interface Custom : NSObject { NSMutableArray *things; NSMutableArray *log; }
@property (retain) NSMutableArray *things;
@property (retain) NSMutableArray *log;
@end
@implementation Custom
@synthesize things, log;
- (id)valueInThingsAtIndex:(NSUInteger)i { [log addObject:@"valueIn"]; return @"custom"; }
- (id)valueInThingsWithName:(NSString *)n { [log addObject:@"name"]; return @"byname"; }
- (id)valueInThingsWithUniqueID:(id)u { [log addObject:@"uid"]; return @"byuid"; }
- (void)insertInThings:(id)v atIndex:(NSUInteger)i { [log addObject:@"insertAt"]; }
- (void)insertInThings:(id)v { [log addObject:@"insert"]; }
- (void)removeFromThingsAtIndex:(NSUInteger)i { [log addObject:@"remove"]; }
- (void)replaceInThings:(id)v atIndex:(NSUInteger)i { [log addObject:@"replace"]; }
@end

static Item *item(NSString *name, NSString *uid)
{
    Item *i = [[[Item alloc] init] autorelease];
    i.name = name;
    i.uniqueID = uid;
    return i;
}

int main(void)
{
    @autoreleasepool {
        Box *box = [[Box alloc] init];
        box.items = [NSMutableArray arrayWithObjects:item(@"one", @"1"), item(@"two", @"2"), nil];
        report("valueAtIndex:inPropertyWithKey:", [[box valueAtIndex:1 inPropertyWithKey:@"items"] isEqual:box.items[1]]);
        // Probed on macOS 26.7.3: an index outside the array raises, and the name, unique ID and append accessors have no fallback.
        BOOL rangeRaised = NO;
        @try { [box valueAtIndex:9 inPropertyWithKey:@"items"]; } @catch (NSException *e) { rangeRaised = [[e name] isEqualToString:NSRangeException]; }
        report("an index out of range raises NSRangeException", rangeRaised);
        BOOL unknown = NO;
        NSString *reason = nil;
        @try { [box valueWithName:@"two" inPropertyWithKey:@"items"]; } @catch (NSException *e) { unknown = [[e name] isEqualToString:NSUndefinedKeyException]; reason = [e reason]; }
        report("valueWithName: without an accessor raises NSUnknownKeyException naming it", unknown && [reason containsString:@"valueInItemsWithName:"]);
        unknown = NO;
        @try { [box valueWithUniqueID:@"1" inPropertyWithKey:@"items"]; } @catch (NSException *e) { unknown = [[e name] isEqualToString:NSUndefinedKeyException]; reason = [e reason]; }
        report("valueWithUniqueID: without an accessor raises NSUnknownKeyException naming it", unknown && [reason containsString:@"valueInItemsWithUniqueID:"]);
        unknown = NO;
        @try { [box insertValue:item(@"three", @"3") inPropertyWithKey:@"items"]; } @catch (NSException *e) { unknown = [[e name] isEqualToString:NSUndefinedKeyException]; reason = [e reason]; }
        report("insertValue:inPropertyWithKey: without an accessor raises NSUnknownKeyException naming it", unknown && [reason containsString:@"insertInItems:"]);
        report("the failed insertion changed nothing", [box.items count] == 2);
        [box.items addObject:item(@"three", @"3")];
        [box insertValue:item(@"zero", @"0") atIndex:0 inPropertyWithKey:@"items"];
        report("insertion at an index", [box.items count] == 4 && [[box.items[0] name] isEqual:@"zero"] && [[box.items[3] name] isEqual:@"three"]);
        report("the constant has the macOS string", [NSOperationNotSupportedForKeyException isEqualToString:@"NSOperationNotSupportedForKey"]);
        [box replaceValueAtIndex:1 inPropertyWithKey:@"items" withValue:item(@"ONE", @"1")];
        [box removeValueAtIndex:0 fromPropertyWithKey:@"items"];
        report("replace and remove", [box.items count] == 3 && [[box.items[0] name] isEqual:@"ONE"]);
        BOOL raised = NO;
        @try { [box removeValueAtIndex:99 fromPropertyWithKey:@"items"]; } @catch (NSException *e) { raised = [[e name] isEqualToString:NSRangeException]; }
        report("an out-of-range removal raises through the array proxy", raised);
        Custom *c = [[Custom alloc] init];
        c.log = [NSMutableArray array];
        id r1 = [c valueAtIndex:0 inPropertyWithKey:@"things"];
        id r2 = [c valueWithName:@"x" inPropertyWithKey:@"things"];
        id r3 = [c valueWithUniqueID:@"x" inPropertyWithKey:@"things"];
        [c insertValue:@"v" atIndex:0 inPropertyWithKey:@"things"];
        [c insertValue:@"v" inPropertyWithKey:@"things"];
        [c removeValueAtIndex:0 fromPropertyWithKey:@"things"];
        [c replaceValueAtIndex:0 inPropertyWithKey:@"things" withValue:@"v"];
        report("scripting accessors are used when the class implements them", [r1 isEqual:@"custom"] && [r2 isEqual:@"byname"] && [r3 isEqual:@"byuid"]);
        report("every scripting accessor was called", [c.log isEqual:@[@"valueIn", @"name", @"uid", @"insertAt", @"insert", @"remove", @"replace"]]);
    }
    printf("%s\n", failures ? "FAIL" : "PASS");
    return failures != 0;
}
