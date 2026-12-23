// Copyright (C) 2026 Darling Team
//
// Guest test: NSScriptWhoseTest, NSLogicalTest and NSSpecifierTest. The expected values come from the
// public documentation for these classes (developer.apple.com, Foundation), not from observation of
// macOS. The empty and nil list results (AND is true, OR is false), the exception for a nil NOT
// subtest and what the documentation leaves open in a specifier test are the implementation's own choices,
// not documented behavior.
#import <Foundation/Foundation.h>

static int failures;

static void report(const char *name, BOOL ok)
{
    printf("%s: %s\n", ok ? "PASS" : "FAIL", name);
    if (!ok)
        failures++;
}

// A test whose result is fixed, to feed the logical combinations.
@interface FixedTest : NSScriptWhoseTest
{
    BOOL _value;
}
- (instancetype)initWithValue:(BOOL)value;
@end

@implementation FixedTest
- (instancetype)initWithValue:(BOOL)value
{
    if ((self = [super init]))
        _value = value;
    return self;
}
- (BOOL)isTrue
{
    return _value;
}
@end

static int counted;

// A true test that counts how often it is asked.
@interface CountingTest : NSScriptWhoseTest
@end

@implementation CountingTest
- (BOOL)isTrue
{
    counted++;
    return YES;
}
@end

static NSScriptWhoseTest *constant(BOOL value)
{
    return [[FixedTest alloc] initWithValue:value];
}

static BOOL andOf(NSArray *tests)
{
    return [[[NSLogicalTest alloc] initAndTestWithTests:tests] isTrue];
}

static BOOL orOf(NSArray *tests)
{
    return [[[NSLogicalTest alloc] initOrTestWithTests:tests] isTrue];
}

static BOOL notOf(NSScriptWhoseTest *test)
{
    return [[[NSLogicalTest alloc] initNotTestWithTest:test] isTrue];
}

// An object with its own scripting comparisons, which say what a plain comparison would not.
@interface WTWord : NSObject
@end
@implementation WTWord
- (BOOL)scriptingIsEqualTo:(id)object { return [object isEqual:[NSNumber numberWithInt:7]]; }
- (BOOL)scriptingIsLessThan:(id)object { return [object isEqual:[NSNumber numberWithInt:7]]; }
- (BOOL)scriptingBeginsWith:(id)object { return [object isEqual:[NSNumber numberWithInt:7]]; }
@end

// Takes any string for itself and has no scripting comparisons.
@interface WTAlias : NSObject
@end
@implementation WTAlias
- (BOOL)isEqual:(id)object { return self == object || [object isKindOfClass:[NSString class]]; }
@end

// Only the ordering methods, about its own rank and a number.
@interface WTRank : NSObject
@end
@implementation WTRank
- (BOOL)scriptingIsLessThanOrEqualTo:(id)object { return 2 <= [object intValue]; }
- (BOOL)scriptingIsLessThan:(id)object { return 2 < [object intValue]; }
- (BOOL)scriptingIsGreaterThanOrEqualTo:(id)object { return 2 >= [object intValue]; }
- (BOOL)scriptingIsGreaterThan:(id)object { return 2 > [object intValue]; }
@end

@interface WTItem : NSObject
{
@public
    id value;
}
@end
@implementation WTItem
- (id)value { return value; }
@end

static NSScriptClassDescription *itemDescription(void)
{
    static NSScriptClassDescription *description;
    if (description == nil)
        description = [[NSScriptClassDescription alloc] initWithSuiteName:@"WTSuite" className:@"WTItem"
            dictionary:[NSDictionary dictionaryWithObject:@"witm" forKey:@"AppleEventCode"]];
    return description;
}

// A property of the object being tested.
static NSPropertySpecifier *ofTested(NSString *key)
{
    NSPropertySpecifier *specifier = [[[NSPropertySpecifier alloc]
        initWithContainerClassDescription:itemDescription() containerSpecifier:nil key:key] autorelease];
    [specifier setContainerIsObjectBeingTested:YES];
    return specifier;
}

static BOOL passes(id value, NSTestComparisonOperation operation, id other)
{
    WTItem *item = [[[WTItem alloc] init] autorelease];
    item->value = value;
    [[NSScriptExecutionContext sharedScriptExecutionContext] setObjectBeingTested:item];
    BOOL result = [[[[NSSpecifierTest alloc] initWithObjectSpecifier:ofTested(@"value") comparisonOperator:operation
        testObject:other] autorelease] isTrue];
    [[NSScriptExecutionContext sharedScriptExecutionContext] setObjectBeingTested:nil];
    return result;
}

