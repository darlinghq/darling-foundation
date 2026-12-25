/* SPDX-License-Identifier: GPL-3.0-or-later */
/* Shared zero-alloc comparison, hashing, and value extraction helpers for
 * NSConstantNumbers.m and NSNumber.m. */
#ifndef FOUNDATION_NSNUMBER_COMPARE_INTERNAL_H
#define FOUNDATION_NSNUMBER_COMPARE_INTERNAL_H

#include <limits.h>
#include <math.h>
#include <stdbool.h>
#include <stdint.h>
#include <string.h>
#import <Foundation/NSObjCRuntime.h>
#import <CoreFoundation/CFNumber.h>
#import "ForFoundationOnly.h"

CF_EXPORT CFNumberType _CFNumberGetType2(CFNumberRef number);

typedef enum {
    NSNumKindSigned = 0,
    NSNumKindUnsigned = 1,
    NSNumKindDouble = 2,
} NSNumKind;

typedef struct {
    NSNumKind kind;
    union {
        int64_t s;
        uint64_t u;
        double d;
    } val;
} NSNumValue;

static inline NSComparisonResult nsnumberInvertComparison(NSComparisonResult r)
{
    switch (r)
    {
        case NSOrderedAscending: return NSOrderedDescending;
        case NSOrderedDescending: return NSOrderedAscending;
        default: return NSOrderedSame;
    }
}

static inline NSComparisonResult nsnumberCompareValues(NSNumValue a, NSNumValue b)
{
    if (a.kind != NSNumKindDouble && b.kind != NSNumKindDouble)
    {
        if (a.kind == NSNumKindSigned && b.kind == NSNumKindSigned)
            return a.val.s < b.val.s ? NSOrderedAscending : (a.val.s > b.val.s ? NSOrderedDescending : NSOrderedSame);
        if (a.kind == NSNumKindUnsigned && b.kind == NSNumKindUnsigned)
            return a.val.u < b.val.u ? NSOrderedAscending : (a.val.u > b.val.u ? NSOrderedDescending : NSOrderedSame);
        if (a.kind == NSNumKindSigned)
        {
            if (a.val.s < 0) return NSOrderedAscending;
            uint64_t au = (uint64_t)a.val.s;
            return au < b.val.u ? NSOrderedAscending : (au > b.val.u ? NSOrderedDescending : NSOrderedSame);
        }
        if (b.val.s < 0) return NSOrderedDescending;
        uint64_t bu = (uint64_t)b.val.s;
        return a.val.u < bu ? NSOrderedAscending : (a.val.u > bu ? NSOrderedDescending : NSOrderedSame);
    }

    if (a.kind == NSNumKindDouble && b.kind == NSNumKindDouble)
    {
        double d1 = a.val.d, d2 = b.val.d;
        double s1 = copysign(1.0, d1), s2 = copysign(1.0, d2);
        if (isnan(d1) && isnan(d2)) return NSOrderedSame;
        if (isnan(d1)) return (s2 < 0.0) ? NSOrderedDescending : NSOrderedAscending;
        if (isnan(d2)) return (s1 < 0.0) ? NSOrderedAscending : NSOrderedDescending;
        if (s1 < s2) return NSOrderedAscending;
        if (s2 < s1) return NSOrderedDescending;
        if (d1 < d2) return NSOrderedAscending;
        if (d2 < d1) return NSOrderedDescending;
        return NSOrderedSame;
    }

    bool swapped = false;
    if (b.kind == NSNumKindDouble)
    {
        NSNumValue tmp = a;
        a = b;
        b = tmp;
        swapped = true;
    }

    double d = a.val.d;
    bool iNeg = (b.kind == NSNumKindSigned && b.val.s < 0);
    if (isnan(d))
        return iNeg ? (!swapped ? NSOrderedDescending : NSOrderedAscending)
                    : (!swapped ? NSOrderedAscending : NSOrderedDescending);

    bool dNeg = (signbit(d) != 0);
    if (dNeg && !iNeg) return !swapped ? NSOrderedAscending : NSOrderedDescending;
    if (!dNeg && iNeg) return !swapped ? NSOrderedDescending : NSOrderedAscending;

    if (!iNeg)
    {
        uint64_t u = (b.kind == NSNumKindUnsigned) ? b.val.u : (uint64_t)b.val.s;
        if (d >= 0x1.0p+64) return !swapped ? NSOrderedDescending : NSOrderedAscending;
        double tr = trunc(d);
        uint64_t du = (uint64_t)tr;
        if (du < u) return !swapped ? NSOrderedAscending : NSOrderedDescending;
        if (du > u) return !swapped ? NSOrderedDescending : NSOrderedAscending;
        if (d > tr) return !swapped ? NSOrderedDescending : NSOrderedAscending;
        return NSOrderedSame;
    }

    uint64_t magU = (uint64_t)(-(b.val.s + 1)) + 1ULL;
    double magD = -d;
    if (magD > 0x1.0p+63) return !swapped ? NSOrderedAscending : NSOrderedDescending;
    double tr = trunc(magD);
    uint64_t du = (uint64_t)tr;
    if (du < magU) return !swapped ? NSOrderedDescending : NSOrderedAscending;
    if (du > magU) return !swapped ? NSOrderedAscending : NSOrderedDescending;
    if (magD > tr) return !swapped ? NSOrderedAscending : NSOrderedDescending;
    return NSOrderedSame;
}

