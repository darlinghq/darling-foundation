/* SPDX-License-Identifier: GPL-3.0-or-later */
/* Writer, stream, surrogate-boundary, and depth-limit tests for NSJSONSerialization host harness. */

static void test_writer_and_streams(void) {
    NSError *err = nil;

    /* Control characters & escapes round-trip without stringWithFormat: */
    unichar all[34];
    for (unichar c = 0; c < 0x20; c++) all[c] = c;
    all[32] = '"'; all[33] = '\\';
    NSString *ctrlStr = [NSString stringWithCharacters:all length:34];
    NSArray *wrap = [NSArray arrayWithObjects:(const id[]){ ctrlStr } count:1];
    reset_counters();
    NSData *ctrlData = [NSJSONSerialization dataWithJSONObject:wrap options:0 error:&err];
    check(ctrlData != nil && g_format_calls == 0, "control char write zero stringWithFormat:");
    id back = [NSJSONSerialization JSONObjectWithData:ctrlData options:0 error:&err];
    check(back != nil && [(NSArray *)back count] == 1 && [[(NSArray *)back objectAtIndex:0] isEqual:ctrlStr],
          "control char round-trip exact");
    [back release];
    [ctrlData release];

    /* Fragments write & non-string dict key rejected */
    NSData *fd = [NSJSONSerialization dataWithJSONObject:@"a\"b" options:NSJSONWritingFragmentsAllowed error:&err];
    check(data_equals(fd, "\"a\\\"b\""), "fragment string write");
    [fd release];
    long exBefore = g_exception_raises;
    NSDictionary *badDict = [NSDictionary dictionaryWithObjects:(const id[]){ @"v" }
                                                        forKeys:(const id[]){ [NSNumber numberWithBool:YES] }
                                                          count:1];
    check(![NSJSONSerialization isValidJSONObject:badDict], "non-string dict key invalid for JSON");
    @try {
        (void)[NSJSONSerialization dataWithJSONObject:badDict options:0 error:&err];
    } @catch (id ex) { (void)ex; }
    check(g_exception_raises == exBefore + 1, "non-string dict key raises");

    /* Partial stream writes stay bounded by remaining length and handle write error */
    NSMutableString *big = [NSMutableString stringWithCapacity:5000];
    unichar chunk[100];
    for (int i = 0; i < 100; i++) chunk[i] = 'a';
    for (int i = 0; i < 50; i++) [big appendCharacters:chunk length:100];
    NSArray *bigArr = [NSArray arrayWithObjects:(const id[]){ big } count:1];
    NSOutputStream *os = [[NSOutputStream alloc] initToMemory];
    [os open];
    g_partial_write_cap = 37;
    g_stream_write_fail = 0;
    reset_counters();
    NSInteger nw = [NSJSONSerialization writeJSONObject:bigArr toStream:os options:0 error:&err];
    check(nw == 5004 && [os->_out length] == 5004 && g_out_stream_writes > 1 && g_max_stream_write_len <= 4096,
          "partial stream write completes all 5004 bytes bounded by 4096");
    g_partial_write_cap = 0;
    [os release];

    os = [[NSOutputStream alloc] initToMemory];
    [os open];
    g_stream_write_fail = 1;
    err = nil;
    nw = [NSJSONSerialization writeJSONObject:bigArr toStream:os options:0 error:&err];
    check(nw == 0 && err != nil, "stream write failure returns 0 and error");
    g_stream_write_fail = 0;
    [os release];

    /* Stream read handles -1 error cleanly without underflow */
    NSInputStream *is = [[NSInputStream alloc] initWithData:utf8_data("[1,2,3]")];
    [is open];
    g_in_stream_fail = 1;
    err = nil;
    id sr = [NSJSONSerialization JSONObjectWithStream:is options:0 error:&err];
    check(sr == nil && err != nil, "stream read -1 returns nil and error");
    g_in_stream_fail = 0;
    [is release];

    is = [[NSInputStream alloc] initWithData:utf8_data("[10,20,30]")];
    [is open];
    sr = [NSJSONSerialization JSONObjectWithStream:is options:0 error:&err];
    check(sr != nil && [(NSArray *)sr count] == 3, "stream read valid JSON");
    [sr release];
    [is release];
}

