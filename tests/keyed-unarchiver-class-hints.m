// Copyright (C) 2026 Lubos Dolezel
//
// +classFallbacksForKeyedArchiver and $classhints: the archiver writes the names, and an unarchiver
// that has no class of the archived name uses the first of them it has, before it asks its delegate.
// Binary and XML archives, with and without secure coding. The expected results were observed on
// macOS 10.14.4 and 26.7.3 (x86_64). Manual reference counting (i386).
#import <Foundation/Foundation.h>
#include <stdio.h>

static int failures;
#define CHECK(cond, ...) do { if (!(cond)) { failures++; printf("FAIL %s:%d: ", __func__, __LINE__); printf(__VA_ARGS__); printf("\n"); } } while (0)

@interface HintBase : NSObject <NSSecureCoding> { @public int value; } @end
@implementation HintBase
+ (BOOL)supportsSecureCoding { return YES; }
- (void)encodeWithCoder:(NSCoder *)c { [c encodeInt:value forKey:@"value"]; }
- (id)initWithCoder:(NSCoder *)c { if ((self = [super init])) value = [c decodeIntForKey:@"value"]; return self; }
@end

@interface HintOther : HintBase @end
@implementation HintOther @end

@interface HintOffers : HintBase @end
@implementation HintOffers
+ (NSArray *)classFallbacksForKeyedArchiver { return [NSArray arrayWithObjects:@"HintNoSuchClass", @"HintBase", nil]; }
@end

@interface HintInherits : HintOffers @end
@implementation HintInherits @end

@interface HintOffersNothing : HintBase @end
@implementation HintOffersNothing
+ (NSArray *)classFallbacksForKeyedArchiver { return [NSArray array]; }
@end

@interface HintDelegate : NSObject <NSKeyedUnarchiverDelegate> { @public Class answer; int asked; BOOL namesMatch; } @end
@implementation HintDelegate
- (Class)unarchiver:(NSKeyedUnarchiver *)u cannotDecodeObjectOfClassName:(NSString *)name originalClasses:(NSArray *)names
{
    asked++;
    namesMatch = [name isEqualToString:@"HintGone"] && [names isEqualToArray:[NSArray arrayWithObjects:@"HintGone", @"NSObject", nil]];
    return answer;
}
@end

static NSData *archive(id object, NSPropertyListFormat format, NSString *codedName)
{
    NSMutableData *data = [NSMutableData data];
    NSKeyedArchiver *a = [[NSKeyedArchiver alloc] initForWritingWithMutableData:data];
    [a setOutputFormat:format];
    if (codedName != nil)
        [a setClassName:codedName forClass:[object class]];
    [a encodeObject:object forKey:@"o"];
    [a finishEncoding];
    [a release];
    return data;
}

// The entry that describes the class named `name` in an archive.
static NSDictionary *classEntry(NSData *data, NSString *name)
{
    NSDictionary *plist = [NSPropertyListSerialization propertyListWithData:data options:0 format:NULL error:NULL];
    for (id entry in [plist objectForKey:@"$objects"])
        if ([entry isKindOfClass:[NSDictionary class]] && [[entry objectForKey:@"$classname"] isEqual:name])
            return entry;
    return nil;
}

// An archive of a HintBase whose class is renamed to `name` and given `hints`.
static NSData *renamed(NSString *name, id hints, NSPropertyListFormat format)
{
    HintBase *object = [[HintBase alloc] init];
    object->value = 42;
    NSData *data = archive(object, format, nil);
    [object release];
    NSMutableDictionary *plist = [NSPropertyListSerialization propertyListWithData:data options:NSPropertyListMutableContainers format:NULL error:NULL];
    for (id entry in [plist objectForKey:@"$objects"])
    {
        if (![entry isKindOfClass:[NSDictionary class]] || [entry objectForKey:@"$classname"] == nil)
            continue;
        [entry setObject:name forKey:@"$classname"];
        [entry setObject:[NSArray arrayWithObjects:name, @"NSObject", nil] forKey:@"$classes"];
        if (hints != nil)
            [entry setObject:hints forKey:@"$classhints"];
    }
    return [NSPropertyListSerialization dataWithPropertyList:plist format:format options:0 error:NULL];
}

static NSArray *names(NSString *first, NSString *second)
{
    return [NSArray arrayWithObjects:first, second, nil];
}

// Decodes with an error-reporting unarchiver; checks the class (nil: a corrupt-read error) and the value.
static void expect(NSData *data, Class wanted, Class allowed, HintDelegate *delegate, NSString *mapName, const char *what)
{
    NSError *error = nil;
    NSKeyedUnarchiver *u = [[NSKeyedUnarchiver alloc] initForReadingFromData:data error:&error];
    [u setRequiresSecureCoding:allowed != Nil];
    [u setDelegate:delegate];
    if (mapName != nil)
        [u setClass:[HintOther class] forClassName:mapName];
    id result = allowed != Nil ? [u decodeObjectOfClass:allowed forKey:@"o"] : [u decodeObjectForKey:@"o"];
    if (wanted == Nil)
    {
        CHECK(result == nil, "%s: got a %s", what, object_getClassName(result));
        CHECK([[u error] code] == NSCoderReadCorruptError, "%s: error %ld", what, (long)[[u error] code]);
    }
    else
    {
        CHECK([result isMemberOfClass:wanted], "%s: got %s, error %s", what, result ? object_getClassName(result) : "nil", [[[u error] description] UTF8String]);
        CHECK(result == nil || ((HintBase *)result)->value == 42, "%s: value", what);
    }
    [u release];
}