static void testSpecifierTests(void)
{
    NSNumber *one = [NSNumber numberWithInt:1], *two = [NSNumber numberWithInt:2];
    report("equal", passes(one, NSEqualToComparison, [NSNumber numberWithInt:1])
        && !passes(one, NSEqualToComparison, two) && !passes(@"1", NSEqualToComparison, one));
    report("less than", passes(one, NSLessThanComparison, two) && !passes(two, NSLessThanComparison, two)
        && !passes(two, NSLessThanComparison, one));
    report("less than or equal", passes(one, NSLessThanOrEqualToComparison, two)
        && passes(two, NSLessThanOrEqualToComparison, two) && !passes(two, NSLessThanOrEqualToComparison, one));
    report("greater than", passes(two, NSGreaterThanComparison, one) && !passes(two, NSGreaterThanComparison, two)
        && !passes(one, NSGreaterThanComparison, two));
    report("greater than or equal", passes(two, NSGreaterThanOrEqualToComparison, one)
        && passes(two, NSGreaterThanOrEqualToComparison, two) && !passes(one, NSGreaterThanOrEqualToComparison, two));

    report("string begins", passes(@"abc", NSBeginsWithComparison, @"ab")
        && !passes(@"abc", NSBeginsWithComparison, @"bc") && passes(@"abc", NSBeginsWithComparison, @"AB"));
    report("string ends", passes(@"abc", NSEndsWithComparison, @"bc") && !passes(@"abc", NSEndsWithComparison, @"ab"));
    report("string contains", passes(@"abc", NSContainsComparison, @"b") && !passes(@"abc", NSContainsComparison, @"d")
        && !passes(@"abc", NSContainsComparison, @"") && !passes(@"1", NSContainsComparison, one)
        && !passes(one, NSContainsComparison, one));
    NSAttributedString *styled = [[[NSAttributedString alloc] initWithString:@"abc"] autorelease];
    report("attributed string", passes(styled, NSEqualToComparison, @"abc")
        && passes(styled, NSBeginsWithComparison, @"a"));

    NSArray *list = [NSArray arrayWithObjects:@"a", @"b", @"c", nil];
    NSArray *head = [NSArray arrayWithObjects:@"a", @"b", nil], *tail = [NSArray arrayWithObjects:@"b", @"c", nil];
    NSArray *gap = [NSArray arrayWithObjects:@"a", @"c", nil];
    report("list begins", passes(list, NSBeginsWithComparison, head) && !passes(list, NSBeginsWithComparison, tail)
        && passes(list, NSBeginsWithComparison, @"a") && !passes(list, NSBeginsWithComparison, @"b"));
    report("list ends", passes(list, NSEndsWithComparison, tail) && !passes(list, NSEndsWithComparison, head)
        && passes(list, NSEndsWithComparison, @"c"));
    report("list contains", passes(list, NSContainsComparison, tail) && passes(list, NSContainsComparison, @"b")
        && !passes(list, NSContainsComparison, gap) && !passes(list, NSContainsComparison, [NSArray array]));

    NSAttributedString *start = [[[NSAttributedString alloc] initWithString:@"ab"] autorelease];
    report("NSString's scripting comparisons", [@"abc" scriptingIsEqualTo:@"abc"]
        && [@"abc" scriptingIsEqualTo:@"abc"] && [@"abc" scriptingIsLessThan:@"ABD"]
        && [@"abc" scriptingIsLessThanOrEqualTo:@"abc"] && [@"abd" scriptingIsGreaterThan:@"abc"]
        && ![@"abc" scriptingIsGreaterThanOrEqualTo:@"abd"] && [@"abc" scriptingBeginsWith:start]
        && [@"abc" scriptingEndsWith:@"bc"] && [@"abc" scriptingContains:@"b"] && ![@"abc" scriptingContains:one]);
    report("NSAttributedString's scripting comparisons", [styled scriptingIsEqualTo:@"abc"]
        && [styled scriptingIsLessThan:@"abd"] && [styled scriptingContains:start] && ![styled scriptingEndsWith:start]);
    report("no other object has them", ![NSObject instancesRespondToSelector:@selector(scriptingIsEqualTo:)]
        && ![one respondsToSelector:@selector(scriptingContains:)]
        && ![[NSArray array] respondsToSelector:@selector(scriptingBeginsWith:)]);

    WTWord *word = [[[WTWord alloc] init] autorelease];
    NSNumber *seven = [NSNumber numberWithInt:7];
    report("the value's scripting comparison", passes(word, NSEqualToComparison, seven)
        && !passes(word, NSEqualToComparison, word) && passes(word, NSBeginsWithComparison, seven));
    report("the test object's inverse", passes(seven, NSEqualToComparison, word)
        && passes(seven, NSGreaterThanComparison, word) && !passes(one, NSGreaterThanComparison, word));

    report("a string test object decides by its own method",
        !passes([[[WTAlias alloc] init] autorelease], NSEqualToComparison, @"abc"));

    // Whether 1, 2 and 3 pass against the rank 2: a different answer for each operator, so no inverse can stand in
    // for another.
    NSTestComparisonOperation orderings[] = { NSLessThanComparison, NSLessThanOrEqualToComparison,
        NSGreaterThanComparison, NSGreaterThanOrEqualToComparison };
    const char *expected[] = { "100", "110", "001", "011" };
    WTRank *rank = [[[WTRank alloc] init] autorelease];
    BOOL inverses = YES;
    for (int i = 0; i < 4; i++)
        for (int v = 1; v <= 3; v++)
            inverses = inverses && passes([NSNumber numberWithInt:v], orderings[i], rank) == (expected[i][v - 1] == '1');
    report("the test object's inverse of each ordering", inverses);

    report("nil passes nothing", !passes(nil, NSEqualToComparison, one) && !passes(one, NSEqualToComparison, nil)
        && !passes(nil, NSEqualToComparison, nil) && !passes(nil, NSContainsComparison, one));
    report("NSNull is a value", passes([NSNull null], NSEqualToComparison, [NSNull null])
        && !passes([NSNull null], NSEqualToComparison, one));
    report("a specifier as test object", passes(one, NSEqualToComparison, ofTested(@"value"))
        && !passes(one, NSEqualToComparison, ofTested(@"missing")));
    report("unknown key", !passes(one, NSEqualToComparison, ofTested(@"missing"))
        && !andOf([NSArray arrayWithObject:[[[NSSpecifierTest alloc] initWithObjectSpecifier:ofTested(@"missing")
            comparisonOperator:NSEqualToComparison testObject:one] autorelease]]));
    report("no specifier", ![[[[NSSpecifierTest alloc] initWithObjectSpecifier:nil
        comparisonOperator:NSEqualToComparison testObject:@"x"] autorelease] isTrue]);

    BOOL raised = NO;
    @try {
        passes(one, (NSTestComparisonOperation)99, one);
    } @catch (NSException *e) {
        raised = [[e name] isEqualToString:NSInternalInconsistencyException];
    }
    report("unknown operator raises", raised);
    [[NSScriptExecutionContext sharedScriptExecutionContext] setObjectBeingTested:nil];
}

