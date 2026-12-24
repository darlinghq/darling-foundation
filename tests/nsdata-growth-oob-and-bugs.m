// Copyright (C) 2026 Darling Team
//
// Guest test: NSMutableData geometric growth/zeroing/self-aliasing,
// NSData rangeOfData/isEqualToData/description/dataWithData,
// base64 line-wrapping and nil guards, NSPurgeableData bounds and zeroing.
#import <Foundation/Foundation.h>
#include <stdio.h>
#include <string.h>

static int checks, fails;
#define CK(cond, ...) do { \
    checks++; \
    if (!(cond)) { \
        fails++; \
        printf("FAIL line %d: ", __LINE__); \
        printf(__VA_ARGS__); \
        printf("\n"); \
    } \
} while (0)

static BOOL isAllZero(const uint8_t *p, NSUInteger n)
{
    for (NSUInteger i = 0; i < n; i++) {
        if (p[i] != 0) return NO;
    }
    return YES;
}

int main(void)
{
    setvbuf(stdout, NULL, _IONBF, 0);
    @autoreleasepool {
        // 1. NSMutableData setLength: zeroing after initWithCapacity:, appendBytes:, and shrink-then-grow.
        NSMutableData *md = [[NSMutableData alloc] initWithCapacity:64];
        [md setLength:64];
        CK(isAllZero([md bytes], 64), "initWithCapacity + setLength zeroed");

        uint8_t fill[16];
        memset(fill, 0x5A, sizeof(fill));
        [md setLength:0];
        [md appendBytes:fill length:16];
        [md setLength:4];
        [md setLength:16];
        CK(((const uint8_t *)[md bytes])[0] == 0x5A && ((const uint8_t *)[md bytes])[3] == 0x5A, "prefix preserved on shrink-grow");
        CK(isAllZero((const uint8_t *)[md bytes] + 4, 12), "extended tail zeroed on shrink-then-grow");
        [md release];

        // 2. Self-aliasing appendData: and appendBytes:.
        NSMutableData *sa = [NSMutableData dataWithBytes:"ABCD" length:4];
        [sa appendData:sa];
        CK([sa length] == 8 && memcmp([sa bytes], "ABCDABCD", 8) == 0, "self appendData");
        [sa appendBytes:[sa bytes] length:[sa length]];
        CK([sa length] == 16 && memcmp([sa bytes], "ABCDABCDABCDABCD", 16) == 0, "self appendBytes");

        // 3. replaceBytesInRange:withBytes:length: self-aliasing (including >256B heapCopy path)
        NSMutableData *rb = [NSMutableData dataWithBytes:"0123456789" length:10];
        [rb replaceBytesInRange:NSMakeRange(2, 2) withBytes:[rb bytes] length:6];
        CK([rb length] == 14 && memcmp([rb bytes], "01012345456789", 14) == 0, "replaceBytes grow self-alias");

        NSMutableData *rb2 = [NSMutableData dataWithBytes:"0123456789" length:10];
        [rb2 replaceBytesInRange:NSMakeRange(0, 6) withBytes:(const uint8_t *)[rb2 bytes] + 4 length:4];
        CK([rb2 length] == 8 && memcmp([rb2 bytes], "45676789", 8) == 0, "replaceBytes shrink self-alias tail");

        NSMutableData *rb3 = [NSMutableData dataWithLength:300];
        uint8_t *rb3Bytes = [rb3 mutableBytes];
        for (NSUInteger i = 0; i < 300; i++) rb3Bytes[i] = (uint8_t)(i & 0xff);
        [rb3 replaceBytesInRange:NSMakeRange(10, 0) withBytes:rb3Bytes length:300];
        CK([rb3 length] == 600 && ((const uint8_t *)[rb3 bytes])[10] == 0 && ((const uint8_t *)[rb3 bytes])[309] == 43, "replaceBytes >256B heapCopy self-alias");

        // 4. rangeOfData:options:range: bounds, index 0 backwards, overflow exception.
        NSData *hay = [NSData dataWithBytes:"abcdefab" length:8];
        NSData *needle = [NSData dataWithBytes:"ab" length:2];
        NSData *miss = [NSData dataWithBytes:"zz" length:2];
        CK([hay rangeOfData:miss options:0 range:NSMakeRange(0, 8)].location == NSNotFound, "forward miss");
        CK([hay rangeOfData:needle options:0 range:NSMakeRange(1, 5)].location == NSNotFound, "forward bounded by searchRange");
        NSRange back0 = [hay rangeOfData:needle options:NSDataSearchBackwards range:NSMakeRange(0, 5)];
        CK(back0.location == 0 && back0.length == 2, "backwards finds index 0 (%lu)", (unsigned long)back0.location);
        NSRange backLast = [hay rangeOfData:needle options:NSDataSearchBackwards range:NSMakeRange(0, 8)];
        CK(backLast.location == 6 && backLast.length == 2, "backwards finds last match");
        BOOL threw = NO;
        @try {
            [hay rangeOfData:needle options:0 range:NSMakeRange(2, NSUIntegerMax)];
        } @catch (NSException *e) {
            threw = [[e name] isEqualToString:NSRangeException];
        }
        CK(threw, "overflow searchRange raises NSRangeException");

        // 5. isEqualToData:nil, dataWithData:nil, description.
        NSData *empty = [NSData data];
        CK(![empty isEqualToData:nil], "empty isEqualToData:nil is NO");
        CK(![hay isEqualToData:nil], "non-empty isEqualToData:nil is NO");
        CK([empty isEqualToData:[NSData data]], "empty equals empty");
        NSData *dwn = [NSData dataWithData:nil];
        CK(dwn != nil && [dwn length] == 0, "dataWithData:nil returns empty NSData");
        NSMutableData *mdwn = [NSMutableData dataWithData:nil];
        CK(mdwn != nil && [mdwn length] == 0 && [mdwn isKindOfClass:[NSMutableData class]], "mutable dataWithData:nil");
        CK([[empty description] isEqualToString:@"<>"], "empty description");
        uint8_t descBytes[5] = { 0x01, 0x02, 0x0a, 0xff, 0x10 };
        CK([[[NSData dataWithBytes:descBytes length:5] description] isEqualToString:@"<01020aff 10>"], "5-byte description");

        // 6. Base64 round-trip and line wrapping (exact mode check, no trailing newline) + nil/invalid guards.
        NSUInteger lengths[] = { 0, 1, 2, 3, 45, 47, 48, 49, 57, 58, 96 };
        NSDataBase64EncodingOptions opts[] = {
            0,
            NSDataBase64Encoding64CharacterLineLength,
            NSDataBase64Encoding76CharacterLineLength,
            NSDataBase64Encoding64CharacterLineLength | NSDataBase64EncodingEndLineWithLineFeed,
            NSDataBase64Encoding64CharacterLineLength | NSDataBase64EncodingEndLineWithCarriageReturn
        };
        for (size_t li = 0; li < sizeof(lengths) / sizeof(lengths[0]); li++) {
            NSUInteger n = lengths[li];
            uint8_t buf[96];
            for (NSUInteger i = 0; i < n; i++) buf[i] = (uint8_t)(i * 13 + 7);
            NSData *src = [NSData dataWithBytes:buf length:n];
            for (size_t oi = 0; oi < sizeof(opts) / sizeof(opts[0]); oi++) {
                NSString *enc = [src base64EncodedStringWithOptions:opts[oi]];
                CK(enc != nil, "base64 encode len=%lu opt=%lu", (unsigned long)n, (unsigned long)opts[oi]);
                CK([enc length] == 0 || (![enc hasSuffix:@"\n"] && ![enc hasSuffix:@"\r"]), "no trailing newline len=%lu opt=%lu", (unsigned long)n, (unsigned long)opts[oi]);
                NSDataBase64DecodingOptions decOpts = (opts[oi] == 0) ? 0 : NSDataBase64DecodingIgnoreUnknownCharacters;
                NSData *dec = [[[NSData alloc] initWithBase64EncodedString:enc options:decOpts] autorelease];
                CK(dec != nil && [dec isEqualToData:src], "base64 round-trip len=%lu opt=%lu", (unsigned long)n, (unsigned long)opts[oi]);
            }
        }
        CK([[[NSData alloc] initWithBase64EncodedData:nil options:0] autorelease] == nil, "initWithBase64EncodedData:nil");
        CK([[[NSData alloc] initWithBase64EncodedString:nil options:0] autorelease] == nil, "initWithBase64EncodedString:nil");
        CK([[[NSData alloc] initWithBase64EncodedString:@"A" options:0] autorelease] == nil, "truncated base64 rejected");
        CK([[[NSData alloc] initWithBase64EncodedString:@"!" options:0] autorelease] == nil, "invalid base64 char rejected");
        NSData *emptyEq = [[[NSData alloc] initWithBase64EncodedString:@"====" options:0] autorelease];
        CK(emptyEq != nil && [emptyEq length] == 0, "==== decodes to empty without leaking");

        // 7. NSPurgeableData initWithBytes bounds, cross-page grow (>=32 KiB), self-alias appendBytes, and zeroing.
        char small[5] = { 'h', 'e', 'l', 'l', 'o' };
        NSPurgeableData *pd = [[NSPurgeableData alloc] initWithBytes:small length:5];
        CK(pd != nil && [pd length] == 5 && memcmp([pd bytes], "hello", 5) == 0, "purgeable initWithBytes");
        [pd setLength:16];
        CK(isAllZero((const uint8_t *)[pd bytes] + 5, 11), "purgeable setLength grow in-page zeroed");
        [pd setLength:32768];
        CK(memcmp([pd bytes], "hello", 5) == 0 && isAllZero((const uint8_t *)[pd bytes] + 5, 32763), "purgeable setLength cross-page");
        [pd setLength:4];
        [pd setLength:16];
        CK(isAllZero((const uint8_t *)[pd bytes] + 4, 12), "purgeable shrink-then-grow zeroed");
        NSPurgeableData *pdGrow = [[NSPurgeableData alloc] initWithLength:32768];
        memcpy([pdGrow mutableBytes], "EDGE", 4);
        [pdGrow appendBytes:[pdGrow bytes] length:32768];
        CK([pdGrow length] == 65536 && memcmp((const uint8_t *)[pdGrow bytes] + 32768, "EDGE", 4) == 0, "purgeable appendBytes self-alias across remap");
        [pdGrow release];
        [pd release];

        printf("nsdata-growth-oob-and-bugs: %d checks, %d failures\n%s\n", checks, fails, fails ? "FAIL" : "PASS");
    }
    return fails != 0;
}
