// Copyright (C) 2026 Darling Team
//
// Guest test: +[NSString stringEncodingForData:encodingOptions:convertedString:usedLossyConversion:].
#import <Foundation/Foundation.h>

static int failures;

static void report(const char *name, BOOL ok)
{
    printf("%s: %s\n", ok ? "PASS" : "FAIL", name);
    if (!ok)
        failures++;
}

int main(void)
{
    @autoreleasepool {
        NSString *conv = nil;
        BOOL lossy = YES;
        NSStringEncoding enc = [NSString stringEncodingForData:[@"plain" dataUsingEncoding:NSUTF8StringEncoding] encodingOptions:nil convertedString:&conv usedLossyConversion:&lossy];
        // Observed on macOS 26.7.3 and Mac OS X 10.14.4: text of 7-bit bytes is reported as ASCII, text with a non-ASCII UTF-8 sequence as UTF-8.
        report("plain 7-bit text is ASCII", enc == NSASCIIStringEncoding && [conv isEqualToString:@"plain"] && !lossy);
        enc = [NSString stringEncodingForData:[@"caf\u00e9" dataUsingEncoding:NSUTF8StringEncoding] encodingOptions:nil convertedString:&conv usedLossyConversion:&lossy];
        report("UTF-8 with a non-ASCII sequence", enc == NSUTF8StringEncoding && [conv isEqualToString:@"caf\u00e9"] && !lossy);
        conv = @"untouched";
        const uint8_t withNul[] = { 'a', 0, 'b' };
        enc = [NSString stringEncodingForData:[NSData dataWithBytes:withNul length:3] encodingOptions:nil convertedString:&conv usedLossyConversion:&lossy];
        report("data with a NUL byte and no byte order mark is refused and the outputs are left alone", enc == 0 && [conv isEqualToString:@"untouched"]);
        const uint8_t utf32le[] = { 0xFF, 0xFE, 0, 0, 'h', 0, 0, 0 };
        enc = [NSString stringEncodingForData:[NSData dataWithBytes:utf32le length:8] encodingOptions:nil convertedString:&conv usedLossyConversion:&lossy];
        report("UTF-32 little-endian byte order mark", enc == NSUTF32StringEncoding && [conv isEqualToString:@"h"]);
        const uint8_t utf16[] = { 0xFF, 0xFE, 'h', 0, 'i', 0 };
        enc = [NSString stringEncodingForData:[NSData dataWithBytes:utf16 length:6] encodingOptions:nil convertedString:&conv usedLossyConversion:&lossy];
        report("UTF-16 byte order mark", enc == NSUTF16StringEncoding && [conv isEqualToString:@"hi"]);
        const uint8_t bom8[] = { 0xEF, 0xBB, 0xBF, 'o', 'k' };
        enc = [NSString stringEncodingForData:[NSData dataWithBytes:bom8 length:5] encodingOptions:nil convertedString:&conv usedLossyConversion:&lossy];
        report("UTF-8 byte order mark", enc == NSUTF8StringEncoding && [conv isEqualToString:@"ok"]);
        report("the byte order mark is not part of the converted string", [conv length] == 2);
        const uint8_t invalid[] = { 'a', 0xFF, 'b' };
        NSData *invalidData = [NSData dataWithBytes:invalid length:3];
        enc = [NSString stringEncodingForData:invalidData encodingOptions:@{NSStringEncodingDetectionSuggestedEncodingsKey: @[@(NSUTF8StringEncoding)], NSStringEncodingDetectionUseOnlySuggestedEncodingsKey: @YES} convertedString:&conv usedLossyConversion:&lossy];
        report("only suggested, lossy by default", enc == NSUTF8StringEncoding && lossy && [conv isEqualToString:@"a�b"]);
        enc = [NSString stringEncodingForData:invalidData encodingOptions:@{NSStringEncodingDetectionSuggestedEncodingsKey: @[@(NSUTF8StringEncoding)], NSStringEncodingDetectionUseOnlySuggestedEncodingsKey: @YES, NSStringEncodingDetectionLossySubstitutionKey: @"?"} convertedString:&conv usedLossyConversion:&lossy];
        report("lossy substitution string", [conv isEqualToString:@"a?b"]);
        enc = [NSString stringEncodingForData:invalidData encodingOptions:@{NSStringEncodingDetectionSuggestedEncodingsKey: @[@(NSUTF8StringEncoding)], NSStringEncodingDetectionUseOnlySuggestedEncodingsKey: @YES, NSStringEncodingDetectionAllowLossyKey: @NO} convertedString:&conv usedLossyConversion:&lossy];
        report("lossy disallowed gives 0", enc == 0 && conv == nil && !lossy);
        enc = [NSString stringEncodingForData:invalidData encodingOptions:nil convertedString:&conv usedLossyConversion:&lossy];
        report("any byte sequence converts in a single-byte encoding when unrestricted", enc != 0 && !lossy && [conv length] == 3);
        enc = [NSString stringEncodingForData:[NSData dataWithBytes:"abc" length:3] encodingOptions:@{NSStringEncodingDetectionDisallowedEncodingsKey: @[@(NSUTF8StringEncoding), @(NSASCIIStringEncoding)]} convertedString:&conv usedLossyConversion:&lossy];
        report("disallowed encodings are skipped", enc != NSUTF8StringEncoding && enc != NSASCIIStringEncoding && enc != 0);
        BOOL threw = NO;
        @try { [NSString stringEncodingForData:invalidData encodingOptions:@{NSStringEncodingDetectionSuggestedEncodingsKey: @"x"} convertedString:NULL usedLossyConversion:NULL]; }
        @catch (NSException *e) { threw = YES; }
        report("a non-array option value raises", threw);
    }
    printf("%s\n", failures ? "FAIL" : "PASS");
    return failures != 0;
}
