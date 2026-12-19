#import <Foundation/Foundation.h>
#include <stdio.h>

#define CHECK(condition) do { \
    if (!(condition)) { \
        fprintf(stderr, "FAIL line %d: %s\n", __LINE__, #condition); \
        return 1; \
    } \
} while (0)

@interface FakeFileType : NSObject
{
    NSSet *_conformedTypes;
}
- (instancetype)initWithConformedTypes:(NSSet *)types;
- (BOOL)conformsTo:(NSString *)uti;
@end

@implementation FakeFileType

- (instancetype)initWithConformedTypes:(NSSet *)types
{
    self = [super init];
    if (self != nil)
    {
        _conformedTypes = [types copy];
    }
    return self;
}

- (void)dealloc
{
    [_conformedTypes release];
    [super dealloc];
}

- (BOOL)conformsTo:(NSString *)uti
{
    return [_conformedTypes containsObject:uti];
}

@end

@interface KeywordSelectorTarget : NSObject
- (BOOL)in:(id)arg;
- (BOOL)contains:(id)arg;
@end

@implementation KeywordSelectorTarget

- (BOOL)in:(id)arg
{
    return [arg isEqual:@"ok"];
}

- (BOOL)contains:(id)arg
{
    return [arg isEqual:@"hit"];
}

@end

static BOOL raisesInvalidArgument(NSString *format)
{
    @try
    {
        (void)[NSPredicate predicateWithFormat:format];
        return NO;
    }
    @catch (NSException *ex)
    {
        return [[ex name] isEqualToString:NSInvalidArgumentException];
    }
}

