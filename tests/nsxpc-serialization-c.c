#define CF_PRIVATE
#define YES 1
#define NO 0
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <math.h>
#include <CoreFoundation/CoreFoundation.h>

#include "../src/NSXPCSerialization.c"

extern void *objc_autoreleasePoolPush(void);
extern void objc_autoreleasePoolPop(void *pool);

static int failures = 0;
#define CHECK(cond) do { \
    if (!(cond)) { \
        printf("FAIL line %d: %s\n", __LINE__, #cond); \
        failures++; \
    } \
} while (0)

int main(void) {
    void *pool = objc_autoreleasePoolPush();
    struct NSXPCSerializer ser;
    unsigned char buf[512];
    _NSXPCSerializationStartWrite(&ser, buf, sizeof(buf));
    _NSXPCSerializationStartDictionaryWrite(&ser);

    float f32In = 3.25f;
    CFNumberRef cfF32 = CFNumberCreate(NULL, kCFNumberFloat32Type, &f32In);
    _NSXPCSerializationAddNull(&ser);
    _NSXPCSerializationAddNumber(&ser, cfF32);
    CFRelease(cfF32);

    _NSXPCSerializationAddASCIIString(&ser, "named", 5);
    _NSXPCSerializationAddASCIIString(&ser, "skipme", 6);

    double f64In = -42.125;
    CFNumberRef cfF64 = CFNumberCreate(NULL, kCFNumberFloat64Type, &f64In);
    _NSXPCSerializationAddNull(&ser);
    _NSXPCSerializationAddNumber(&ser, cfF64);
    CFRelease(cfF64);

    _NSXPCSerializationAddNull(&ser);
    _NSXPCSerializationAddASCIIString(&ser, "third", 5);

    _NSXPCSerializationEndDictionaryWrite(&ser);

    xpc_object_t msg = _NSXPCSerializationCreateWriteData(&ser);
    xpc_object_t dict = xpc_dictionary_create(NULL, NULL, 0);
    xpc_dictionary_set_value(dict, "root", msg);
    xpc_release(msg);

    struct NSXPCDeserializer deser;
    struct NSXPCObject root;
    CHECK(_NSXPCSerializationStartRead(dict, &deser, &root));

    struct NSXPCObject val0 = {0}, val1 = {0}, val2 = {0}, val3 = {0};
    CHECK(_NSXPCSerializationCreateObjectInDictionaryForGenericKey(&deser, &root, 0, &val0));
    CHECK(_NSXPCSerializationCreateObjectInDictionaryForGenericKey(&deser, &root, 1, &val1));
    CHECK(_NSXPCSerializationCreateObjectInDictionaryForGenericKey(&deser, &root, 2, &val2));
    CHECK(!_NSXPCSerializationCreateObjectInDictionaryForGenericKey(&deser, &root, 3, &val3));

    CFNumberRef outF32 = _NSXPCSerializationNumberForObject(&deser, &val0);
    float f32Out = 0.0f;
    CHECK(outF32 != NULL);
    CHECK(CFNumberGetValue(outF32, kCFNumberFloat32Type, &f32Out));
    CHECK(fabsf(f32Out - f32In) < 1e-6f);

    CFNumberRef outF64 = _NSXPCSerializationNumberForObject(&deser, &val1);
    double f64Out = 0.0;
    CHECK(outF64 != NULL);
    CHECK(CFNumberGetValue(outF64, kCFNumberFloat64Type, &f64Out));
    CHECK(fabs(f64Out - f64In) < 1e-12);

    const char *s2 = _NSXPCSerializationASCIIStringForObject(&deser, &val2);
    CHECK(s2 != NULL && strcmp(s2, "third") == 0);

    xpc_release(dict);
    objc_autoreleasePoolPop(pool);

    if (failures == 0) {
        printf("PASS: NSXPCSerialization float32/float64 numbers and generic NULL-key lookup\n");
    }
    return failures == 0 ? 0 : 1;
}