static inline NSUInteger nsnumberHashSigned(int64_t v)
{
    if (v > INT32_MIN && v <= INT32_MAX)
        return (NSUInteger)_CFHashInt((long)v);
    return (NSUInteger)_CFHashDouble((double)v);
}

static inline NSUInteger nsnumberHashUnsigned(uint64_t uv)
{
    if (uv <= (uint64_t)INT32_MAX)
        return (NSUInteger)_CFHashInt((long)uv);
    return (NSUInteger)_CFHashDouble((double)uv);
}

static inline double nsnumberSInt128ToDouble(const _CFSInt128Struct *in)
{
    uint64_t hi = (uint64_t)in->high;
    uint64_t lo = in->low;
    bool neg = (in->high < 0);
    if (neg)
    {
        uint64_t tl = ~lo;
        lo = tl + 1ULL;
        hi = ~hi + (tl == UINT64_MAX ? 1ULL : 0ULL);
    }
    double d = (double)hi * 0x1.0p+64 + (double)lo;
    return neg ? -d : d;
}

static inline _CFSInt128Struct nsnumberFloatToSInt128(double d)
{
    _CFSInt128Struct i = {0, 0};
    if (isnan(d)) return i;
    if (d <= -0x1.0p+127)
    {
        i.high = INT64_MIN;
        i.low = 0;
        return i;
    }
    if (d >= 0x1.0p+127)
    {
        i.high = INT64_MAX;
        i.low = UINT64_MAX;
        return i;
    }
    double a = fabs(d);
    double t = floor(a / 0x1.0p+64);
    uint64_t hi = (uint64_t)(int64_t)t;
    uint64_t lo = (uint64_t)(a - t * 0x1.0p+64);
    if (d < 0.0)
    {
        uint64_t tl = ~lo;
        lo = tl + 1ULL;
        hi = ~hi + (tl == UINT64_MAX ? 1ULL : 0ULL);
    }
    i.high = (int64_t)hi;
    i.low = lo;
    return i;
}

static inline NSComparisonResult nsnumberCompareWithSInt128(NSNumValue a, _CFSInt128Struct i2)
{
    if (i2.high == 0)
    {
        NSNumValue ov = { NSNumKindUnsigned, { .u = i2.low } };
        return nsnumberCompareValues(a, ov);
    }
    if (i2.high == -1 && (int64_t)i2.low < 0)
    {
        NSNumValue ov = { NSNumKindSigned, { .s = (int64_t)i2.low } };
        return nsnumberCompareValues(a, ov);
    }
    if (a.kind != NSNumKindDouble)
        return (i2.high < 0) ? NSOrderedDescending : NSOrderedAscending;

    double d1 = a.val.d;
    bool iNeg = (i2.high < 0);
    if (isnan(d1)) return iNeg ? NSOrderedDescending : NSOrderedAscending;
    if (d1 < -0x1.0p+127) return NSOrderedAscending;
    if (d1 >= 0x1.0p+127) return NSOrderedDescending;

    _CFSInt128Struct i1 = nsnumberFloatToSInt128(d1);
    if (i1.high < i2.high) return NSOrderedAscending;
    if (i1.high > i2.high) return NSOrderedDescending;
    if (i1.low < i2.low) return NSOrderedAscending;
    if (i1.low > i2.low) return NSOrderedDescending;

    double s1 = copysign(1.0, d1);
    double s2 = iNeg ? -1.0 : 1.0;
    if (s1 < s2) return NSOrderedAscending;
    if (s2 < s1) return NSOrderedDescending;
    double d2 = nsnumberSInt128ToDouble(&i2);
    if (d1 < d2) return NSOrderedAscending;
    if (d2 < d1) return NSOrderedDescending;
    return NSOrderedSame;
}

