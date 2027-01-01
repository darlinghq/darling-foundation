// CFLAGS: -framework Foundation
// Copyright (C) 2027 Darling contributors
//
// Replacements during keyed archiving: set explicitly, by the delegate through -replaceObject:withObject:, under
// secure coding, with conditional references, and while the delegate archives something else. Manual reference
// counting.
#import <Foundation/Foundation.h>
#include <stdio.h>

static int failures;

static void expect(BOOL ok, const char *what)
{
    if (!ok)
    {
        failures++;
        printf("FAIL %s\n", what);
    }
}

@interface NSKeyedArchiver (Replacing)
- (void)replaceObject:(id)object withObject:(id)replacement;
@end

// Holds a conditional reference, written first, and a strong one.
@interface Pair : NSObject <NSCoding> { @public id weak, strong; } @end
@implementation Pair
- (void)encodeWithCoder:(NSCoder *)coder
{
    [coder encodeConditionalObject:weak forKey:@"weak"];
    [coder encodeObject:strong forKey:@"strong"];
}
- (id)initWithCoder:(NSCoder *)coder
{
    if ((self = [super init]))
    {
        weak = [[coder decodeObjectForKey:@"weak"] retain];
        strong = [[coder decodeObjectForKey:@"strong"] retain];
    }
    return self;
}
@end

@interface SelfReplacing : NSObject { @public id standIn; } @end
@implementation SelfReplacing
- (id)replacementObjectForKeyedArchiver:(NSKeyedArchiver *)archiver { return standIn; }
@end

enum { ExplicitInCallback = 1, Insecure, Nested, SameArchiver };

@interface Delegate : NSObject <NSKeyedArchiverDelegate> { @public int mode, reported, depth; NSData *inner; } @end
@implementation Delegate
- (id)archiver:(NSKeyedArchiver *)archiver willEncodeObject:(id)object
{
    if (mode == ExplicitInCallback && [object isEqual:@"x"])
        [archiver replaceObject:object withObject:@"y"];
    else if (mode == SameArchiver && [object isEqual:@"x"])
    {
        depth++;
        if (depth < 3)
            [archiver encodeObject:object forKey:@"inner"];
    }
    else if (mode == Insecure && [object isEqual:@"x"])
        return [[[Pair alloc] init] autorelease];
    else if (mode == Nested && depth == 0 && [object isEqual:@"x"])
    {
        depth++;
        NSMutableData *data = [NSMutableData data];
        NSKeyedArchiver *other = [[NSKeyedArchiver alloc] initForWritingWithMutableData:data];
        [other setDelegate:self];
        [other encodeObject:[NSArray arrayWithObjects:object, @"z", nil] forKey:@"root"];
        [other finishEncoding];
        [other release];
        inner = [data retain];
        depth--;
        return @"y";
    }
    return object;
}
- (void)archiver:(NSKeyedArchiver *)archiver willReplaceObject:(id)object withObject:(id)newObject
{
    reported++;
}
@end

// Archives root, after replacing from with to if from is given, and returns what it decodes to.
static id roundTrip(id root, id delegate, id from, id to)
{
    NSMutableData *data = [NSMutableData data];
    NSKeyedArchiver *archiver = [[NSKeyedArchiver alloc] initForWritingWithMutableData:data];
    [archiver setDelegate:delegate];
    if (from != nil)
        [archiver replaceObject:from withObject:to];
    [archiver encodeObject:root forKey:@"root"];
    [archiver finishEncoding];
    [archiver release];
    return [NSKeyedUnarchiver unarchiveObjectWithData:data];
}

int main(void)
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    NSArray *twice = [NSArray arrayWithObjects:@"x", @"x", nil], *wanted = [NSArray arrayWithObjects:@"y", @"y", nil];

    expect([roundTrip(twice, nil, @"x", @"y") isEqual:wanted], "replacement set before encoding");

    Delegate *delegate = [[[Delegate alloc] init] autorelease];
    delegate->mode = ExplicitInCallback;
    expect([roundTrip(twice, delegate, nil, nil) isEqual:[NSArray arrayWithObjects:@"x", @"y", nil]],
           "replacement set inside the callback");
    expect(delegate->reported == 1, "reported once");

    delegate->mode = Nested;
    expect([roundTrip(twice, delegate, nil, nil) isEqual:wanted], "archiving inside the callback");
    expect([[NSKeyedUnarchiver unarchiveObjectWithData:delegate->inner]
               isEqual:[NSArray arrayWithObjects:@"x", @"z", nil]], "the inner archive");
    [delegate->inner release];

    delegate->mode = SameArchiver;
    delegate->depth = 0;
    // At the top level: a keyed value cannot be added while a collection writes its elements.
    expect([roundTrip(@"x", delegate, nil, nil) isEqual:@"x"], "encoding the object inside its own question");
#ifdef DARLING
    // macOS asks again; Darling asks once, so that such a delegate cannot recurse.
    expect(delegate->depth == 1, "asked once");
#endif

#ifdef DARLING
    // macOS raises only when such an archive is read; Darling refuses to write it.
    delegate->mode = Insecure;
    NSKeyedArchiver *secure = [[[NSKeyedArchiver alloc] initRequiringSecureCoding:YES] autorelease];
    [secure setDelegate:delegate];
    BOOL raised = NO;
    @try
    {
        [secure encodeObject:twice forKey:@"root"];
    }
    @catch (NSException *exception)
    {
        raised = [[exception name] isEqualToString:NSInvalidArchiveOperationException];
    }
    expect(raised, "secure coding applies to the replacement");
#endif

    SelfReplacing *original = [[[SelfReplacing alloc] init] autorelease];
    original->standIn = @"stand-in";
    Pair *pair = [[[Pair alloc] init] autorelease];
    pair->weak = pair->strong = original;
    Pair *result = roundTrip(pair, nil, nil, nil);
    expect([result->strong isEqual:@"stand-in"] && [result->weak isEqual:@"stand-in"],
           "a conditional reference follows the object's own replacement");

    pair->weak = pair->strong = @"x";
    result = roundTrip(pair, nil, @"x", @"y");
    expect([result->strong isEqual:@"y"] && [result->weak isEqual:@"y"],
           "a conditional reference follows a replacement set explicitly");

#ifdef DARLING
    // The replacement is set after the conditional reference: before the object, or the replacement, is encoded.
    // macOS decodes nil for such a reference; Darling keeps it pointing at the replacement.
    for (int encodedFirst = 0; encodedFirst < 2; encodedFirst++)
    {
        NSMutableData *data = [NSMutableData data];
        NSKeyedArchiver *archiver = [[NSKeyedArchiver alloc] initForWritingWithMutableData:data];
        [archiver encodeConditionalObject:@"x" forKey:@"weak"];
        if (encodedFirst)
            [archiver encodeObject:@"y" forKey:@"first"];
        [archiver replaceObject:@"x" withObject:@"y"];
        if (!encodedFirst)
            [archiver encodeObject:@"x" forKey:@"strong"];
        [archiver finishEncoding];
        [archiver release];
        NSKeyedUnarchiver *unarchiver = [[[NSKeyedUnarchiver alloc] initForReadingWithData:data] autorelease];
        expect([[unarchiver decodeObjectForKey:@"weak"] isEqual:@"y"],
               "a conditional reference follows a later replacement");
    }
#endif

    [pool drain];
    printf(failures ? "%d FAILURES\n" : "PASS\n", failures);
    return failures != 0;
}
