// Copyright (C) 2026 Darling Team
//
// Regression test for NSAttributedString reverse enumerateAttribute:,
// subrange clamping with LongestEffectiveRangeNotRequired, range-overflow
// bounds checks, isEqualToAttributedString: run-limit bug (r2.location*2),
// longestEffectiveRange:inRange: bounded scanning, immutable copyWithZone:,
// and NSMutableAttributedString self-replacement.
// No ARC; ppc-GCC compatible (#if __BLOCKS__ around block enumeration tests).
#import <Foundation/Foundation.h>
#include <limits.h>
#include <stdio.h>

static int failures = 0;

static void expect(const char *name, BOOL ok)
{
    printf("%s: %s\n", ok ? "PASS" : "FAIL", name);
    if (!ok) {
        failures++;
    }
}

// Custom NSAttributedString subclass that reports per-character runs and records
// accessed indices so we exercise base NSAttributedString methods directly.
@interface PerCharAttributedString : NSAttributedString {
    NSString *_str;
    NSArray *_runAttrs;
    NSUInteger _minQueried;
    NSUInteger _maxQueried;
    BOOL _anyQueried;
}
- (id)initWithString:(NSString *)str perCharAttrs:(NSArray *)runAttrs;
- (void)resetQueryBounds;
- (BOOL)anyQueried;
- (NSUInteger)minQueried;
- (NSUInteger)maxQueried;
@end

@implementation PerCharAttributedString
- (id)initWithString:(NSString *)str perCharAttrs:(NSArray *)runAttrs
{
    self = [super init];
    if (self != nil) {
        _str = [str copy];
        _runAttrs = [runAttrs copy];
    }
    return self;
}
- (void)dealloc
{
    [_str release];
    [_runAttrs release];
    [super dealloc];
}
- (void)resetQueryBounds
{
    _anyQueried = NO;
    _minQueried = 0;
    _maxQueried = 0;
}
- (BOOL)anyQueried { return _anyQueried; }
- (NSUInteger)minQueried { return _minQueried; }
- (NSUInteger)maxQueried { return _maxQueried; }
- (NSString *)string { return _str; }
- (NSDictionary *)attributesAtIndex:(NSUInteger)location effectiveRange:(NSRangePointer)range
{
    if (!_anyQueried) {
        _anyQueried = YES;
        _minQueried = location;
        _maxQueried = location;
    } else {
        if (location < _minQueried) _minQueried = location;
        if (location > _maxQueried) _maxQueried = location;
    }
    if (range != NULL) {
        *range = NSMakeRange(location, 1);
    }
    return [_runAttrs objectAtIndex:location];
}
@end

// Custom NSMutableAttributedString subclass backed by an internal mutable string + per-char attrs
@interface CustomMutableAttributedString : NSMutableAttributedString {
    NSMutableString *_str;
    NSMutableArray *_attrs;
}
- (id)initWithString:(NSString *)str attributes:(NSDictionary *)attrs;
@end

@implementation CustomMutableAttributedString
- (id)initWithString:(NSString *)str attributes:(NSDictionary *)attrs
{
    self = [super init];
    if (self != nil) {
        _str = [str mutableCopy];
        _attrs = [[NSMutableArray alloc] init];
        NSDictionary *d = attrs != nil ? attrs : [NSDictionary dictionary];
        NSUInteger n = [_str length];
        for (NSUInteger i = 0; i < n; i++) {
            [_attrs addObject:d];
        }
    }
    return self;
}
- (void)dealloc
{
    [_str release];
    [_attrs release];
    [super dealloc];
}
- (NSString *)string { return _str; }
- (NSDictionary *)attributesAtIndex:(NSUInteger)location effectiveRange:(NSRangePointer)range
{
    if (range != NULL) {
        *range = NSMakeRange(location, 1);
    }
    return [_attrs objectAtIndex:location];
}
- (void)replaceCharactersInRange:(NSRange)range withString:(NSString *)str
{
    NSDictionary *inherited = (range.location < [_attrs count]) ? [_attrs objectAtIndex:range.location] : [NSDictionary dictionary];
    [inherited retain];
    [_str replaceCharactersInRange:range withString:str];
    [_attrs removeObjectsInRange:range];
    NSUInteger addLen = [str length];
    for (NSUInteger i = 0; i < addLen; i++) {
        [_attrs insertObject:inherited atIndex:range.location + i];
    }
    [inherited release];
}
- (void)setAttributes:(NSDictionary *)attrs range:(NSRange)range
{
    NSDictionary *d = attrs != nil ? [NSDictionary dictionaryWithDictionary:attrs] : [NSDictionary dictionary];
    for (NSUInteger i = range.location; i < range.location + range.length; i++) {
        [_attrs replaceObjectAtIndex:i withObject:d];
    }
}
@end

