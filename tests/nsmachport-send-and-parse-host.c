#include <math.h>
#include <stddef.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

typedef int BOOL;
#define YES 1
#define NO 0
typedef double NSTimeInterval;
typedef uint32_t mach_msg_size_t;
typedef uint32_t mach_msg_timeout_t;
typedef uint32_t mach_port_t;

#define MACH_MSGH_BITS_COMPLEX 0x80000000U
#define MACH_MSG_PORT_DESCRIPTOR 0U
#define MACH_MSG_OOL_DESCRIPTOR 1U
#define MACH_MSG_TIMEOUT_NONE 0U

#ifndef TEST_64BIT
#define TEST_64BIT 1
#endif

#pragma pack(push, 4)
typedef struct {
    uint32_t msgh_bits;
    mach_msg_size_t msgh_size;
    mach_port_t msgh_remote_port;
    mach_port_t msgh_local_port;
    mach_port_t msgh_voucher_port;
    int32_t msgh_id;
} mach_msg_header_t;

typedef struct {
    mach_msg_size_t msgh_descriptor_count;
} mach_msg_body_t;

typedef struct {
    uint32_t pad1;
    uint32_t pad2;
    uint32_t pad3 : 24;
    uint32_t type : 8;
} mach_msg_type_descriptor_t;

typedef struct {
    mach_port_t name;
    uint32_t pad1;
    uint16_t pad2;
    uint8_t disposition;
    uint8_t type;
} mach_msg_port_descriptor_t;

typedef struct {
#if TEST_64BIT
    uint64_t address;
#else
    uint32_t address;
    mach_msg_size_t size;
#endif
    uint8_t deallocate : 8;
    uint8_t copy : 8;
    uint8_t pad1 : 8;
    uint8_t type : 8;
#if TEST_64BIT
    mach_msg_size_t size;
#endif
} mach_msg_ool_descriptor_t;

typedef union {
    mach_msg_port_descriptor_t port;
    mach_msg_ool_descriptor_t out_of_line;
    mach_msg_type_descriptor_t type;
} mach_msg_descriptor_t;
#pragma pack(pop)

_Static_assert(sizeof(mach_msg_header_t) == 24, "header size");
_Static_assert(sizeof(mach_msg_body_t) == 4, "body size");
_Static_assert(sizeof(mach_msg_port_descriptor_t) == 12, "port descriptor size");
#if TEST_64BIT
_Static_assert(sizeof(mach_msg_ool_descriptor_t) == 16, "64-bit OOL descriptor size");
_Static_assert(sizeof(mach_msg_descriptor_t) == 16, "64-bit descriptor union size");
#else
_Static_assert(sizeof(mach_msg_ool_descriptor_t) == 12, "32-bit OOL descriptor size");
_Static_assert(sizeof(mach_msg_descriptor_t) == 12, "32-bit descriptor union size");
#endif

#include "nsmachport_helpers.h"

static int g_failures = 0;

#define CHECK(cond, msg) do { \
    if (!(cond)) { \
        fprintf(stderr, "FAIL line %d: %s\n", __LINE__, (msg)); \
        g_failures++; \
    } \
} while (0)

static void check_timeout(const char *label, NSTimeInterval input, BOOL expectUse, mach_msg_timeout_t expectMs)
{
    mach_msg_timeout_t got = 0xdeadbeefU;
    BOOL use = _NSMachPortComputeSendTimeout(input, &got);
    if (use != expectUse || got != expectMs) {
        fprintf(stderr, "FAIL timeout %s: got use=%d ms=%u, expected use=%d ms=%u\n",
                label, use, got, expectUse, expectMs);
        g_failures++;
    }
}