// An element of the collection the whose specifiers filter.
@interface WTShape : NSObject
{
@public
    int w;
    NSString *color;
    NSArray *parts;
}
@end
@implementation WTShape
- (NSNumber *)w { return [NSNumber numberWithInt:w]; }
- (NSString *)color { return color; }
- (NSArray *)parts { return parts; }
@end

@interface WTDoc : NSObject
{
@public
    NSArray *shapes;
}
@end
@implementation WTDoc
- (NSArray *)shapes { return shapes; }
@end

// Records the object being tested, and raises on request.
@interface WTWatching : NSScriptWhoseTest
{
@public
    NSMutableArray *seen;
    BOOL raises;
}
@end
@implementation WTWatching
- (BOOL)isTrue
{
    [seen addObject:[[NSScriptExecutionContext sharedScriptExecutionContext] objectBeingTested]];
    if (raises)
        [NSException raise:NSGenericException format:@"test"];
    return NO;
}
@end

static WTShape *shape(int w, NSString *color)
{
    WTShape *result = [[[WTShape alloc] init] autorelease];
    result->w = w;
    result->color = color;
    return result;
}

static NSScriptWhoseTest *compare(NSScriptObjectSpecifier *specifier, NSTestComparisonOperation operation, id other)
{
    return [[[NSSpecifierTest alloc] initWithObjectSpecifier:specifier comparisonOperator:operation
                                                  testObject:other] autorelease];
}

