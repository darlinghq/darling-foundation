//
//  NSPort.m
//  Foundation
//
//  Copyright (c) 2014 Apportable. All rights reserved.
//

#import <Foundation/NSPort.h>
#import <Foundation/NSException.h>
#import <Foundation/NSRunLoop.h>
#import <Foundation/NSNotification.h>
#import <Foundation/NSPortCoder.h>
#import <Foundation/NSPortMessage.h>
#import <Foundation/NSData.h>
#import "NSObjectInternal.h"
#import "NSDataInternal.h"
#import <CoreFoundation/CFRunLoop.h>
#import <CoreFoundation/CFMachPort.h>
#import <mach/mach_port.h>
#import <mach/vm_map.h>
#import <mach/mach_init.h>
#import <libkern/OSAtomic.h>
#include <stdint.h>

/* NSMACHPORT_HOST_TEST_BEGIN */
static BOOL _NSMachPortComputeSendTimeout(NSTimeInterval time, mach_msg_timeout_t *timeoutOut)
{
    if (!(time < (double)UINT32_MAX / 1000.0)) {
        *timeoutOut = MACH_MSG_TIMEOUT_NONE;
        return NO;
    }
    if (time <= 0.0) {
        *timeoutOut = 0;
        return YES;
    }
    double ms = time * 1000.0;
    if (ms >= (double)UINT32_MAX) {
        *timeoutOut = MACH_MSG_TIMEOUT_NONE;
        return NO;
    }
    *timeoutOut = (mach_msg_timeout_t)ms;
    return YES;
}

typedef enum {
    _NSMachPortDescriptorDone = 0,
    _NSMachPortDescriptorPort,
    _NSMachPortDescriptorOOL,
    _NSMachPortDescriptorUnknown,
    _NSMachPortDescriptorTruncated
} _NSMachPortDescriptorKind;

typedef struct {
    const char *cursor;
    const char *end;
    mach_msg_size_t remainingCount;
} _NSMachPortDescriptorIter;

static BOOL _NSMachPortDescriptorIterInit(
    _NSMachPortDescriptorIter *iter,
    const void *msg,
    size_t msgSize,
    mach_msg_size_t *capacityHintOut
)
{
    iter->cursor = NULL;
    iter->end = NULL;
    iter->remainingCount = 0;
    *capacityHintOut = 0;

    if (msg == NULL || msgSize < sizeof(mach_msg_header_t)) {
        return NO;
    }

    const mach_msg_header_t *header = (const mach_msg_header_t *)msg;
    if ((header->msgh_bits & MACH_MSGH_BITS_COMPLEX) == 0) {
        return YES;
    }

    if (msgSize < sizeof(mach_msg_header_t) + sizeof(mach_msg_body_t)) {
        return NO;
    }

    const mach_msg_body_t *body = (const mach_msg_body_t *)((const char *)msg + sizeof(mach_msg_header_t));
    const char *start = (const char *)msg + sizeof(mach_msg_header_t) + sizeof(mach_msg_body_t);
    const char *end = (const char *)msg + msgSize;
    size_t availBytes = (size_t)(end - start);
    size_t maxPossible = availBytes / sizeof(mach_msg_port_descriptor_t);
    mach_msg_size_t count = body->msgh_descriptor_count;

    iter->cursor = start;
    iter->end = end;
    iter->remainingCount = count;
    *capacityHintOut = (count > maxPossible) ? (mach_msg_size_t)maxPossible : count;
    return YES;
}

