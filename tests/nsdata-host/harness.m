// SPDX-License-Identifier: GPL-3.0-or-later
#include "mock.h"
#include "mock_impl.inc"

/* Redirect allocations and memory ops inside NSData.m only. */
#define malloc(n) wrap_malloc(n)
#define calloc(c, s) wrap_calloc(c, s)
#define realloc(p, n) wrap_realloc(p, n)
#define free(p) wrap_free(p)
#define mmap(a, l, pr, fl, fd, o) wrap_mmap(a, l, pr, fl, fd, o)
#define munmap(a, l) wrap_munmap(a, l)
#define madvise(a, l, ad) wrap_madvise(a, l, ad)
#define memcpy(d, s, n) wrap_memcpy(d, s, n)
#define memcmp(a, b, n) wrap_memcmp(a, b, n)

#include "nsdata_body.inc"

#undef malloc
#undef calloc
#undef realloc
#undef free
#undef mmap
#undef munmap
#undef madvise
#undef memcpy
#undef memcmp

static int g_pass = 0, g_fail = 0;
#define CHECK(cond, msg) do { if (cond) g_pass++; else { g_fail++; printf("FAIL line %d: %s\n", __LINE__, (msg)); } } while (0)

static int all_zero(const uint8_t *p, NSUInteger n) {
    for (NSUInteger i = 0; i < n; i++) if (p[i] != 0) return 0;
    return 1;
}

