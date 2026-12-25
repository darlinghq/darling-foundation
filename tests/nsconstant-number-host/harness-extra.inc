    /* Expanded boundary, encoding, 128-bit, hash, and lossiness coverage. */
    NSConstantDoubleNumber *cDPow63 = mk_cd(0x1.0p+63);
    NSConstantDoubleNumber *cDPow64 = mk_cd(0x1.0p+64);
    NSConstantDoubleNumber *cDPrev64 = mk_cd(nextafter(0x1.0p+64, 0.0));
    NSConstantDoubleNumber *cDNegPow63 = mk_cd(-0x1.0p+63);
    NSConstantDoubleNumber *cDNegPow63m = mk_cd(-0x1.0p+63 - 2048.0);
    NSConstantDoubleNumber *cDPow53p1 = mk_cd((double)((1ULL << 53) + 1));
    NSConstantDoubleNumber *cDPosInf = mk_cd(INFINITY);
    NSConstantDoubleNumber *cDNegInf = mk_cd(-INFINITY);
    NSConstantDoubleNumber *cDNegNaN = mk_cd(-NAN);
    NSConstantDoubleNumber *cD1e30 = mk_cd(1e30);
    NSConstantDoubleNumber *cDNeg1e30 = mk_cd(-1e30);
    NSConstantDoubleNumber *cD1e200 = mk_cd(1e200);
    NSConstantIntegerNumber *cS64Max = mk_ci("q", INT64_MAX);
    NSConstantIntegerNumber *cU63 = mk_ci("Q", (long long)(1ULL << 63));
    NSConstantIntegerNumber *cU53p1 = mk_ci("Q", (long long)((1ULL << 53) + 1));
    NSConstantIntegerNumber *cEncC = mk_ci("c", -5);
    NSConstantIntegerNumber *cEncUC = mk_ci("C", 250);
    NSConstantIntegerNumber *cEncS = mk_ci("s", -1000);
    NSConstantIntegerNumber *cEncUS = mk_ci("S", 60000);
    NSConstantIntegerNumber *cEncUI = mk_ci("I", UINT32_MAX);
    NSConstantIntegerNumber *cEncL = mk_ci("l", -123456);
    NSConstantIntegerNumber *cEncUL = mk_ci("L", 123456);

    /* Double/int exact boundaries & NaN/Inf ordering */
    CHECK([cDPow63 compare:cS64Max] == NSOrderedDescending);
    CHECK([cDPow63 compare:cU63] == NSOrderedSame);
    CHECK([cDPow64 compare:cUMax] == NSOrderedDescending);
    CHECK([cDPrev64 compare:cUMax] == NSOrderedAscending);
    CHECK([cDNegPow63 compare:cLongMin] == NSOrderedSame);
    CHECK([cDNegPow63m compare:cLongMin] == NSOrderedAscending);
    CHECK([cDPow53p1 compare:cU53p1] == NSOrderedAscending);
    CHECK([cDPosInf compare:cUMax] == NSOrderedDescending);
    CHECK([cDNegInf compare:cLongMin] == NSOrderedAscending);
    CHECK([cDNaN compare:cDNegZero] == NSOrderedDescending);
    CHECK([cDNaN compare:cDPosZero] == NSOrderedAscending);
    CHECK([cDNaN compare:cDNegInf] == NSOrderedDescending);
    CHECK([cDNaN compare:cDPosInf] == NSOrderedAscending);
    CHECK([cDNaN compare:cUMax] == NSOrderedAscending);
    CHECK([cDNegNaN compare:cDNaN] == NSOrderedSame);
    CHECK([cD1e200 compare:cfHighOnly] == NSOrderedDescending);
    CHECK([cDNeg1e30 compare:cfNegHighOnly] == NSOrderedAscending);

    /* All integer encodings */
    CHECK([cEncC compare:cZero] == NSOrderedAscending);
    CHECK([cEncUC compare:cEncC] == NSOrderedDescending);
    CHECK([cEncS compare:cZero] == NSOrderedAscending);
    CHECK([cEncUS compare:cEncS] == NSOrderedDescending);
    CHECK([cEncUI compare:cS64Max] == NSOrderedAscending);
    CHECK([cEncUI compare:cNeg1] == NSOrderedDescending);
    CHECK([cEncL compare:cEncUL] == NSOrderedAscending);

    /* NSNumber base class vs 128-bit __NSCFNumber and non-overriding CustomNum */
    CustomNum *nBase = [CustomNum signedVal:1 type:"q"];
    CustomNum *nBaseD = [CustomNum doubleVal:1.5];
    CustomNum *nBaseNeg = [CustomNum signedVal:-1 type:"q"];
    CHECK([nBase compare:cfHighOnly] == NSOrderedAscending);
    CHECK([nBase compare:cfNegHighOnly] == NSOrderedDescending);
    CHECK([nBaseD compare:cfHighOnly] == NSOrderedAscending);
    CHECK([nBaseD compare:cfNegHighOnly] == NSOrderedDescending);
    CHECK([cOne compare:nBase] == NSOrderedSame);
    CHECK([cOne compare:nBaseD] == NSOrderedAscending);
    CHECK([cZero compare:nBaseNeg] == NSOrderedDescending);
    [nBase release]; [nBaseD release]; [nBaseNeg release];

    /* Independent CFNumber hash parity */
    MockCFObj *cfI32Min = (MockCFObj *)CFNumberCreate(kCFAllocatorSystemDefault, kCFNumberSInt32Type, &(int32_t){INT32_MIN});
    MockCFObj *cfI64Min = (MockCFObj *)CFNumberCreate(kCFAllocatorSystemDefault, kCFNumberSInt64Type, &(int64_t){INT64_MIN});
    MockCFObj *cfI64Max = (MockCFObj *)CFNumberCreate(kCFAllocatorSystemDefault, kCFNumberSInt64Type, &(int64_t){INT64_MAX});
    MockCFObj *cfU32Max = (MockCFObj *)CFNumberCreate(kCFAllocatorSystemDefault, kCFNumberSInt64Type, &(int64_t){UINT32_MAX});
    MockCFObj *cfZeroD = (MockCFObj *)CFNumberCreate(kCFAllocatorSystemDefault, kCFNumberFloat64Type, &(double){0.0});
    CHECK([cInt32Min hash] == [cfI32Min hash]);
    CHECK([cLongMin hash] == [cfI64Min hash]);
    CHECK([cS64Max hash] == [cfI64Max hash]);
    CHECK([cEncUI hash] == [cfU32Max hash]);
    CHECK([cUMax hash] == [cfU64Max hash]);
    CHECK([cDNegZero hash] == [cfZeroD hash]);
    CFRelease(cfI32Min); CFRelease(cfI64Min); CFRelease(cfI64Max); CFRelease(cfU32Max); CFRelease(cfZeroD);

    /* All 17 CFNumberTypes, NULL out, saturation, and lossiness returns */
    int8_t v8 = 0; int16_t v16 = 0; int32_t v32 = 0; int64_t v64 = 0; long vl = 0;
    float vf = 0; double vd = 0; CFIndex vcf = 0; NSInteger vns = 0;
    _CFSInt128Struct v128 = {0, 0};
    CHECK([cOne _getValue:&v8 forType:kCFNumberSInt8Type] && v8 == 1);
    CHECK([cOne _getValue:&v8 forType:kCFNumberCharType] && v8 == 1);
    CHECK([cOne _getValue:&v16 forType:kCFNumberSInt16Type] && v16 == 1);
    CHECK([cOne _getValue:&v16 forType:kCFNumberShortType] && v16 == 1);
    CHECK([cOne _getValue:&v32 forType:kCFNumberSInt32Type] && v32 == 1);
    CHECK([cOne _getValue:&v32 forType:kCFNumberIntType] && v32 == 1);
    CHECK([cOne _getValue:&v64 forType:kCFNumberSInt64Type] && v64 == 1);
    CHECK([cOne _getValue:&v64 forType:kCFNumberLongLongType] && v64 == 1);
    CHECK([cOne _getValue:&vl forType:kCFNumberLongType] && vl == 1);
    CHECK([cOne _getValue:&vcf forType:kCFNumberCFIndexType] && vcf == 1);
    CHECK([cOne _getValue:&vns forType:kCFNumberNSIntegerType] && vns == 1);
    CHECK([cD15 _getValue:&vf forType:kCFNumberFloatType] && vf == 1.5f);
    CHECK([cD15 _getValue:&vd forType:kCFNumberDoubleType] && vd == 1.5);
    CHECK([cD15 _getValue:&vd forType:kCFNumberCGFloatType] && vd == 1.5);
    CHECK([cUMax _getValue:&v128 forType:_kCFNumberSInt128Type] && v128.high == 0 && v128.low == UINT64_MAX);
    CHECK([cOne _getValue:NULL forType:kCFNumberIntType] == YES);
    CHECK([cD15 _getValue:&v32 forType:kCFNumberIntType] == NO && v32 == 1);
    NSConstantIntegerNumber *c300 = mk_ci("i", 300);
    CHECK([c300 _getValue:&v8 forType:kCFNumberSInt8Type] == NO);
    free(c300);
    CHECK([cUMax _getValue:&v64 forType:kCFNumberSInt64Type] == NO);
    CHECK([cDNaN _getValue:&v64 forType:kCFNumberSInt64Type] == NO && v64 == 0);
    CHECK([cD1e200 _getValue:&vf forType:kCFNumberFloat32Type] == NO);
    CHECK([cD15 _getValue:&v128 forType:_kCFNumberSInt128Type] == NO);
    CHECK([cD1e30 _getValue:&v8 forType:kCFNumberSInt8Type] == NO && v8 == INT8_MAX);
    CHECK([cDNeg1e30 _getValue:&v8 forType:kCFNumberSInt8Type] == NO && v8 == INT8_MIN);
    CHECK([cUMax _getValue:&vd forType:kCFNumberFloat64Type] == NO);
    NSConstantDoubleNumber *cDPow127 = mk_cd(0x1.0p+127);
    NSConstantDoubleNumber *cDNeg05 = mk_cd(-0.5);
    CHECK([cDPow127 _getValue:&v128 forType:_kCFNumberSInt128Type] == NO);
    CHECK([cDNeg05 _getValue:&v8 forType:kCFNumberSInt8Type] == NO && v8 == 0);
    CHECK([cDNeg05 _getValue:&v64 forType:kCFNumberSInt64Type] == NO && v64 == 0);
    CHECK([cDNaN _getValue:&vf forType:kCFNumberFloat32Type] == YES && isnan(vf));
    CHECK([cDPosInf _getValue:&vf forType:kCFNumberFloat32Type] == YES && isinf(vf) && vf > 0);
    CHECK([cDNegInf _getValue:&vf forType:kCFNumberFloat32Type] == YES && isinf(vf) && vf < 0);
    free(cDPow127); free(cDNeg05);
