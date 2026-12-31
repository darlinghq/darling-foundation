#import <Foundation/Foundation.h>
#include <math.h>
#include <stdio.h>

static int gFailures = 0;

#define CHECK(cond, msg, ...) do { \
    if (!(cond)) { \
        fprintf(stderr, "FAIL: " msg "\n", ##__VA_ARGS__); \
        gFailures++; \
    } \
} while (0)

@interface CustomScanner : NSScanner {
    NSString *_str;
    NSUInteger _loc;
    NSCharacterSet *_skip;
    BOOL _cs;
    id _locObj;
}
@end
@implementation CustomScanner
- (id)initWithString:(NSString *)string
{
    self = [super initWithString:string];
    if (self != nil)
    {
        _str = [string copy];
        _skip = [[NSCharacterSet whitespaceAndNewlineCharacterSet] retain];
    }
    return self;
}
- (void)dealloc
{
    [_str release];
    [_skip release];
    [_locObj release];
    [super dealloc];
}
- (NSString *)string { return _str; }
- (NSUInteger)scanLocation { return _loc; }
- (void)setScanLocation:(NSUInteger)pos { _loc = pos; }
- (NSCharacterSet *)charactersToBeSkipped { return _skip; }
- (void)setCharactersToBeSkipped:(NSCharacterSet *)set
{
    NSCharacterSet *cp = [set copy];
    [_skip release];
    _skip = cp;
}
- (BOOL)caseSensitive { return _cs; }
- (void)setCaseSensitive:(BOOL)flag { _cs = flag; }
- (id)locale { return _locObj; }
- (void)setLocale:(id)loc
{
    [loc retain];
    [_locObj release];
    _locObj = loc;
}
@end

static int gThrowCopyScannerDeallocs = 0;
@interface ThrowOnCopyScanner : CustomScanner
@end
@implementation ThrowOnCopyScanner
- (void)setLocale:(id)loc
{
    (void)loc;
    [NSException raise:@"TestLocaleBoom" format:@"locale boom"];
}
- (void)dealloc { gThrowCopyScannerDeallocs++; [super dealloc]; }
@end

// Inherit NSObject (not NSCharacterSet) because NSCharacterSet -init currently replaces subclasses with __NSCFCharacterSet.
static int gTrackedSetDeallocs = 0;
@interface TrackedCharSet : NSObject {
    unichar _ch;
}
@end
@implementation TrackedCharSet
- (id)initWithChar:(unichar)ch
{
    self = [super init];
    if (self != nil) _ch = ch;
    return self;
}
- (void)dealloc { gTrackedSetDeallocs++; [super dealloc]; }
- (id)copyWithZone:(NSZone *)zone { (void)zone; return [self retain]; }
- (BOOL)characterIsMember:(unichar)aCharacter { return aCharacter == _ch; }
- (BOOL)isEqual:(id)other { return other == self; }
@end

@interface ThrowingCharSet : NSObject
@end
@implementation ThrowingCharSet
- (id)copyWithZone:(NSZone *)zone
{
    (void)zone;
    [NSException raise:@"TestCopyBoom" format:@"copy boom"];
    return nil;
}
- (BOOL)characterIsMember:(unichar)aCharacter { (void)aCharacter; return NO; }
@end

