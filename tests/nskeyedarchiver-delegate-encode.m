// CFLAGS: -framework Foundation
// Copyright (C) 2027 Darling contributors
//
// NSKeyedArchiverDelegate: -archiver:willEncodeObject: substitutes or drops objects, and
// -archiver:didEncodeObject: follows what is written (NSKeyedArchiverDelegate reference). The pages do not settle how
// often didEncodeObject: is sent, or that a replacement is not asked about again; those expectations are assumptions.
// Manual reference counting.
#import <Foundation/Foundation.h>
#include <stdio.h>

static int failures;
static int liveStandIns;

static void expect(BOOL ok, const char *what)
{
    if (!ok)
    {
        failures++;
        printf("FAIL %s\n", what);
    }
}

@interface Box : NSObject <NSCoding> { @public NSString *name; id items, dropped, weak, nothing; Box *standIn; BOOL counted; } @end
@implementation Box
- (id)replacementObjectForKeyedArchiver:(NSKeyedArchiver *)archiver
{
    return standIn != nil ? (id)standIn : self;
}
- (void)encodeWithCoder:(NSCoder *)coder
{
    // The conditional reference comes first, before its target is written.
    [coder encodeConditionalObject:weak forKey:@"weak"];
    [coder encodeObject:name forKey:@"name"];
    [coder encodeObject:items forKey:@"items"];
    [coder encodeObject:dropped forKey:@"dropped"];
    [coder encodeObject:nothing forKey:@"nothing"];
}
- (id)initWithCoder:(NSCoder *)coder
{
    if ((self = [super init]))
    {
        weak = [[coder decodeObjectForKey:@"weak"] retain];
        name = [[coder decodeObjectForKey:@"name"] retain];
        items = [[coder decodeObjectForKey:@"items"] retain];
        dropped = [[coder decodeObjectForKey:@"dropped"] retain];
    }
    return self;
}
- (void)dealloc
{
    liveStandIns -= counted;
    [super dealloc];
}
@end

static Box *box(NSString *name)
{
    Box *result = [[[Box alloc] init] autorelease];
    result->name = name;
    return result;
}

static NSUInteger countOf(NSArray *list, id object)
{
    NSUInteger count = 0;
    for (id entry in list)
        count += entry == object;
    return count;
}

@interface Delegate : NSObject <NSKeyedArchiverDelegate> { @public NSMutableArray *asked, *done, *replaced; int nils; } @end
@implementation Delegate
- (id)init
{
    if ((self = [super init]))
    {
        asked = [[NSMutableArray alloc] init];
        done = [[NSMutableArray alloc] init];
        replaced = [[NSMutableArray alloc] init];
    }
    return self;
}
- (id)archiver:(NSKeyedArchiver *)archiver willEncodeObject:(id)object
{
    expect(object != nil, "asked about nil");
    [asked addObject:object];
    if ([object isKindOfClass:[Box class]])
    {
        NSString *name = ((Box *)object)->name;
        if ([name isEqualToString:@"drop"])
            return nil;
        if ([name isEqualToString:@"swap"] || [name isEqualToString:@"stand-in"])
        {
            Box *result = box([name isEqualToString:@"swap"] ? @"swapped" : @"final");
            result->counted = YES;
            liveStandIns++;
            return result;
        }
    }
    else if ([object isEqual:@"secret"])
        return [NSString stringWithFormat:@"%@", @"public"];
    else if ([object isEqual:[NSNumber numberWithInt:7]])
        return [NSNumber numberWithInt:8];
    return object;
}
- (void)archiver:(NSKeyedArchiver *)archiver didEncodeObject:(id)object
{
    if (object == nil)
        nils++;
    else
        [done addObject:object];
}
- (void)archiver:(NSKeyedArchiver *)archiver willReplaceObject:(id)object withObject:(id)newObject
{
    [replaced addObject:object];
}
@end

static NSData *archive(id root, id delegate)
{
    NSMutableData *data = [NSMutableData data];
    NSKeyedArchiver *archiver = [[NSKeyedArchiver alloc] initForWritingWithMutableData:data];
    [archiver setDelegate:delegate];
    [archiver encodeObject:root forKey:@"root"];
    [archiver finishEncoding];
    [archiver release];
    return data;
}

static id unarchive(NSData *data)
{
    return [NSKeyedUnarchiver unarchiveObjectWithData:data];
}

