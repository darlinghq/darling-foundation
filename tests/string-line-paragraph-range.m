// Regression test for -[NSString _getBlockStart:end:contentsEnd:forRange:stopAtLineSeparators:]
// reading past the end of non-newline-terminated strings and at range.location == length.

#import <Foundation/Foundation.h>
#if __has_include(<Foundation/NSCheapMutableString.h>)
#import <Foundation/NSCheapMutableString.h>
#endif
#include <stdio.h>

static int failures;

static void expectRange(const char *label, NSRange got, NSRange expected)
{
    BOOL ok = NSEqualRanges(got, expected);
    printf("%s %s: got {%lu, %lu}, expected {%lu, %lu}\n",
           ok ? "PASS" : "FAIL", label,
           (unsigned long)got.location, (unsigned long)got.length,
           (unsigned long)expected.location, (unsigned long)expected.length);
    failures += !ok;
}

static void expectTrue(const char *label, BOOL ok)
{
    printf("%s %s\n", ok ? "PASS" : "FAIL", label);
    failures += !ok;
}

static void expectLineParts(const char *label, NSString *str, NSRange range,
                            NSUInteger expStart, NSUInteger expEnd, NSUInteger expContentsEnd)
{
    NSUInteger s = NSNotFound, e = NSNotFound, c = NSNotFound;
    [str getLineStart:&s end:&e contentsEnd:&c forRange:range];
    BOOL ok = (s == expStart && e == expEnd && c == expContentsEnd);
    printf("%s %s (line): got (%lu,%lu,%lu), expected (%lu,%lu,%lu)\n",
           ok ? "PASS" : "FAIL", label,
           (unsigned long)s, (unsigned long)e, (unsigned long)c,
           (unsigned long)expStart, (unsigned long)expEnd, (unsigned long)expContentsEnd);
    failures += !ok;
}

static void expectParaParts(const char *label, NSString *str, NSRange range,
                            NSUInteger expStart, NSUInteger expEnd, NSUInteger expContentsEnd)
{
    NSUInteger s = NSNotFound, e = NSNotFound, c = NSNotFound;
    [str getParagraphStart:&s end:&e contentsEnd:&c forRange:range];
    BOOL ok = (s == expStart && e == expEnd && c == expContentsEnd);
    printf("%s %s (para): got (%lu,%lu,%lu), expected (%lu,%lu,%lu)\n",
           ok ? "PASS" : "FAIL", label,
           (unsigned long)s, (unsigned long)e, (unsigned long)c,
           (unsigned long)expStart, (unsigned long)expEnd, (unsigned long)expContentsEnd);
    failures += !ok;
}

@interface StrictBoundsString : NSString {
    NSString *_backing;
}
- (instancetype)initWithString:(NSString *)str;
@end

@implementation StrictBoundsString
- (instancetype)initWithString:(NSString *)str
{
    if ((self = [super init])) {
        _backing = [str copy];
    }
    return self;
}
- (void)dealloc
{
    [_backing release];
    [super dealloc];
}
- (NSUInteger)length
{
    return [_backing length];
}
- (unichar)characterAtIndex:(NSUInteger)index
{
    if (index >= [_backing length]) {
        [NSException raise:NSRangeException format:@"OOB characterAtIndex:%lu (len=%lu)",
         (unsigned long)index, (unsigned long)[_backing length]];
    }
    return [_backing characterAtIndex:index];
}
@end

static StrictBoundsString *strictStr(NSString *s)
{
    return [[[StrictBoundsString alloc] initWithString:s] autorelease];
}

static void testStringVariants(const char *suite, NSString *str)
{
    NSUInteger len = [str length];
    expectRange(suite, [str lineRangeForRange:NSMakeRange(0, 0)], NSMakeRange(0, len));
    expectRange(suite, [str paragraphRangeForRange:NSMakeRange(0, 0)], NSMakeRange(0, len));
    expectRange(suite, [str lineRangeForRange:NSMakeRange(len, 0)], NSMakeRange(0, len));
    expectRange(suite, [str paragraphRangeForRange:NSMakeRange(len, 0)], NSMakeRange(0, len));
    expectLineParts(suite, str, NSMakeRange(0, 0), 0, len, len);
    expectParaParts(suite, str, NSMakeRange(0, 0), 0, len, len);
    if (len > 1) {
        expectRange(suite, [str lineRangeForRange:NSMakeRange(1, 1)], NSMakeRange(0, len));
        expectRange(suite, [str paragraphRangeForRange:NSMakeRange(1, 1)], NSMakeRange(0, len));
    }
}

