/* SPDX-License-Identifier: GPL-3.0-or-later */
/* Independent CFNumber reference oracle for testing NSConstantNumbers.m and NSNumber.m.
 * Does NOT call any helper in NSNumberCompareInternal.h. */
#ifndef NSCONSTANT_NUMBER_HOST_MOCK_CFNUMBER_H
#define NSCONSTANT_NUMBER_HOST_MOCK_CFNUMBER_H

static inline bool ref_is_neg128(const _CFSInt128Struct *in) { return in->high < 0; }

static inline CFComparisonResult ref_cmp128(const _CFSInt128Struct *a, const _CFSInt128Struct *b) {
    if (a->high < b->high) return kCFCompareLessThan;
    if (a->high > b->high) return kCFCompareGreaterThan;
    if (a->low < b->low) return kCFCompareLessThan;
    if (a->low > b->low) return kCFCompareGreaterThan;
    return kCFCompareEqualTo;
}

static inline double ref_i128_to_d(const _CFSInt128Struct *in) {
    uint64_t hi = (uint64_t)in->high, lo = in->low;
    bool neg = (in->high < 0);
    if (neg) {
        uint64_t tl = ~lo;
        lo = tl + 1ULL;
        hi = ~hi + (tl == UINT64_MAX ? 1ULL : 0ULL);
    }
    double d = (double)hi * 0x1.0p+64 + (double)lo;
    return neg ? -d : d;
}

static inline _CFSInt128Struct ref_d_to_i128(double d) {
    _CFSInt128Struct r = {0, 0};
    if (isnan(d)) return r;
    if (d <= -0x1.0p+127) { r.high = INT64_MIN; r.low = 0; return r; }
    if (d >= 0x1.0p+127) { r.high = INT64_MAX; r.low = UINT64_MAX; return r; }
    double a = fabs(d);
    double t = floor(a / 0x1.0p+64);
    uint64_t hi = (uint64_t)(int64_t)t;
    uint64_t lo = (uint64_t)(a - t * 0x1.0p+64);
    if (d < 0.0) {
        uint64_t tl = ~lo;
        lo = tl + 1ULL;
        hi = ~hi + (tl == UINT64_MAX ? 1ULL : 0ULL);
    }
    r.high = (int64_t)hi;
    r.low = lo;
    return r;
}

static inline int64_t ref_d_to_i64(double d) {
    if (isnan(d)) return 0;
    if (d <= (double)INT64_MIN) return INT64_MIN;
    if (d >= 0x1.0p+63) return INT64_MAX;
    return (int64_t)d;
}

static inline CFNumberRef CFNumberCreate(CFAllocatorRef a, CFNumberType t, const void *p) {
    (void)a;
    Class cls = objc_getClass("__NSCFNumber");
    MockCFObj *o = (MockCFObj *)class_createInstance(cls, 0);
    o->_rc = 1; o->_cfTypeID = kMockNumberTypeID; o->_numType = t;
    if (t == kCFNumberFloat32Type || t == kCFNumberFloatType) { o->_isFloat = 1; o->_dval = *(const float *)p; }
    else if (t == kCFNumberFloat64Type || t == kCFNumberDoubleType) { o->_isFloat = 1; o->_dval = *(const double *)p; }
    else if (t == kCFNumberCGFloatType) {
        o->_isFloat = 1;
#if __LP64__
        o->_dval = *(const double *)p;
#else
        o->_dval = *(const float *)p;
#endif
    }
    else if (t == _kCFNumberSInt128Type) { o->_i128 = *(const _CFSInt128Struct *)p; }
    else if (t == kCFNumberSInt8Type || t == kCFNumberCharType) { o->_ival = *(const int8_t *)p; }
    else if (t == kCFNumberSInt16Type || t == kCFNumberShortType) { o->_ival = *(const int16_t *)p; }
    else if (t == kCFNumberSInt32Type || t == kCFNumberIntType) { o->_ival = *(const int32_t *)p; }
    else if (t == kCFNumberLongType || t == kCFNumberCFIndexType || t == kCFNumberNSIntegerType) { o->_ival = *(const long *)p; }
    else { o->_ival = *(const int64_t *)p; }
    g_cfnumber_creates++;
    return o;
}

