/* SPDX-License-Identifier: GPL-3.0-or-later */
/* Decimal, chunk boundary, scaling, and skip-set invalidation tests for NSScanner host harness. */
static void test_chunk_boundaries_and_decimal(void)
{
    /* 127, 128, 129 leading spaces before a number */
    for (int n = 126; n <= 130; n++)
    {
        unichar *buf = (unichar *)malloc(((size_t)n + 3) * sizeof(unichar));
        for (int i = 0; i < n; i++) buf[i] = ' ';
        buf[n] = '4'; buf[n + 1] = '2'; buf[n + 2] = 'z';
        MockHeapString *ms = [MockHeapString stringWithUnichars:buf length:(NSUInteger)n + 3];
        free(buf);
        NSScanner *s = [NSScanner scannerWithString:ms];
        int iv = 0;
        reset_counters();
        check([s scanInt:&iv] && iv == 42 && [s scanLocation] == (NSUInteger)n + 2 && g_mallocs == 0,
              "scanInt across chunk boundary");
        [s setScanLocation:0];
        NSDecimal d;
        check([s scanDecimal:&d] && decimal_to_double(&d) == 42.0 && [s scanLocation] == (NSUInteger)n + 2 && g_mallocs == 0,
              "scanDecimal across chunk boundary");
        [ms release];
    }

    /* Decimal with >128 leading zeros so Pass 2 rewinds across chunk boundary */
    unichar big[136];
    for (int i = 0; i < 130; i++) big[i] = '0';
    big[130] = '1'; big[131] = '2'; big[132] = '.'; big[133] = '5'; big[134] = 'e'; big[135] = '1';
    MockHeapString *bs = [MockHeapString stringWithUnichars:big length:136];
    NSScanner *s = [NSScanner scannerWithString:bs];
    NSDecimal d;
    reset_counters();
    check([s scanDecimal:&d] && fabs(decimal_to_double(&d) - 125.0) < 1e-9 && [s scanLocation] == 136 && g_mallocs == 0,
          "scanDecimal Pass 2 rewind across chunk boundary");
    [bs release];

    /* Regression: 1. + 128 zeros, 1 + 128 zeros, 1 + 129 zeros + 5, 1 + 39 zeros */
    unichar one_dot_128[130];
    one_dot_128[0] = '1'; one_dot_128[1] = '.';
    for (int i = 2; i < 130; i++) one_dot_128[i] = '0';
    MockHeapString *od128 = [MockHeapString stringWithUnichars:one_dot_128 length:130];
    s = [NSScanner scannerWithString:od128];
    check([s scanDecimal:&d] && fabs(decimal_to_double(&d) - 1.0) < 1e-9 && [s scanLocation] == 130,
          "scanDecimal 1. + 128 zeros equals 1.0");
    [od128 release];

    unichar one_128[129];
    one_128[0] = '1';
    for (int i = 1; i < 129; i++) one_128[i] = '0';
    MockHeapString *o128 = [MockHeapString stringWithUnichars:one_128 length:129];
    s = [NSScanner scannerWithString:o128];
    check([s scanDecimal:&d] && d._exponent == 127 && !d._isNegative && [s scanLocation] == 129,
          "scanDecimal 1 + 128 zeros clamps exponent to 127");
    [o128 release];

    unichar one_129_5[131];
    one_129_5[0] = '1';
    for (int i = 1; i < 130; i++) one_129_5[i] = '0';
    one_129_5[130] = '5';
    MockHeapString *o1295 = [MockHeapString stringWithUnichars:one_129_5 length:131];
    s = [NSScanner scannerWithString:o1295];
    check([s scanDecimal:&d] && d._exponent == 127 && [s scanLocation] == 131,
          "scanDecimal 1 + 129 zeros + 5 clamps exponent to 127");
    [o1295 release];

    unichar one_39[40];
    one_39[0] = '1';
    for (int i = 1; i < 40; i++) one_39[i] = '0';
    MockHeapString *o39 = [MockHeapString stringWithUnichars:one_39 length:40];
    s = [NSScanner scannerWithString:o39];
    check([s scanDecimal:&d] && d._exponent == 39 && [s scanLocation] == 40,
          "scanDecimal 1 + 39 zeros preserves exponent 39");
    [o39 release];

    /* Exponent edge cases and rollback */
    s = [NSScanner scannerWithString:@"1.5end"];
    reset_counters();
    check([s scanDecimal:&d] && fabs(decimal_to_double(&d) - 1.5) < 1e-9 && [s scanLocation] == 3 && g_mallocs == 0,
          "scanDecimal 1.5end stops before e");
    check([s scanString:@"end" intoString:NULL], "scanDecimal leaves end intact");

    s = [NSScanner scannerWithString:@"1e+"];
    check([s scanDecimal:&d] && fabs(decimal_to_double(&d) - 1.0) < 1e-9 && [s scanLocation] == 1,
          "scanDecimal 1e+ stops before e");
    s = [NSScanner scannerWithString:@"1e"];
    check([s scanDecimal:&d] && fabs(decimal_to_double(&d) - 1.0) < 1e-9 && [s scanLocation] == 1,
          "scanDecimal 1e stops before e");
    s = [NSScanner scannerWithString:@"1e+x"];
    check([s scanDecimal:&d] && fabs(decimal_to_double(&d) - 1.0) < 1e-9 && [s scanLocation] == 1,
          "scanDecimal 1e+x stops before e");
    s = [NSScanner scannerWithString:@"1e+0"];
    check([s scanDecimal:&d] && fabs(decimal_to_double(&d) - 1.0) < 1e-9 && [s scanLocation] == 4,
          "scanDecimal 1e+0");
    s = [NSScanner scannerWithString:@"1e-0"];
    check([s scanDecimal:&d] && fabs(decimal_to_double(&d) - 1.0) < 1e-9 && [s scanLocation] == 4,
          "scanDecimal 1e-0");
    s = [NSScanner scannerWithString:@"1e1+2"];
    check([s scanDecimal:&d] && fabs(decimal_to_double(&d) - 10.0) < 1e-9 && [s scanLocation] == 3,
          "scanDecimal 1e1+2 stops before +");
    s = [NSScanner scannerWithString:@"1.2e3.4"];
    check([s scanDecimal:&d] && fabs(decimal_to_double(&d) - 1200.0) < 1e-9 && [s scanLocation] == 5,
          "scanDecimal 1.2e3.4 stops before .4");
    s = [NSScanner scannerWithString:@"1e+308"];
    check([s scanDecimal:&d] && d._exponent == 127 && [s scanLocation] == 6,
          "scanDecimal 1e+308 clamps to 127");
    s = [NSScanner scannerWithString:@".5"];
    check([s scanDecimal:&d] && fabs(decimal_to_double(&d) - 0.5) < 1e-9 && [s scanLocation] == 2,
          "scanDecimal .5");
    s = [NSScanner scannerWithString:@"1.2.3"];
    check([s scanDecimal:&d] && fabs(decimal_to_double(&d) - 1.2) < 1e-9 && [s scanLocation] == 3,
          "scanDecimal 1.2.3 stops before second dot");
    s = [NSScanner scannerWithString:@"+."];
    check(![s scanDecimal:&d] && [s scanLocation] == 0, "scanDecimal +. fails");
    s = [NSScanner scannerWithString:@"-."];
    check(![s scanDecimal:&d] && [s scanLocation] == 0, "scanDecimal -. fails");
    s = [NSScanner scannerWithString:@"-"];
    check(![s scanDecimal:&d] && [s scanLocation] == 0, "scanDecimal - fails");
    s = [NSScanner scannerWithString:@"2.5"];
    check([s scanDecimal:NULL] && [s scanLocation] == 3, "scanDecimal NULL");

    NSLocale *commaLoc = [NSLocale localeWithDecimalSeparator:@","];
    s = [NSScanner scannerWithString:@"4,75"];
    [s setLocale:commaLoc];
    check([s scanDecimal:&d] && fabs(decimal_to_double(&d) - 4.75) < 1e-9 && [s scanLocation] == 4,
          "scanDecimal comma separator");
    [commaLoc release];

    s = [NSScanner scannerWithString:@"1e999999999999999999999999"];
    check([s scanDecimal:&d] && d._exponent == 127 && [s scanLocation] == 26,
          "scanDecimal huge exponent clamps to 127 without overflow");

    s = [NSScanner scannerWithString:@"1e-999999999999999999999999"];
    check([s scanDecimal:&d] && d._exponent == -128 && [s scanLocation] == 27,
          "scanDecimal huge neg exponent clamps to -128 without overflow");

    s = [NSScanner scannerWithString:@"+"];
    check(![s scanDecimal:&d] && [s scanLocation] == 0, "scanDecimal bare + fails");
    s = [NSScanner scannerWithString:@"-0.0"];
    check([s scanDecimal:&d] && !d._isNegative && decimal_to_double(&d) == 0.0, "scanDecimal -0.0 unsigned");

    /* Empty decimal separator locale */
    NSLocale *emptySep = [NSLocale localeWithDecimalSeparator:@""];
    s = [NSScanner scannerWithString:@"3.25"];
    [s setLocale:emptySep];
    check([s scanDecimal:&d] && fabs(decimal_to_double(&d) - 3.25) < 1e-9,
          "scanDecimal empty separator falls back to '.'");
    [emptySep release];

    /* Long skip run (> 128 spaces) */
    MockHeapString *spaces = make_char_str(' ', 200);
    s = [NSScanner scannerWithString:spaces];
    check(![s scanInt:NULL] && [s isAtEnd], "200 spaces scanInt NO and isAtEnd YES");
    [spaces release];
}

