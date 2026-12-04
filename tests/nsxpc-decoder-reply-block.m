#import <Foundation/Foundation.h>
#import <xpc/xpc.h>
#include <stdio.h>
#include <string.h>
#include <math.h>

static int failures = 0;
#define CHECK(cond) do { \
    if (!(cond)) { \
        printf("FAIL line %d: %s\n", __LINE__, #cond); \
        failures++; \
    } \
} while (0)

@interface GenericBox : NSObject <NSSecureCoding>
@property (nonatomic, copy) NSString *first;
@property (nonatomic, copy) NSString *second;
@property (nonatomic, strong) NSNumber *f32;
@property (nonatomic, strong) NSNumber *f64;
@end

@implementation GenericBox
+ (BOOL)supportsSecureCoding { return YES; }
- (void)encodeWithCoder:(NSCoder *)coder {
    [coder encodeObject:self.first forKey:nil];
    [coder encodeObject:self.f32 forKey:@"f32"];
    [coder encodeObject:self.second forKey:nil];
    [coder encodeObject:self.f64 forKey:@"f64"];
}
- (instancetype)initWithCoder:(NSCoder *)coder {
    if ((self = [super init])) {
        _first = [[coder decodeObjectOfClass:[NSString class] forKey:nil] copy];
        _f32 = [[coder decodeObjectOfClass:[NSNumber class] forKey:@"f32"] retain];
        _second = [[coder decodeObjectOfClass:[NSString class] forKey:nil] copy];
        _f64 = [[coder decodeObjectOfClass:[NSNumber class] forKey:@"f64"] retain];
    }
    return self;
}
- (void)dealloc {
    [_first release];
    [_second release];
    [_f32 release];
    [_f64 release];
    [super dealloc];
}
@end

@protocol TestSvc
- (void)grantAccessClaim:(NSURL *)claim withReply:(void (^)(NSString *))reply;
- (void)pingWithReply:(void (^)(NSNumber *))reply;
- (void)middleFirst:(NSString *)a reply:(void (^)(NSString *))reply second:(NSNumber *)b;
- (void)echoBox:(GenericBox *)box withReply:(void (^)(GenericBox *))reply;
- (void)processItem:(id)item withReply:(void (^)(id))reply;
@end

@interface NSObject (NSXPCSPIForTest)
- (void)_encodeInvocation:(NSInvocation *)invocation isReply:(BOOL)isReply into:(xpc_object_t)dict;
- (void)_decodeMessageFromXPCObject:(xpc_object_t)object
          allowingSimpleMessageSend:(BOOL)allowSimple
                      outInvocation:(NSInvocation **)invocation
                       outArguments:(NSArray **)arguments
               outArgumentsMaxCount:(NSUInteger)maxCount
                 outMethodSignature:(NSMethodSignature **)signature
                        outSelector:(SEL *)selector
                          interface:(NSXPCInterface *)interface;
- (NSInvocation *)_decodeReplyFromXPCObject:(xpc_object_t)object
                                forSelector:(SEL)selector
                                  interface:(NSXPCInterface *)interface;
@end

static NSXPCInterface *makeInterface(void) {
    NSXPCInterface *iface = [NSXPCInterface interfaceWithProtocol:@protocol(TestSvc)];
    [iface setClasses:[NSSet setWithObject:[NSURL class]]
          forSelector:@selector(processItem:withReply:)
        argumentIndex:0
              ofReply:NO];
    [iface setClasses:[NSSet setWithObjects:[NSString class], [NSData class], nil]
          forSelector:@selector(processItem:withReply:)
        argumentIndex:0
              ofReply:YES];
    return iface;
}

static xpc_object_t encodeCall(SEL sel, void (^fill)(NSInvocation *inv), NSXPCInterface *iface) {
    NSMethodSignature *sig = [iface _methodSignatureForRemoteSelector:sel];
    NSInvocation *inv = [NSInvocation invocationWithMethodSignature:sig];
    [inv setSelector:sel];
    if (fill) fill(inv);
    id encoder = [[NSClassFromString(@"NSXPCEncoder") new] autorelease];
    xpc_object_t dict = xpc_dictionary_create(NULL, NULL, 0);
    [encoder _encodeInvocation:inv isReply:NO into:dict];
    return dict;
}