static void testCopyAndSubclasses(void)
{
    /* 1. Concrete NSScanner -copy preserves all state independently */
    NSScanner *s = [NSScanner scannerWithString:@"  hello 42"];
    [s setScanLocation:2];
    [s setCaseSensitive:YES];
    NSCharacterSet *customSkip = [NSCharacterSet characterSetWithCharactersInString:@","];
    [s setCharactersToBeSkipped:customSkip];
    NSLocale *enUS = [[[NSLocale alloc] initWithLocaleIdentifier:@"en_US"] autorelease];
    [s setLocale:enUS];

    NSScanner *cp = [s copy];
    CHECK(cp != nil && cp != s, "copy returned nil or self");
    CHECK([[cp string] isEqualToString:@"  hello 42"] && [cp scanLocation] == 2 &&
          [cp caseSensitive] == YES && [[cp charactersToBeSkipped] isEqual:customSkip] &&
          [cp locale] == enUS, "copy state mismatch");

    [cp setScanLocation:8];
    [cp setCaseSensitive:NO];
    [cp setCharactersToBeSkipped:nil];
    CHECK([s scanLocation] == 2 && [s caseSensitive] == YES && [[s charactersToBeSkipped] isEqual:customSkip],
          "mutating copy mutated original");
    [cp release];

    /* Copy with nil skipSet, nil locale, and scanLocation == [string length] */
    NSScanner *edge = [NSScanner scannerWithString:@"abc"];
    [edge setCharactersToBeSkipped:nil];
    [edge setLocale:nil];
    [edge setScanLocation:3];
    NSScanner *edgeCp = [edge copy];
    CHECK(edgeCp != nil && [edgeCp charactersToBeSkipped] == nil && [edgeCp locale] == nil &&
          [edgeCp scanLocation] == 3 && [edgeCp isAtEnd], "edge copy failed");
    [edgeCp release];

    /* 2. +scannerWithString:, +localizedScannerWithString:, copyWithZone: preserve subclass & release on throw */
    CustomScanner *sub1 = [CustomScanner scannerWithString:@"0x1.8p1"];
    CHECK([sub1 isMemberOfClass:[CustomScanner class]], "+scannerWithString: lost subclass");
    double sd = 0.0;
    CHECK([sub1 scanHexDouble:&sd] && sd == 3.0, "CustomScanner scanHexDouble failed");

    CustomScanner *sub2 = [CustomScanner localizedScannerWithString:@"abc"];
    CHECK([sub2 isMemberOfClass:[CustomScanner class]] && [sub2 locale] != nil, "+localizedScannerWithString: lost subclass or locale");
    [sub2 setScanLocation:2];
    [sub2 setCaseSensitive:YES];
    [sub2 setCharactersToBeSkipped:customSkip];
    CustomScanner *subCp = [sub2 copy];
    CHECK([subCp isMemberOfClass:[CustomScanner class]] && [[subCp string] isEqualToString:@"abc"] &&
          [subCp scanLocation] == 2 && [subCp caseSensitive] == YES &&
          [[subCp charactersToBeSkipped] isEqual:customSkip] && [subCp locale] == [sub2 locale],
          "subclass copy state mismatch");
    [subCp release];

    gThrowCopyScannerDeallocs = 0;
    BOOL threw = NO;
    @autoreleasepool {
        @try { (void)[ThrowOnCopyScanner localizedScannerWithString:@"abc"]; }
        @catch (NSException *e) { threw = [[e name] isEqualToString:@"TestLocaleBoom"]; }
    }
    CHECK(threw && gThrowCopyScannerDeallocs == 1, "+localizedScannerWithString: leaked on throw (threw=%d deallocs=%d)",
          threw, gThrowCopyScannerDeallocs);

    gThrowCopyScannerDeallocs = 0;
    threw = NO;
    @autoreleasepool {
        ThrowOnCopyScanner *tc = [[[ThrowOnCopyScanner alloc] initWithString:@"abc"] autorelease];
        @try { (void)[tc copy]; }
        @catch (NSException *e) { threw = [[e name] isEqualToString:@"TestLocaleBoom"]; }
    }
    CHECK(threw && gThrowCopyScannerDeallocs == 2, "-copyWithZone: leaked copy on throw (threw=%d deallocs=%d)",
          threw, gThrowCopyScannerDeallocs);

    /* 3. setCharactersToBeSkipped: non-singleton set survives throwing copy (fails mutation probe if release-before-copy) */
    gTrackedSetDeallocs = 0;
    @autoreleasepool {
        NSScanner *ts = [NSScanner scannerWithString:@"##42"];
        TrackedCharSet *ownedSkip = [[TrackedCharSet alloc] initWithChar:'#'];
        [ts setCharactersToBeSkipped:(NSCharacterSet *)ownedSkip];
        [ownedSkip release]; /* ts is now sole owner (RC == 1) */
        CHECK(gTrackedSetDeallocs == 0, "ownedSkip deallocated prematurely");

        ThrowingCharSet *bad = [[ThrowingCharSet alloc] init];
        threw = NO;
        @try { [ts setCharactersToBeSkipped:(NSCharacterSet *)bad]; }
        @catch (NSException *e) { threw = [[e name] isEqualToString:@"TestCopyBoom"]; }
        [bad release];
        CHECK(threw && gTrackedSetDeallocs == 0, "setCharactersToBeSkipped: freed prior set before throwing copy");
        int iv = 0;
        CHECK([ts scanInt:&iv] && iv == 42, "scanner failed after throwing setCharactersToBeSkipped:");
    }
    CHECK(gTrackedSetDeallocs == 1, "ownedSkip leaked (deallocs=%d)", gTrackedSetDeallocs);

    /* Mutable character set snapshot + invertedSkipSet invalidation */
    NSMutableCharacterSet *mcs = [NSMutableCharacterSet characterSetWithCharactersInString:@","];
    NSScanner *ms = [NSScanner scannerWithString:@",;42"];
    [ms setCharactersToBeSkipped:mcs];
    NSString *tok = nil;
    CHECK([ms scanUpToString:@"4" intoString:&tok] && [tok isEqualToString:@";"], "cached invertedSkipSet warmup failed");
    [mcs addCharactersInString:@";"];
    [ms setScanLocation:0];
    int miv = 0;
    CHECK(![ms scanInt:&miv], "setCharactersToBeSkipped: aliased mutable set");
    [ms setCharactersToBeSkipped:mcs];
    CHECK([ms scanString:@"42" intoString:NULL] && [ms isAtEnd], "setCharactersToBeSkipped: did not invalidate invertedSkipSet");
}

