// Regression tests for NSValue / NSConcreteValue safety:
// - NULL objCType and NULL bytes validation in valueWithBytes:objCType:
// - Zero-size and large (> MAX_STACK) values in description, isEqualToValue:, hash, getValue:
// - NULL / zero-size / heap-path decoding in initWithCoder: (placeholder and base class)
// - NULL objCType subclass guards in hash, isEqual:, isEqualToValue:, encodeWithCoder:
// - encodeWithCoder: void* / zero-size exceptions and large-struct exception safety
// Build: clang nsvalue-vla-null-and-coding.m -framework Foundation (add -DDARLING=1 on Darling)
#import <Foundation/Foundation.h>
#include <stdio.h>
#include <string.h>

static int failures = 0;

static void expect(int cond, const char *name, int line)
{
    if (!cond)
    {
        printf("FAIL line %d: %s\n", line, name);
        failures++;
    }
}

#define EXPECT(cond, name) expect((cond), (name), __LINE__)

typedef struct {
    unsigned char bytes[2048];
} BigStruct;

@interface ScriptedValueCoder : NSCoder
{
    BOOL _keyed;
    const char *_typeStr;
    const void *_payload;
    NSUInteger _payloadLen;
    BOOL _throwOnValue;
}
- (id)initKeyed:(BOOL)keyed typeString:(const char *)typeStr payload:(const void *)payload length:(NSUInteger)len throwOnValue:(BOOL)throwOnValue;
@end

@implementation ScriptedValueCoder
- (id)initKeyed:(BOOL)keyed typeString:(const char *)typeStr payload:(const void *)payload length:(NSUInteger)len throwOnValue:(BOOL)throwOnValue
{
    self = [super init];
    if (self != nil)
    {
        _keyed = keyed;
        _typeStr = typeStr;
        _payload = payload;
        _payloadLen = len;
        _throwOnValue = throwOnValue;
    }
    return self;
}
- (BOOL)allowsKeyedCoding { return _keyed; }
- (BOOL)containsValueForKey:(NSString *)key
{
    (void)key;
    return NO;
}
- (void)decodeValueOfObjCType:(const char *)type at:(void *)data
{
    if (strcmp(type, @encode(char *)) == 0)
    {
        *(const char **)data = _typeStr;
        return;
    }
    if (_throwOnValue)
    {
        [NSException raise:NSGenericException format:@"intentional decode failure"];
    }
    if (_payload != NULL && _payloadLen > 0)
    {
        memcpy(data, _payload, _payloadLen);
    }
}
@end

@interface SubBigValue : NSValue
{
    BigStruct _s;
}
- (id)initWithBigStruct:(const BigStruct *)s;
@end

@implementation SubBigValue
- (id)initWithBigStruct:(const BigStruct *)s
{
    self = [super init];
    if (self != nil)
    {
        _s = *s;
    }
    return self;
}
- (const char *)objCType { return @encode(BigStruct); }
- (void)getValue:(void *)value { memcpy(value, &_s, sizeof(_s)); }
@end

@interface ZeroSubValue : NSValue
@end

@implementation ZeroSubValue
- (const char *)objCType { return "v"; }
- (void)getValue:(void *)value { (void)value; }
@end

@interface NullTypeSubValue : NSValue
@end

@implementation NullTypeSubValue
- (const char *)objCType { return NULL; }
- (void)getValue:(void *)value { (void)value; }
@end

@interface ThrowingSubValue : NSValue
@end

@implementation ThrowingSubValue
- (const char *)objCType { return @encode(BigStruct); }
- (void)getValue:(void *)value
{
    (void)value;
    [NSException raise:NSGenericException format:@"intentional getValue failure"];
}
@end