int main(void)
{
    @autoreleasepool {
        /* 1. Xcode-shaped File Inspector predicate with $inspectedFileType */
        NSPredicate *imagePred = [NSPredicate predicateWithFormat:
            @"($inspectedFileType conformsTo: 'public.image') AND !($inspectedFileType conformsTo: 'com.adobe.illustrator.ai-image') AND !($inspectedFileType conformsTo: 'public.svg-image')"];
        CHECK(imagePred != nil);

        FakeFileType *png = [[[FakeFileType alloc] initWithConformedTypes:[NSSet setWithObjects:@"public.image", @"public.png", nil]] autorelease];
        FakeFileType *ai = [[[FakeFileType alloc] initWithConformedTypes:[NSSet setWithObjects:@"public.image", @"com.adobe.illustrator.ai-image", nil]] autorelease];
        FakeFileType *svg = [[[FakeFileType alloc] initWithConformedTypes:[NSSet setWithObjects:@"public.image", @"public.svg-image", nil]] autorelease];
        FakeFileType *swift = [[[FakeFileType alloc] initWithConformedTypes:[NSSet setWithObjects:@"public.swift-source", nil]] autorelease];

        CHECK([imagePred evaluateWithObject:nil substitutionVariables:@{@"inspectedFileType": png}]);
        CHECK(![imagePred evaluateWithObject:nil substitutionVariables:@{@"inspectedFileType": ai}]);
        CHECK(![imagePred evaluateWithObject:nil substitutionVariables:@{@"inspectedFileType": svg}]);
        CHECK(![imagePred evaluateWithObject:nil substitutionVariables:@{@"inspectedFileType": swift}]);

        NSPredicate *boundPng = [imagePred predicateWithSubstitutionVariables:@{@"inspectedFileType": png}];
        NSPredicate *boundAi = [imagePred predicateWithSubstitutionVariables:@{@"inspectedFileType": ai}];
        CHECK([boundPng evaluateWithObject:nil]);
        CHECK(![boundAi evaluateWithObject:nil]);

        /* 2. Built-in NSString single-arg BOOL selectors & predicate properties */
        NSComparisonPredicate *prefixPred = (NSComparisonPredicate *)[NSPredicate predicateWithFormat:@"SELF hasPrefix: 'foo'"];
        CHECK([prefixPred isKindOfClass:[NSComparisonPredicate class]]);
        CHECK([prefixPred predicateOperatorType] == NSCustomSelectorPredicateOperatorType);
        CHECK([prefixPred comparisonPredicateModifier] == NSDirectPredicateModifier);
        CHECK(sel_isEqual([prefixPred customSelector], @selector(hasPrefix:)));
        CHECK([prefixPred evaluateWithObject:@"foobar"]);
        CHECK(![prefixPred evaluateWithObject:@"barfoo"]);

        NSPredicate *suffixPred = [NSPredicate predicateWithFormat:@"SELF hasSuffix: 'bar'"];
        CHECK([suffixPred evaluateWithObject:@"foobar"]);
        CHECK(![suffixPred evaluateWithObject:@"barfoo"]);

        NSPredicate *equalStrPred = [NSPredicate predicateWithFormat:@"SELF isEqualToString: 'hello'"];
        CHECK([equalStrPred evaluateWithObject:@"hello"]);
        CHECK(![equalStrPred evaluateWithObject:@"world"]);

        /* 3. No-space RHS and keyword-named custom selectors (in:, contains:) */
        NSPredicate *noSpacePred = [NSPredicate predicateWithFormat:@"SELF hasPrefix:'foo'"];
        CHECK([noSpacePred evaluateWithObject:@"foobaz"]);
        CHECK(![noSpacePred evaluateWithObject:@"bazfoo"]);

        KeywordSelectorTarget *kwTarget = [[[KeywordSelectorTarget alloc] init] autorelease];
        NSComparisonPredicate *inSelPred = (NSComparisonPredicate *)[NSPredicate predicateWithFormat:@"SELF in: 'ok'"];
        CHECK([inSelPred predicateOperatorType] == NSCustomSelectorPredicateOperatorType);
        CHECK(sel_isEqual([inSelPred customSelector], @selector(in:)));
        CHECK([inSelPred evaluateWithObject:kwTarget]);
        NSPredicate *inSelFalsePred = [NSPredicate predicateWithFormat:@"SELF in: 'no'"];
        CHECK(![inSelFalsePred evaluateWithObject:kwTarget]);

        NSComparisonPredicate *containsSelPred = (NSComparisonPredicate *)[NSPredicate predicateWithFormat:@"SELF contains: 'hit'"];
        CHECK([containsSelPred predicateOperatorType] == NSCustomSelectorPredicateOperatorType);
        CHECK(sel_isEqual([containsSelPred customSelector], @selector(contains:)));
        CHECK([containsSelPred evaluateWithObject:kwTarget]);
        NSPredicate *containsSelFalsePred = [NSPredicate predicateWithFormat:@"SELF contains: 'miss'"];
        CHECK(![containsSelFalsePred evaluateWithObject:kwTarget]);

        /* 4. Aggregate modifiers + predicateFormat round-trip */
        NSDictionary *itemBag = @{@"items": @[@"alpha", @"apricot", @"beta"]};
        NSDictionary *allAlphaBag = @{@"items": @[@"alpha", @"apricot"]};

        NSComparisonPredicate *anyPred = (NSComparisonPredicate *)[NSPredicate predicateWithFormat:@"ANY items hasPrefix: 'a'"];
        CHECK([anyPred predicateOperatorType] == NSCustomSelectorPredicateOperatorType);
        CHECK([anyPred comparisonPredicateModifier] == NSAnyPredicateModifier);
        CHECK(sel_isEqual([anyPred customSelector], @selector(hasPrefix:)));
        CHECK([anyPred evaluateWithObject:itemBag]);
        NSPredicate *anyRoundTrip = [NSPredicate predicateWithFormat:[anyPred predicateFormat]];
        CHECK([anyRoundTrip evaluateWithObject:itemBag]);

        NSComparisonPredicate *somePred = (NSComparisonPredicate *)[NSPredicate predicateWithFormat:@"SOME items hasPrefix: 'b'"];
        CHECK([somePred predicateOperatorType] == NSCustomSelectorPredicateOperatorType);
        CHECK([somePred comparisonPredicateModifier] == NSAnyPredicateModifier);
        CHECK(sel_isEqual([somePred customSelector], @selector(hasPrefix:)));
        CHECK([somePred evaluateWithObject:itemBag]);
        CHECK(![somePred evaluateWithObject:allAlphaBag]);

        NSComparisonPredicate *allPred = (NSComparisonPredicate *)[NSPredicate predicateWithFormat:@"ALL items hasPrefix: 'a'"];
        CHECK([allPred predicateOperatorType] == NSCustomSelectorPredicateOperatorType);
        CHECK([allPred comparisonPredicateModifier] == NSAllPredicateModifier);
        CHECK(sel_isEqual([allPred customSelector], @selector(hasPrefix:)));
        CHECK(![allPred evaluateWithObject:itemBag]);
        CHECK([allPred evaluateWithObject:allAlphaBag]);
        NSPredicate *allRoundTrip = [NSPredicate predicateWithFormat:[allPred predicateFormat]];
        CHECK(![allRoundTrip evaluateWithObject:itemBag]);
        CHECK([allRoundTrip evaluateWithObject:allAlphaBag]);

        NSPredicate *nonePred = [NSPredicate predicateWithFormat:@"NONE items hasPrefix: 'z'"];
        CHECK([nonePred evaluateWithObject:itemBag]);
        NSPredicate *noneRoundTrip = [NSPredicate predicateWithFormat:[nonePred predicateFormat]];
        CHECK([noneRoundTrip evaluateWithObject:itemBag]);
        CHECK(![[NSPredicate predicateWithFormat:@"NONE items hasPrefix: 'b'"] evaluateWithObject:itemBag]);

        /* 5. Variable assignment regression (spaced and unspaced before :=) */
        NSMutableDictionary *vars = [NSMutableDictionary dictionary];
        NSPredicate *assignSpaced = [NSPredicate predicateWithFormat:@"($x := 5) == 5"];
        CHECK([assignSpaced evaluateWithObject:nil substitutionVariables:vars]);
        CHECK([[NSPredicate predicateWithFormat:@"($x := 7) == $x"] evaluateWithObject:nil substitutionVariables:vars]);

        NSPredicate *assignTight = [NSPredicate predicateWithFormat:@"($x:=5) == 5"];
        CHECK([assignTight evaluateWithObject:nil substitutionVariables:vars]);
        CHECK([[NSPredicate predicateWithFormat:@"($y:=9) == $y"] evaluateWithObject:nil substitutionVariables:vars]);

        /* 6. Negative syntax error cases */
        CHECK(raisesInvalidArgument(@"SELF hasPrefix:"));
        CHECK(raisesInvalidArgument(@"SELF hasPrefix:[c] 'a'"));

        /* 7. Standard operators still work */
        NSDictionary *row = @{@"name": @"HelloWorld", @"num": @5, @"tags": @[@"one", @"two"]};
        CHECK([[NSPredicate predicateWithFormat:@"name == 'HelloWorld' AND num != 4"] evaluateWithObject:row]);
        CHECK([[NSPredicate predicateWithFormat:@"name CONTAINS[cd] 'llowo' AND name BEGINSWITH 'Hello'"] evaluateWithObject:row]);
        CHECK([[NSPredicate predicateWithFormat:@"'two' IN tags AND num BETWEEN {1, 10}"] evaluateWithObject:row]);
        CHECK([[NSPredicate predicateWithFormat:@"NOT (num == 4) OR FALSEPREDICATE"] evaluateWithObject:row]);
    }
    puts("PASS: predicate custom selector operator");
    return 0;
}