static _NSMachPortDescriptorKind _NSMachPortDescriptorIterNext(
    _NSMachPortDescriptorIter *iter,
    const mach_msg_port_descriptor_t **portOut,
    const mach_msg_ool_descriptor_t **oolOut
)
{
    *portOut = NULL;
    *oolOut = NULL;

    if (iter->remainingCount == 0) {
        return _NSMachPortDescriptorDone;
    }

    size_t avail = (size_t)(iter->end - iter->cursor);
    if (avail < sizeof(mach_msg_type_descriptor_t)) {
        iter->remainingCount = 0;
        return _NSMachPortDescriptorTruncated;
    }

    const mach_msg_type_descriptor_t *typeDesc = (const mach_msg_type_descriptor_t *)iter->cursor;
    if (typeDesc->type == MACH_MSG_PORT_DESCRIPTOR) {
        if (avail < sizeof(mach_msg_port_descriptor_t)) {
            iter->remainingCount = 0;
            return _NSMachPortDescriptorTruncated;
        }
        *portOut = (const mach_msg_port_descriptor_t *)iter->cursor;
        iter->cursor += sizeof(mach_msg_port_descriptor_t);
        iter->remainingCount--;
        return _NSMachPortDescriptorPort;
    }
    if (typeDesc->type == MACH_MSG_OOL_DESCRIPTOR) {
        if (avail < sizeof(mach_msg_ool_descriptor_t)) {
            iter->remainingCount = 0;
            return _NSMachPortDescriptorTruncated;
        }
        *oolOut = (const mach_msg_ool_descriptor_t *)iter->cursor;
        iter->cursor += sizeof(mach_msg_ool_descriptor_t);
        iter->remainingCount--;
        return _NSMachPortDescriptorOOL;
    }
    if (avail < sizeof(mach_msg_descriptor_t)) {
        iter->remainingCount = 0;
        return _NSMachPortDescriptorTruncated;
    }
    iter->cursor += sizeof(mach_msg_descriptor_t);
    iter->remainingCount--;
    return _NSMachPortDescriptorUnknown;
}
/* NSMACHPORT_HOST_TEST_END */

extern CFMachPortContext *_CFMachPortGetContext(CFMachPortRef mp);

@interface NSMachPort ()

- (BOOL) sendBeforeTime: (NSTimeInterval) time
             streamData: (void *) data
             components: (NSMutableArray *) components
                   from: (NSPort *) receivePort
                  msgid: (NSUInteger) msgID;

+ (BOOL) sendBeforeTime: (NSTimeInterval) time
             streamData: (void *) data
             components: (NSMutableArray *) components
                     to: (NSPort *) sendPort
                   from: (NSPort *) receivePort
                  msgid: (NSUInteger) msgID;
@end

const NSNotificationName NSPortDidBecomeInvalidNotification = @"NSPortDidBecomeInvalidNotification";

// The class itself lives in CoreFoundation, which is where macOS exports
// _OBJC_CLASS_$_NSPort from; this category supplies the implementation.
@implementation NSPort (NSPort)

+ (id)allocWithZone:(NSZone *)zone
{
    if (self == [NSPort class])
    {
        return [NSMachPort allocWithZone:zone];
    }
    else
    {
        return [super allocWithZone:zone];
    }
}

+ (NSPort *)port
{
    return [[[NSPort alloc] init] autorelease];
}

+ (id)portWithMachPort:(uint32_t)port
{
    return [[[self alloc] initWithMachPort:port] autorelease];
}

- (id)initWithMachPort:(uint32_t)port
 {
    NSRequestConcreteImplementation();
    [self release];
    return nil;
 }

- (void)invalidate
{
    NSRequestConcreteImplementation();
}

- (BOOL)isValid
{
    NSRequestConcreteImplementation();
    return NO;
}

- (void)setDelegate:(id <NSPortDelegate>)anObject
{
    NSRequestConcreteImplementation();
}

- (id <NSPortDelegate>)delegate
{
    NSRequestConcreteImplementation();
    return nil;
}

- (void)scheduleInRunLoop:(NSRunLoop *)runLoop forMode:(NSString *)mode
{
    NSRequestConcreteImplementation();
}

- (void)removeFromRunLoop:(NSRunLoop *)runLoop forMode:(NSString *)mode
{
    NSRequestConcreteImplementation();
}

