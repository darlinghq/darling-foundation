// Host regression test for NSUnkeyedPortCoder scalar wire order and decode bounds.
#include <limits.h>
#include <setjmp.h>
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

typedef bool BOOL;
#define NSUNKEYED_MAX_SCALAR_SIZE 16

typedef struct NSUnkeyedPortCoder {
    unsigned char buf[128];
    size_t len;
    size_t pos;
    int raised;
    jmp_buf jmp;
} NSUnkeyedPortCoder;

static int failures;

static void appendBytes(NSUnkeyedPortCoder *self, const void *bytes, size_t length) {
    if (self->len + length > sizeof(self->buf)) {
        fprintf(stderr, "FAIL: test buffer overflow\n");
        failures++;
        longjmp(self->jmp, 2);
    }
    memcpy(self->buf + self->len, bytes, length);
    self->len += length;
}

static void readBytes(NSUnkeyedPortCoder *self, void *buffer, size_t count) {
    if (count == 0) {
        return;
    }
    if (self->pos + count > self->len) {
        fprintf(stderr, "FAIL: test buffer underflow (pos=%zu count=%zu len=%zu)\n",
                self->pos, count, self->len);
        failures++;
        longjmp(self->jmp, 3);
    }
    memcpy(buffer, self->buf + self->pos, count);
    self->pos += count;
}

static char readByte(NSUnkeyedPortCoder *self) {
    char b = 0;
    readBytes(self, &b, 1);
    return b;
}

#define TEST_RAISE_INVALID_ARG() do { self->raised = 1; longjmp(self->jmp, 1); } while (0)

#include CODEC_INC

static void reset_coder(NSUnkeyedPortCoder *c) {
    memset(c->buf, 0xaa, sizeof(c->buf));
    c->len = 0;
    c->pos = 0;
    c->raised = 0;
}

#if defined(__BIG_ENDIAN__) || (defined(__BYTE_ORDER__) && __BYTE_ORDER__ == __ORDER_BIG_ENDIAN__)
#define HOST_BIG_ENDIAN 1
#else
#define HOST_BIG_ENDIAN 0
#endif

static void to_test_order(unsigned char *dst, const void *src, size_t size) {
    const unsigned char *s = (const unsigned char *) src;
#if HOST_BIG_ENDIAN != TEST_BIG_ENDIAN
    for (size_t i = 0; i < size; i++) dst[i] = s[size - 1 - i];
#else
    memcpy(dst, s, size);
#endif
}

static void from_test_order(void *dst, const unsigned char *src, size_t size) {
    unsigned char *d = (unsigned char *) dst;
#if HOST_BIG_ENDIAN != TEST_BIG_ENDIAN
    for (size_t i = 0; i < size; i++) d[i] = src[size - 1 - i];
#else
    memcpy(d, src, size);
#endif
}

static void check_guard_and_pos(const char *label, const NSUnkeyedPortCoder *c,
                                const unsigned char *buf, size_t used, size_t total) {
    if (c->pos != c->len) {
        fprintf(stderr, "FAIL: %s pos=%zu != len=%zu\n", label, c->pos, c->len);
        failures++;
    }
    for (size_t i = used; i < total; i++) {
        if (buf[i] != 0x5a) {
            fprintf(stderr, "FAIL: %s overwrote canary byte %zu\n", label, i);
            failures++;
            break;
        }
    }
}

static void check_wire(const char *label, const NSUnkeyedPortCoder *c,
                       const unsigned char *want, size_t want_len) {
    if (c->len != want_len || memcmp(c->buf, want, want_len) != 0) {
        fprintf(stderr, "FAIL: %s wire mismatch (got len=%zu, want len=%zu)\n",
                label, c->len, want_len);
        failures++;
    }
}