int main(void) {
#if __BLOCKS__
    init_mock_blocks();
#endif
    /* 1. Geometric growth: 1000x 8-byte appends should do <= 12 reallocs (baseline does 997). */
    g_realloc_calls = 0;
    NSMutableData *g = [[NSMutableData alloc] initWithCapacity:8];
    uint8_t chunk[8] = {1,2,3,4,5,6,7,8};
    for (int i = 0; i < 1000; i++) [g appendBytes:chunk length:8];
    CHECK([g length] == 8000, "append 8000 bytes");
    CHECK(g_realloc_calls <= 12, "geometric growth realloc count <= 12");
    [g release];

    /* 2. setLength: zeroes bytes (mock malloc poisons with 0xAA). */
    NSMutableData *z = [[NSMutableData alloc] initWithCapacity:64];
    [z setLength:64];
    CHECK(all_zero([z bytes], 64), "setLength after initWithCapacity zeroes");
    uint8_t pat[16]; memset(pat, 0x5A, sizeof(pat));
    [z setLength:0];
    [z appendBytes:pat length:16];
    [z setLength:4];
    [z setLength:16];
    CHECK(((const uint8_t *)[z bytes])[0] == 0x5A && all_zero((const uint8_t *)[z bytes] + 4, 12), "shrink-then-grow zeroes tail");
    [z release];

    /* 3. Self-aliasing appendData:, appendBytes:, replaceBytesInRange: (mock realloc always moves + poisons 0xDD). */
    NSMutableData *sa = [[NSMutableData alloc] initWithBytes:"ABCD" length:4];
    [sa appendData:sa];
    CHECK([sa length] == 8 && memcmp([sa bytes], "ABCDABCD", 8) == 0, "self appendData");
    [sa appendBytes:[sa bytes] length:[sa length]];
    CHECK([sa length] == 16 && memcmp([sa bytes], "ABCDABCDABCDABCD", 16) == 0, "self appendBytes");
    [sa release];

    NSMutableData *rb = [[NSMutableData alloc] initWithBytes:"0123456789" length:10];
    [rb replaceBytesInRange:NSMakeRange(2, 2) withBytes:[rb bytes] length:6];
    CHECK([rb length] == 14 && memcmp([rb bytes], "01012345456789", 14) == 0, "replaceBytes grow self-alias");
    [rb release];

    NSMutableData *rb2 = [[NSMutableData alloc] initWithBytes:"0123456789" length:10];
    [rb2 replaceBytesInRange:NSMakeRange(0, 6) withBytes:(const uint8_t *)[rb2 bytes] + 4 length:4];
    CHECK([rb2 length] == 8 && memcmp([rb2 bytes], "45676789", 8) == 0, "replaceBytes shrink self-alias tail");
    [rb2 release];

    /* >256B heapCopy self-alias + exception safety */
    NSMutableData *rb3 = [[NSMutableData alloc] initWithLength:300];
    uint8_t *rb3b = [rb3 mutableBytes];
    for (NSUInteger i = 0; i < 300; i++) rb3b[i] = (uint8_t)(i & 0xff);
    [rb3 replaceBytesInRange:NSMakeRange(10, 0) withBytes:rb3b length:300];
    CHECK([rb3 length] == 600 && ((const uint8_t *)[rb3 bytes])[10] == 0 && ((const uint8_t *)[rb3 bytes])[309] == 43, "replaceBytes >256B heapCopy self-alias");
    g_fail_next_realloc = 2;
    BOOL rbThrew = NO;
    @try { [rb3 replaceBytesInRange:NSMakeRange(0, 0) withBytes:[rb3 bytes] length:300]; }
    @catch (NSException *e) { rbThrew = [[e name] isEqualToString:NSMallocException]; }
    g_fail_next_realloc = 0;
    CHECK(rbThrew, "replaceBytes heapCopy freed on setLength exception");
    [rb3 release];

    /* 2-arg replaceBytesInRange:withBytes: growing self-alias */
    NSMutableData *rb4 = [[NSMutableData alloc] initWithBytes:"ABCD" length:4];
    [rb4 replaceBytesInRange:NSMakeRange(4, 4) withBytes:[rb4 bytes]];
    CHECK([rb4 length] == 8 && memcmp([rb4 bytes], "ABCDABCD", 8) == 0, "2-arg replaceBytes growing self-alias");
    [rb4 release];

    /* Doubled realloc failure falls back to exact-size realloc */
    NSMutableData *fb = [[NSMutableData alloc] initWithCapacity:8];
    g_fail_next_realloc = 1;
    [fb appendBytes:"01234567890123456789" length:20];
    g_fail_next_realloc = 0;
    CHECK([fb length] == 20 && memcmp([fb bytes], "01234567890123456789", 20) == 0, "appendBytes fallback on doubled realloc OOM");
    [fb release];

    /* initWithBytes:NULL length:>0 zeroes memory */
    NSMutableData *nz = [[NSMutableData alloc] initWithBytes:NULL length:16];
    CHECK([nz length] == 16 && all_zero([nz bytes], 16), "initWithBytes:NULL zeroes memory");
    [nz release];

    /* 4. rangeOfData: bounds, backwards index 0, single-byte, full-range, anchored, overflow exception. */
    NSData *hay = [[NSData alloc] initWithBytes:"abcdefab" length:8];
    NSData *needle = [[NSData alloc] initWithBytes:"ab" length:2];
    NSData *miss = [[NSData alloc] initWithBytes:"zz" length:2];
    NSData *one = [[NSData alloc] initWithBytes:"f" length:1];
    CHECK([hay rangeOfData:miss options:0 range:NSMakeRange(0, 8)].location == NSNotFound, "forward miss");
    CHECK([hay rangeOfData:needle options:0 range:NSMakeRange(1, 5)].location == NSNotFound, "forward bounded by searchRange");
    CHECK([hay rangeOfData:one options:0 range:NSMakeRange(0, 8)].location == 5, "single-byte forward match");
    CHECK([hay rangeOfData:needle options:NSDataSearchAnchored range:NSMakeRange(0, 8)].location == 0, "forward anchored");
    CHECK([hay rangeOfData:needle options:NSDataSearchAnchored range:NSMakeRange(1, 7)].location == NSNotFound, "forward anchored miss");
    CHECK([hay rangeOfData:needle options:(NSDataSearchBackwards | NSDataSearchAnchored) range:NSMakeRange(0, 8)].location == 6, "backwards anchored");
    CHECK([hay rangeOfData:hay options:0 range:NSMakeRange(0, 8)].location == 0, "full-range match");
    NSRange back0 = [hay rangeOfData:needle options:NSDataSearchBackwards range:NSMakeRange(0, 5)];
    CHECK(back0.location == 0 && back0.length == 2, "backwards finds index 0");
    NSRange backLast = [hay rangeOfData:needle options:NSDataSearchBackwards range:NSMakeRange(0, 8)];
    CHECK(backLast.location == 6 && backLast.length == 2, "backwards finds last match");
    BOOL threw = NO;
    @try { [hay rangeOfData:needle options:0 range:NSMakeRange(2, (NSUInteger)-1)]; }
    @catch (NSException *e) { threw = [[e name] isEqualToString:NSRangeException]; }
    CHECK(threw, "overflow searchRange raises NSRangeException");
    threw = NO;
    @try { [hay rangeOfData:[NSData data] options:0 range:NSMakeRange(9, 1)]; }
    @catch (NSException *e) { threw = [[e name] isEqualToString:NSRangeException]; }
    CHECK(threw, "OOB searchRange raises even for empty needle");
    [one release];

    /* 5. isEqualToData:nil, getBytes: on empty, dataWithData:nil, description. */
    NSData *empty = [NSData data];
    CHECK(![empty isEqualToData:nil], "empty isEqualToData:nil is NO");
    CHECK(![hay isEqualToData:nil], "non-empty isEqualToData:nil is NO");
    CHECK([empty isEqualToData:[NSData data]], "empty equals empty");
    uint8_t dummy = 0;
    [empty getBytes:&dummy];
    [empty getBytes:&dummy length:10];
    CHECK(g_memcpy_null_calls == 0 && g_memcmp_null_calls == 0, "no NULL memcpy/memcmp UB");
    CHECK([[NSData dataWithData:nil] length] == 0, "dataWithData:nil returns empty");
    CHECK([[empty description] isEqualToString:@"<>"], "empty description");
    uint8_t d5[5] = { 0x01, 0x02, 0x0a, 0xff, 0x10 };
    NSData *dd = [[NSData alloc] initWithBytes:d5 length:5];
    CHECK([[dd description] isEqualToString:@"<01020aff 10>"], "5-byte description");
    [dd release];
    [hay release]; [needle release]; [miss release];

    /* 6. NSPurgeableData: initWithBytes length, MAP_PRIVATE, MAP_FAILED, zeroing, cross-page self-alias. */
    char *small = (char *)malloc(5);
    memcpy(small, "hello", 5);
    NSPurgeableData *pd = [[NSPurgeableData alloc] initWithBytes:small length:5];
    CHECK([pd length] == 5 && memcmp([pd bytes], "hello", 5) == 0, "purgeable initWithBytes");
    [pd setLength:16];
    CHECK(all_zero((const uint8_t *)[pd bytes] + 5, 11), "purgeable in-page grow zeroed");
    [pd setLength:32768];
    CHECK(memcmp([pd bytes], "hello", 5) == 0 && all_zero((const uint8_t *)[pd bytes] + 5, 32763), "purgeable cross-page");
    [pd setLength:4];
    [pd setLength:16];
    CHECK(all_zero((const uint8_t *)[pd bytes] + 4, 12), "purgeable shrink-then-grow zeroed");
    NSPurgeableData *pdGrow = [[NSPurgeableData alloc] initWithLength:32768];
    memcpy([pdGrow mutableBytes], "EDGE", 4);
    int mmaps_before = g_mmap_live;
    [pdGrow appendBytes:[pdGrow bytes] length:32768];
    CHECK([pdGrow length] == 65536 && memcmp((const uint8_t *)[pdGrow bytes] + 32768, "EDGE", 4) == 0 && g_mmap_live == mmaps_before, "purgeable appendBytes self-alias across remap");
    [pdGrow release];
    g_fail_mmap = 1;
    BOOL mapThrew = NO;
    @try { [pd setLength:65536]; }
    @catch (NSException *e) { mapThrew = [[e name] isEqualToString:NSMallocException]; }
    g_fail_mmap = 0;
    CHECK(mapThrew, "purgeable setLength MAP_FAILED raises NSMallocException");
    [pd release];
    free(small);

    /* NSPurgeableData initWithCapacity:0 + beginContentAccess at length 0 */
    NSPurgeableData *pd0 = [[NSPurgeableData alloc] initWithCapacity:0];
    [pd0 endContentAccess];
    CHECK([pd0 beginContentAccess] == YES, "purgeable length-0 beginContentAccess safe");
    [pd0 release];

    /* 7. Base64 (only when compiled with -fblocks). */
#if __BLOCKS__
    mock_drain();
    int obj_before = g_obj_live;
    NSUInteger lens[] = { 0, 1, 2, 3, 45, 47, 48, 49, 57, 58, 96 };
    NSDataBase64EncodingOptions opts[] = {
        0,
        NSDataBase64Encoding64CharacterLineLength,
        NSDataBase64Encoding76CharacterLineLength,
        NSDataBase64Encoding64CharacterLineLength | NSDataBase64EncodingEndLineWithLineFeed,
        NSDataBase64Encoding64CharacterLineLength | NSDataBase64EncodingEndLineWithCarriageReturn
    };
    for (size_t li = 0; li < sizeof(lens) / sizeof(lens[0]); li++) {
        uint8_t buf[96];
        for (NSUInteger i = 0; i < lens[li]; i++) buf[i] = (uint8_t)(i * 13 + 7);
        NSData *src = [[NSData alloc] initWithBytes:buf length:lens[li]];
        for (size_t oi = 0; oi < sizeof(opts) / sizeof(opts[0]); oi++) {
            NSString *enc = [src base64EncodedStringWithOptions:opts[oi]];
            CHECK(enc != nil, "base64 encode ok");
            CHECK([enc length] == 0 || (![enc hasSuffix:@"\n"] && ![enc hasSuffix:@"\r"]), "no trailing newline");
            NSDataBase64DecodingOptions decOpts = (opts[oi] == 0) ? 0 : NSDataBase64DecodingIgnoreUnknownCharacters;
            NSData *dec = [[NSData alloc] initWithBase64EncodedString:enc options:decOpts];
            CHECK(dec != nil && [dec isEqualToData:src], "base64 round-trip ok");
            [dec release];
        }
        [src release];
    }
    CHECK([[NSData alloc] initWithBase64EncodedData:nil options:0] == nil, "initWithBase64EncodedData:nil");
    CHECK([[NSData alloc] initWithBase64EncodedString:nil options:0] == nil, "initWithBase64EncodedString:nil");
    CHECK([[NSData alloc] initWithBase64EncodedString:@"A" options:0] == nil, "truncated base64 rejected");
    CHECK([[NSData alloc] initWithBase64EncodedString:@"!" options:0] == nil, "invalid base64 char rejected");
    NSData *eq = [[NSData alloc] initWithBase64EncodedString:@"====" options:0];
    CHECK(eq != nil && [eq length] == 0, "==== decodes to empty");
    [eq release];
    /* Exact base64 strings and line-break placement */
    NSData *hello = [[NSData alloc] initWithBytes:"Hello" length:5];
    CHECK([[hello base64EncodedStringWithOptions:0] isEqualToString:@"SGVsbG8="], "exact Hello base64");
    [hello release];
    uint8_t b49[49]; memset(b49, 0x41, sizeof(b49));
    NSData *d49 = [[NSData alloc] initWithBytes:b49 length:49];
    NSString *crlf = [d49 base64EncodedStringWithOptions:NSDataBase64Encoding64CharacterLineLength];
    const char *crlfS = [crlf UTF8String];
    CHECK([crlf length] == 70 && crlfS[64] == '\r' && crlfS[65] == '\n', "64-char default CRLF at 64");
    NSString *crOnly = [d49 base64EncodedStringWithOptions:NSDataBase64Encoding64CharacterLineLength | NSDataBase64EncodingEndLineWithCarriageReturn];
    const char *crS = [crOnly UTF8String];
    CHECK([crOnly length] == 69 && crS[64] == '\r' && crS[65] != '\n', "64-char CR-only at 64");
    NSString *lfOnly = [d49 base64EncodedStringWithOptions:NSDataBase64Encoding64CharacterLineLength | NSDataBase64EncodingEndLineWithLineFeed];
    const char *lfS = [lfOnly UTF8String];
    CHECK([lfOnly length] == 69 && lfS[64] == '\n', "64-char LF-only at 64");
    [d49 release];

    /* NSConcreteData -dealloc with _bytes == NULL and non-nil deallocator skips callback and balances retain/release */
    int br = g_block_retains, brel = g_block_releases;
    __block int deallocCalled = 0;
    NSData *nullnc = [[NSData alloc] initWithBytes:NULL length:4 copy:NO deallocator:^(void *b, NSUInteger l) { (void)b; (void)l; deallocCalled++; }];
    [nullnc release];
    CHECK(deallocCalled == 0 && g_block_retains == br + 1 && g_block_releases == brel + 1, "NSConcreteData dealloc skips callback and releases block when _bytes == NULL");
    mock_drain();
    CHECK(g_obj_live == obj_before, "base64 has 0 object leaks");
#else
    mock_drain();
#endif

    /* 8. 32-bit length cap in NSConcreteMutableData setLength: / appendBytes: */
    NSMutableData *cap = [[NSMutableData alloc] initWithCapacity:8];
    BOOL capThrew = NO;
    @try { [cap setLength:0x80000000UL]; }
    @catch (NSException *e) { capThrew = [[e name] isEqualToString:NSMallocException]; }
    CHECK(capThrew, "setLength >= 2GB raises NSMallocException");
    capThrew = NO;
    @try { [cap appendBytes:"x" length:0x80000000UL]; }
    @catch (NSException *e) { capThrew = [[e name] isEqualToString:NSMallocException]; }
    CHECK(capThrew, "appendBytes >= 2GB raises NSMallocException");
    [cap release];

    CHECK(g_live_allocs == 0 && g_mmap_live == 0 && g_madvise_bad_calls == 0, "live_allocs=0 mmap_live=0 madvise_bad=0");
    printf("PASS=%d FAIL=%d live_allocs=%d mmap_live=%d reallocs=%d\n",
           g_pass, g_fail, g_live_allocs, g_mmap_live, g_realloc_calls);
    return g_fail != 0;
}