static NSScriptWhoseTest *colorIs(NSString *color)
{
    return compare(ofTested(@"color"), NSEqualToComparison, color);
}

static NSWhoseSpecifier *whose(NSString *key, NSScriptWhoseTest *test)
{
    return [[[NSWhoseSpecifier alloc] initWithContainerClassDescription:itemDescription() containerSpecifier:nil
                                                                    key:key test:test] autorelease];
}

// Whether the specifier names exactly the objects at the given places of the list, -1 ending them.
static BOOL gives(NSScriptObjectSpecifier *specifier, id container, NSArray *list, int a, int b, int c)
{
    NSMutableArray *expected = [NSMutableArray array];
    int places[] = { a, b, c };
    for (int i = 0; i < 3 && places[i] >= 0; i++)
        [expected addObject:[list objectAtIndex:places[i]]];
    id result = [specifier objectsByEvaluatingWithContainers:container];
    if ([expected count] == 0)
        return result == nil && [specifier evaluationErrorNumber] == NSInvalidIndexSpecifierError;
    // Every object that passes comes as a list, also a single one.
    BOOL asList = [specifier isKindOfClass:[NSWhoseSpecifier class]]
        && [(NSWhoseSpecifier *)specifier startSubelementIdentifier] == NSEverySubelement;
    id wanted = [expected count] == 1 && !asList ? [expected objectAtIndex:0] : (id)expected;
    return [result isEqual:wanted] && [specifier evaluationErrorNumber] == NSNoSpecifierError;
}

// An empty list and no error: what a filtered "every" gives when nothing passes.
static BOOL none(NSScriptObjectSpecifier *specifier, id container)
{
    id result = [specifier objectsByEvaluatingWithContainers:container];
    return [result isEqual:[NSArray array]] && [specifier evaluationErrorNumber] == NSNoSpecifierError;
}

// QUIRK test, see NSScriptWhoseTests.m: macOS 10.14.4 and 26.7.3 ignore case, but not diacritics.
static void testScriptingStringCase(void)
{
    report("comparisons ignore case", [@"abc" scriptingIsEqualTo:@"ABC"] && [@"Abc" scriptingBeginsWith:@"a"]
        && [@"abc" scriptingEndsWith:@"BC"] && [@"abc" scriptingContains:@"B"] && [@"a" scriptingIsLessThan:@"B"]
        && ![@"e" scriptingIsEqualTo:@"\u00e9"]);
    report("nothing and empty match nothing", ![@"a" scriptingIsEqualTo:nil] && ![@"" scriptingContains:@""]
        && ![@"a" scriptingBeginsWith:@""] && ![@"5" scriptingIsEqualTo:[NSNumber numberWithInt:5]]);
}

