// Copyright (C) 2026 Darling Team
//
// Guest test: Small public methods of NSScanner, NSIndexPath, NSMutableData, NSOrthography, NSRunLoop and NSProxy.
#import <Foundation/Foundation.h>
static int fails, checks;
#define CK(c, ...) do { checks++; if (!(c)) { fails++; printf("FAIL line %d: ", __LINE__); printf(__VA_ARGS__); printf("\n"); } } while (0)

int main(void)
{
    setvbuf(stdout, NULL, _IONBF, 0);
    @autoreleasepool {
        // NSScanner
        NSScanner *sc = [NSScanner scannerWithString:@"  0x1.8p3 rest"];
        double hd = 0;
        CK([sc scanHexDouble:&hd] && hd == 12.0 && [sc scanLocation] == 9, "scanHexDouble %f loc %lu", hd, (unsigned long)[sc scanLocation]);
        float hf = 0; sc = [NSScanner scannerWithString:@"1p4"];
        CK(![sc scanHexFloat:&hf] && [sc scanLocation] == 0, "scanHexFloat rejects unprefixed float");
        sc = [NSScanner scannerWithString:@"-0X1.8p2"];
        CK([sc scanHexFloat:&hf] && hf == -6.0f, "scanHexFloat signed uppercase prefix %f", hf);
        NSMutableString *longHex = [NSMutableString stringWithString:@"0x1."];
        for (int i = 0; i < 150; i++)
            [longHex appendString:@"0"];
        [longHex appendString:@"p4"];
        sc = [NSScanner scannerWithString:longHex];
        CK([sc scanHexDouble:&hd] && hd == 16.0 && [sc scanLocation] == [longHex length], "scanHexDouble handles >128 chars");
        sc = [NSScanner scannerWithString:@"zz"];
        CK(![sc scanHexDouble:&hd] && [sc scanLocation] == 0, "scanHexDouble rejects non-numbers");

        // NSIndexPath, NSMutableData, NSOrthography
        NSUInteger idx[] = {4, 5, 6, 7};
        NSIndexPath *ip = [NSIndexPath indexPathWithIndexes:idx length:4];
        NSUInteger got[2] = {0, 0};
        [ip getIndexes:got range:NSMakeRange(1, 2)];
        CK(got[0] == 5 && got[1] == 6, "getIndexes:range:");
        BOOL rangeRaised = NO;
        @try { [ip getIndexes:got range:NSMakeRange(3, 2)]; } @catch (NSException *e) { rangeRaised = [[e name] isEqualToString:NSRangeException]; }
        CK(rangeRaised, "getIndexes:range: out of bounds raises NSRangeException");
        BOOL overflowRaised = NO;
        @try { [ip getIndexes:got range:NSMakeRange(NSUIntegerMax, 2)]; } @catch (NSException *e) { overflowRaised = [[e name] isEqualToString:NSRangeException]; }
        CK(overflowRaised, "getIndexes:range: overflow raises NSRangeException");

        NSMutableData *md = [NSMutableData dataWithData:[@"compress me compress me compress me compress me" dataUsingEncoding:NSUTF8StringEncoding]];
        NSData *orig = [[md copy] autorelease];
        CK([md compressUsingAlgorithm:NSDataCompressionAlgorithmLZFSE error:NULL] && [md length] != [orig length], "compressUsingAlgorithm");
        CK([md decompressUsingAlgorithm:NSDataCompressionAlgorithmLZFSE error:NULL] && [md isEqualToData:orig], "decompressUsingAlgorithm round trip");

        CK([NSOrthography defaultOrthographyForLanguage:nil] == nil, "defaultOrthographyForLanguage:nil returns nil");
        NSOrthography *o = [NSOrthography defaultOrthographyForLanguage:@"ru_RU"];
        CK([[o dominantScript] isEqualToString:@"Cyrl"] && [[o languageMap][@"Cyrl"] containsObject:@"ru_RU"], "defaultOrthographyForLanguage:ru_RU");
        o = [NSOrthography defaultOrthographyForLanguage:@"zh-Hant"];
        CK([[o dominantScript] isEqualToString:@"Hant"], "defaultOrthographyForLanguage:zh-Hant");
        o = [NSOrthography defaultOrthographyForLanguage:@"zh_TW"];
        CK([[o dominantScript] isEqualToString:@"Hant"], "defaultOrthographyForLanguage:zh_TW");
        o = [NSOrthography defaultOrthographyForLanguage:@"zh-Hans"];
        CK([[o dominantScript] isEqualToString:@"Hans"], "defaultOrthographyForLanguage:zh-Hans");

        printf("%s: %d checks, %d failures\n%s\n", "nsmisc-small-completions", checks, fails, fails ? "FAIL" : "PASS");
    }
    return fails != 0;
}
