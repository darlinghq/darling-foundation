// SPDX-License-Identifier: GPL-3.0-or-later
/* Runs the reply decoding path of src/NSXPCConnection.m against a mock connection, decoder and invocation: a reply
 * that does not decode must invalidate the connection and reach the error handler with NSXPCConnectionReplyInvalid,
 * and an exception from the caller's reply block must pass through. tests/nsxpc-invalid-reply-host.sh extracts the
 * code at build time. */
#include <objc/runtime.h>
#include <stdio.h>
#include <stdlib.h>

typedef long NSInteger;
typedef unsigned long NSUInteger;
typedef void *xpc_object_t;
id class_createInstance(Class, unsigned long);

__attribute__((objc_root_class))
@interface NSObject { Class isa; }
+ (id)alloc;
+ (id)new;
- (id)autorelease;
@end
@implementation NSObject
+ (id)alloc { return class_createInstance(self, 0); }
+ (id)new { return [self alloc]; }
- (id)autorelease { return self; }
@end

@interface NSString : NSObject
@end
@implementation NSString
@end
@interface NSConstantString : NSString { const char *chars; unsigned int length; }
@end
@implementation NSConstantString
@end

@interface NSException : NSObject
- (NSString *)name;
- (NSString *)reason;
@end
@implementation NSException
- (NSString *)name { return @"name"; }
- (NSString *)reason { return @"reason"; }
@end

@interface NSDictionary : NSObject
+ (id)dictionaryWithObjects:(const id *)objects forKeys:(const id *)keys count:(NSUInteger)count;
@end
@implementation NSDictionary
+ (id)dictionaryWithObjects:(const id *)objects forKeys:(const id *)keys count:(NSUInteger)count { return [self alloc]; }
@end

@interface NSError : NSObject { @public NSString *domain; NSInteger code; }
+ (id)errorWithDomain:(NSString *)d code:(NSInteger)c userInfo:(NSDictionary *)info;
@end
@implementation NSError
+ (id)errorWithDomain:(NSString *)d code:(NSInteger)c userInfo:(NSDictionary *)info {
    NSError *e = [self alloc]; e->domain = d; e->code = c; return e;
}
@end

static NSString *NSCocoaErrorDomain = @"NSCocoaErrorDomain";
static NSString *kCFErrorDescriptionKey = @"NSDescription";
enum { NSInvalidArgumentException_unused, NSXPCConnectionReplyInvalid = 4101 };
static NSString *NSInvalidArgumentException = @"NSInvalidArgumentException";

#define os_log_debug(...) ((void)0)
#define os_log_error(...) ((void)0)
#define nsxpc_get_log() 0
#define sel_getName(s) ""

static void *tsd;
#define __CFTSDKeyNSXPCCurrentConnection 0
static void *_CFGetTSD(int key) { return tsd; }
static void _CFSetTSD(int key, void *value, void *destructor) { tsd = value; }

/* what the decoder does, and what the reply block does */
static enum { GOOD, DECODER_RAISES, DECODER_NIL } reply_kind;
static int block_raises, invoked, invalidated, errors, cleanups;
static NSError *last_error;
static void *tsd_during_invoke;

@interface NSException (Raise)
+ (void)raise:(NSString *)name format:(NSString *)format, ...;
@end
@implementation NSException (Raise)
+ (void)raise:(NSString *)name format:(NSString *)format, ... { @throw [self alloc]; }
@end

@interface NSInvocation : NSObject
- (void)setTarget:(id)target;
- (void)invoke;
@end
@implementation NSInvocation
- (void)setTarget:(id)target {}
- (void)invoke {
    invoked++;
    tsd_during_invoke = tsd;
    if (block_raises) [NSException raise:NSInvalidArgumentException format:@"from the reply block"];
}
@end

@interface NSXPCDecoder : NSObject
- (void)setConnection:(id)connection;
- (NSInvocation *)_decodeReplyFromXPCObject:(xpc_object_t)object forSelector:(SEL)selector interface:(id)interface;
- (unsigned char)_bplistVersion;
@end
@implementation NSXPCDecoder
- (void)setConnection:(id)connection {}
- (NSInvocation *)_decodeReplyFromXPCObject:(xpc_object_t)object forSelector:(SEL)selector interface:(id)interface {
    if (reply_kind == DECODER_RAISES) [NSException raise:NSInvalidArgumentException format:@"bad reply"];
    return reply_kind == DECODER_NIL ? nil : [NSInvocation new];
}
- (unsigned char)_bplistVersion { return '7'; }
@end

@interface _NSXPCConnectionExpectedReplyInfo : NSObject
@property (assign) id replyBlock;
@property (assign) void (^errorBlock)(NSError *);
@property (assign) void (^cleanupBlock)(void);
@property (assign) SEL selector;
@property (assign) id interface;
@end
@implementation _NSXPCConnectionExpectedReplyInfo
@synthesize replyBlock, errorBlock, cleanupBlock, selector, interface;
@end

@interface NSXPCConnection : NSObject
- (void)invalidate;
- (void)_setPeerBplistVersion:(unsigned char)version;
@end
@interface NSXPCConnection (Reply)
- (void)_decodeAndInvokeReplyBlockWithEvent:(xpc_object_t)event sequence:(NSUInteger)sequence replyInfo:(_NSXPCConnectionExpectedReplyInfo *)replyInfo;
@end
@implementation NSXPCConnection
- (void)invalidate { invalidated++; }
- (void)_setPeerBplistVersion:(unsigned char)version {}
@end

#include METHODS_INC

static int failures;
static void run(const char *name, int kind, int raises, int want_invoked, int want_failed) {
    static int outer;
    NSXPCConnection *connection = [NSXPCConnection new];
    _NSXPCConnectionExpectedReplyInfo *info = [_NSXPCConnectionExpectedReplyInfo new];
    int escaped = 0, ok;

    reply_kind = kind; block_raises = raises;
    invoked = invalidated = errors = cleanups = 0;
    last_error = nil; tsd = &outer; tsd_during_invoke = NULL;
    info.errorBlock = ^(NSError *error) { errors++; last_error = error; };
    info.cleanupBlock = ^{ cleanups++; };

    @try {
        [connection _decodeAndInvokeReplyBlockWithEvent:NULL sequence:1 replyInfo:info];
    } @catch (NSException *e) {
        escaped = 1;
    }

    ok = escaped == raises && invoked == want_invoked && invalidated == want_failed && errors == want_failed
        && cleanups == 1 && tsd == &outer && (!want_invoked || tsd_during_invoke == connection)
        && (!want_failed || (last_error->code == NSXPCConnectionReplyInvalid && last_error->domain == NSCocoaErrorDomain));
    printf("%s %s: escaped=%d invoked=%d invalidated=%d errors=%d cleanups=%d tsd_restored=%d\n", ok ? "PASS" : "FAIL",
           name, escaped, invoked, invalidated, errors, cleanups, tsd == &outer);
    failures += !ok;
}

int main(void) {
    run("good reply", GOOD, 0, 1, 0);
    run("decoder raises", DECODER_RAISES, 0, 0, 1);
    run("decoder returns nil", DECODER_NIL, 0, 0, 1);
    run("reply block raises", GOOD, 1, 1, 0);
    return failures != 0;
}