static void testWhoseSpecifiers(void)
{
    WTDoc *doc = [[[WTDoc alloc] init] autorelease];
    // The places 0, 2, 4 and 5 are red.
    NSArray *s = [NSArray arrayWithObjects:shape(1, @"red"), shape(2, @"blue"), shape(3, @"red"), shape(4, @"blue"),
        shape(5, @"red"), shape(6, @"red"), nil];
    doc->shapes = s;
    NSWhoseSpecifier *red = whose(@"shapes", colorIs(@"red"));
    report("whose: defaults", [red startSubelementIdentifier] == NSEverySubelement
        && [red endSubelementIdentifier] == NSNoSubelement && [red test] != nil);
    report("whose: sub-element numbers", NSIndexSubelement == 0 && NSEverySubelement == 1 && NSMiddleSubelement == 2
        && NSRandomSubelement == 3 && NSNoSubelement == 4);
    id result = [red objectsByEvaluatingWithContainers:doc];
    report("whose: every", [result isEqual:[NSArray arrayWithObjects:[s objectAtIndex:0], [s objectAtIndex:2],
        [s objectAtIndex:4], [s objectAtIndex:5], nil]]);
    NSInteger count = 0, *indices = [red indicesOfObjectsByEvaluatingWithContainer:doc count:&count];
    report("whose: places in the whole collection", count == 4 && indices[0] == 0 && indices[1] == 2
        && indices[2] == 4 && indices[3] == 5);

    [red setEndSubelementIdentifier:NSIndexSubelement];
    [red setEndSubelementIndex:0];
    report("whose: every ignores the end", [[red objectsByEvaluatingWithContainers:doc] count] == 4);
    [red setStartSubelementIdentifier:NSIndexSubelement];
    report("whose: the first", gives(red, doc, s, 0, -1, -1));
    [red setStartSubelementIndex:1];
    [red setEndSubelementIndex:3];
    report("whose: a run", gives(red, doc, s, 2, 4, 5));
    [red setStartSubelementIndex:-1];
    [red setEndSubelementIndex:-2];
    report("whose: from the end, reversed", gives(red, doc, s, 4, 5, -1));
    [red setEndSubelementIdentifier:NSNoSubelement];
    [red setStartSubelementIndex:1];
    report("whose: no end", gives(red, doc, s, 2, -1, -1));
    [red setEndSubelementIdentifier:NSEverySubelement];
    report("whose: every as end", gives(red, doc, s, 2, 4, 5));
    [red setStartSubelementIdentifier:NSMiddleSubelement];
    report("whose: middle to the last", gives(red, doc, s, 2, 4, 5));
    [red setEndSubelementIdentifier:NSMiddleSubelement];
    report("whose: the middle", gives(red, doc, s, 2, -1, -1));
    [red setStartSubelementIdentifier:NSIndexSubelement];
    [red setStartSubelementIndex:0];
    report("whose: up to the middle", [[red objectsByEvaluatingWithContainers:doc]
        isEqual:[NSArray arrayWithObjects:[s objectAtIndex:0], [s objectAtIndex:2], nil]]);
    [red setStartSubelementIndex:4];
    report("whose: start out of range", gives(red, doc, s, -1, -1, -1));
    [red setStartSubelementIndex:-5];
    report("whose: start before the first", gives(red, doc, s, -1, -1, -1));
    [red setStartSubelementIndex:0];
    [red setEndSubelementIdentifier:NSIndexSubelement];
    [red setEndSubelementIndex:4];
    report("whose: end out of range", gives(red, doc, s, -1, -1, -1));
    [red setStartSubelementIdentifier:NSRandomSubelement];
    [red setEndSubelementIdentifier:NSRandomSubelement];
    id picked = [red objectsByEvaluatingWithContainers:doc];
    NSArray *list = [picked isKindOfClass:[NSArray class]] ? picked : [NSArray arrayWithObjects:picked, nil];
    BOOL allRed = [list count] > 0;
    for (WTShape *one in list) allRed = allRed && [one->color isEqual:@"red"];
    report("whose: random picks among those that pass", allRed);

    [red setStartSubelementIdentifier:NSNoSubelement];
    report("whose: no sub-element as start", [red objectsByEvaluatingWithContainers:doc] == nil
        && [red evaluationErrorNumber] == NSInternalSpecifierError);
    [red setStartSubelementIdentifier:NSEverySubelement];
    [red setEndSubelementIdentifier:(NSWhoseSubelementIdentifier)9];
    report("whose: unknown end", [red objectsByEvaluatingWithContainers:doc] == nil
        && [red evaluationErrorNumber] == NSInternalSpecifierError);

    report("whose: every of nothing", none(whose(@"shapes", colorIs(@"green")), doc));
    report("whose: no test", none(whose(@"shapes", nil), doc));
    report("whose: a failing test",
        none(whose(@"shapes", compare(ofTested(@"missing"), NSEqualToComparison, @"x")), doc));
    NSWhoseSpecifier *firstGreen = whose(@"shapes", colorIs(@"green"));
    [firstGreen setStartSubelementIdentifier:NSIndexSubelement];
    report("whose: a single object of nothing", gives(firstGreen, doc, s, -1, -1, -1));
    NSWhoseSpecifier *unknown = whose(@"missing", colorIs(@"red"));
    report("whose: unknown key", [unknown objectsByEvaluatingWithContainers:doc] == nil
        && [unknown evaluationErrorNumber] == NSUnknownKeySpecifierError);
    NSScriptWhoseTest *notRed = [[[NSLogicalTest alloc] initNotTestWithTest:colorIs(@"red")] autorelease];
    NSScriptWhoseTest *small = compare(ofTested(@"w"), NSLessThanComparison, [NSNumber numberWithInt:4]);
    NSScriptWhoseTest *both = [[[NSLogicalTest alloc] initAndTestWithTests:
        [NSArray arrayWithObjects:notRed, small, nil]] autorelease];
    report("whose: logical test", gives(whose(@"shapes", both), doc, s, 1, -1, -1));

    // A whose inside a test: it asks another color of the parts than the outer test asks of their holder.
    WTShape *holder = shape(1, @"red"), *other = shape(2, @"red");
    holder->parts = [NSArray arrayWithObject:shape(7, @"green")];
    other->parts = [NSArray arrayWithObject:shape(8, @"blue")];
    doc->shapes = [NSArray arrayWithObjects:other, holder, nil];
    NSWhoseSpecifier *inner = whose(@"parts", colorIs(@"green"));
    [inner setContainerIsObjectBeingTested:YES];
    NSScriptWhoseTest *nested = [[[NSLogicalTest alloc] initAndTestWithTests:[NSArray arrayWithObjects:
        compare(inner, NSEqualToComparison,
            [NSArray arrayWithObject:[holder->parts objectAtIndex:0]]), colorIs(@"red"), nil]] autorelease];
    report("whose: a whose inside a test", gives(whose(@"shapes", nested), doc, doc->shapes, 1, -1, -1));

    // A range inside a test, over the parts of the object being tested.
    holder->parts = [NSArray arrayWithObjects:shape(7, @"red"), shape(9, @"red"), nil];
    NSIndexSpecifier *ends[2];
    for (int i = 0; i < 2; i++) {
        ends[i] = [[[NSIndexSpecifier alloc] initWithContainerClassDescription:itemDescription() containerSpecifier:nil
                                                                           key:@"parts" index:i] autorelease];
        [ends[i] setContainerIsRangeContainerObject:YES];
    }
    NSRangeSpecifier *range = [[[NSRangeSpecifier alloc] initWithContainerClassDescription:itemDescription()
        containerSpecifier:nil key:@"parts" startSpecifier:ends[0] endSpecifier:ends[1]] autorelease];
    [range setContainerIsObjectBeingTested:YES];
    report("whose: a range inside a test",
        gives(whose(@"shapes", compare(range, NSEqualToComparison, holder->parts)), doc, doc->shapes, 1, -1, -1));

    // Several containers: each answers for itself, and one without the key leaves NSNull in its place.
    WTDoc *front = [[[WTDoc alloc] init] autorelease], *back = [[[WTDoc alloc] init] autorelease];
    front->shapes = [NSArray arrayWithObjects:shape(1, @"red"), shape(2, @"blue"), nil];
    back->shapes = [NSArray arrayWithObjects:shape(3, @"red"), shape(4, @"red"), nil];
    NSWhoseSpecifier *each = whose(@"shapes", colorIs(@"red"));
    id results = [each objectsByEvaluatingWithContainers:
        [NSArray arrayWithObjects:front, [[[WTItem alloc] init] autorelease], back, nil]];
    NSArray *wanted = [NSArray arrayWithObjects:[NSArray arrayWithObject:[front->shapes objectAtIndex:0]], [NSNull null],
        back->shapes, nil];
    report("whose: several containers", [results isEqual:wanted]
        && [each evaluationErrorNumber] == NSNoSpecifierError);

    NSScriptExecutionContext *context = [NSScriptExecutionContext sharedScriptExecutionContext];
    WTWatching *watching = [[[WTWatching alloc] init] autorelease];
    watching->seen = [NSMutableArray array];
    [context setObjectBeingTested:doc];
    [whose(@"shapes", watching) objectsByEvaluatingWithContainers:doc];
    report("whose: each element is tested in order", [watching->seen isEqual:doc->shapes]);
    report("whose: the object being tested is put back", [context objectBeingTested] == doc);
    watching->raises = YES;
    BOOL raised = NO;
    @try {
        [whose(@"shapes", watching) objectsByEvaluatingWithContainers:doc];
    } @catch (NSException *e) {
        raised = YES;
    }
    report("whose: put back after an exception", raised && [context objectBeingTested] == doc);
    [context setObjectBeingTested:nil];
}