- (NSUInteger)reservedSpaceLength
{
    return 0;
}

- (BOOL) sendBeforeDate: (NSDate *) limitDate
             components: (NSMutableArray *) components
                   from: (NSPort *) receivePort
               reserved: (NSUInteger) headerSpaceReserved
{
    NSRequestConcreteImplementation();
    return NO;
}

- (BOOL) sendBeforeDate: (NSDate *) limitDate
                  msgid: (NSUInteger) msgID
             components: (NSMutableArray *) components
                   from: (NSPort *) receivePort
               reserved: (NSUInteger) headerSpaceReserved
{
    NSRequestConcreteImplementation();
    return NO;
}

- (Class)classForCoder
{
    [NSException raise:NSInvalidArgumentException format:@"Cannot encode NSPorts"];
    return Nil;
}

- (id) replacementObjectForPortCoder: (NSPortCoder *) portCoder {
    return self;
}

- (void) addConnection: (NSConnection *) connection
             toRunLoop: (NSRunLoop *) runLoop
               forMode: (NSString *) mode
{
    [runLoop addPort: self forMode: mode];
}

- (void) removeConnection: (NSConnection *) connection
              fromRunLoop: (NSRunLoop *) runLoop
                  forMode: (NSString *) mode
{
    [runLoop removePort: self forMode: mode];
}

@end


// Like NSPort, the NSMachPort class is defined in CoreFoundation.
@implementation NSMachPort (NSMachPort)

+ (NSPort *) portWithMachPort: (uint32_t) machPort
{
    return [[[self alloc] initWithMachPort:machPort] autorelease];
}

+ (NSPort *) portWithMachPort: (uint32_t) machPort
                      options: (NSMachPortOptions) options
{
    return [[[self alloc] initWithMachPort: machPort options: options] autorelease];
}

- (id) init
{
    mach_port_name_t port;
    if (mach_port_allocate(mach_task_self(), MACH_PORT_RIGHT_RECEIVE, &port) != KERN_SUCCESS) {
        // Cannot call [self release], as self is not TFBed at this point.
        [super release];
        return nil;
    }
    if (mach_port_insert_right(mach_task_self(), port, port, MACH_MSG_TYPE_MAKE_SEND) != KERN_SUCCESS) {
        [super release];
        return nil;
    }
    return [self initWithMachPort: port];
}

- (id) initWithMachPort: (uint32_t) machPort
{
    NSMachPortOptions options = NSMachPortDeallocateSendRight | NSMachPortDeallocateReceiveRight;
    return [self initWithMachPort: machPort options: options];
}

- (void)setDelegate:(id <NSMachPortDelegate>)anObject
{
    if ([self class] != [NSMachPort class])
    {
        _delegate = anObject;
    }
    else if (CFMachPortIsValid((CFMachPortRef)self))
    {
        CFMachPortContext ctx = {0};
        CFMachPortGetContext((CFMachPortRef)self, &ctx);
        if (ctx.info != NULL)
        {
            *(id *)ctx.info = anObject;
        }
    }
}

- (id <NSMachPortDelegate>)delegate
{
    if ([self class] != [NSMachPort class])
    {
        return _delegate;
    }
    else if (CFMachPortIsValid((CFMachPortRef)self))
    {
        CFMachPortContext ctx = {0};
        CFMachPortGetContext((CFMachPortRef)self, &ctx);
        if (ctx.info != NULL)
        {
            return *(id *)ctx.info;
        }
    }
    return nil;
}