static void check_int_case(const char *label, const void *val, size_t size,
                           const unsigned char *want_wire, size_t want_len) {
    NSUnkeyedPortCoder c;
    unsigned char in[16], out[24], roundtrip[16];
    memset(in, 0, sizeof(in));
    memset(out, 0x5a, sizeof(out));
    memset(roundtrip, 0, sizeof(roundtrip));

    reset_coder(&c);
    to_test_order(in, val, size);
    if (setjmp(c.jmp) != 0) {
        fprintf(stderr, "FAIL: %s encode raised unexpectedly\n", label);
        failures++;
        return;
    }
    encodeInteger(&c, in, (unsigned char) size);
    check_wire(label, &c, want_wire, want_len);

    if (setjmp(c.jmp) != 0) {
        fprintf(stderr, "FAIL: %s decode raised unexpectedly\n", label);
        failures++;
        return;
    }
    decodeInteger(&c, out, (unsigned char) size);
    check_guard_and_pos(label, &c, out, size, sizeof(out));
    from_test_order(roundtrip, out, size);
    if (memcmp(roundtrip, val, size) != 0) {
        fprintf(stderr, "FAIL: %s roundtrip mismatch\n", label);
        failures++;
    }
}

static void check_cross_width(const char *label, const unsigned char *wire,
                              size_t wire_len, const void *want, size_t target_size) {
    NSUnkeyedPortCoder c;
    unsigned char raw[24], got[16];
    reset_coder(&c);
    memcpy(c.buf, wire, wire_len);
    c.len = wire_len;
    memset(raw, 0x5a, sizeof(raw));
    memset(got, 0, sizeof(got));

    if (setjmp(c.jmp) != 0) {
        fprintf(stderr, "FAIL: %s decode raised unexpectedly\n", label);
        failures++;
        return;
    }
    decodeInteger(&c, raw, (unsigned char) target_size);
    check_guard_and_pos(label, &c, raw, target_size, sizeof(raw));
    from_test_order(got, raw, target_size);
    if (memcmp(got, want, target_size) != 0) {
        fprintf(stderr, "FAIL: %s value mismatch\n", label);
        failures++;
    }
}

static void check_decode_raises(const char *label, const unsigned char *wire,
                                size_t wire_len, unsigned char target_size) {
    NSUnkeyedPortCoder c;
    unsigned char guard[32];
    reset_coder(&c);
    memcpy(c.buf, wire, wire_len);
    c.len = wire_len;
    memset(guard, 0xc3, sizeof(guard));

    int jmp_rc = setjmp(c.jmp);
    if (jmp_rc == 0) {
        decodeInteger(&c, guard, target_size);
        fprintf(stderr, "FAIL: %s did not raise\n", label);
        failures++;
        return;
    }
    if (jmp_rc != 1 || !c.raised) {
        fprintf(stderr, "FAIL: %s wrong trap (%d)\n", label, jmp_rc);
        failures++;
        return;
    }
    for (size_t i = 0; i < sizeof(guard); i++) {
        if (guard[i] != 0xc3) {
            fprintf(stderr, "FAIL: %s overwrote guard byte %zu\n", label, i);
            failures++;
            return;
        }
    }
}

static void check_encode_raises(const char *label, unsigned char size) {
    NSUnkeyedPortCoder c;
    unsigned char zero[32];
    reset_coder(&c);
    memset(zero, 0, sizeof(zero));

    int jmp_rc = setjmp(c.jmp);
    if (jmp_rc == 0) {
        encodeInteger(&c, zero, size);
        fprintf(stderr, "FAIL: %s did not raise\n", label);
        failures++;
        return;
    }
    if (jmp_rc != 1 || !c.raised) {
        fprintf(stderr, "FAIL: %s wrong trap (%d)\n", label, jmp_rc);
        failures++;
    }
}

static void check_short_case(const char *label, uint16_t val) {
#ifdef HAS_SHORT_CODEC
    NSUnkeyedPortCoder c;
    unsigned char in[2], out[8];
    unsigned char want[2] = { (unsigned char) (val & 0xffu), (unsigned char) (val >> 8) };
    uint16_t got = 0;

    reset_coder(&c);
    memset(out, 0x5a, sizeof(out));
    to_test_order(in, &val, sizeof(val));
    if (setjmp(c.jmp) != 0) { fprintf(stderr, "FAIL: %s encodeShort trapped\n", label); failures++; return; }
    encodeShort(&c, in);
    check_wire(label, &c, want, sizeof(want));
    if (setjmp(c.jmp) != 0) { fprintf(stderr, "FAIL: %s decodeShort trapped\n", label); failures++; return; }
    decodeShort(&c, out);
    check_guard_and_pos(label, &c, out, sizeof(val), sizeof(out));
    from_test_order(&got, out, sizeof(got));
    if (got != val) {
        fprintf(stderr, "FAIL: %s short mismatch (got %u, want %u)\n", label, got, val);
        failures++;
    }
#else
    (void) label;
    (void) val;
#if TEST_BIG_ENDIAN
    fprintf(stderr, "FAIL: %s missing encodeShort/decodeShort\n", label);
    failures++;
#endif
#endif
}