static void test_timeouts(void)
{
    double limit = (double)UINT32_MAX / 1000.0;
    double justBelow = nextafter(limit, 0.0);

    check_timeout("-inf", -INFINITY, YES, 0);
    check_timeout("distantPast", -6.4e13, YES, 0);
    check_timeout("-1.0", -1.0, YES, 0);
    check_timeout("-0.001", -0.001, YES, 0);
    check_timeout("-0.0", -0.0, YES, 0);
    check_timeout("0.0", 0.0, YES, 0);
    check_timeout("0.0005", 0.0005, YES, 0);
    check_timeout("0.001", 0.001, YES, 1);
    check_timeout("0.5", 0.5, YES, 500);
    check_timeout("1.5", 1.5, YES, 1500);
    check_timeout("60.0", 60.0, YES, 60000);
    check_timeout("4294967.0", 4294967.0, YES, 4294967000U);
    check_timeout("justBelow", justBelow, YES, 4294967294U);
    check_timeout("exactLimit", limit, NO, MACH_MSG_TIMEOUT_NONE);
    check_timeout("distantFuture", 1e12, NO, MACH_MSG_TIMEOUT_NONE);
    check_timeout("+inf", INFINITY, NO, MACH_MSG_TIMEOUT_NONE);
    check_timeout("NaN", NAN, NO, MACH_MSG_TIMEOUT_NONE);
}

static void test_parse_headers_and_simple(void)
{
    _NSMachPortDescriptorIter iter;
    mach_msg_size_t cap = 99;
    const mach_msg_port_descriptor_t *portDesc = NULL;
    const mach_msg_ool_descriptor_t *oolDesc = NULL;

    CHECK(!_NSMachPortDescriptorIterInit(&iter, NULL, 64, &cap) && cap == 0, "NULL msg rejected");
    _Alignas(8) unsigned char buf[64];
    memset(buf, 0xa5, sizeof(buf));
    CHECK(!_NSMachPortDescriptorIterInit(&iter, buf, 0, &cap) && cap == 0, "size 0 rejected");
    CHECK(!_NSMachPortDescriptorIterInit(&iter, buf, 23, &cap) && cap == 0, "size 23 rejected");

    mach_msg_header_t hdr;
    memset(&hdr, 0, sizeof(hdr));
    memcpy(buf, &hdr, sizeof(hdr));
    CHECK(_NSMachPortDescriptorIterInit(&iter, buf, sizeof(hdr), &cap) && cap == 0, "simple header-only ok");
    CHECK(_NSMachPortDescriptorIterNext(&iter, &portDesc, &oolDesc) == _NSMachPortDescriptorDone,
          "simple header-only ignores poisoned tail");

    uint32_t magic = 0xdeadbeefU;
    memcpy(buf + sizeof(hdr), &magic, sizeof(magic));
    CHECK(_NSMachPortDescriptorIterInit(&iter, buf, sizeof(hdr) + 16, &cap) && cap == 0, "simple inline ok");
    CHECK(_NSMachPortDescriptorIterNext(&iter, &portDesc, &oolDesc) == _NSMachPortDescriptorDone,
          "simple inline has no descriptors");

    hdr.msgh_bits = MACH_MSGH_BITS_COMPLEX;
    memcpy(buf, &hdr, sizeof(hdr));
    CHECK(!_NSMachPortDescriptorIterInit(&iter, buf, 24, &cap) && cap == 0, "complex size 24 rejected");
    CHECK(!_NSMachPortDescriptorIterInit(&iter, buf, 27, &cap) && cap == 0, "complex size 27 rejected");

    mach_msg_body_t body = { 0 };
    memcpy(buf + sizeof(hdr), &body, sizeof(body));
    CHECK(_NSMachPortDescriptorIterInit(&iter, buf, 28, &cap) && cap == 0, "complex 0 desc ok");
    CHECK(_NSMachPortDescriptorIterNext(&iter, &portDesc, &oolDesc) == _NSMachPortDescriptorDone,
          "complex 0 desc done");

    body.msgh_descriptor_count = 0xffffffffU;
    memcpy(buf + sizeof(hdr), &body, sizeof(body));
    CHECK(_NSMachPortDescriptorIterInit(&iter, buf, 28, &cap) && cap == 0, "bogus count cap clamped to 0");
    CHECK(_NSMachPortDescriptorIterNext(&iter, &portDesc, &oolDesc) == _NSMachPortDescriptorTruncated,
          "bogus count immediately truncated");
}