static void __NSFireMachPort(CFMachPortRef port, void *msg, CFIndex size, void *info)
{
    if (info == NULL)
    {
        return;
    }
    id<NSMachPortDelegate> delegate = *(id<NSMachPortDelegate> *) info;

    if ([delegate respondsToSelector: @selector(handleMachMessage:)])
    {
        [delegate handleMachMessage: msg];
        return;
    }
    if (![delegate respondsToSelector: @selector(handlePortMessage:)])
    {
        return;
    }
    if (msg == NULL || size < 0 || (size_t)size < sizeof(mach_msg_header_t))
    {
        NSLog(@"NSMachPort: truncated Mach message header");
        return;
    }

    const mach_msg_header_t *header = (const mach_msg_header_t *)msg;
    size_t msgSize = (size_t)size;
    if (header->msgh_size >= sizeof(mach_msg_header_t) && header->msgh_size < msgSize)
    {
        msgSize = header->msgh_size;
    }
    NSMachPort *receivePort = (header->msgh_local_port != MACH_PORT_NULL)
        ? (NSMachPort *)[NSMachPort portWithMachPort: header->msgh_local_port]
        : nil;
    NSMachPort *sendPort = (header->msgh_remote_port != MACH_PORT_NULL)
        ? (NSMachPort *)[NSMachPort portWithMachPort: header->msgh_remote_port]
        : nil;
    uint32_t msgid = header->msgh_id;

    _NSMachPortDescriptorIter iter;
    mach_msg_size_t capacityHint = 0;
    if (!_NSMachPortDescriptorIterInit(&iter, msg, msgSize, &capacityHint))
    {
        NSLog(@"NSMachPort: truncated Mach message body");
        return;
    }

    NSMutableArray *components = [NSMutableArray arrayWithCapacity: capacityHint];
    if ((header->msgh_bits & MACH_MSGH_BITS_COMPLEX) == 0)
    {
        if (msgSize > sizeof(mach_msg_header_t))
        {
            NSData *inlineData = [NSData dataWithBytes: (const char *)msg + sizeof(mach_msg_header_t)
                                                length: msgSize - sizeof(mach_msg_header_t)];
            if (inlineData != nil)
            {
                [components addObject: inlineData];
            }
        }
    }
    else
    {
        const mach_msg_port_descriptor_t *portDesc = NULL;
        const mach_msg_ool_descriptor_t *oolDesc = NULL;
        for (;;)
        {
            _NSMachPortDescriptorKind kind = _NSMachPortDescriptorIterNext(&iter, &portDesc, &oolDesc);
            if (kind == _NSMachPortDescriptorDone)
            {
                break;
            }
            if (kind == _NSMachPortDescriptorPort)
            {
                if (portDesc->name != MACH_PORT_NULL)
                {
                    NSMachPort *descPort = (NSMachPort *)[NSMachPort portWithMachPort: portDesc->name];
                    if (descPort != nil)
                    {
                        [components addObject: descPort];
                    }
                }
            }
            else if (kind == _NSMachPortDescriptorOOL)
            {
                if (oolDesc->size == 0)
                {
                    [components addObject: [NSData data]];
                }
                else if (oolDesc->address == NULL)
                {
                    NSLog(@"NSMachPort: ignoring NULL OOL descriptor with nonzero size");
                }
                else
                {
                    NSData *data = [[NSData alloc] initWithBytes: oolDesc->address
                                                          length: oolDesc->size
                                                            copy: NO
                                                    freeWhenDone: YES
                                                      bytesAreVM: YES];
                    if (data != nil)
                    {
                        [components addObject: data];
                        [data release];
                    }
                    else
                    {
                        vm_deallocate(mach_task_self(), (vm_address_t)oolDesc->address, oolDesc->size);
                    }
                }
            }
            else if (kind == _NSMachPortDescriptorUnknown)
            {
                NSLog(@"NSMachPort: cannot decode an object");
            }
            else
            {
                NSLog(@"NSMachPort: truncated Mach message descriptor");
                break;
            }
        }
    }

    NSPortMessage *portMessage = [[NSPortMessage alloc] initWithSendPort: sendPort
                                                             receivePort: receivePort
                                                              components: components];
    [portMessage setMsgid: msgid];
    [delegate handlePortMessage: portMessage];
    [portMessage release];
}