int main(void)
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];

    // 1. NULL objCType and NULL bytes with non-zero size raise NSInvalidArgumentException.
    int sample = 42;
    const char *nullType = NULL;
    const void *nullBytes = NULL;
    volatile int nullTypeCaught = 0;
    @try
    {
        (void)[NSValue valueWithBytes:&sample objCType:nullType];
    }
    @catch (NSException *ex)
    {
        if ([[ex name] isEqualToString:NSInvalidArgumentException])
        {
            nullTypeCaught = 1;
        }
    }
    EXPECT(nullTypeCaught == 1, "valueWithBytes:objCType:NULL raises NSInvalidArgumentException");

    volatile int nullBytesCaught = 0;
    @try
    {
        (void)[NSValue valueWithBytes:nullBytes objCType:@encode(int)];
    }
    @catch (NSException *ex)
    {
        if ([[ex name] isEqualToString:NSInvalidArgumentException])
        {
            nullBytesCaught = 1;
        }
    }
    EXPECT(nullBytesCaught == 1, "valueWithBytes:NULL objCType:int raises NSInvalidArgumentException");

    // 2. Zero-size NSValue (void encoding "v"): no stack OOB in description / isEqualToValue: / hash / getValue:.
    NSValue *zv1 = [NSValue valueWithBytes:&sample objCType:"v"];
    NSValue *zv2 = [NSValue valueWithBytes:&sample objCType:"v"];
    ZeroSubValue *zsub = [[[ZeroSubValue alloc] init] autorelease];
    EXPECT(zv1 != nil && zv2 != nil, "zero-size NSValue allocates cleanly");
    void *nullOut = NULL;
    [zv1 getValue:nullOut];
    EXPECT([zv1 isEqualToValue:zv2] && [zv1 isEqual:zv2], "two zero-size NSValues are equal");
    EXPECT([zv1 hash] == [zv2 hash] && [zv1 hash] == [zsub hash], "zero-size NSValue hashes match");
    EXPECT([zsub isEqualToValue:zv1] && [zv1 isEqualToValue:zsub], "zero-size subclass equals concrete value");
#if defined(__DARLING__) || defined(DARLING)
    NSValue *zvNull = [NSValue valueWithBytes:nullBytes objCType:"v"];
    EXPECT(zvNull != nil && [[zvNull description] isEqualToString:@"<>"], "zero-size NSConcreteValue description is <>");
    EXPECT([zvNull isEqualToValue:zv1], "zero-size NULL-bytes value equals zero-size value");
#else
    EXPECT([[zv1 description] length] > 0, "zero-size description is non-empty");
#endif

    // 3. Large (> MAX_STACK) NSValue: heap path in description, isEqualToValue:, hash, and subclass comparison.
    BigStruct b1;
    BigStruct b2;
    memset(&b1, 0xAB, sizeof(b1));
    memset(&b2, 0xAB, sizeof(b2));
    b2.bytes[2047] = 0xCD;

    NSValue *vb1 = [NSValue valueWithBytes:&b1 objCType:@encode(BigStruct)];
    NSValue *vb1Copy = [NSValue valueWithBytes:&b1 objCType:@encode(BigStruct)];
    NSValue *vb2 = [NSValue valueWithBytes:&b2 objCType:@encode(BigStruct)];
    SubBigValue *subBig1 = [[[SubBigValue alloc] initWithBigStruct:&b1] autorelease];
    SubBigValue *subBig2 = [[[SubBigValue alloc] initWithBigStruct:&b2] autorelease];

    EXPECT([vb1 isEqualToValue:vb1Copy] && ![vb1 isEqualToValue:vb2], "large NSConcreteValue equality works on heap");
    EXPECT([vb1 isEqualToValue:subBig1] && [subBig1 isEqualToValue:vb1], "large concrete/subclass equality matches");
    EXPECT(![vb1 isEqualToValue:subBig2] && ![subBig1 isEqualToValue:vb2], "large concrete/subclass inequality matches");
    EXPECT([vb1 hash] == [subBig1 hash], "large concrete/subclass hashes match");

    NSString *bigDesc = [vb1 description];