static void test_parse_mixed_and_truncation(void)
{
    _Alignas(8) unsigned char buf[256];
    memset(buf, 0, sizeof(buf));
    mach_msg_header_t hdr = { .msgh_bits = MACH_MSGH_BITS_COMPLEX };
    mach_msg_body_t body = { .msgh_descriptor_count = 4 };
    mach_msg_port_descriptor_t p1 = { .name = 0x1111, .disposition = 17, .type = MACH_MSG_PORT_DESCRIPTOR };
#if TEST_64BIT
    const uint64_t expectedOolAddr = 0x1122334455667788ULL;
#else
    const uint32_t expectedOolAddr = 0x22223333U;
#endif
    mach_msg_ool_descriptor_t o1 = { .address = expectedOolAddr, .size = 4096, .type = MACH_MSG_OOL_DESCRIPTOR };
    mach_msg_port_descriptor_t p2 = { .name = 0, .disposition = 17, .type = MACH_MSG_PORT_DESCRIPTOR };
    mach_msg_ool_descriptor_t o2 = { .address = 0, .size = 0, .type = MACH_MSG_OOL_DESCRIPTOR };

    CHECK(((const unsigned char *)&p1)[11] == MACH_MSG_PORT_DESCRIPTOR, "port type at byte 11");
    CHECK(((const unsigned char *)&o1)[11] == MACH_MSG_OOL_DESCRIPTOR, "ool type at byte 11");

    size_t off = 0;
    memcpy(buf + off, &hdr, sizeof(hdr)); off += sizeof(hdr);
    memcpy(buf + off, &body, sizeof(body)); off += sizeof(body);
    memcpy(buf + off, &p1, sizeof(p1)); off += sizeof(p1);
    memcpy(buf + off, &o1, sizeof(o1)); off += sizeof(o1);
    memcpy(buf + off, &p2, sizeof(p2)); off += sizeof(p2);
    memcpy(buf + off, &o2, sizeof(o2)); off += sizeof(o2);

    _NSMachPortDescriptorIter iter;
    mach_msg_size_t cap = 0;
    const mach_msg_port_descriptor_t *portDesc = NULL;
    const mach_msg_ool_descriptor_t *oolDesc = NULL;

    CHECK(_NSMachPortDescriptorIterInit(&iter, buf, off, &cap), "mixed init ok");
    CHECK(cap == 4, "mixed cap == 4");
    CHECK(_NSMachPortDescriptorIterNext(&iter, &portDesc, &oolDesc) == _NSMachPortDescriptorPort &&
          portDesc && portDesc->name == 0x1111, "mixed[0] port 0x1111");
    CHECK(_NSMachPortDescriptorIterNext(&iter, &portDesc, &oolDesc) == _NSMachPortDescriptorOOL &&
          oolDesc && oolDesc->address == expectedOolAddr && oolDesc->size == 4096, "mixed[1] ool");
    CHECK(_NSMachPortDescriptorIterNext(&iter, &portDesc, &oolDesc) == _NSMachPortDescriptorPort &&
          portDesc && portDesc->name == 0, "mixed[2] port 0");
    CHECK(_NSMachPortDescriptorIterNext(&iter, &portDesc, &oolDesc) == _NSMachPortDescriptorOOL &&
          oolDesc && oolDesc->address == 0 && oolDesc->size == 0, "mixed[3] ool 0");
    CHECK(_NSMachPortDescriptorIterNext(&iter, &portDesc, &oolDesc) == _NSMachPortDescriptorDone, "mixed done");

    /* Truncated mid-descriptor (after p1, keep 1 byte short of full o1). */
    size_t truncLen = sizeof(hdr) + sizeof(body) + sizeof(p1) + (sizeof(o1) - 1);
    CHECK(_NSMachPortDescriptorIterInit(&iter, buf, truncLen, &cap), "mid-desc init ok");
    CHECK(_NSMachPortDescriptorIterNext(&iter, &portDesc, &oolDesc) == _NSMachPortDescriptorPort, "mid-desc[0]");
    CHECK(_NSMachPortDescriptorIterNext(&iter, &portDesc, &oolDesc) == _NSMachPortDescriptorTruncated,
          "mid-desc[1] truncated");
    CHECK(_NSMachPortDescriptorIterNext(&iter, &portDesc, &oolDesc) == _NSMachPortDescriptorDone,
          "mid-desc stops after truncation");

    /* Count=2 with only 1 descriptor present. */
    body.msgh_descriptor_count = 2;
    memcpy(buf + sizeof(hdr), &body, sizeof(body));
    size_t shortCountLen = sizeof(hdr) + sizeof(body) + sizeof(p1);
    CHECK(_NSMachPortDescriptorIterInit(&iter, buf, shortCountLen, &cap), "short count init ok");
    CHECK(cap == 1, "short count cap clamped to 1");
    CHECK(_NSMachPortDescriptorIterNext(&iter, &portDesc, &oolDesc) == _NSMachPortDescriptorPort, "short[0]");
    CHECK(_NSMachPortDescriptorIterNext(&iter, &portDesc, &oolDesc) == _NSMachPortDescriptorTruncated,
          "short[1] truncated");

    /* 11-byte tail: one byte short of mach_msg_type_descriptor_t. */
    size_t partial11 = sizeof(hdr) + sizeof(body) + (sizeof(mach_msg_type_descriptor_t) - 1);
    CHECK(_NSMachPortDescriptorIterInit(&iter, buf, partial11, &cap), "partial11 init ok");
    CHECK(cap == 0, "partial11 cap == 0");
    CHECK(_NSMachPortDescriptorIterNext(&iter, &portDesc, &oolDesc) == _NSMachPortDescriptorTruncated,
          "partial11 truncated");

    /* Unknown descriptor followed by a valid port descriptor verifies stride alignment. */
    memset(buf, 0, sizeof(buf));
    body.msgh_descriptor_count = 2;
    mach_msg_descriptor_t unk;
    memset(&unk, 0, sizeof(unk));
    unk.type.type = 7;
    CHECK(((const unsigned char *)&unk)[11] == 7, "unknown type at byte 11");
    mach_msg_port_descriptor_t pAfter = { .name = 0x5555, .disposition = 17, .type = MACH_MSG_PORT_DESCRIPTOR };
    off = 0;
    memcpy(buf + off, &hdr, sizeof(hdr)); off += sizeof(hdr);
    memcpy(buf + off, &body, sizeof(body)); off += sizeof(body);
    memcpy(buf + off, &unk, sizeof(unk)); off += sizeof(unk);
    memcpy(buf + off, &pAfter, sizeof(pAfter)); off += sizeof(pAfter);
    CHECK(_NSMachPortDescriptorIterInit(&iter, buf, off, &cap), "unknown+port init ok");
    CHECK(_NSMachPortDescriptorIterNext(&iter, &portDesc, &oolDesc) == _NSMachPortDescriptorUnknown,
          "unknown+port[0] advances");
    CHECK(_NSMachPortDescriptorIterNext(&iter, &portDesc, &oolDesc) == _NSMachPortDescriptorPort &&
          portDesc && portDesc->name == 0x5555, "unknown+port[1] port 0x5555");
    CHECK(_NSMachPortDescriptorIterNext(&iter, &portDesc, &oolDesc) == _NSMachPortDescriptorDone,
          "unknown+port done");

    /* Unknown descriptor 1 byte short of mach_msg_descriptor_t is rejected as truncated. */
    body.msgh_descriptor_count = 1;
    off = 0;
    memcpy(buf + off, &hdr, sizeof(hdr)); off += sizeof(hdr);
    memcpy(buf + off, &body, sizeof(body)); off += sizeof(body);
    memcpy(buf + off, &unk, sizeof(unk) - 1); off += sizeof(unk) - 1;
    CHECK(_NSMachPortDescriptorIterInit(&iter, buf, off, &cap), "short unknown init ok");
    CHECK(_NSMachPortDescriptorIterNext(&iter, &portDesc, &oolDesc) == _NSMachPortDescriptorTruncated,
          "short unknown truncated");
}

int main(void)
{
    test_timeouts();
    test_parse_headers_and_simple();
    test_parse_mixed_and_truncation();
    return g_failures ? 1 : 0;
}