static NSInvocation *decodeRequest(xpc_object_t dict, NSXPCInterface *iface, SEL *outSel) {
    id decoder = [[NSClassFromString(@"NSXPCDecoder") new] autorelease];
    NSInvocation *inv = nil;
    [decoder _decodeMessageFromXPCObject:dict
               allowingSimpleMessageSend:NO
                           outInvocation:&inv
                            outArguments:NULL
                    outArgumentsMaxCount:0
                      outMethodSignature:NULL
                             outSelector:outSel
                               interface:iface];
    return inv;
}

static xpc_object_t makeWireMessage(const char *selName, const char *types, BOOL includeNullBlockSlot, BOOL nonNullBlockSlot) {
    uint8_t buf[256];
    size_t p = 0;
    memcpy(buf + p, "bplist16", 8); p += 8;

    buf[p++] = 0xa0;
    size_t rootEndPos = p;
    p += 8;

    size_t selLen = strlen(selName) + 1;
    buf[p++] = 0x70 | 0x0f;
    buf[p++] = 0x11;
    buf[p++] = (uint8_t)selLen;
    memcpy(buf + p, selName, selLen); p += selLen;

    size_t typLen = strlen(types) + 1;
    buf[p++] = 0x70 | 0x0f;
    buf[p++] = 0x11;
    buf[p++] = (uint8_t)typLen;
    memcpy(buf + p, types, typLen); p += typLen;

    buf[p++] = 0xa0;
    size_t argsEndPos = p;
    p += 8;

    const uint16_t alpha[] = {'a', 'l', 'p', 'h', 'a'};
    buf[p++] = 0x65;
    memcpy(buf + p, alpha, sizeof(alpha)); p += sizeof(alpha);

    if (includeNullBlockSlot) {
        buf[p++] = 0xe0;
    } else if (nonNullBlockSlot) {
        buf[p++] = 0x61;
        buf[p++] = 'x';
        buf[p++] = 0;
    }

    buf[p++] = 0x11;
    buf[p++] = 99;

    uint64_t argsEnd = (uint64_t)(p - 1);
    memcpy(buf + argsEndPos, &argsEnd, 8);

    uint64_t rootEnd = (uint64_t)(p - 1);
    memcpy(buf + rootEndPos, &rootEnd, 8);

    xpc_object_t msg = xpc_dictionary_create(NULL, NULL, 0);
    xpc_dictionary_set_data(msg, "root", buf, p);
    return msg;
}