#if __BLOCKS__
static void testEnumeration(void)
{
    NSMutableAttributedString *s = [[[NSMutableAttributedString alloc] initWithString:@"aabbcc"] autorelease];
    [s addAttribute:@"K" value:@"v1" range:NSMakeRange(0, 2)];
    [s addAttribute:@"K" value:@"v2" range:NSMakeRange(4, 2)];

    // 1. Reverse enumerateAttribute: must deliver attribute values (v2, nil, v1), NOT NSDictionary
    __block NSMutableArray *seenVals = [NSMutableArray array];
    __block NSMutableArray *seenRanges = [NSMutableArray array];
    __block BOOL gotDict = NO;
    [s enumerateAttribute:@"K"
                  inRange:NSMakeRange(0, 6)
                  options:NSAttributedStringEnumerationReverse
               usingBlock:^(id val, NSRange r, BOOL *stop) {
                   (void)stop;
                   if ([val isKindOfClass:[NSDictionary class]]) {
                       gotDict = YES;
                   }
                   [seenVals addObject:val != nil ? val : [NSNull null]];
                   [seenRanges addObject:[NSValue valueWithRange:r]];
               }];
    expect("reverse enumerateAttribute: delivers values (not dictionaries) in reverse order",
           !gotDict && [seenVals count] == 3 &&
           [[seenVals objectAtIndex:0] isEqual:@"v2"] &&
           [seenVals objectAtIndex:1] == [NSNull null] &&
           [[seenVals objectAtIndex:2] isEqual:@"v1"] &&
           NSEqualRanges([[seenRanges objectAtIndex:0] rangeValue], NSMakeRange(4, 2)) &&
           NSEqualRanges([[seenRanges objectAtIndex:1] rangeValue], NSMakeRange(2, 2)) &&
           NSEqualRanges([[seenRanges objectAtIndex:2] rangeValue], NSMakeRange(0, 2)));

    // 2. Subrange clamping with NSAttributedStringEnumerationLongestEffectiveRangeNotRequired
    NSAttributedString *oneRun = [[[NSAttributedString alloc] initWithString:@"0123456789"
                                                                  attributes:[NSDictionary dictionaryWithObject:@"val" forKey:@"K"]] autorelease];
    __block NSRange fwdAttrsRange = NSMakeRange(NSNotFound, 0);
    [oneRun enumerateAttributesInRange:NSMakeRange(2, 3)
                               options:NSAttributedStringEnumerationLongestEffectiveRangeNotRequired
                            usingBlock:^(NSDictionary *attrs, NSRange r, BOOL *stop) {
                                (void)attrs;
                                (void)stop;
                                fwdAttrsRange = r;
                            }];
    __block NSRange revAttrsRange = NSMakeRange(NSNotFound, 0);
    [oneRun enumerateAttributesInRange:NSMakeRange(2, 3)
                               options:(NSAttributedStringEnumerationReverse | NSAttributedStringEnumerationLongestEffectiveRangeNotRequired)
                            usingBlock:^(NSDictionary *attrs, NSRange r, BOOL *stop) {
                                (void)attrs;
                                (void)stop;
                                revAttrsRange = r;
                            }];
    __block NSRange fwdAttrRange = NSMakeRange(NSNotFound, 0);
    __block id fwdAttrVal = nil;
    [oneRun enumerateAttribute:@"K"
                       inRange:NSMakeRange(2, 3)
                       options:NSAttributedStringEnumerationLongestEffectiveRangeNotRequired
                    usingBlock:^(id val, NSRange r, BOOL *stop) {
                        (void)stop;
                        fwdAttrVal = val;
                        fwdAttrRange = r;
                    }];
    __block NSRange revAttrRange = NSMakeRange(NSNotFound, 0);
    __block id revAttrVal = nil;
    [oneRun enumerateAttribute:@"K"
                       inRange:NSMakeRange(2, 3)
                       options:(NSAttributedStringEnumerationReverse | NSAttributedStringEnumerationLongestEffectiveRangeNotRequired)
                    usingBlock:^(id val, NSRange r, BOOL *stop) {
                        (void)stop;
                        revAttrVal = val;
                        revAttrRange = r;
                    }];
    expect("LongestEffectiveRangeNotRequired clamps effRange to enumerationRange (fwd & rev)",
           NSEqualRanges(fwdAttrsRange, NSMakeRange(2, 3)) &&
           NSEqualRanges(revAttrsRange, NSMakeRange(2, 3)) &&
           NSEqualRanges(fwdAttrRange, NSMakeRange(2, 3)) &&
           NSEqualRanges(revAttrRange, NSMakeRange(2, 3)) &&
           [fwdAttrVal isEqual:@"val"] && [revAttrVal isEqual:@"val"]);

    // 3. Overflowing range must raise NSRangeException instead of wrapping uint64_t
    NSRange overflowRange = NSMakeRange(NSUIntegerMax, 1);
    volatile BOOL threwAttrs = NO;
    @try {
        [oneRun enumerateAttributesInRange:overflowRange options:0 usingBlock:^(NSDictionary *a, NSRange r, BOOL *st) { (void)a; (void)r; (void)st; }];
    } @catch (NSException *ex) {
        threwAttrs = [[ex name] isEqualToString:NSRangeException];
    }
    volatile BOOL threwAttr = NO;
    @try {
        [oneRun enumerateAttribute:@"K" inRange:overflowRange options:0 usingBlock:^(id v, NSRange r, BOOL *st) { (void)v; (void)r; (void)st; }];
    } @catch (NSException *ex) {
        threwAttr = [[ex name] isEqualToString:NSRangeException];
    }
    expect("enumeration rejects overflowing NSRange with NSRangeException", threwAttrs && threwAttr);

    // 4. Valid zero-length boundary ranges ({length, 0} and {0, 0} on empty string)
    __block NSUInteger zeroCalls = 0;
    [oneRun enumerateAttributesInRange:NSMakeRange(10, 0) options:0 usingBlock:^(NSDictionary *a, NSRange r, BOOL *st) {
        (void)a; (void)r; (void)st; zeroCalls++;
    }];
    [oneRun enumerateAttribute:@"K" inRange:NSMakeRange(10, 0) options:NSAttributedStringEnumerationReverse usingBlock:^(id v, NSRange r, BOOL *st) {
        (void)v; (void)r; (void)st; zeroCalls++;
    }];
    NSAttributedString *emptyStr = [[[NSAttributedString alloc] initWithString:@""] autorelease];
    [emptyStr enumerateAttributesInRange:NSMakeRange(0, 0) options:0 usingBlock:^(NSDictionary *a, NSRange r, BOOL *st) {
        (void)a; (void)r; (void)st; zeroCalls++;
    }];
    expect("valid zero-length boundary ranges do not throw and invoke block 0 times", zeroCalls == 0);

    // 5. *stop = YES early termination in forward and reverse enumeration
    __block NSUInteger fwdStops = 0;
    [s enumerateAttribute:@"K" inRange:NSMakeRange(0, 6) options:0 usingBlock:^(id v, NSRange r, BOOL *st) {
        (void)v; (void)r; fwdStops++; *st = YES;
    }];
    __block NSUInteger revStops = 0;
    [s enumerateAttribute:@"K" inRange:NSMakeRange(0, 6) options:NSAttributedStringEnumerationReverse usingBlock:^(id v, NSRange r, BOOL *st) {
        (void)v; (void)r; revStops++; *st = YES;
    }];
    expect("enumeration respects *stop = YES in both forward and reverse directions",
           fwdStops == 1 && revStops == 1);
}
#endif