// Writes the keys of a test, to be read back as one.
@interface WTForged : NSObject <NSCoding>
{
@public
    NSString *numberKey, *objectKey;
    NSInteger number;
    id object;
}
@end
@implementation WTForged
- (id)initWithCoder:(NSCoder *)coder { return [self init]; }
- (void)encodeWithCoder:(NSCoder *)coder
{
    [coder encodeInteger:number forKey:numberKey];
    [coder encodeObject:object forKey:objectKey];
}
@end

static id unforged(NSString *className, WTForged *object)
{
    NSMutableData *data = [NSMutableData data];
    NSKeyedArchiver *archiver = [[[NSKeyedArchiver alloc] initForWritingWithMutableData:data] autorelease];
    [archiver setClassName:className forClass:[WTForged class]];
    [archiver encodeObject:object forKey:NSKeyedArchiveRootObjectKey];
    [archiver finishEncoding];
    @try {
        return [NSKeyedUnarchiver unarchiveObjectWithData:data];
    } @catch (NSException *e) {
        return nil; // a coder that enforces classes raises instead
    }
}

static id securelyUnarchived(id object, Class expected)
{
    NSData *data = [NSKeyedArchiver archivedDataWithRootObject:object requiringSecureCoding:YES error:NULL];
    return [NSKeyedUnarchiver unarchivedObjectOfClass:expected fromData:data error:NULL];
}