static void testEncoderDecoderRoundTrips(void) {
    NSXPCInterface *iface = makeInterface();

    // 1. Trailing @? reply block: -grantAccessClaim:withReply:
    NSURL *claim = [NSURL URLWithString:@"https://example.com/claim"];
    xpc_object_t claimMsg = encodeCall(@selector(grantAccessClaim:withReply:), ^(NSInvocation *inv) {
        NSURL *c = claim;
        [inv setArgument:&c atIndex:2];
    }, iface);
    SEL outSel = NULL;
    NSInvocation *claimInv = decodeRequest(claimMsg, iface, &outSel);
    CHECK(claimInv != nil);
    CHECK(outSel == @selector(grantAccessClaim:withReply:));
    NSURL *decodedClaim = nil;
    id decodedReply = (id)0x1;
    [claimInv getArgument:&decodedClaim atIndex:2];
    [claimInv getArgument:&decodedReply atIndex:3];
    CHECK([decodedClaim isEqual:claim]);
    CHECK(decodedReply == nil);
    xpc_release(claimMsg);

    // 2. Zero non-block arguments with @?: -pingWithReply:
    xpc_object_t pingMsg = encodeCall(@selector(pingWithReply:), nil, iface);
    NSInvocation *pingInv = decodeRequest(pingMsg, iface, NULL);
    CHECK(pingInv != nil);
    xpc_release(pingMsg);

    // 3. Embedded @? reply block: -middleFirst:reply:second: (indices must not shift)
    xpc_object_t midMsg = encodeCall(@selector(middleFirst:reply:second:), ^(NSInvocation *inv) {
        NSString *s = @"hello";
        NSNumber *n = @42;
        [inv setArgument:&s atIndex:2];
        [inv setArgument:&n atIndex:4];
    }, iface);
    NSInvocation *midInv = decodeRequest(midMsg, iface, NULL);
    CHECK(midInv != nil);
    NSString *midS = nil;
    id midReply = (id)0x1;
    NSNumber *midN = nil;
    [midInv getArgument:&midS atIndex:2];
    [midInv getArgument:&midReply atIndex:3];
    [midInv getArgument:&midN atIndex:4];
    CHECK([midS isEqualToString:@"hello"]);
    CHECK(midReply == nil);
    CHECK([midN isEqualToNumber:@42]);
    xpc_release(midMsg);

    // 4. Generic nil-keyed coding + float32/float64 NSNumber round-trip through NSXPCEncoder/Decoder.
    GenericBox *box = [[GenericBox new] autorelease];
    box.first = @"one";
    box.second = @"two";
    box.f32 = [NSNumber numberWithFloat:3.5f];
    box.f64 = [NSNumber numberWithDouble:10.25];
    xpc_object_t boxMsg = encodeCall(@selector(echoBox:withReply:), ^(NSInvocation *inv) {
        GenericBox *b = box;
        [inv setArgument:&b atIndex:2];
    }, iface);
    NSInvocation *boxInv = decodeRequest(boxMsg, iface, NULL);
    CHECK(boxInv != nil);
    GenericBox *outBox = nil;
    [boxInv getArgument:&outBox atIndex:2];
    CHECK([outBox.first isEqualToString:@"one"]);
    CHECK([outBox.second isEqualToString:@"two"]);
    CHECK(fabsf([outBox.f32 floatValue] - 3.5f) < 1e-5f);
    CHECK(fabs([outBox.f64 doubleValue] - 10.25) < 1e-9);
    xpc_release(boxMsg);

    // 5. Request whitelist (ofReply:NO) vs reply whitelist (ofReply:YES).
    xpc_object_t okReq = encodeCall(@selector(processItem:withReply:), ^(NSInvocation *inv) {
        NSURL *u = [NSURL URLWithString:@"https://example.com/item"];
        [inv setArgument:&u atIndex:2];
    }, iface);
    NSInvocation *okReqInv = decodeRequest(okReq, iface, NULL);
    CHECK(okReqInv != nil);
    NSURL *decodedItem = nil;
    [okReqInv getArgument:&decodedItem atIndex:2];
    CHECK([decodedItem isEqual:[NSURL URLWithString:@"https://example.com/item"]]);
    xpc_release(okReq);

    // Disallowed class in request (NSData is allowed ONLY in reply, not in request).
    xpc_object_t badReq = encodeCall(@selector(processItem:withReply:), ^(NSInvocation *inv) {
        NSData *d = [NSData dataWithBytes:"abc" length:3];
        [inv setArgument:&d atIndex:2];
    }, iface);
    BOOL rejectedBadReq = NO;
    @try {
        (void)decodeRequest(badReq, iface, NULL);
    } @catch (NSException *ex) {
        rejectedBadReq = YES;
    }
    CHECK(rejectedBadReq);
    xpc_release(badReq);

    // Reply whitelist (ofReply:YES) accepts NSData in reply invocation.
    id repEnc = [[NSClassFromString(@"NSXPCEncoder") new] autorelease];
    NSMethodSignature *repSig = [iface replyBlockSignatureForSelector:@selector(processItem:withReply:)];
    NSInvocation *repSend = [NSInvocation invocationWithMethodSignature:repSig];
    NSData *repData = [NSData dataWithBytes:"xyz" length:3];
    [repSend setArgument:&repData atIndex:1];
    xpc_object_t repDict = xpc_dictionary_create(NULL, NULL, 0);
    [repEnc _encodeInvocation:repSend isReply:YES into:repDict];
    id repDec = [[NSClassFromString(@"NSXPCDecoder") new] autorelease];
    NSInvocation *repRecv = [repDec _decodeReplyFromXPCObject:repDict forSelector:@selector(processItem:withReply:) interface:iface];
    CHECK(repRecv != nil);
    NSData *repOut = nil;
    [repRecv getArgument:&repOut atIndex:1];
    CHECK([repOut isEqualToData:repData]);
    xpc_release(repDict);
}