static void testSubstitution(void)
{
    Box *root = box(@"root"), *swap = box(@"swap"), *drop = box(@"drop"), *kept = box(@"kept"), *loose = box(@"loose");
    NSString *secret = @"secret";
    NSNumber *seven = [NSNumber numberWithInt:7];
    root->weak = swap;
    root->items = [NSArray arrayWithObjects:swap, swap, secret, seven, root, kept, nil];
    root->dropped = drop;
    kept->dropped = drop;
    kept->weak = loose;

    Delegate *delegate = [[Delegate alloc] init];
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    Box *result = [unarchive(archive(root, delegate)) retain];

    expect([result->items count] == 6, "item count");
    if ([result->items count] == 6)
    {
        Box *first = [result->items objectAtIndex:0];
        expect([first->name isEqualToString:@"swapped"], "object replaced");
        expect(first == [result->items objectAtIndex:1], "replacement keeps its identity");
        expect(first == result->weak, "conditional reference follows the replacement");
        expect([[result->items objectAtIndex:2] isEqual:@"public"], "string replaced");
        expect([[result->items objectAtIndex:3] intValue] == 8, "number replaced");
        expect([result->items objectAtIndex:4] == result, "cycle");
        Box *last = [result->items objectAtIndex:5];
        expect([last->name isEqualToString:@"kept"] && last->weak == nil, "conditional-only object left out");
    }
    expect(result->dropped == nil, "nil answer encodes nil");
    expect([result->items count] == 6 && ((Box *)[result->items objectAtIndex:5])->dropped == nil, "dropped again");
    expect(countOf(delegate->asked, drop) == 1, "asked once about a dropped object");

    expect(countOf(delegate->asked, swap) == 1, "asked once about a repeated object");
    expect(countOf(delegate->asked, root) == 1, "asked once about a cycle");
    expect(countOf(delegate->asked, loose) == 1, "asked about a conditional object");
    for (Box *entry in delegate->asked)
        expect(![entry isKindOfClass:[Box class]] || !entry->counted, "not asked about the replacement");

    expect(countOf(delegate->done, swap) == 0 && countOf(delegate->done, loose) == 0, "nothing reported for unwritten objects");
    expect(countOf(delegate->done, root) == 1 && [delegate->done lastObject] == root, "the root is reported last, once");
    expect(countOf(delegate->done, kept) == 1, "written object reported once");
    expect(delegate->nils == 0, "nil not reported");

    expect(countOf(delegate->replaced, swap) == 1 && countOf(delegate->replaced, drop) == 1 &&
           countOf(delegate->replaced, secret) == 1, "substitutions reported");
    expect(countOf(delegate->replaced, kept) == 0, "an unchanged object is not a substitution");

    [result release];
    [delegate->asked removeAllObjects];
    [delegate->done removeAllObjects];
    [delegate release];
    [pool drain];
    expect(liveStandIns == 0, "replacements released with the archiver");
}

static void testOwnReplacement(void)
{
    Box *original = box(@"original"), *standIn = box(@"stand-in"), *root = box(@"root");
    original->standIn = standIn;
    root->items = [NSArray arrayWithObjects:original, original, nil];

    Delegate *delegate = [[[Delegate alloc] init] autorelease];
    Box *result = unarchive(archive(root, delegate));
    expect([result->items count] == 2, "item count after own replacement");
    if ([result->items count] == 2)
    {
        Box *first = [result->items objectAtIndex:0];
        expect([first->name isEqualToString:@"final"] && first == [result->items objectAtIndex:1],
               "delegate replaces the object's own replacement");
    }
    expect(countOf(delegate->asked, original) == 0 && countOf(delegate->asked, standIn) == 1,
           "asked after the object's own replacement");
    expect(countOf(delegate->replaced, original) == 1 && countOf(delegate->replaced, standIn) == 0,
           "the delegate's substitution is reported for the original");
}

// The archive of a delegate without the methods, against its expected content.
static void testPassiveDelegate(void)
{
    NSArray *root = [NSArray arrayWithObjects:@"a", [NSNumber numberWithInt:7], @"a", nil];
    NSMutableData *data = [NSMutableData data];
    NSKeyedArchiver *archiver = [[NSKeyedArchiver alloc] initForWritingWithMutableData:data];
    [archiver setOutputFormat:NSPropertyListXMLFormat_v1_0];
    [archiver setDelegate:(id)[[[NSObject alloc] init] autorelease]];
    [archiver encodeObject:root forKey:@"root"];
    [archiver finishEncoding];
    [archiver release];

    NSString *text = [[[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] autorelease];
    NSRange start = [text rangeOfString:@"<dict>"];
    expect(start.length != 0, "XML archive");
    if (start.length == 0)
        return;
    NSArray *lines = [[text substringFromIndex:start.location]
        componentsSeparatedByCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
#define UID(n) @"<dict><key>CF$UID</key><integer>" n @"</integer></dict>"
    NSString *wanted = [@"<dict>"
        @"<key>$archiver</key><string>NSKeyedArchiver</string>"
        @"<key>$objects</key><array><string>$null</string>"
        @"<dict><key>$class</key>" UID("4") @"<key>NS.objects</key><array>" UID("2") UID("3") UID("2") @"</array></dict>"
        @"<string>a</string><integer>7</integer>"
        @"<dict><key>$classes</key><array><string>NSArray</string><string>NSObject</string></array>"
        @"<key>$classname</key><string>NSArray</string></dict></array>"
        @"<key>$top</key><dict><key>root</key>" UID("1") @"</dict>"
        @"<key>$version</key><integer>100000</integer></dict>"
        stringByAppendingString:@"</plist>"];
    expect([[lines componentsJoinedByString:@""] isEqualToString:wanted], "a delegate without the methods changes nothing");
}

int main(void)
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    testSubstitution();
    testOwnReplacement();
    testPassiveDelegate();
    [pool drain];
    printf(failures ? "%d FAILURES\n" : "PASS\n", failures);
    return failures != 0;
}