static void testCoding(void)
{
    WTDoc *doc = [[[WTDoc alloc] init] autorelease];
    NSArray *s = [NSArray arrayWithObjects:shape(1, @"red"), shape(2, @"blue"), shape(3, @"red"), shape(4, @"red"),
        nil];
    doc->shapes = s;
    NSScriptWhoseTest *notOne = [[[NSLogicalTest alloc] initNotTestWithTest:
        compare(ofTested(@"w"), NSEqualToComparison, [NSNumber numberWithInt:1])] autorelease];
    NSScriptWhoseTest *test = [[[NSLogicalTest alloc] initAndTestWithTests:
        [NSArray arrayWithObjects:colorIs(@"red"), notOne, nil]] autorelease];
    NSWhoseSpecifier *original = whose(@"shapes", test);
    [original setStartSubelementIdentifier:NSIndexSubelement];
    [original setStartSubelementIndex:1];
    [original setEndSubelementIdentifier:NSIndexSubelement];
    [original setEndSubelementIndex:-1];

    NSWhoseSpecifier *copy = securelyUnarchived(original, [NSScriptObjectSpecifier class]);
    report("coding: whose properties", [copy isKindOfClass:[NSWhoseSpecifier class]]
        && [copy startSubelementIdentifier] == NSIndexSubelement && [copy startSubelementIndex] == 1
        && [copy endSubelementIdentifier] == NSIndexSubelement && [copy endSubelementIndex] == -1);
    report("coding: the copied test picks the same", gives(copy, doc, s, 3, -1, -1));
    copy = [NSKeyedUnarchiver unarchiveObjectWithData:[NSKeyedArchiver archivedDataWithRootObject:original]];
    report("coding: without secure coding", gives(copy, doc, s, 3, -1, -1));
    report("coding: a test on its own", [securelyUnarchived(test, [NSScriptWhoseTest class])
        isKindOfClass:[NSLogicalTest class]]);

    // A test whose specifier lies inside the whose specifier that holds the test would never finish.
    NSPropertySpecifier *within = [[[NSPropertySpecifier alloc] initWithContainerClassDescription:itemDescription()
        containerSpecifier:original key:@"w"] autorelease];
    [original setTest:compare(within, NSEqualToComparison, @"x")];
    report("coding: a whose inside its own test",
        securelyUnarchived(original, [NSScriptObjectSpecifier class]) == nil);
    [original setTest:nil];

    WTForged *forged = [[[WTForged alloc] init] autorelease];
    forged->numberKey = @"DSOperation";
    forged->objectKey = @"DSSubTests";
    forged->object = [NSArray array];
    report("coding: a forged test reads", [unforged(@"NSLogicalTest", forged) isKindOfClass:[NSLogicalTest class]]);
    forged->object = [NSArray arrayWithObject:@"x"];
    report("coding: a subtest that is no test", unforged(@"NSLogicalTest", forged) == nil);
    forged->object = [NSArray arrayWithObject:forged];
    report("coding: a test that is its own subtest", unforged(@"NSLogicalTest", forged) == nil);
    forged->number = 2;
    forged->object = [NSArray array];
    report("coding: not without a subtest", unforged(@"NSLogicalTest", forged) == nil);
    forged->numberKey = @"DSOperator";
    forged->objectKey = @"DSTestObject";
    forged->object = @"x";
    report("coding: a forged specifier test reads",
        [unforged(@"NSSpecifierTest", forged) isKindOfClass:[NSSpecifierTest class]]);
    forged->number = 99;
    report("coding: an unknown operator", unforged(@"NSSpecifierTest", forged) == nil);
}