#if defined(__DARLING__) || defined(DARLING)
    // 2048 bytes -> 4096 hex chars + 511 spaces + '<' + '>' = 4609 chars.
    EXPECT(bigDesc != nil && [bigDesc length] == 4609 && [bigDesc hasPrefix:@"<abababab "] && [bigDesc hasSuffix:@" abababab>"],
        "large NSConcreteValue description formats cleanly on heap");
#else
    EXPECT(bigDesc != nil && [bigDesc length] > 0, "large NSValue description is non-empty");
#endif

    // 4. Custom subclass returning NULL objCType does not crash in hash/isEqual:/isEqualToValue:/encodeWithCoder:.
    NullTypeSubValue *nullSub1 = [[[NullTypeSubValue alloc] init] autorelease];
    NullTypeSubValue *nullSub2 = [[[NullTypeSubValue alloc] init] autorelease];
    EXPECT([nullSub1 hash] == 0, "NULL objCType subclass hash returns 0");
    EXPECT([nullSub1 isEqual:nullSub1] && [nullSub1 isEqualToValue:nullSub1], "NULL objCType self-equality is YES");
    EXPECT(![nullSub1 isEqual:nullSub2] && ![nullSub1 isEqualToValue:nullSub2], "NULL objCType distinct instances compare NO");
    EXPECT(![vb1 isEqual:nullSub1] && ![vb1 isEqualToValue:nullSub1], "concrete vs NULL objCType subclass compares NO");
    EXPECT(![subBig1 isEqual:nullSub1] && ![subBig1 isEqualToValue:nullSub1], "subclass vs NULL objCType compares NO");

    // 5. ScriptedValueCoder: NULL type, zero-size type, large heap decode, and throwing decode cleanup.
    ScriptedValueCoder *nullKeyed = [[[ScriptedValueCoder alloc] initKeyed:YES typeString:NULL payload:NULL length:0 throwOnValue:NO] autorelease];
    ScriptedValueCoder *nullUnkeyed = [[[ScriptedValueCoder alloc] initKeyed:NO typeString:NULL payload:NULL length:0 throwOnValue:NO] autorelease];
    ScriptedValueCoder *zeroKeyed = [[[ScriptedValueCoder alloc] initKeyed:YES typeString:"v" payload:NULL length:0 throwOnValue:NO] autorelease];
    ScriptedValueCoder *zeroUnkeyed = [[[ScriptedValueCoder alloc] initKeyed:NO typeString:"v" payload:NULL length:0 throwOnValue:NO] autorelease];
    ScriptedValueCoder *bigCoder = [[[ScriptedValueCoder alloc] initKeyed:NO typeString:@encode(BigStruct) payload:&b1 length:sizeof(b1) throwOnValue:NO] autorelease];
    ScriptedValueCoder *throwBigCoder = [[[ScriptedValueCoder alloc] initKeyed:NO typeString:@encode(BigStruct) payload:NULL length:0 throwOnValue:YES] autorelease];

    EXPECT([[[NSValue alloc] initWithCoder:nullKeyed] autorelease] == nil, "placeholder initWithCoder: NULL type returns nil");
    EXPECT([[[NSValue alloc] initWithCoder:nullUnkeyed] autorelease] == nil, "unkeyed placeholder initWithCoder: NULL type returns nil");
    EXPECT([[[NSValue alloc] initWithCoder:zeroKeyed] autorelease] == nil, "placeholder initWithCoder: zero-size type returns nil");
    EXPECT([[[ZeroSubValue alloc] initWithCoder:nullUnkeyed] autorelease] == nil, "base NSValue initWithCoder: NULL type returns nil");
    EXPECT([[[ZeroSubValue alloc] initWithCoder:zeroUnkeyed] autorelease] == nil, "base NSValue initWithCoder: zero-size type returns nil");

    NSValue *decodedBig = [[[NSValue alloc] initWithCoder:bigCoder] autorelease];
    EXPECT(decodedBig != nil && [decodedBig isEqualToValue:vb1], "heap-path initWithCoder: decodes large struct cleanly");

    volatile int throwDecodeCaught = 0;
    @try
    {
        (void)[[[NSValue alloc] initWithCoder:throwBigCoder] autorelease];
    }
    @catch (NSException *ex)
    {
        (void)ex;
        throwDecodeCaught = 1;
    }
    EXPECT(throwDecodeCaught == 1, "heap-path initWithCoder: propagates decode exception cleanly");

    // 6. encodeWithCoder: raises NSInvalidArgumentException for void *, NULL objCType, zero-size, and cleans up on throw.
    NSValue *ptrVal = [NSValue valueWithPointer:&sample];
    NSMutableData *buf = [NSMutableData data];
    NSKeyedArchiver *arch = [[[NSKeyedArchiver alloc] initForWritingWithMutableData:buf] autorelease];
    volatile int voidPtrCaught = 0;
    @try
    {
        [ptrVal encodeWithCoder:arch];
    }
    @catch (NSException *ex)
    {
        if ([[ex name] isEqualToString:NSInvalidArgumentException])
        {
            voidPtrCaught = 1;
        }
    }
    EXPECT(voidPtrCaught == 1, "encodeWithCoder: raises NSInvalidArgumentException for void *");

    volatile int nullEncCaught = 0;
    @try
    {
        [nullSub1 encodeWithCoder:arch];
    }
    @catch (NSException *ex)
    {
        if ([[ex name] isEqualToString:NSInvalidArgumentException])
        {
            nullEncCaught = 1;
        }
    }
    EXPECT(nullEncCaught == 1, "encodeWithCoder: raises NSInvalidArgumentException for NULL objCType");

    volatile int zeroEncCaught = 0;
    @try
    {
        [zsub encodeWithCoder:arch];
    }
    @catch (NSException *ex)
    {
        if ([[ex name] isEqualToString:NSInvalidArgumentException])
        {
            zeroEncCaught = 1;
        }
    }
    EXPECT(zeroEncCaught == 1, "encodeWithCoder: raises NSInvalidArgumentException for zero-size type");

    ThrowingSubValue *throwing = [[[ThrowingSubValue alloc] init] autorelease];
    volatile int throwEncodeCaught = 0;
    @try
    {
        [throwing encodeWithCoder:arch];
    }
    @catch (NSException *ex)
    {
        (void)ex;
        throwEncodeCaught = 1;
    }
    EXPECT(throwEncodeCaught == 1, "encodeWithCoder: propagates getValue: exception cleanly");

    volatile int throwEqCaught = 0;
    @try
    {
        (void)[vb1 isEqualToValue:throwing];
    }
    @catch (NSException *ex)
    {
        (void)ex;
        throwEqCaught = 1;
    }
    EXPECT(throwEqCaught == 1, "NSConcreteValue isEqualToValue: propagates exception cleanly");

    volatile int throwSubEqCaught = 0;
    @try
    {
        (void)[subBig1 isEqualToValue:throwing];
    }
    @catch (NSException *ex)
    {
        (void)ex;
        throwSubEqCaught = 1;
    }
    EXPECT(throwSubEqCaught == 1, "NSValue base isEqualToValue: propagates heap exception cleanly");

    volatile int throwHashCaught = 0;
    @try
    {
        (void)[throwing hash];
    }
    @catch (NSException *ex)
    {
        (void)ex;
        throwHashCaught = 1;
    }
    EXPECT(throwHashCaught == 1, "NSValue hash propagates exception cleanly");

    [pool drain];
    if (failures == 0)
    {
        puts("ALL PASSED");
        return 0;
    }
    printf("FAILED (%d)\n", failures);
    return 1;
}