static void testWireDecoderVariants(void) {
    NSXPCInterface *iface = makeInterface();

    // 1. Apple-style wire format (@? omitted).
    xpc_object_t appleMsg = makeWireMessage("middleFirst:reply:second:", "v32@0:8@16@?24@32", NO, NO);
    NSInvocation *inv1 = decodeRequest(appleMsg, iface, NULL);
    CHECK(inv1 != nil);
    NSString *argA = nil; id argReply = (id)0x1; NSNumber *argB = nil;
    [inv1 getArgument:&argA atIndex:2];
    [inv1 getArgument:&argReply atIndex:3];
    [inv1 getArgument:&argB atIndex:4];
    CHECK([argA isEqualToString:@"alpha"]);
    CHECK(argReply == nil);
    CHECK([argB isEqualToNumber:@99]);
    xpc_release(appleMsg);

    // 2. Legacy Darling-style wire format (NSXPC_NULL placeholder at @?).
    xpc_object_t legacyMsg = makeWireMessage("middleFirst:reply:second:", "v32@0:8@16@?24@32", YES, NO);
    NSInvocation *inv2 = decodeRequest(legacyMsg, iface, NULL);
    CHECK(inv2 != nil);
    NSString *argA2 = nil; id argReply2 = (id)0x1; NSNumber *argB2 = nil;
    [inv2 getArgument:&argA2 atIndex:2];
    [inv2 getArgument:&argReply2 atIndex:3];
    [inv2 getArgument:&argB2 atIndex:4];
    CHECK([argA2 isEqualToString:@"alpha"]);
    CHECK(argReply2 == nil);
    CHECK([argB2 isEqualToNumber:@99]);
    xpc_release(legacyMsg);

    // 3. Non-null payload in @? slot must raise.
    xpc_object_t badMsg = makeWireMessage("middleFirst:reply:second:", "v32@0:8@16@?24@32", NO, YES);
    BOOL threw = NO;
    @try {
        (void)decodeRequest(badMsg, iface, NULL);
    } @catch (NSException *ex) {
        threw = YES;
    }
    CHECK(threw);
    xpc_release(badMsg);

    // 4. Non-array arguments container (even for 0-non-block-arg selector pingWithReply:) must raise.
    uint8_t nonArrBuf[128];
    size_t np = 0;
    memcpy(nonArrBuf + np, "bplist16", 8); np += 8;
    nonArrBuf[np++] = 0xa0;
    size_t nRootEnd = np; np += 8;
    const char *pSel = "pingWithReply:";
    nonArrBuf[np++] = 0x70 | 0x0f; nonArrBuf[np++] = 0x11; nonArrBuf[np++] = (uint8_t)(strlen(pSel) + 1);
    memcpy(nonArrBuf + np, pSel, strlen(pSel) + 1); np += strlen(pSel) + 1;
    const char *pTyp = "v16@0:8@?16";
    nonArrBuf[np++] = 0x70 | 0x0f; nonArrBuf[np++] = 0x11; nonArrBuf[np++] = (uint8_t)(strlen(pTyp) + 1);
    memcpy(nonArrBuf + np, pTyp, strlen(pTyp) + 1); np += strlen(pTyp) + 1;
    nonArrBuf[np++] = 0xe0; // NSXPC_NULL instead of NSXPC_ARRAY
    uint64_t nEnd = (uint64_t)(np - 1);
    memcpy(nonArrBuf + nRootEnd, &nEnd, 8);
    xpc_object_t nonArrMsg = xpc_dictionary_create(NULL, NULL, 0);
    xpc_dictionary_set_data(nonArrMsg, "root", nonArrBuf, np);
    BOOL nonArrThrew = NO;
    @try {
        (void)decodeRequest(nonArrMsg, iface, NULL);
    } @catch (NSException *ex) {
        nonArrThrew = YES;
    }
    CHECK(nonArrThrew);
    xpc_release(nonArrMsg);

    // 5. Truncated root array (< 3 items) must raise.
    uint8_t truncBuf[64];
    size_t tp = 0;
    memcpy(truncBuf + tp, "bplist16", 8); tp += 8;
    truncBuf[tp++] = 0xa0;
    size_t tRootEnd = tp; tp += 8;
    truncBuf[tp++] = 0x70 | 0x0f; truncBuf[tp++] = 0x11; truncBuf[tp++] = (uint8_t)(strlen(pSel) + 1);
    memcpy(truncBuf + tp, pSel, strlen(pSel) + 1); tp += strlen(pSel) + 1;
    uint64_t tEnd = (uint64_t)(tp - 1);
    memcpy(truncBuf + tRootEnd, &tEnd, 8);
    xpc_object_t truncMsg = xpc_dictionary_create(NULL, NULL, 0);
    xpc_dictionary_set_data(truncMsg, "root", truncBuf, tp);
    BOOL truncThrew = NO;
    @try {
        (void)decodeRequest(truncMsg, iface, NULL);
    } @catch (NSException *ex) {
        truncThrew = YES;
    }
    CHECK(truncThrew);
    xpc_release(truncMsg);
}

int main(void) {
    @autoreleasepool {
        testEncoderDecoderRoundTrips();
        testWireDecoderVariants();

        if (failures == 0) {
            printf("PASS: NSXPCDecoder whitelist and reply block wire handling\n");
        }
        return failures == 0 ? 0 : 1;
    }
}