static void _NSPortDeathNotify(CFMachPortRef port, void *info) {
    [[NSNotificationCenter defaultCenter] postNotificationName: NSPortDidBecomeInvalidNotification
                                                        object: (NSMachPort *) port
                                                      userInfo: nil];
}

- (id) initWithMachPort: (uint32_t) machPort
                options: (NSMachPortOptions) options
{
    if ([self class] != [NSMachPort class]) {
        self = [super init];
        if (self) {
            _machPort = machPort;
            _flags = options;
        }
    } else {
        [self dealloc];
        // Now, the real plot twist: options are ignored,
        // and the port rights never get released.
        (void) options;

        id *delegateRef = (id *)calloc(1, sizeof(id));
        if (delegateRef == NULL) {
            return nil;
        }
        CFMachPortContext context = {
            0,
            delegateRef,
            NULL,
            (void (*)(const void *)) &free,
            NULL
        };
        Boolean shouldFreeInfo = false;
        self = (NSMachPort *) CFMachPortCreateWithPort(
            kCFAllocatorDefault,
            machPort,
            &__NSFireMachPort,
            &context,
            &shouldFreeInfo
        );
        if (shouldFreeInfo) {
            free(context.info);
        }
        if (self != nil) {
            CFMachPortSetInvalidationCallBack((CFMachPortRef) self, _NSPortDeathNotify);
        }
    }
    return self;
}

- (void) dealloc
{
    [super dealloc];
}

- (uint32_t) machPort
{
    if ([self class] != [NSMachPort class])
    {
        return _machPort;
    }
    else
    {
        return CFMachPortGetPort((CFMachPortRef)self);
    }
}

- (void) scheduleInRunLoop: (NSRunLoop *) runLoop forMode: (NSRunLoopMode) mode
{
    if ([self class] != [NSMachPort class])
    {
        NSRequestConcreteImplementation();
    }
    else
    {
        CFRunLoopSourceRef source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, (CFMachPortRef) self, 0);
        CFRunLoopAddSource([runLoop getCFRunLoop], source, (CFStringRef) mode);
        CFRelease(source);
    }
}

- (void) removeFromRunLoop: (NSRunLoop *) runLoop forMode: (NSRunLoopMode) mode
{
    if ([self class] != [NSMachPort class])
    {
        NSRequestConcreteImplementation();
    }
    else
    {
        CFRunLoopSourceRef source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, (CFMachPortRef) self, 0);
        CFRunLoopRemoveSource([runLoop getCFRunLoop], source, (CFStringRef) mode);
        CFRelease(source);
    }
}

- (void) invalidate
{
    BOOL invalidated = NO;
    if ([self class] != [NSMachPort class])
    {
        if (_machPort != 0)
        {
            [self setDelegate: nil];
            mach_port_deallocate(mach_task_self(), _machPort);
            _machPort = 0;
            invalidated = YES;
        }
    }
    else
    {
        if (CFMachPortIsValid((CFMachPortRef) self))
        {
            uint32_t mach_port = CFMachPortGetPort((CFMachPortRef) self);
            CFMachPortInvalidate((CFMachPortRef) self);
            mach_port_deallocate(0, mach_port);
            invalidated = YES;
        }
    }
    if (invalidated)
    {
        [[NSNotificationCenter defaultCenter] postNotificationName: NSPortDidBecomeInvalidNotification
                                                            object: self
                                                          userInfo: nil];
    }
}

- (BOOL) isValid
{
    if ([self class] != [NSMachPort class])
    {
        return _machPort != 0;
    }
    else
    {
        return CFMachPortIsValid((CFMachPortRef) self);
    }
}

- (BOOL) sendBeforeDate: (NSDate *) limitDate
             components: (NSMutableArray *) components
                   from: (NSPort *) receivePort
               reserved: (NSUInteger) headerSpaceReserved
{
    return [self sendBeforeTime: [limitDate timeIntervalSinceNow]
                     streamData: NULL
                     components: components
                           from: receivePort
                          msgid: 0];
}