static void test_depth_and_surrogates(void) {
    NSError *err = nil;

    /* Surrogate pair split across WRITER_CHUNK_CHARS (256) boundary: indices 255 and 256 */
    unichar sp[260];
    for (int i = 0; i < 255; i++) sp[i] = 'x';
    sp[255] = 0xD83D; sp[256] = 0xDE00;
    sp[257] = 'y'; sp[258] = 0xD83D; sp[259] = 'z';
    NSString *spStr = [NSString stringWithCharacters:sp length:260];
    NSData *spd = [NSJSONSerialization dataWithJSONObject:spStr options:NSJSONWritingFragmentsAllowed error:&err];
    check(spd != nil, "split surrogate pair serializes");
    /* Expect 255 'x' + F0 9F 98 80 (U+1F600) + 'y' + EF BF BD (U+FFFD) + 'z' + quotes = 266 bytes */
    const uint8_t *b = (const uint8_t *)[spd bytes];
    check([spd length] == 266 && b[256] == 0xF0 && b[257] == 0x9F && b[258] == 0x98 && b[259] == 0x80 &&
          b[261] == 0xEF && b[262] == 0xBF && b[263] == 0xBD,
          "split surrogate pair emits exact UTF-8 and unpaired emits U+FFFD");
    [spd release];

    /* Deep nesting (> 512) rejected cleanly on both read and write */
    char deep[1100];
    for (int i = 0; i < 520; i++) deep[i] = '[';
    for (int i = 0; i < 520; i++) deep[520 + i] = ']';
    deep[1040] = '\0';
    err = nil;
    id deepObj = [NSJSONSerialization JSONObjectWithData:utf8_data(deep) options:0 error:&err];
    check(deepObj == nil && err != nil, "reader rejects nesting depth > 512");

    id cur = [NSArray arrayWithObjects:(const id[]){ @"leaf" } count:1];
    for (int i = 0; i < 520; i++) {
        cur = [NSArray arrayWithObjects:(const id[]){ cur } count:1];
    }
    check(![NSJSONSerialization isValidJSONObject:cur], "validForJSON rejects nesting depth > 512");

    /* Depth-50 nested array serialization is O(N) (not O(N^2)) */
    id nested = [NSArray arrayWithObjects:(const id[]){ @"leaf" } count:1];
    for (int i = 0; i < 49; i++) {
        nested = [NSArray arrayWithObjects:(const id[]){ nested } count:1];
    }
    reset_counters();
    NSData *nd = [NSJSONSerialization dataWithJSONObject:nested options:0 error:&err];
    check(nd != nil && g_is_array_calls <= 120, "depth-50 serialization O(N) isNSArray__ calls");
    [nd release];

    /* NSJSONWritingPrettyPrinted emits newlines/tabs and round-trips */
    NSNumber *nOne = [[NSNumber alloc] initWithLongLong:1];
    NSNumber *nTwo = [[NSNumber alloc] initWithLongLong:2];
    NSArray *inner = [NSArray arrayWithObjects:(const id[]){ nOne, nTwo } count:2];
    [nOne release];
    [nTwo release];
    NSDictionary *pd = [NSDictionary dictionaryWithObjects:(const id[]){ inner } forKeys:(const id[]){ @"k" } count:1];
    NSData *pp = [NSJSONSerialization dataWithJSONObject:pd options:NSJSONWritingPrettyPrinted error:&err];
    BOOL hasNL = NO, hasTab = NO;
    if (pp != nil) {
        const uint8_t *pb = (const uint8_t *)[pp bytes];
        for (NSUInteger i = 0; i < [pp length]; i++) {
            if (pb[i] == '\n') hasNL = YES;
            if (pb[i] == '\t') hasTab = YES;
        }
    }
    id ppBack = pp ? [NSJSONSerialization JSONObjectWithData:pp options:0 error:&err] : nil;
    check(pp != nil && hasNL && hasTab && ppBack != nil && [(NSDictionary *)ppBack count] == 1,
          "pretty-printed nested JSON emits newlines/tabs and round-trips");
    [ppBack release];
    [pp release];

    /* UTF-16LE BOM input parses to 2-element array */
    uint8_t utf16le[] = { 0xFF, 0xFE, '[', 0, '1', 0, ',', 0, '2', 0, ']', 0 };
    NSData *u16Data = [NSData dataWithBytes:utf16le length:sizeof(utf16le)];
    id u16Arr = [NSJSONSerialization JSONObjectWithData:u16Data options:0 error:&err];
    check(u16Arr != nil && [(NSArray *)u16Arr count] == 2, "UTF-16LE BOM parses to 2-element array");
    [u16Arr release];
}