static void test_scaling_and_cleanup(void)
{
    /* 512 tokens * 8 chars = 4096 chars */
    MockHeapString *many = make_repeated_tokens(512, "1234567 ");
    NSScanner *s = [NSScanner scannerWithString:many];
    reset_counters();
    int count = 0;
    int v = 0;
    while ([s scanInt:&v])
    {
        if (v != 1234567) { check(0, "token value mismatch"); break; }
        count++;
    }
    long long chars_copied = g_get_chars_total;
    check(count == 512, "scanned all 512 tokens");
    check(g_mallocs == 0, "512-token scan zero mallocs");
    check(chars_copied <= 512 * 128, "512-token scan bounded chunk copies (not O(N^2))");
    [many release];

    /* setCharactersToBeSkipped: same pointer short-circuits isEqual: */
    s = [NSScanner scannerWithString:@"abc"];
    NSCharacterSet *cur = [s charactersToBeSkipped];
    reset_counters();
    [s setCharactersToBeSkipped:cur];
    check(g_is_equal_calls == 0, "setCharactersToBeSkipped same ptr skips isEqual:");

    /* Distinct set updates skipSet and invalidates populated invertedSkipSet; nil -> nil works */
    (void)[s isAtEnd];
    NSCharacterSet *aSet = [NSCharacterSet characterSetWithCharactersInString:@"a"];
    [s setCharactersToBeSkipped:aSet];
    NSString *out = nil;
    check([s scanCharactersFromSet:[NSCharacterSet letterCharacterSet] intoString:&out] && [out isEqual:@"bc"],
          "setCharactersToBeSkipped invalidates invertedSkipSet");
    [out release];
    [s setCharactersToBeSkipped:nil];
    [s setCharactersToBeSkipped:nil];
    check([s charactersToBeSkipped] == nil, "setCharactersToBeSkipped nil->nil");
    [aSet release];

    /* _skipLeading callers */
    s = [NSScanner scannerWithString:@"  hello:world"];
    check([s scanUpToCharactersFromSet:[NSCharacterSet characterSetWithCharactersInString:@":"] intoString:&out] &&
          [out isEqual:@"hello"], "scanUpToCharactersFromSet");
    [out release];
    check([s scanUpToString:@"world" intoString:&out] && [out isEqual:@":"], "scanUpToString");
    [out release];
    check([s scanCharactersFromSet:[NSCharacterSet letterCharacterSet] intoString:&out] && [out isEqual:@"world"],
          "scanCharactersFromSet");
    [out release];
    check([s isAtEnd], "isAtEnd after scan");
    s = [NSScanner scannerWithString:nil];
    check([s isAtEnd], "isAtEnd on nil string");

    /* Subclass does not trigger invertedSet on numeric scan */
    SubScanner *sub = [[SubScanner alloc] initWithString:@"  42 0x10 3.5"];
    reset_counters();
    int iv = 0;
    unsigned uv = 0;
    double dv = 0.0;
    check([sub scanInt:&iv] && iv == 42, "subclass scanInt");
    check([sub scanHexInt:&uv] && uv == 0x10u, "subclass scanHexInt");
    check([sub scanDouble:&dv] && fabs(dv - 3.5) < 1e-9, "subclass scanDouble");
    check(g_inverted_set_calls == 0 && g_mallocs == 0, "subclass numeric scans avoid invertedSet and malloc");
    [sub release];
}