static void testScanHexDoubleAndFloat(void)
{
    double d = 0.0;
    float f = 0.0f;

    /* 1. Positive/negative, fraction, exponent, uppercase/lowercase, trailing dot, NULL out-param, locale independence */
    NSScanner *s = [NSScanner scannerWithString:@"  0x1.8p+1 -0X1.0p2 +0x10. 0x0 0x1.fp-2 0x1p0"];
    [s setLocale:[[[NSLocale alloc] initWithLocaleIdentifier:@"fr_FR"] autorelease]];
    CHECK([s scanHexDouble:&d] && d == 3.0, "0x1.8p+1 got %g", d);
    CHECK([s scanHexDouble:&d] && d == -4.0, "-0X1.0p2 got %g", d);
    CHECK([s scanHexDouble:&d] && d == 16.0, "+0x10. got %g", d);
    CHECK([s scanHexDouble:&d] && d == 0.0, "0x0 got %g", d);
    CHECK([s scanHexDouble:&d] && fabs(d - 0.484375) < 1e-12, "0x1.fp-2 got %.12g", d);
    CHECK([s scanHexDouble:NULL] && [s isAtEnd], "scanHexDouble:NULL failed");

    /* 2. scanHexFloat: single rounding (no double-rounding via double), -0.0, subnormal, NULL */
    NSScanner *sf = [NSScanner scannerWithString:@"0x1.000002ffffffffffffffp0 -0x0 0x1p-149 0x1p0"];
    CHECK([sf scanHexFloat:&f] && f == 0x1.000002p0f, "scanHexFloat double-rounded: got %a want %a", f, 0x1.000002p0f);
    CHECK([sf scanHexFloat:&f] && f == 0.0f && signbit(f) != 0, "scanHexFloat -0x0 signbit wrong");
    CHECK([sf scanHexFloat:&f] && f == 0x1p-149f, "scanHexFloat subnormal got %a", f);
    CHECK([sf scanHexFloat:NULL] && [sf isAtEnd], "scanHexFloat NULL failed");

    /* 3. Overflow / underflow (including negative underflow signbit) */
    NSScanner *so = [NSScanner scannerWithString:@"0x1p2000 -0x1p2000 0x1p-2000 -0x1p-2000"];
    CHECK([so scanHexDouble:&d] && isinf(d) && !signbit(d), "double +inf overflow failed");
    CHECK([so scanHexDouble:&d] && isinf(d) && signbit(d), "double -inf overflow failed");
    CHECK([so scanHexDouble:&d] && d == 0.0 && !signbit(d), "double +underflow failed");
    CHECK([so scanHexDouble:&d] && d == 0.0 && signbit(d) != 0, "double -underflow signbit failed");

    NSScanner *sfo = [NSScanner scannerWithString:@"0x1p500 -0x1p500 0x1p-500"];
    CHECK([sfo scanHexFloat:&f] && isinf(f) && !signbit(f), "float +inf overflow failed");
    CHECK([sfo scanHexFloat:&f] && isinf(f) && signbit(f), "float -inf overflow failed");
    CHECK([sfo scanHexFloat:&f] && f == 0.0f, "float underflow failed");

    /* 4. Incomplete exponent rewinds cleanly, second dot stops cleanly, embedded NUL stops cleanly */
    NSScanner *sp = [NSScanner scannerWithString:@"0x1.8p+Z 0x1.8p 0x1.8.4"];
    CHECK([sp scanHexDouble:&d] && d == 1.5 && [sp scanString:@"p+Z" intoString:NULL], "p+Z rewind failed");
    CHECK([sp scanHexDouble:&d] && d == 1.5 && [sp scanString:@"p" intoString:NULL], "bare p rewind failed");
    CHECK([sp scanHexDouble:&d] && d == 1.5 && [sp scanString:@".4" intoString:NULL], "second dot stop failed");

    unichar nulHex[7] = { '0', 'x', '1', '.', '8', '\0', '4' };
    NSScanner *sn = [NSScanner scannerWithString:[NSString stringWithCharacters:nulHex length:7]];
    CHECK([sn scanHexDouble:&d] && d == 1.5 && [sn scanLocation] == 5, "embedded NUL stop failed");

    /* 5. Invalid inputs (including macOS 26.7.3 observed "0x.8", non-ASCII digit, skipSet==nil with leading space) */
    const char *badInputs[] = { "", "   ", "1.5", "0x", "0X", "-0x", "0x.", "0x.8", "-0X.8p2", "0x.p1", "0xZ", "+0X" };
    for (size_t i = 0; i < sizeof(badInputs) / sizeof(badInputs[0]); i++)
    {
        NSScanner *sb = [NSScanner scannerWithString:[NSString stringWithUTF8String:badInputs[i]]];
        d = 77.0;
        CHECK(![sb scanHexDouble:&d] && d == 77.0 && [sb scanLocation] == 0,
              "scanHexDouble accepted bad input '%s'", badInputs[i]);
        f = 88.0f;
        CHECK(![sb scanHexFloat:&f] && f == 88.0f && [sb scanLocation] == 0,
              "scanHexFloat accepted bad input '%s'", badInputs[i]);
    }
    unichar arabHex[4] = { '0', 'x', 0x0660, '1' };
    NSScanner *sa = [NSScanner scannerWithString:[NSString stringWithCharacters:arabHex length:4]];
    CHECK(![sa scanHexDouble:&d] && [sa scanLocation] == 0, "scanHexDouble accepted Arabic-Indic digit");

    NSScanner *noSkip = [NSScanner scannerWithString:@" 0x1p0"];
    [noSkip setCharactersToBeSkipped:nil];
    CHECK(![noSkip scanHexDouble:&d] && [noSkip scanLocation] == 0, "skipSet==nil skipped leading space");

    /* 6. Long hex-float token (>260 bytes) exercises multi-step heap growth (128 -> 256 -> 512) */
    NSMutableString *longHex = [NSMutableString stringWithString:@"0x"];
    for (int i = 0; i < 270; i++) [longHex appendString:@"0"];
    [longHex appendString:@"1.8p+2"];
    NSScanner *sl = [NSScanner scannerWithString:longHex];
    CHECK([sl scanHexDouble:&d] && d == 6.0 && [sl isAtEnd], "long hex double (>260 chars) failed: d=%g", d);
}

int main(void)
{
    @autoreleasepool {
        testCopyAndSubclasses();
        testScanHexDoubleAndFloat();
    }
    if (gFailures != 0)
    {
        fprintf(stderr, "TOTAL FAILURES: %d\n", gFailures);
        return 1;
    }
    puts("ALL PASSED");
    return 0;
}