int main(void) {
    int32_t i0 = 0, i1 = 1, im1 = -1, i127 = 127, i128 = 128, i255 = 255, i256 = 256;
    int32_t im127 = -127, im128 = -128, im129 = -129, im256 = -256;
    int32_t imagic = 0x0e1ffeed, imax = INT32_MAX, imin = INT32_MIN;
    uint32_t u0 = 0, uhi = 0x80000000u, uall = 0xffffffffu;
    int64_t q0 = 0, q1 = 1, qm1 = -1, qmin = INT64_MIN, qm128 = -128;
    uint64_t uq = 0x123456789abcdef0ULL, uqmagic = 0x0e1ffeedULL;
    float f0 = 0.0f, f1 = 1.5f, fm = -2.25f;
    double d0 = 0.0, d1 = 3.75, dm = -2.0;
    bool b0 = false, b1 = true;

    check_int_case("i32 0", &i0, 4, (const unsigned char[]){ 0 }, 1);
    check_int_case("i32 1", &i1, 4, (const unsigned char[]){ 1, 1 }, 2);
    check_int_case("i32 -1", &im1, 4, (const unsigned char[]){ (unsigned char)-1, 0xff }, 2);
    check_int_case("i32 127", &i127, 4, (const unsigned char[]){ 1, 0x7f }, 2);
    check_int_case("i32 128", &i128, 4, (const unsigned char[]){ 1, 0x80 }, 2);
    check_int_case("i32 255", &i255, 4, (const unsigned char[]){ 1, 0xff }, 2);
    check_int_case("i32 256", &i256, 4, (const unsigned char[]){ 2, 0x00, 0x01 }, 3);
    check_int_case("i32 -127", &im127, 4, (const unsigned char[]){ (unsigned char)-1, 0x81 }, 2);
    check_int_case("i32 -128", &im128, 4, (const unsigned char[]){ (unsigned char)-1, 0x80 }, 2);
    check_int_case("i32 -129", &im129, 4, (const unsigned char[]){ (unsigned char)-1, 0x7f }, 2);
    check_int_case("i32 -256", &im256, 4, (const unsigned char[]){ (unsigned char)-1, 0x00 }, 2);
    int32_t im257 = -257;
    check_int_case("i32 -257", &im257, 4, (const unsigned char[]){ (unsigned char)-2, 0xff, 0xfe }, 3);
    check_int_case("i32 magic", &imagic, 4, (const unsigned char[]){ 4, 0xed, 0xfe, 0x1f, 0x0e }, 5);
    check_int_case("i32 INT32_MAX", &imax, 4, (const unsigned char[]){ 4, 0xff, 0xff, 0xff, 0x7f }, 5);
    check_int_case("i32 INT32_MIN", &imin, 4, (const unsigned char[]){ (unsigned char)-4, 0x00, 0x00, 0x00, 0x80 }, 5);

    check_int_case("u32 0", &u0, 4, (const unsigned char[]){ 0 }, 1);
    check_int_case("u32 0x80000000", &uhi, 4, (const unsigned char[]){ (unsigned char)-4, 0x00, 0x00, 0x00, 0x80 }, 5);
    check_int_case("u32 0xffffffff", &uall, 4, (const unsigned char[]){ (unsigned char)-1, 0xff }, 2);

    check_int_case("i64 0", &q0, 8, (const unsigned char[]){ 0 }, 1);
    check_int_case("i64 1", &q1, 8, (const unsigned char[]){ 1, 1 }, 2);
    check_int_case("i64 -1", &qm1, 8, (const unsigned char[]){ (unsigned char)-1, 0xff }, 2);
    check_int_case("i64 pattern", &uq, 8, (const unsigned char[]){ 8, 0xf0, 0xde, 0xbc, 0x9a, 0x78, 0x56, 0x34, 0x12 }, 9);
    check_int_case("i64 INT64_MIN", &qmin, 8, (const unsigned char[]){ (unsigned char)-8, 0, 0, 0, 0, 0, 0, 0, 0x80 }, 9);

    check_int_case("float 0.0", &f0, 4, (const unsigned char[]){ 0 }, 1);
    check_int_case("float 1.5", &f1, 4, (const unsigned char[]){ 4, 0x00, 0x00, 0xc0, 0x3f }, 5);
    check_int_case("float -2.25", &fm, 4, (const unsigned char[]){ (unsigned char)-4, 0x00, 0x00, 0x10, 0xc0 }, 5);
    check_int_case("double 0.0", &d0, 8, (const unsigned char[]){ 0 }, 1);
    check_int_case("double 3.75", &d1, 8, (const unsigned char[]){ 8, 0, 0, 0, 0, 0, 0, 0x0e, 0x40 }, 9);
    check_int_case("double -2.0", &dm, 8, (const unsigned char[]){ (unsigned char)-8, 0, 0, 0, 0, 0, 0, 0x00, 0xc0 }, 9);
    check_int_case("bool 0", &b0, 1, (const unsigned char[]){ 0 }, 1);
    check_int_case("bool 1", &b1, 1, (const unsigned char[]){ 1, 1 }, 2);

    check_short_case("short 0", 0);
    check_short_case("short 1", 1);
    check_short_case("short -1", 0xffffu);
    check_short_case("short 128", 128);
    check_short_case("short 256", 256);
    check_short_case("short 0x1234", 0x1234);
    check_short_case("short -32768", 0x8000u);
    check_short_case("short 32767", 32767);
    check_short_case("ushort 65531", 65531);
    check_short_case("ushort 65535", 65535);

    int32_t w16 = 16, wm1 = -1;
    check_cross_width("cross 16->i32", (const unsigned char[]){ 1, 0x10 }, 2, &w16, 4);
    check_cross_width("cross -1->i32", (const unsigned char[]){ (unsigned char)-1, 0xff }, 2, &wm1, 4);
    check_cross_width("cross magic->u64", (const unsigned char[]){ 4, 0xed, 0xfe, 0x1f, 0x0e }, 5, &uqmagic, 8);
    check_cross_width("cross -128->i64", (const unsigned char[]){ (unsigned char)-1, 0x80 }, 2, &qm128, 8);

    unsigned char wide16_wire[17] = { 16, 1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,0x7f };
    unsigned char wide16[16];
    for (size_t i = 0; i < 16; i++)
        wide16[i] = HOST_BIG_ENDIAN ? wide16_wire[16 - i] : wide16_wire[1 + i];
    check_int_case("size 16 max", wide16, 16, wide16_wire, 17);
    check_decode_raises("decode len 5 into i32", (const unsigned char[]){ 5, 1, 2, 3, 4, 5 }, 6, 4);
    check_decode_raises("decode len -5 into i32", (const unsigned char[]){ (unsigned char)-5, 1, 2, 3, 4, 5 }, 6, 4);
    check_decode_raises("decode len 17 into 16", (const unsigned char[]){ 17 }, 1, 16);
    check_decode_raises("decode len 127 into i64", (const unsigned char[]){ 127 }, 1, 8);
    check_decode_raises("decode SCHAR_MIN into i32", (const unsigned char[]){ 0x80, 1, 2, 3, 4 }, 5, 4);
    check_decode_raises("decode SCHAR_MIN into i64", (const unsigned char[]){ 0x80, 1, 2, 3, 4, 5, 6, 7, 8 }, 9, 8);
    check_decode_raises("decode target size 0", (const unsigned char[]){ 0 }, 1, 0);
    check_decode_raises("decode target size 17", (const unsigned char[]){ 0 }, 1, 17);
    check_encode_raises("encode size 0", 0);
    check_encode_raises("encode size 17", 17);

    if (failures) {
        printf("FAILED (%d failures)\n", failures);
    } else {
        printf("PASSED (%s)\n", TEST_BIG_ENDIAN ? "BE" : "LE");
    }
    return failures != 0;
}