int main(void)
{
    @autoreleasepool {
        NSScriptWhoseTest *T = constant(YES);
        NSScriptWhoseTest *F = constant(NO);

        report("NSScriptWhoseTest superclass is NSObject", [NSScriptWhoseTest superclass] == [NSObject class]);
        report("NSLogicalTest superclass is NSScriptWhoseTest", [NSLogicalTest superclass] == [NSScriptWhoseTest class]);
        report("NSSpecifierTest superclass is NSScriptWhoseTest", [NSSpecifierTest superclass] == [NSScriptWhoseTest class]);

        report("base isTrue is NO", ![[[NSScriptWhoseTest alloc] init] isTrue]);

        report("and: T T", andOf(@[T, T]));
        report("and: T F", !andOf(@[T, F]));
        report("and: F T", !andOf(@[F, T]));
        report("and: F F", !andOf(@[F, F]));
        report("and: single true", andOf(@[T]));
        report("and: single false", !andOf(@[F]));
        report("and: three with one false", !andOf(@[T, T, F]));

        report("or: T T", orOf(@[T, T]));
        report("or: T F", orOf(@[T, F]));
        report("or: F T", orOf(@[F, T]));
        report("or: F F", !orOf(@[F, F]));
        report("or: single true", orOf(@[T]));
        report("or: single false", !orOf(@[F]));
        report("or: three with one true", orOf(@[F, F, T]));

        report("not: true", !notOf(T));
        report("not: false", notOf(F));

        // Implementation choices, not documented.
        report("empty and is true", andOf(@[]));
        report("empty or is false", !orOf(@[]));
        report("nil and behaves like empty", andOf(nil));
        report("nil or behaves like empty", !orOf(nil));

        NSScriptWhoseTest *C = [[CountingTest alloc] init];
        andOf([NSArray arrayWithObjects:F, C, nil]);
        orOf([NSArray arrayWithObjects:T, C, nil]);
        report("and, or stop at the deciding test", counted == 0);
        andOf([NSArray arrayWithObjects:T, C, nil]);
        orOf([NSArray arrayWithObjects:F, C, nil]);
        report("and, or ask the rest", counted == 2);

        BOOL raised = NO;
        @try {
            [[NSLogicalTest alloc] initNotTestWithTest:nil];
        } @catch (NSException *e) {
            raised = [[e name] isEqualToString:NSInvalidArgumentException];
        }
        report("not with a nil test raises NSInvalidArgumentException", raised);

        // Plain NSArray locals: the header types the elements as NSSpecifierTest, but any test is accepted.
        NSArray *innerAnd = @[T, F];
        NSArray *nestedTests = @[[[NSLogicalTest alloc] initAndTestWithTests:innerAnd], [[NSLogicalTest alloc] initNotTestWithTest:F]];
        NSScriptWhoseTest *nested = [[NSLogicalTest alloc] initOrTestWithTests:nestedTests];
        report("nested or(and(T, F), not(F))", [nested isTrue]);

        NSMutableArray *mutableTests = [NSMutableArray arrayWithObject:T];
        NSLogicalTest *copied = [[NSLogicalTest alloc] initAndTestWithTests:mutableTests];
        [mutableTests addObject:F];
        report("later changes to the passed array do not affect the test", [copied isTrue]);

        report("logical tests are NSScriptWhoseTest instances", [nested isKindOfClass:[NSScriptWhoseTest class]]);

        report("comparison operator numbers", NSEqualToComparison == 0 && NSLessThanOrEqualToComparison == 1
            && NSLessThanComparison == 2 && NSGreaterThanOrEqualToComparison == 3 && NSGreaterThanComparison == 4
            && NSBeginsWithComparison == 5 && NSEndsWithComparison == 6 && NSContainsComparison == 7);

        testScriptingStringCase();
        testSpecifierTests();
        testWhoseSpecifiers();
        testCoding();
    }
    printf("%s\n", failures ? "FAILED" : "PASSED");
    return failures != 0;
}