static void testArchiver(NSPropertyListFormat format)
{
    NSArray *offered = names(@"HintNoSuchClass", @"HintBase");
    CHECK([[classEntry(archive([[[HintOffers alloc] init] autorelease], format, nil), @"HintOffers") objectForKey:@"$classhints"] isEqual:offered], "hints of the class");
    CHECK([[classEntry(archive([[[HintInherits alloc] init] autorelease], format, nil), @"HintInherits") objectForKey:@"$classhints"] isEqual:offered], "inherited hints");
    NSDictionary *entry = classEntry(archive([[[HintOffersNothing alloc] init] autorelease], format, nil), @"HintOffersNothing");
    CHECK(entry != nil && [entry objectForKey:@"$classhints"] == nil, "an empty list is not written");
    entry = classEntry(archive([[[HintBase alloc] init] autorelease], format, nil), @"HintBase");
    CHECK(entry != nil && [entry objectForKey:@"$classhints"] == nil, "no list, no hints");
    entry = classEntry(archive([[[HintOffers alloc] init] autorelease], format, @"HintCoded"), @"HintCoded");
    CHECK(entry != nil && [entry objectForKey:@"$classhints"] == nil, "a renamed class gets no hints");
}

static void testUnarchiver(NSPropertyListFormat format)
{
    Class base = [HintBase class], other = [HintOther class];
    expect(renamed(@"HintGone", names(@"HintNoSuchClass", @"HintOther"), format), other, Nil, nil, nil, "second hint");
    expect(renamed(@"HintGone", names(@"HintBase", @"HintOther"), format), base, Nil, nil, nil, "first hint that is loaded");
    expect(renamed(@"HintOther", names(@"HintBase", @"HintBase"), format), other, Nil, nil, nil, "a loaded name ignores hints");
    expect(renamed(@"HintGone", [NSArray array], format), Nil, Nil, nil, nil, "empty hints");
    expect(renamed(@"HintGone", nil, format), Nil, Nil, nil, nil, "no hints");
    expect(renamed(@"HintGone", @"HintBase", format), Nil, Nil, nil, nil, "a string is not a list of hints");
    expect(renamed(@"HintGone", names(@"HintBase", @"HintBase"), format), other, Nil, nil, @"HintGone", "setClass: of the name beats hints");
    expect(renamed(@"HintGone", names(@"HintMapped", @"HintBase"), format), base, Nil, nil, @"HintMapped", "a hint is not looked up in the map");
    expect(renamed(@"HintGone", names(@"HintBase", @"HintBase"), format), base, Nil, nil, @"HintBase", "a loaded hint is not remapped");

    HintDelegate *delegate = [[[HintDelegate alloc] init] autorelease];
    delegate->answer = other;
    expect(renamed(@"HintGone", names(@"HintBase", @"HintBase"), format), base, Nil, delegate, nil, "hints come before the delegate");
    CHECK(delegate->asked == 0, "delegate asked %d times", delegate->asked);
    expect(renamed(@"HintGone", names(@"HintNoSuchClass", @"HintNoSuchClass"), format), other, Nil, delegate, nil, "delegate after unknown hints");
    CHECK(delegate->asked == 1 && delegate->namesMatch, "delegate asked %d times, names %d", delegate->asked, delegate->namesMatch);
    expect(renamed(@"HintGone", nil, format), other, base, delegate, nil, "delegate under secure coding");
    delegate->answer = Nil;
    expect(renamed(@"HintGone", nil, format), Nil, Nil, delegate, nil, "delegate without an answer");

    expect(renamed(@"HintGone", names(@"HintNoSuchClass", @"HintBase"), format), base, base, nil, nil, "allowed hint");
    expect(renamed(@"HintGone", names(@"HintBase", @"HintOther"), format), Nil, other, nil, nil, "only the first loaded hint is checked");
    expect(renamed(@"HintGone", names(@"NSObject", @"HintBase"), format), Nil, base, nil, nil, "hint without secure coding");

    // The raising failure policy, as unarchivers made with -initForReadingWithData: have it.
    NSKeyedUnarchiver *u = [[NSKeyedUnarchiver alloc] initForReadingWithData:renamed(@"HintGone", nil, format)];
    BOOL raised = NO;
    @try
    {
        [u decodeObjectForKey:@"o"];
    }
    @catch (NSException *exception)
    {
        raised = [[exception name] isEqualToString:NSInvalidUnarchiveOperationException];
    }
    CHECK(raised, "an unknown class raises");
    [u release];
}

int main(void)
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    NSPropertyListFormat formats[] = { NSPropertyListBinaryFormat_v1_0, NSPropertyListXMLFormat_v1_0 };
    for (int i = 0; i < 2; i++)
    {
        printf("format %d\n", (int)formats[i]);
        testArchiver(formats[i]);
        testUnarchiver(formats[i]);
    }
    [pool drain];
    printf(failures ? "%d FAILURES\n" : "PASS\n", failures);
    return failures != 0;
}
