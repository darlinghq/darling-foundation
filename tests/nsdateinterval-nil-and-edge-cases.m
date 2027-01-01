// Regression tests for NSDateInterval nil arguments, NaN/infinite dates,
// subclass accessors, coding validation, compare:nil, and dealloc safety.
// Build: clang -framework Foundation tests/nsdateinterval-nil-and-edge-cases.m -o test
// (add -DDARLING=1 on Darling for Darling-legacy NS.endDate fallback test)

#import <Foundation/Foundation.h>
#include <math.h>
#include <stdio.h>

static int gFailures = 0;

#define EXPECT(cond, fmt, ...)                                                 \
    do {                                                                       \
        if (!(cond)) {                                                         \
            fprintf(stderr, "FAIL line %d: " fmt "\n", __LINE__,               \
                    ##__VA_ARGS__);                                            \
            gFailures++;                                                       \
        }                                                                      \
    } while (0)

@interface TestDateIntervalCoder : NSCoder {
    NSDate *_start;
    BOOL _hasDuration;
    double _duration;
    BOOL _hasEndDate;
    NSDate *_end;
    BOOL _keyed;
    NSError *_recordedError;
}
- (instancetype)initKeyed:(BOOL)keyed start:(NSDate *)s hasDuration:(BOOL)hasDur duration:(double)d hasEnd:(BOOL)hasEnd end:(NSDate *)e;
- (NSError *)recordedError;
@end

@implementation TestDateIntervalCoder
- (instancetype)initKeyed:(BOOL)keyed start:(NSDate *)s hasDuration:(BOOL)hasDur duration:(double)d hasEnd:(BOOL)hasEnd end:(NSDate *)e {
    self = [super init];
    if (self) {
        _keyed = keyed;
        _start = [s retain];
        _hasDuration = hasDur;
        _duration = d;
        _hasEndDate = hasEnd;
        _end = [e retain];
    }
    return self;
}
- (void)dealloc {
    [_start release];
    [_end release];
    [_recordedError release];
    [super dealloc];
}
- (BOOL)allowsKeyedCoding { return _keyed; }
- (BOOL)containsValueForKey:(NSString *)key {
    if ([key isEqualToString:@"NS.startDate"]) return _start != nil;
    if ([key isEqualToString:@"NS.duration"]) return _hasDuration;
    if ([key isEqualToString:@"NS.endDate"]) return _hasEndDate;
    return NO;
}
- (id)decodeObjectOfClass:(Class)cls forKey:(NSString *)key {
    id val = nil;
    if ([key isEqualToString:@"NS.startDate"]) val = _start;
    else if ([key isEqualToString:@"NS.endDate"]) val = _end;
    if (val != nil && ![val isKindOfClass:cls]) return nil;
    return val;
}
- (double)decodeDoubleForKey:(NSString *)key {
    if ([key isEqualToString:@"NS.duration"]) return _duration;
    return 0.0;
}
- (void)failWithError:(NSError *)error {
    if (_recordedError != error) {
        [_recordedError release];
        _recordedError = [error retain];
    }
}
- (NSError *)recordedError { return _recordedError; }
@end

// Records the keys that -encodeWithCoder: writes.
@interface KeyRecorder : NSCoder {
@public
    NSMutableArray *_keys;
}
@end

@implementation KeyRecorder
- (BOOL)allowsKeyedCoding { return YES; }
- (void)encodeObject:(id)object forKey:(NSString *)key { (void)object; [_keys addObject:key]; }
- (void)encodeDouble:(double)value forKey:(NSString *)key { (void)value; [_keys addObject:key]; }
@end

@interface CustomDateInterval : NSDateInterval {
    NSDate *_customStart;
    NSTimeInterval _customDuration;
}
- (instancetype)initCustomStart:(NSDate *)s duration:(NSTimeInterval)d;
@end

@implementation CustomDateInterval
- (instancetype)initCustomStart:(NSDate *)s duration:(NSTimeInterval)d {
    // Subclass overrides startDate and duration without overriding endDate.
    self = [super init];
    if (self) {
        _customStart = [s retain];
        _customDuration = d;
    }
    return self;
}
- (void)dealloc {
    [_customStart release];
    [super dealloc];
}
- (NSDate *)startDate { return _customStart; }
- (NSTimeInterval)duration { return _customDuration; }
@end

int main(void) {
    setvbuf(stdout, NULL, _IONBF, 0);
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];

    NSDate *tNeg = [NSDate dateWithTimeIntervalSinceReferenceDate:-100.0];
    NSDate *tZero = [NSDate dateWithTimeIntervalSinceReferenceDate:0.0];
    NSDate *tPos = [NSDate dateWithTimeIntervalSinceReferenceDate:100.0];
    NSDate *tFar = [NSDate dateWithTimeIntervalSinceReferenceDate:200.0];
    NSDate *tNaN = [NSDate dateWithTimeIntervalSinceReferenceDate:(NSTimeInterval)NAN];
    NSDate *tInf = [NSDate dateWithTimeIntervalSinceReferenceDate:(NSTimeInterval)INFINITY];

    NSDateInterval *spanZero = [[[NSDateInterval alloc] initWithStartDate:tNeg duration:200.0] autorelease];
    NSDateInterval *nilInterval = nil;
    NSDate *nilDate = nil;

    // 1. intersectionWithDateInterval:nil and intersectsDateInterval:nil.
    EXPECT([spanZero intersectionWithDateInterval:nilInterval] == nil,
           "intersectionWithDateInterval:nil must return nil");
    EXPECT(![spanZero intersectsDateInterval:nilInterval],
           "intersectsDateInterval:nil must return NO");

    // 2. containsDate:nil and containsDate:NaN must return NO even when
    //    the interval spans reference date 0.0.
    EXPECT([spanZero containsDate:tZero], "interval [-100, 100] must contain 0");
    EXPECT([spanZero containsDate:tNeg], "interval must contain startDate");
    EXPECT([spanZero containsDate:tPos], "interval must contain endDate");
    EXPECT(![spanZero containsDate:tFar], "interval must not contain date after endDate");
    EXPECT(![spanZero containsDate:nilDate], "containsDate:nil must return NO");
    EXPECT(![spanZero containsDate:tNaN], "containsDate:NaN must return NO");

    // 3. Normal overlap, touching boundary, disjoint, NaN start, and infinite endpoints.
    {
        NSDateInterval *a = [[[NSDateInterval alloc] initWithStartDate:tNeg duration:150.0] autorelease];
        NSDateInterval *b = [[[NSDateInterval alloc] initWithStartDate:tZero duration:100.0] autorelease];
        NSDateInterval *touch = [[[NSDateInterval alloc] initWithStartDate:tPos duration:50.0] autorelease];
        NSDateInterval *disjoint = [[[NSDateInterval alloc] initWithStartDate:tFar duration:50.0] autorelease];

        EXPECT([a intersectsDateInterval:b], "overlapping intervals must intersect");
        NSDateInterval *ab = [a intersectionWithDateInterval:b];
        EXPECT(ab != nil && [[ab startDate] isEqualToDate:tZero] && [ab duration] == 50.0,
               "overlap intersection expected [0, 50]");

        EXPECT([spanZero intersectsDateInterval:touch], "touching intervals must intersect");
        NSDateInterval *atTouch = [spanZero intersectionWithDateInterval:touch];
        EXPECT(atTouch != nil && [[atTouch startDate] isEqualToDate:tPos] && [atTouch duration] == 0.0,
               "touching intersection expected [100, 0]");

        EXPECT(![spanZero intersectsDateInterval:disjoint], "disjoint intervals must not intersect");
        EXPECT([spanZero intersectionWithDateInterval:disjoint] == nil,
               "disjoint intersection must be nil");

        // NaN startDate must never fabricate an intersection in either argument order.
        NSDateInterval *nanIv = [[[NSDateInterval alloc] initWithStartDate:tNaN duration:10.0] autorelease];
        EXPECT([nanIv intersectionWithDateInterval:spanZero] == nil,
               "NaN.intersection(valid) must be nil");
        EXPECT([spanZero intersectionWithDateInterval:nanIv] == nil,
               "valid.intersection(NaN) must be nil");
        EXPECT(![nanIv intersectsDateInterval:spanZero], "NaN.intersects(valid) must be NO");
        EXPECT(![spanZero intersectsDateInterval:nanIv], "valid.intersects(NaN) must be NO");

        // Infinite endpoints: [+Inf, 0] and [0, +Inf] intersect at [+Inf, 0] without Inf-Inf=NaN.
        NSDateInterval *infPoint = [[[NSDateInterval alloc] initWithStartDate:tInf duration:0.0] autorelease];
        NSDateInterval *infPoint2 = [[[NSDateInterval alloc] initWithStartDate:tInf endDate:tInf] autorelease];
        NSDateInterval *infSpan = [[[NSDateInterval alloc] initWithStartDate:tZero duration:(NSTimeInterval)INFINITY] autorelease];
        EXPECT([infPoint isEqualToDateInterval:infPoint2], "[+Inf, +Inf] endDate init must match [+Inf, 0]");
        EXPECT([infPoint intersectsDateInterval:infPoint], "[+Inf, 0] must intersect itself");
        NSDateInterval *ii = [infPoint intersectionWithDateInterval:infPoint];
        EXPECT(ii != nil && [ii duration] == 0.0, "[+Inf, 0] self-intersection must have duration 0");
        EXPECT([infSpan intersectsDateInterval:infPoint], "[0, +Inf] must intersect [+Inf, 0]");
        NSDateInterval *si = [infSpan intersectionWithDateInterval:infPoint];
        EXPECT(si != nil && [si duration] == 0.0, "[0, +Inf] ^ [+Inf, 0] must have duration 0");
        NSDateInterval *ss = [infSpan intersectionWithDateInterval:[[[NSDateInterval alloc] initWithStartDate:tPos duration:(NSTimeInterval)INFINITY] autorelease]];
        EXPECT(ss != nil && [[ss startDate] isEqualToDate:tPos] && isinf([ss duration]),
               "[0, +Inf] ^ [100, +Inf] must be [100, +Inf]");
    }

    // 4. compare:nil and subclass accessor overrides.
    {
        EXPECT([spanZero compare:nilInterval] == NSOrderedDescending,
               "compare:nil must return NSOrderedDescending");

        CustomDateInterval *sub = [[[CustomDateInterval alloc] initCustomStart:tPos duration:50.0] autorelease];
        EXPECT([sub containsDate:tPos], "subclass containsDate must use accessors");
        EXPECT(![sub containsDate:tZero], "subclass containsDate must not read base ivar 0");
        NSDateInterval *inter = [sub intersectionWithDateInterval:spanZero];
        EXPECT(inter != nil && [[inter startDate] isEqualToDate:tPos] && [inter duration] == 0.0,
               "subclass intersection must use accessors");

        CustomDateInterval *nilSub = [[[CustomDateInterval alloc] initCustomStart:nilDate duration:10.0] autorelease];
        EXPECT(![nilSub containsDate:tZero], "subclass with nil startDate must return NO for containsDate");
        EXPECT([nilSub intersectionWithDateInterval:spanZero] == nil,
               "subclass with nil startDate must return nil intersection");
        EXPECT([spanZero intersectionWithDateInterval:nilSub] == nil,
               "intersection with nil-startDate subclass must return nil");
    }

    // 5. Failed initializers raise cleanly and deallocate without crashing.
    {
        volatile BOOL threw = NO;
        @try {
            NSDateInterval *bad = [[NSDateInterval alloc] initWithStartDate:nilDate duration:10.0];
            [bad release];
        } @catch (NSException *e) {
            threw = [[e name] isEqualToString:NSInvalidArgumentException];
        }
        EXPECT(threw, "initWithStartDate:nil duration: must raise NSInvalidArgumentException");

        threw = NO;
        @try {
            NSDateInterval *bad = [[NSDateInterval alloc] initWithStartDate:tZero duration:-1.0];
            [bad release];
        } @catch (NSException *e) {
            threw = [[e name] isEqualToString:NSInvalidArgumentException];
        }
        EXPECT(threw, "initWithStartDate:duration:<0 must raise NSInvalidArgumentException");

        threw = NO;
        @try {
            NSDateInterval *bad = [[NSDateInterval alloc] initWithStartDate:tZero duration:(NSTimeInterval)NAN];
            [bad release];
        } @catch (NSException *e) {
            threw = [[e name] isEqualToString:NSInvalidArgumentException];
        }
        EXPECT(threw, "initWithStartDate:duration:NAN must raise NSInvalidArgumentException");

        threw = NO;
        @try {
            NSDateInterval *bad = [[NSDateInterval alloc] initWithStartDate:tPos endDate:tNeg];
            [bad release];
        } @catch (NSException *e) {
            threw = [[e name] isEqualToString:NSInvalidArgumentException];
        }
        EXPECT(threw, "initWithStartDate:endDate:<start must raise NSInvalidArgumentException");
    }

    // 6. Keyed coding: valid round-trip (incl. +Inf), invalid/NaN/missing/non-keyed rejection.
    {
        NSData *data = [NSKeyedArchiver archivedDataWithRootObject:spanZero];
        NSDateInterval *decoded = [NSKeyedUnarchiver unarchiveObjectWithData:data];
        EXPECT(decoded != nil && [decoded isEqualToDateInterval:spanZero],
               "NSKeyedArchiver round-trip must preserve NSDateInterval");

        KeyRecorder *recorder = [[KeyRecorder alloc] init];
        recorder->_keys = [NSMutableArray array];
        [spanZero encodeWithCoder:recorder];
        EXPECT([recorder->_keys isEqual:([NSArray arrayWithObjects:@"NS.startDate", @"NS.endDate", @"NS.duration", nil])],
               "encodeWithCoder: must write NS.startDate, NS.endDate and NS.duration");
        [recorder release];

        NSDateInterval *infPoint = [[[NSDateInterval alloc] initWithStartDate:tInf duration:0.0] autorelease];
        NSData *infData = [NSKeyedArchiver archivedDataWithRootObject:infPoint];
        NSDateInterval *infDecoded = [NSKeyedUnarchiver unarchiveObjectWithData:infData];
        EXPECT(infDecoded != nil && [infDecoded isEqualToDateInterval:infPoint],
               "NSKeyedArchiver round-trip must preserve [+Inf, 0]");

        TestDateIntervalCoder *badNeg = [[TestDateIntervalCoder alloc] initKeyed:YES start:tZero hasDuration:YES duration:-5.0 hasEnd:NO end:nil];
        NSDateInterval *r1 = [[NSDateInterval alloc] initWithCoder:badNeg];
        EXPECT(r1 == nil && [badNeg recordedError] != nil, "initWithCoder: with negative duration must return nil and failWithError");
        [r1 release];
        [badNeg release];

        TestDateIntervalCoder *badNaN = [[TestDateIntervalCoder alloc] initKeyed:YES start:tZero hasDuration:YES duration:(double)NAN hasEnd:NO end:nil];
        volatile BOOL threwNaN = NO;
        NSDateInterval * volatile r2 = nil;
        @try {
            r2 = [[NSDateInterval alloc] initWithCoder:badNaN];
        } @catch (NSException *e) {
            (void)e;
            threwNaN = YES;
        }
        EXPECT(!threwNaN && r2 == nil && [badNaN recordedError] != nil,
               "initWithCoder: with NaN duration must return nil without throwing");
        [r2 release];
        [badNaN release];

        TestDateIntervalCoder *missingKeys = [[TestDateIntervalCoder alloc] initKeyed:YES start:tZero hasDuration:NO duration:0.0 hasEnd:NO end:nil];
        NSDateInterval *r3 = [[NSDateInterval alloc] initWithCoder:missingKeys];
        EXPECT(r3 == nil && [missingKeys recordedError] != nil,
               "initWithCoder: missing duration must return nil and failWithError");
        [r3 release];
        [missingKeys release];

        TestDateIntervalCoder *nonKeyed = [[TestDateIntervalCoder alloc] initKeyed:NO start:tZero hasDuration:YES duration:10.0 hasEnd:NO end:nil];
        volatile BOOL threwNonKeyed = NO;
        @try {
            NSDateInterval *r4 = [[NSDateInterval alloc] initWithCoder:nonKeyed];
            [r4 release];
        } @catch (NSException *e) {
            threwNonKeyed = [[e name] isEqualToString:NSInvalidArgumentException];
        }
        EXPECT(threwNonKeyed, "initWithCoder: on non-keyed coder must raise NSInvalidArgumentException");
        [nonKeyed release];

#if defined(__DARLING__) || defined(DARLING)
        // Legacy Darling NS.endDate fallback still decodes valid intervals and rejects NaN/inverted ones.
        TestDateIntervalCoder *legacyOk = [[TestDateIntervalCoder alloc] initKeyed:YES start:tNeg hasDuration:NO duration:0.0 hasEnd:YES end:tPos];
        NSDateInterval *rl = [[NSDateInterval alloc] initWithCoder:legacyOk];
        EXPECT(rl != nil && [rl isEqualToDateInterval:spanZero], "legacy NS.endDate fallback must decode");
        [rl release];
        [legacyOk release];

        TestDateIntervalCoder *legacyNaN = [[TestDateIntervalCoder alloc] initKeyed:YES start:tNaN hasDuration:NO duration:0.0 hasEnd:YES end:tPos];
        NSDateInterval *rlBad = [[NSDateInterval alloc] initWithCoder:legacyNaN];
        EXPECT(rlBad == nil, "legacy NS.endDate with NaN date must return nil");
        [rlBad release];
        [legacyNaN release];
#endif
    }

    [pool drain];

    if (gFailures != 0) {
        fprintf(stderr, "TOTAL FAILURES: %d\n", gFailures);
        return 1;
    }
    printf("ALL PASSED\n");
    return 0;
}