static inline Boolean nsnumberConvertToSignedInt(NSNumValue v, int64_t minV, int64_t maxV, int64_t *written)
{
    if (v.kind == NSNumKindSigned)
    {
        *written = v.val.s;
        return (v.val.s >= minV && v.val.s <= maxV);
    }
    if (v.kind == NSNumKindUnsigned)
    {
        *written = (int64_t)v.val.u;
        return (v.val.u <= (uint64_t)maxV);
    }
    double d = v.val.d;
    if (isnan(d))
    {
        *written = 0;
        return NO;
    }
    if (d < (double)minV)
    {
        *written = minV;
        return NO;
    }
    double upper = (maxV == INT64_MAX) ? 0x1.0p+63 : ((double)maxV + 1.0);
    if (d >= upper)
    {
        *written = maxV;
        return NO;
    }
    *written = (int64_t)d;
    return ((double)(*written) == d);
}

static inline Boolean nsnumberWriteValueForType(NSNumValue v, CFNumberType type, void *out)
{
    uint64_t scratch[2] = {0, 0};
    if (!out) out = scratch;

    int64_t s = 0;
    switch (type)
    {
        case kCFNumberSInt8Type:
        case kCFNumberCharType:
        {
            Boolean ok = nsnumberConvertToSignedInt(v, INT8_MIN, INT8_MAX, &s);
            *(int8_t *)out = (int8_t)s;
            return ok;
        }
        case kCFNumberSInt16Type:
        case kCFNumberShortType:
        {
            Boolean ok = nsnumberConvertToSignedInt(v, INT16_MIN, INT16_MAX, &s);
            *(int16_t *)out = (int16_t)s;
            return ok;
        }
        case kCFNumberSInt32Type:
        case kCFNumberIntType:
        {
            Boolean ok = nsnumberConvertToSignedInt(v, INT32_MIN, INT32_MAX, &s);
            *(int32_t *)out = (int32_t)s;
            return ok;
        }
        case kCFNumberSInt64Type:
        case kCFNumberLongLongType:
        {
            Boolean ok = nsnumberConvertToSignedInt(v, INT64_MIN, INT64_MAX, &s);
            *(int64_t *)out = s;
            return ok;
        }
        case kCFNumberLongType:
        case kCFNumberCFIndexType:
        case kCFNumberNSIntegerType:
        {
#if __LP64__
            Boolean ok = nsnumberConvertToSignedInt(v, INT64_MIN, INT64_MAX, &s);
            *(int64_t *)out = s;
#else
            Boolean ok = nsnumberConvertToSignedInt(v, INT32_MIN, INT32_MAX, &s);
            *(int32_t *)out = (int32_t)s;
#endif
            return ok;
        }
        case kCFNumberFloat32Type:
        case kCFNumberFloatType:
#if !__LP64__
        case kCFNumberCGFloatType:
#endif
        {
            double d = (v.kind == NSNumKindDouble) ? v.val.d :
                       (v.kind == NSNumKindUnsigned ? (double)v.val.u : (double)v.val.s);
            float f = (float)d;
            *(float *)out = f;
            if (isnan(d)) return YES;
            if (v.kind == NSNumKindDouble) return ((double)f == d);
            NSNumValue fv = { NSNumKindDouble, { .d = (double)f } };
            return nsnumberCompareValues(v, fv) == NSOrderedSame;
        }
        case kCFNumberFloat64Type:
        case kCFNumberDoubleType:
#if __LP64__
        case kCFNumberCGFloatType:
#endif
        {
            double d = (v.kind == NSNumKindDouble) ? v.val.d :
                       (v.kind == NSNumKindUnsigned ? (double)v.val.u : (double)v.val.s);
            *(double *)out = d;
            if (v.kind == NSNumKindDouble) return YES;
            NSNumValue dv = { NSNumKindDouble, { .d = d } };
            return nsnumberCompareValues(v, dv) == NSOrderedSame;
        }
        case _kCFNumberSInt128Type:
        {
            _CFSInt128Struct i128;
            if (v.kind == NSNumKindDouble)
            {
                double d = v.val.d;
                i128 = nsnumberFloatToSInt128(d);
                *(_CFSInt128Struct *)out = i128;
                return (!isnan(d) && !isinf(d) && d < 0x1.0p+127 && d >= -0x1.0p+127 &&
                        nsnumberSInt128ToDouble(&i128) == d);
            }
            if (v.kind == NSNumKindUnsigned)
            {
                i128.high = 0;
                i128.low = v.val.u;
            }
            else
            {
                i128.high = (v.val.s < 0) ? -1 : 0;
                i128.low = (uint64_t)v.val.s;
            }
            *(_CFSInt128Struct *)out = i128;
            return YES;
        }
        default:
            return NO;
    }
}

#endif