static inline Boolean CFNumberGetValue(CFNumberRef n, CFNumberType t, void *out) {
    if (!n) return 0;
    uint64_t scratch[2] = {0, 0};
    if (!out) out = scratch;
    Class cfNum = objc_getClass("__NSCFNumber");
    if (object_getClass(n) != cfNum) return [(NSNumber *)n _getValue:out forType:t];
    _CFSInt128Struct i128 = {0, 0};
    double d = 0.0;
    int64_t i64 = 0;
    if (n->_isFloat) {
        d = n->_dval; i64 = ref_d_to_i64(d); i128 = ref_d_to_i128(d);
    } else if (n->_numType == _kCFNumberSInt128Type) {
        i128 = n->_i128; i64 = (int64_t)i128.low; d = ref_i128_to_d(&i128);
    } else {
        i64 = n->_ival; d = (double)i64;
        i128.high = (i64 < 0) ? -1 : 0; i128.low = (uint64_t)i64;
    }
    switch (t) {
        case kCFNumberSInt8Type:
        case kCFNumberCharType: *(int8_t *)out = (int8_t)i64; return 1;
        case kCFNumberSInt16Type:
        case kCFNumberShortType: *(int16_t *)out = (int16_t)i64; return 1;
        case kCFNumberSInt32Type:
        case kCFNumberIntType: *(int32_t *)out = (int32_t)i64; return 1;
        case kCFNumberSInt64Type:
        case kCFNumberLongLongType: *(int64_t *)out = i64; return 1;
        case kCFNumberLongType:
        case kCFNumberCFIndexType:
        case kCFNumberNSIntegerType: *(long *)out = (long)i64; return 1;
        case kCFNumberFloat32Type:
        case kCFNumberFloatType: *(float *)out = (float)d; return 1;
        case kCFNumberFloat64Type:
        case kCFNumberDoubleType: *(double *)out = d; return 1;
        case kCFNumberCGFloatType:
#if __LP64__
            *(double *)out = d;
#else
            *(float *)out = (float)d;
#endif
            return 1;
        case _kCFNumberSInt128Type: *(_CFSInt128Struct *)out = i128; return 1;
        default: return 0;
    }
}

static inline CFComparisonResult CFNumberCompare(CFNumberRef n1, CFNumberRef n2, void *ctx) {
    (void)ctx;
    if ((n1 && CFGetTypeID(n1) == kMockBooleanTypeID) || (n2 && CFGetTypeID(n2) == kMockBooleanTypeID))
        g_bool_passed_to_cfnumber_compare++;
    Class cfNum = objc_getClass("__NSCFNumber");
    if (n1 && object_getClass(n1) != cfNum) return [(NSNumber *)n1 compare:(id)n2];
    if (n2 && object_getClass(n2) != cfNum) return [(NSNumber *)n2 _reverseCompare:(id)n1];
    if (!n1->_isFloat && !n2->_isFloat) {
        _CFSInt128Struct a = {0, 0}, b = {0, 0};
        CFNumberGetValue(n1, _kCFNumberSInt128Type, &a);
        CFNumberGetValue(n2, _kCFNumberSInt128Type, &b);
        return ref_cmp128(&a, &b);
    }
    if (n1->_isFloat && n2->_isFloat) {
        double d1 = n1->_dval, d2 = n2->_dval;
        double s1 = copysign(1.0, d1), s2 = copysign(1.0, d2);
        if (isnan(d1) && isnan(d2)) return kCFCompareEqualTo;
        if (isnan(d1)) return (s2 < 0.0) ? kCFCompareGreaterThan : kCFCompareLessThan;
        if (isnan(d2)) return (s1 < 0.0) ? kCFCompareLessThan : kCFCompareGreaterThan;
        if (s1 < s2) return kCFCompareLessThan;
        if (s2 < s1) return kCFCompareGreaterThan;
        if (d1 < d2) return kCFCompareLessThan;
        if (d2 < d1) return kCFCompareGreaterThan;
        return kCFCompareEqualTo;
    }
    bool swapped = false;
    if (n2->_isFloat) { CFNumberRef tmp = n1; n1 = n2; n2 = tmp; swapped = true; }
    double d1 = n1->_dval;
    _CFSInt128Struct i2 = {0, 0};
    CFNumberGetValue(n2, _kCFNumberSInt128Type, &i2);
    if (isnan(d1)) return ref_is_neg128(&i2) ? (!swapped ? kCFCompareGreaterThan : kCFCompareLessThan)
                                             : (!swapped ? kCFCompareLessThan : kCFCompareGreaterThan);
    if (d1 < -0x1.0p+127) return !swapped ? kCFCompareLessThan : kCFCompareGreaterThan;
    if (d1 >= 0x1.0p+127) return !swapped ? kCFCompareGreaterThan : kCFCompareLessThan;
    _CFSInt128Struct i1 = ref_d_to_i128(d1);
    CFComparisonResult r = ref_cmp128(&i1, &i2);
    if (r != kCFCompareEqualTo) return !swapped ? r : -r;
    double s1 = copysign(1.0, d1);
    double s2 = ref_is_neg128(&i2) ? -1.0 : 1.0;
    if (s1 < s2) return !swapped ? kCFCompareLessThan : kCFCompareGreaterThan;
    if (s2 < s1) return !swapped ? kCFCompareGreaterThan : kCFCompareLessThan;
    double d2 = ref_i128_to_d(&i2);
    if (d1 < d2) return !swapped ? kCFCompareLessThan : kCFCompareGreaterThan;
    if (d2 < d1) return !swapped ? kCFCompareGreaterThan : kCFCompareLessThan;
    return kCFCompareEqualTo;
}

#endif