static void testEqualityLongestRangeCopyAndSelfReplace(void)
{
    // 1. isEqualToAttributedString: r2.location + r2.location skip bug
    // s1: {A:1} on 0..1, {A:2} on 1..5
    // s2 (PerCharAttributedString): {A:1} at 0, {A:2} at 1, {A:2} at 2, {A:999} at 3, {A:2} at 4
    // With the old bug: at i=2, r1={1,4} limit1=5, r2={2,1} limit2=2+2=4 -> next=4, skipping index 3!
    NSDictionary *d1 = [NSDictionary dictionaryWithObject:[NSNumber numberWithInt:1] forKey:@"A"];
    NSDictionary *d2 = [NSDictionary dictionaryWithObject:[NSNumber numberWithInt:2] forKey:@"A"];
    NSDictionary *d999 = [NSDictionary dictionaryWithObject:[NSNumber numberWithInt:999] forKey:@"A"];

    NSMutableAttributedString *s1 = [[[NSMutableAttributedString alloc] initWithString:@"abcde" attributes:d2] autorelease];
    [s1 setAttributes:d1 range:NSMakeRange(0, 1)];
    PerCharAttributedString *s2 = [[[PerCharAttributedString alloc] initWithString:@"abcde"
        perCharAttrs:[NSArray arrayWithObjects:d1, d2, d2, d999, d2, nil]] autorelease];
    expect("isEqualToAttributedString: detects differing attribute at index 3 (no r2.location*2 skip)",
           ![s2 isEqualToAttributedString:s1] && ![s1 isEqualToAttributedString:s2]);

    PerCharAttributedString *s2Eq = [[[PerCharAttributedString alloc] initWithString:@"abcde"
        perCharAttrs:[NSArray arrayWithObjects:d1, d2, d2, d2, d2, nil]] autorelease];
    expect("isEqualToAttributedString: matches equal custom subclass attributed strings",
           [s2Eq isEqualToAttributedString:s1] && [s1 isEqualToAttributedString:s2Eq]);

    // 2. longestEffectiveRange:inRange: must not scan outside rangeLimit
    PerCharAttributedString *bounded = [[[PerCharAttributedString alloc] initWithString:@"01234567"
        perCharAttrs:[NSArray arrayWithObjects:d1, d1, d1, d1, d1, d1, d1, d1, nil]] autorelease];
    [bounded resetQueryBounds];
    NSRange rDict = NSMakeRange(0, 0);
    [bounded attributesAtIndex:4 longestEffectiveRange:&rDict inRange:NSMakeRange(3, 3)];
    BOOL dictBounded = NSEqualRanges(rDict, NSMakeRange(3, 3)) &&
                       [bounded anyQueried] && [bounded minQueried] >= 3 && [bounded maxQueried] <= 5;
    [bounded resetQueryBounds];
    NSRange rAttr = NSMakeRange(0, 0);
    [bounded attribute:@"A" atIndex:4 longestEffectiveRange:&rAttr inRange:NSMakeRange(3, 3)];
    BOOL attrBounded = NSEqualRanges(rAttr, NSMakeRange(3, 3)) &&
                       [bounded anyQueried] && [bounded minQueried] >= 3 && [bounded maxQueried] <= 5;
    expect("longestEffectiveRange:inRange: stops scanning at rangeLimit boundaries",
           dictBounded && attrBounded);

    // 2b. Overflowing and past-end rangeLimit clamping
    [bounded resetQueryBounds];
    NSRange rOverflow = NSMakeRange(0, 0);
    [bounded attributesAtIndex:4 longestEffectiveRange:&rOverflow inRange:NSMakeRange(3, NSUIntegerMax)];
    BOOL overflowOK = NSEqualRanges(rOverflow, NSMakeRange(3, 5)) && [bounded minQueried] >= 3;
    [bounded resetQueryBounds];
    NSRange rPastEnd = NSMakeRange(99, 99);
    [bounded attributesAtIndex:4 longestEffectiveRange:&rPastEnd inRange:NSMakeRange(20, 5)];
    BOOL pastEndOK = NSEqualRanges(rPastEnd, NSMakeRange(0, 0)) && [bounded minQueried] == 4 && [bounded maxQueried] == 4;
    expect("longestEffectiveRange:inRange: handles overflowing and past-end rangeLimit safely",
           overflowOK && pastEndOK);

    // 3. attributedSubstringFromRange: rejects overflowing NSRange and allows {length, 0}
    volatile BOOL threwSub = NO;
    @try {
        [bounded attributedSubstringFromRange:NSMakeRange(NSUIntegerMax, 1)];
    } @catch (NSException *ex) {
        threwSub = [[ex name] isEqualToString:NSRangeException];
    }
    NSAttributedString *tailEmpty = [bounded attributedSubstringFromRange:NSMakeRange(8, 0)];
    expect("attributedSubstringFromRange: rejects overflowing NSRange and allows {length, 0}",
           threwSub && tailEmpty != nil && [tailEmpty length] == 0);

    // 4. copyWithZone: on custom subclass returns immutable NSAttributedString
    NSAttributedString *immCopy = [bounded copy];
    NSAttributedString *immCopy2 = [immCopy copy];
    expect("-[NSAttributedString copyWithZone:] returns immutable NSAttributedString on subclass",
           immCopy != nil && [immCopy classForCoder] == [NSAttributedString class] &&
           immCopy2 == immCopy && [immCopy isEqualToAttributedString:bounded]);
    [immCopy2 release];
    [immCopy release];

    // 5. NSMutableAttributedString copy isolation and self-replacement
    CustomMutableAttributedString *cm = [[[CustomMutableAttributedString alloc] initWithString:@"ab" attributes:d1] autorelease];
    [cm setAttributes:d2 range:NSMakeRange(1, 1)];
    NSAttributedString *cmCopy = [cm copy];
    [cm appendAttributedString:cm];
    expect("NSMutableAttributedString copy is isolated and self-append preserves attributes",
           [cmCopy classForCoder] == [NSAttributedString class] &&
           [[cmCopy string] isEqualToString:@"ab"] &&
           [[cm string] isEqualToString:@"abab"] &&
           [[cm attributesAtIndex:0 effectiveRange:NULL] isEqualToDictionary:d1] &&
           [[cm attributesAtIndex:1 effectiveRange:NULL] isEqualToDictionary:d2] &&
           [[cm attributesAtIndex:2 effectiveRange:NULL] isEqualToDictionary:d1] &&
           [[cm attributesAtIndex:3 effectiveRange:NULL] isEqualToDictionary:d2]);
    [cmCopy release];
}

int main(void)
{
    setvbuf(stdout, NULL, _IONBF, 0);
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
#if __BLOCKS__
    testEnumeration();
#endif
    testEqualityLongestRangeCopyAndSelfReplace();
    [pool drain];
    printf("%s\n", failures ? "FAILED" : "ALL PASSED");
    return failures != 0;
}