int main(void)
{
    @autoreleasepool {
        // Empty string
        StrictBoundsString *empty = strictStr(@"");
        expectRange("empty line", [empty lineRangeForRange:NSMakeRange(0, 0)], NSMakeRange(0, 0));
        expectRange("empty para", [empty paragraphRangeForRange:NSMakeRange(0, 0)], NSMakeRange(0, 0));
        expectLineParts("empty parts", empty, NSMakeRange(0, 0), 0, 0, 0);

        // Single-character strings (non-newline, leading \n, trailing \r)
        StrictBoundsString *oneChar = strictStr(@"a");
        expectLineParts("oneChar {0,0}", oneChar, NSMakeRange(0, 0), 0, 1, 1);
        expectLineParts("oneChar {0,1}", oneChar, NSMakeRange(0, 1), 0, 1, 1);
        expectLineParts("oneChar {1,0}", oneChar, NSMakeRange(1, 0), 0, 1, 1);

        StrictBoundsString *oneLF = strictStr(@"\n");
        expectLineParts("oneLF {0,0}", oneLF, NSMakeRange(0, 0), 0, 1, 0);
        expectLineParts("oneLF {0,1}", oneLF, NSMakeRange(0, 1), 0, 1, 0);
        expectLineParts("oneLF {1,0}", oneLF, NSMakeRange(1, 0), 1, 1, 1);

        StrictBoundsString *oneCR = strictStr(@"\r");
        expectLineParts("oneCR {0,0}", oneCR, NSMakeRange(0, 0), 0, 1, 0);
        expectLineParts("oneCR {0,1}", oneCR, NSMakeRange(0, 1), 0, 1, 0);
        expectLineParts("oneCR {1,0}", oneCR, NSMakeRange(1, 0), 1, 1, 1);

        // Single-line non-newline-terminated across string classes
        NSString *single = @"hello";
        testStringVariants("StrictBounds single", strictStr(single));
        testStringVariants("NSMutableString single", [NSMutableString stringWithString:single]);

        const unichar uChars[] = { 'h', 'e', 0x00E9, 'l', 'o' };
        NSString *uSingle = [NSString stringWithCharacters:uChars length:5];
        testStringVariants("Unicode single", uSingle);
        testStringVariants("StrictBounds Unicode single", strictStr(uSingle));

#if __has_include(<Foundation/NSCheapMutableString.h>)
        NSCheapMutableString *cheap = [[[NSCheapMutableString alloc] init] autorelease];
        [cheap setContentsNoCopy:(void *)"hello" length:5 freeWhenDone:NO isUnicode:NO];
        testStringVariants("NSCheapMutableString single", cheap);
#endif

        // Multi-line non-newline-terminated (LF) & trailing-newline {len, 0}
        StrictBoundsString *multiLF = strictStr(@"alpha\nbeta");
        expectLineParts("multiLF line0", multiLF, NSMakeRange(0, 0), 0, 6, 5);
        expectLineParts("multiLF line1", multiLF, NSMakeRange(6, 0), 6, 10, 10);
        expectLineParts("multiLF line1 end", multiLF, NSMakeRange(10, 0), 6, 10, 10);
        expectParaParts("multiLF para1 end", multiLF, NSMakeRange(10, 0), 6, 10, 10);
        expectLineParts("multiLF spanning", multiLF, NSMakeRange(2, 6), 0, 10, 10);

        StrictBoundsString *leadLF = strictStr(@"\nabc");
        expectLineParts("leadLF {0,0}", leadLF, NSMakeRange(0, 0), 0, 1, 0);
        expectLineParts("leadLF {1,0}", leadLF, NSMakeRange(1, 0), 1, 4, 4);

        StrictBoundsString *trailLF = strictStr(@"alpha\n");
        expectLineParts("trailLF {6,0}", trailLF, NSMakeRange(6, 0), 6, 6, 6);
        StrictBoundsString *trailCR = strictStr(@"alpha\r");
        expectLineParts("trailCR {0,0}", trailCR, NSMakeRange(0, 0), 0, 6, 5);
        expectLineParts("trailCR {5,1}", trailCR, NSMakeRange(5, 1), 0, 6, 5);

        // CRLF (\r\n) and \n\r
        StrictBoundsString *multiCRLF = strictStr(@"alpha\r\nbeta");
        expectLineParts("multiCRLF line0", multiCRLF, NSMakeRange(0, 0), 0, 7, 5);
        expectLineParts("multiCRLF mid-CRLF", multiCRLF, NSMakeRange(6, 0), 0, 7, 5);
        expectLineParts("multiCRLF {5,1}", multiCRLF, NSMakeRange(5, 1), 0, 7, 5);
        expectLineParts("multiCRLF {5,2}", multiCRLF, NSMakeRange(5, 2), 0, 7, 5);
        expectLineParts("multiCRLF {6,1}", multiCRLF, NSMakeRange(6, 1), 0, 7, 5);
        expectLineParts("multiCRLF {6,2}", multiCRLF, NSMakeRange(6, 2), 0, 11, 11);
        expectLineParts("multiCRLF line1", multiCRLF, NSMakeRange(7, 0), 7, 11, 11);
        expectLineParts("multiCRLF line1 end", multiCRLF, NSMakeRange(11, 0), 7, 11, 11);
        expectParaParts("multiCRLF para0", multiCRLF, NSMakeRange(0, 0), 0, 7, 5);
        expectParaParts("multiCRLF para1 end", multiCRLF, NSMakeRange(11, 0), 7, 11, 11);

        StrictBoundsString *trailCRLF = strictStr(@"alpha\r\n");
        expectLineParts("trailCRLF {7,0}", trailCRLF, NSMakeRange(7, 0), 7, 7, 7);

        StrictBoundsString *lfCr = strictStr(@"a\n\rb");
        expectLineParts("lfCr {0,0}", lfCr, NSMakeRange(0, 0), 0, 2, 1);
        expectLineParts("lfCr {2,0}", lfCr, NSMakeRange(2, 0), 2, 3, 2);
        expectLineParts("lfCr {3,0}", lfCr, NSMakeRange(3, 0), 3, 4, 4);

        // Unicode separators: U+0085 (NEL), U+2028 (LS), U+2029 (PS)
        const unichar uLineSep[] = { 'a', 0x2028, 'b' };
        StrictBoundsString *uLS = strictStr([NSString stringWithCharacters:uLineSep length:3]);
        expectLineParts("U+2028 line0", uLS, NSMakeRange(0, 0), 0, 2, 1);
        expectLineParts("U+2028 line1", uLS, NSMakeRange(2, 0), 2, 3, 3);
        expectParaParts("U+2028 para", uLS, NSMakeRange(0, 0), 0, 3, 3);

        const unichar uNel[] = { 'a', 0x0085, 'b' };
        StrictBoundsString *uNEL = strictStr([NSString stringWithCharacters:uNel length:3]);
        expectLineParts("U+0085 line0", uNEL, NSMakeRange(0, 0), 0, 2, 1);
        expectLineParts("U+0085 line1", uNEL, NSMakeRange(2, 0), 2, 3, 3);
        expectParaParts("U+0085 para", uNEL, NSMakeRange(0, 0), 0, 3, 3);

        const unichar uParaSep[] = { 'a', 0x2029, 'b' };
        StrictBoundsString *uPS = strictStr([NSString stringWithCharacters:uParaSep length:3]);
        expectLineParts("U+2029 line0", uPS, NSMakeRange(0, 0), 0, 2, 1);
        expectParaParts("U+2029 para0", uPS, NSMakeRange(0, 0), 0, 2, 1);
        expectParaParts("U+2029 para1", uPS, NSMakeRange(2, 0), 2, 3, 3);

        // NULL output pointer combinations
        NSUInteger onlyStart = NSNotFound, onlyEnd = NSNotFound, onlyContents = NSNotFound;
        [multiCRLF getLineStart:&onlyStart end:NULL contentsEnd:NULL forRange:NSMakeRange(8, 0)];
        expectTrue("startPtr only", onlyStart == 7);
        [multiCRLF getLineStart:NULL end:&onlyEnd contentsEnd:NULL forRange:NSMakeRange(0, 0)];
        expectTrue("endPtr only", onlyEnd == 7);
        [multiCRLF getLineStart:NULL end:NULL contentsEnd:&onlyContents forRange:NSMakeRange(0, 0)];
        expectTrue("contentsEndPtr only", onlyContents == 5);

        // Out-of-bounds range (including NSUInteger overflow) leaves outputs untouched and raises NSRangeException
        BOOL raisedOOB = NO;
        NSUInteger s = 123, e = 456, c = 789;
        @try {
            [empty getLineStart:&s end:&e contentsEnd:&c forRange:NSMakeRange(1, 0)];
        } @catch (NSException *ex) {
            raisedOOB = [[ex name] isEqualToString:NSRangeException];
        }
        expectTrue("OOB getLineStart raises NSRangeException and preserves outputs",
                   raisedOOB && s == 123 && e == 456 && c == 789);

        BOOL raisedParaOOB = NO;
        @try {
            [empty paragraphRangeForRange:NSMakeRange(1, 0)];
        } @catch (NSException *ex) {
            raisedParaOOB = [[ex name] isEqualToString:NSRangeException];
        }
        expectTrue("OOB paragraphRangeForRange raises NSRangeException", raisedParaOOB);

        BOOL raisedOverflow = NO;
        @try {
            [multiLF getParagraphStart:&s end:&e contentsEnd:&c forRange:NSMakeRange(1, NSUIntegerMax)];
        } @catch (NSException *ex) {
            raisedOverflow = [[ex name] isEqualToString:NSRangeException];
        }
        expectTrue("Overflow range raises NSRangeException", raisedOverflow && s == 123 && e == 456 && c == 789);
    }
    printf("failures=%d\n", failures);
    return failures ? 1 : 0;
}