- (BOOL) sendBeforeDate: (NSDate *) limitDate
                  msgid: (NSUInteger) msgID
             components: (NSMutableArray *) components
                   from: (NSPort *) receivePort
               reserved: (NSUInteger) headerSpaceReserved
{
    return [self sendBeforeTime: [limitDate timeIntervalSinceNow]
                     streamData: NULL
                     components: components
                           from: receivePort
                          msgid: msgID];
}

- (BOOL) sendBeforeTime: (NSTimeInterval) time
             streamData: (void *) data
             components: (NSMutableArray *) components
                   from: (NSPort *) receivePort
                  msgid: (NSUInteger) msgID {

    return [NSMachPort sendBeforeTime: time
                           streamData: data
                           components: components
                                   to: self
                                 from: receivePort
                                msgid: msgID];
}

+ (BOOL) sendBeforeTime: (NSTimeInterval) time
             streamData: (void *) data
             components: (NSMutableArray *) components
                     to: (NSPort*) sendPort
                   from: (NSPort *) receivePort
                  msgid: (NSUInteger) msgID
{
    NSUInteger count = [components count];

    struct {
        mach_msg_header_t header;
        mach_msg_body_t body;
        // mach_msg_descriptor_t descriptors[];
    } *message;
    if (count > (SIZE_MAX - sizeof(*message)) / sizeof(mach_msg_descriptor_t) ||
        sizeof(*message) + count * sizeof(mach_msg_descriptor_t) > UINT32_MAX) {
        [NSException raise: NSPortSendException
                    format: @"%s: message too large", __PRETTY_FUNCTION__];
        return NO;
    }
    size_t size = sizeof(*message) + count * sizeof(mach_msg_descriptor_t);
    message = calloc(1, size);
    if (message == NULL) {
        [NSException raise: NSPortSendException
                    format: @"%s: out of memory", __PRETTY_FUNCTION__];
        return NO;
    }

    mach_port_t remote_port = [(NSMachPort *) sendPort machPort];
    mach_port_t local_port = [(NSMachPort *) receivePort machPort];
    mach_msg_type_name_t reply_type_name = (local_port != MACH_PORT_NULL) ? MACH_MSG_TYPE_MAKE_SEND : 0;
    message->header.msgh_bits = MACH_MSGH_BITS(MACH_MSG_TYPE_COPY_SEND, reply_type_name) | MACH_MSGH_BITS_COMPLEX;
    message->header.msgh_remote_port = remote_port;
    message->header.msgh_local_port = local_port;
    message->header.msgh_id = msgID;

    mach_msg_size_t descriptorCount = 0;
    char *descriptor = (char *) (message + 1);
    for (NSUInteger i = 0; i < count; i++) {
        id component = [components objectAtIndex: i];
        if ([component respondsToSelector: @selector(machPort)]) {
            NSMachPort *port = (NSMachPort *) component;
            mach_msg_port_descriptor_t *port_descriptor = (mach_msg_port_descriptor_t *) descriptor;
            port_descriptor->name = [port machPort];
            port_descriptor->disposition = MACH_MSG_TYPE_COPY_SEND; // ???
            port_descriptor->type = MACH_MSG_PORT_DESCRIPTOR;
            descriptor += sizeof(mach_msg_port_descriptor_t);
            descriptorCount++;
        } else if ([component respondsToSelector: @selector(bytes)]) {
            NSData *data = (NSData *) component;
            NSUInteger dataLength = [data length];
            if (dataLength > UINT32_MAX) {
                free(message);
                [NSException raise: NSPortSendException
                            format: @"%s: data component too large", __PRETTY_FUNCTION__];
                return NO;
            }
            mach_msg_ool_descriptor_t *ool_descriptor = (mach_msg_ool_descriptor_t *) descriptor;
            ool_descriptor->address = (void *) [data bytes];
            ool_descriptor->size = (mach_msg_size_t)dataLength;
            ool_descriptor->deallocate = 0;
            ool_descriptor->copy = MACH_MSG_PHYSICAL_COPY;
            ool_descriptor->type = MACH_MSG_OOL_DESCRIPTOR;
            descriptor += sizeof(mach_msg_ool_descriptor_t);
            descriptorCount++;
        } else {
            NSLog(@"%s: cannot encode an object of type %@", __PRETTY_FUNCTION__, [component class]);
        }
    }
    message->body.msgh_descriptor_count = descriptorCount;
    mach_msg_size_t sendSize = (mach_msg_size_t)(descriptor - (char *)message);

    mach_msg_option_t options = MACH_SEND_MSG;
    mach_msg_timeout_t timeout = MACH_MSG_TIMEOUT_NONE;
    if (_NSMachPortComputeSendTimeout(time, &timeout)) {
        options |= MACH_SEND_TIMEOUT;
    }

    kern_return_t kr = mach_msg(
        &message->header,
        options,
        sendSize,
        0,
        MACH_PORT_NULL,
        timeout,
        MACH_PORT_NULL
    );
    free(message);

    switch (kr) {
        case MACH_MSG_SUCCESS:
             return YES;
        case MACH_SEND_TIMED_OUT:
             return NO;
        case MACH_SEND_INVALID_DEST:
            [NSException raise: NSInvalidSendPortException
                        format: @"%s: invalid send port", __PRETTY_FUNCTION__];
            return NO;
        case MACH_SEND_INVALID_REPLY:
            [NSException raise: NSInvalidReceivePortException
                        format: @"%s: invalid reply port", __PRETTY_FUNCTION__];
            return NO;
        default:
            [NSException raise: NSPortSendException
                        format: @"%s: mach_msg(): %s", __PRETTY_FUNCTION__, mach_error_string(kr)];
            return NO;
    }
}

