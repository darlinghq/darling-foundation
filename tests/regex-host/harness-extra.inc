    /* Real progress callbacks fire on non-matching scan and stop early. */
    NSMutableString *longTxt = [NSMutableString string];
    for (int i = 0; i < 600; i++) [longTxt appendString:(NSString *)@"a"];
    NSRegularExpression *progRe = [NSRegularExpression regularExpressionWithPattern:(NSString *)@"z" options:0 error:NULL];
    __block NSUInteger progCalls = 0, matchHits = 0;
    [progRe enumerateMatchesInString:longTxt options:NSMatchingReportProgress range:NSMakeRange(0, [longTxt length])
                          usingBlock:^(NSTextCheckingResult *r, NSMatchingFlags fl, BOOL *stop) {
        if (r) matchHits++;
        else if (fl == NSMatchingProgress) { progCalls++; *stop = YES; }
    }];
    CHECK(matchHits == 0 && progCalls == 1);

    /* Exception thrown inside progress callback unwinds safely through ICU. */
    BOOL progThrew = NO;
    @try {
        [progRe enumerateMatchesInString:longTxt options:NSMatchingReportProgress range:NSMakeRange(0, [longTxt length])
                              usingBlock:^(NSTextCheckingResult *r, NSMatchingFlags fl, BOOL *stop) {
            (void)r; (void)stop;
            if (fl == NSMatchingProgress) [NSException raise:NSInvalidArgumentException format:@"stop"];
        }];
    } @catch (NSException *e) {
        progThrew = [[e name] isEqualToString:NSInvalidArgumentException];
    }
    CHECK(progThrew);
    [progRe release];

    /* Matched empty capture group, negative/extreme offsets, $00/$01, long template/pattern/escape (>256/>512). */
    NSRegularExpression *emptyCap = [NSRegularExpression regularExpressionWithPattern:(NSString *)@"(a)()" options:0 error:NULL];
    NSTextCheckingResult *mEmpty = [emptyCap firstMatchInString:(NSString *)@"ZZayy" options:0 range:NSMakeRange(0, 5)];
    CHECK(mEmpty != nil && [[emptyCap replacementStringForResult:mEmpty inString:(NSString *)@"ZZayy" offset:0 template:(NSString *)@"<$1|$2|$00|$01>"]
                            isEqualToString:(NSString *)@"<a||a|a>"]);
    CHECK([[emptyCap replacementStringForResult:mEmpty inString:(NSString *)@"ayy" offset:-2 template:(NSString *)@"$0-$1"]
           isEqualToString:(NSString *)@"a-a"]);
    CHECK(throws_exc(NSRangeException, ^{
        (void)[emptyCap replacementStringForResult:mEmpty inString:(NSString *)@"ayy" offset:INTPTR_MIN template:(NSString *)@"$0"];
    }));
    CHECK(throws_exc(NSRangeException, ^{
        (void)[emptyCap replacementStringForResult:mEmpty inString:(NSString *)@"ayy" offset:INTPTR_MAX template:(NSString *)@"$0"];
    }));
    CHECK([[emptyCap replacementStringForResult:mEmpty inString:(NSString *)@"ZZayy" offset:0 template:(NSString *)@"$999999999999999999999"]
           isEqualToString:(NSString *)@"99999999999999999999"]);
    [emptyCap release];

    /* Heap fallback paths (>256 pattern/escape/template, >512 text) clean up cleanly. */
    NSMutableString *longMeta = [NSMutableString string];
    for (int i = 0; i < 300; i++) [longMeta appendString:(NSString *)@"?"];
    g_hide_fast_chars = 1;
    NSString *longEsc = [NSRegularExpression escapedPatternForString:longMeta];
    CHECK([longEsc length] == 600);
    NSRegularExpression *longRe = [NSRegularExpression regularExpressionWithPattern:longMeta
        options:NSRegularExpressionIgnoreMetacharacters error:NULL];
    CHECK(longRe != nil);
    NSString *longRep = [startRe stringByReplacingMatchesInString:longTxt options:0 range:NSMakeRange(0, 1) withTemplate:longMeta];
    CHECK([longRep length] == 900);
    g_hide_fast_chars = 0;
    [longRe release]; [longEsc release]; [longRep release]; [longMeta release]; [longTxt release];

    /* Empty string zero-length replacement, subrange zero-length replacement, replace nil template. */
    CHECK([[startRe stringByReplacingMatchesInString:(NSString *)@"" options:0 range:NSMakeRange(0, 0) withTemplate:(NSString *)@"X"]
           isEqualToString:(NSString *)@"X"]);
    CHECK([[laRe stringByReplacingMatchesInString:(NSString *)@"abcb" options:0 range:NSMakeRange(2, 2) withTemplate:(NSString *)@"_"]
           isEqualToString:(NSString *)@"abc_b"]);
    NSMutableString *mutNil = [NSMutableString stringWithString:(NSString *)@"abc"];
    CHECK(throws_exc(NSInvalidArgumentException, ^{
        (void)[startRe replaceMatchesInString:mutNil options:0 range:NSMakeRange(0, 3) withTemplate:nil];
    }));
    [mutNil release];