- (void) addConnection: (NSConnection *) connection
             toRunLoop: (NSRunLoop *) runLoop
               forMode: (NSString *) mode
{
    if (runLoop) {
        [super addConnection: connection
                   toRunLoop: runLoop
                     forMode: mode];
        if (![self delegate]) {
            [self setDelegate: (id<NSPortDelegate>) connection];
        }
    }
}

// - (BOOL)isMemberOfClass:(Class)cls;
// - (BOOL)isKindOfClass:(Class)cls;

- (NSUInteger) retainCount
{
    if ([self class] != [NSMachPort class])
    {
        return _reserved + 1;
    }
    else
    {
        return CFGetRetainCount((CFTypeRef) self);
    }
}

- (BOOL)_tryRetain
{
    return NO;
}

- (BOOL)_isDeallocating
{
    return YES;
}

- (oneway void) release
{
    if ([self class] != [NSMachPort class])
    {
        if (OSAtomicDecrement32(&_reserved) == -1)
        {
            // This is here just in case the dealloc is somehow called on a base
            // class instance.
            [self invalidate];
            [self dealloc];
        }
    }
    else
    {
        CFRelease((CFTypeRef)self);
    }
}

- (id) retain
{
    if ([self class] != [NSMachPort class])
    {
        OSAtomicIncrement32(&_reserved);
        return self;
    } else {
        return (id) CFRetain((CFTypeRef) self);
    }
}

- (NSUInteger) hash
{
    if ([self class] != [NSMachPort class])
    {
        return (NSUInteger)_machPort;
    } else {
        return (NSUInteger) CFHash((CFTypeRef) self);
    }
}

- (BOOL) isEqual: (id) other
{
    if ([other isKindOfClass: [NSMachPort class]])
    {
        return [(NSMachPort *) other machPort] == [self machPort];
    }
    return NO;
}

- (unsigned long)_cfTypeID
{
    return CFMachPortGetTypeID();
}

@end


@implementation NSMessagePort

@end
