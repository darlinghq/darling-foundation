//
//  NSNetServices.m
//  Foundation
//
//  Copyright (c) 2014 Apportable. All rights reserved.
//

#import <Foundation/NSNetServices.h>
#import <Foundation/NSLegacyIvarAccess.h>
#import <Foundation/NSException.h>
#import <Foundation/NSArray.h>
#import <Foundation/NSRunLoop.h>
#import <Foundation/NSData.h>
#import <Foundation/NSDictionary.h>
#import <Foundation/NSValue.h>
#import <Foundation/NSString.h>
#import <Foundation/NSObjCRuntime.h>
#import <CFNetwork/CFNetServices.h>
#import <objc/objc-internal.h>

NSString * const NSNetServicesErrorCode = @"NSNetServicesErrorCode";
NSString * const NSNetServicesErrorDomain = @"NSNetServicesErrorDomain";

#warning TODO: Move this to CFSocketStream.h
extern void CFStreamCreatePairWithSocketToNetService(CFAllocatorRef alloc, CFNetServiceRef service, CFReadStreamRef *readStream, CFWriteStreamRef *writeStream);

// Private to CFNetwork, which declares the same (CFNetServices.c): a successful registration and the end of a
// resolve that found addresses.
enum {
    _kCFNetServiceEventRegistered = 1,
    _kCFNetServiceEventResolveFinished = 2,
};
typedef void (*_CFNetServiceEventCallBack)(CFNetServiceRef service, CFIndex event, void *info);
extern void _CFNetServiceSetEventCallBack(CFNetServiceRef service, _CFNetServiceEventCallBack callback);

static const NSTimeInterval NSNetServiceDefaultTimeout = 5.0; // TODO: verify this

typedef NS_ENUM(NSInteger, NSNetServiceActivity) {
    NSNetServiceIdle,
    NSNetServicePublishing,
    NSNetServiceResolving,
};

// A failure without a documented code is the unknown error.
static NSDictionary *_netServicesErrorDictionary(const CFStreamError *error)
{
    NSInteger code = NSNetServicesUnknownError;
    if (error->domain == kCFStreamErrorDomainNetServices
        && error->error >= NSNetServicesTimeoutError && error->error <= NSNetServicesUnknownError)
    {
        code = error->error;
    }
    CFIndex domain = error->domain != 0 ? error->domain : kCFStreamErrorDomainNetServices;
    // No literals or boxed expressions: the PowerPC slice is built without them
    return [NSDictionary dictionaryWithObjectsAndKeys:[NSNumber numberWithInteger:code], NSNetServicesErrorCode,
            [NSNumber numberWithInteger:domain], NSNetServicesErrorDomain, nil];
}

// What CFNetwork calls back with: it outlives the service or browser, which another thread may release at any time
CF_PRIVATE
@interface NSNetServicesWeakReference : NSObject {
    id _object;
}
+ (id)referenceTo:(id)object;
- (id)newObject; // retained, or nil once the object is going away
@end

@implementation NSNetServicesWeakReference

+ (id)referenceTo:(id)object
{
    NSNetServicesWeakReference *reference = [[[self alloc] init] autorelease];
    objc_storeWeak(&reference->_object, object);
    return reference;
}

- (id)newObject
{
    return objc_loadWeakRetained(&_object);
}

- (void)dealloc
{
    objc_storeWeak(&_object, nil);
    [super dealloc];
}

@end

static CFNetServiceClientContext _netServicesContext(id object)
{
    CFNetServiceClientContext context = {
        .version = 0,
        .info = [NSNetServicesWeakReference referenceTo:object],
        .retain = CFRetain,
        .release = CFRelease,
    };
    return context;
}

CF_PRIVATE
@interface NSNetServicesInternal : NSObject {
    BOOL _includesPeerToPeer;
    NSMutableArray *_monitors;
    NSObject *_listener;
    NSNetServiceActivity _activity;
}

@property (retain) NSMutableArray *monitors;
@property NSNetServiceActivity activity;

@property BOOL includesPeerToPeer;

- (void)setListener:(NSObject *)listener;
- (NSObject *)listener;
- (void)dealloc;

@end

@implementation NSNetServicesInternal

@synthesize monitors = _monitors;
@synthesize includesPeerToPeer = _includesPeerToPeer;
@synthesize activity = _activity;

- (void)setListener:(NSObject *)listener
{
    if (_listener != listener)
    {
        _listener = [listener retain];
    }
}

- (NSObject *)listener
{
    return _listener;
}

- (void)dealloc
{
    [_listener release];
    [_monitors release];
    [super dealloc];
}

@end

@interface NSNetService ()

- (CFNetServiceRef)_internalNetService;
- (void)_scheduleInDefaultRunLoopForMode:(CFStringRef)mode;
- (void)publishWithServer:(NSNetServiceOptions)options;
- (void)_internal_publishWithOptions:(NSNetServiceOptions)options;
- (NSArray *)_monitors;
- (void)_dispatchCallBackWithError:(CFStreamError *)error;
- (void)_dispatchEvent:(CFIndex)event;
- (BOOL)_beginActivity:(NSNetServiceActivity)activity error:(CFStreamError *)error;
- (void)_endActivity;
- (void)_reportFailureOfActivity:(NSNetServiceActivity)activity error:(const CFStreamError *)error;

@end

@implementation NSNetService

- (BOOL)includesPeerToPeer
{
    return [_reserved includesPeerToPeer];
}

- (void)setIncludesPeerToPeer:(BOOL)includesPeerToPeer
{
    // The DNS-SD backend offers ordinary interface discovery only.
    [_reserved setIncludesPeerToPeer:includesPeerToPeer];
}

+ (NSDictionary *)dictionaryFromTXTRecordData:(NSData *)txtData
{
    if (txtData == nil)
    {
        [NSException raise:NSInvalidArgumentException format:@"TXT record data cannot be nil"];
        return nil;
    }
    
    // The documentation has an assertion here, but the data comes from other machines: an empty record is nil and a truncated one
    // an empty dictionary, as CFNetService parses them
    NSDictionary *dict = (NSDictionary *)CFNetServiceCreateDictionaryWithTXTData(kCFAllocatorDefault, (CFDataRef)txtData);
    return [dict autorelease];
}

+ (NSData *)dataFromTXTRecordDictionary:(NSDictionary *)txtDictionary
{
    if (txtDictionary == nil)
    {
        [NSException raise:NSInvalidArgumentException format:@"txt record dictionary cannot be nil"];
        return nil;
    }
    
    NSData *data = (NSData *)CFNetServiceCreateTXTDataWithDictionary(kCFAllocatorDefault, (CFDictionaryRef)txtDictionary);
    return [data autorelease];
}

static void _netServiceMonitorCallBack(CFNetServiceMonitorRef theMonitor, CFNetServiceRef theService, CFNetServiceMonitorType typeInfo, CFDataRef rdata, CFStreamError *error, void *info) {
    NSNetService *service = [(NSNetServicesWeakReference *)info newObject];
    id delegate = [service delegate];
    if ([delegate respondsToSelector:@selector(netService:didUpdateTXTRecordData:)])
    {
        [delegate netService:service didUpdateTXTRecordData:(NSData *)rdata];
    }
    [service release];
}

- (id)initWithDomain:(NSString *)domain type:(NSString *)type name:(NSString *)name port:(int)port
{
    self = [super init];
    
    if (self)
    {
        _netService = CFNetServiceCreate(kCFAllocatorDefault, (CFStringRef)domain, (CFStringRef)type, (CFStringRef)name, port);
        _reserved = [[NSNetServicesInternal alloc] init];
        NSMutableArray *monitors = [[NSMutableArray alloc] init];
        _reserved.monitors = monitors;
        [monitors release];
        CFNetServiceClientContext ctx = _netServicesContext(self);
        CFNetServiceMonitorRef monitor = CFNetServiceMonitorCreate(kCFAllocatorDefault, _netService, _netServiceMonitorCallBack, &ctx);
        if (monitor != NULL)
        {
            [monitors addObject:(id)monitor];
            CFRelease(monitor);
        }
        [self _scheduleInDefaultRunLoopForMode:kCFRunLoopCommonModes];
    }
    
    return self;
}

- (id)initWithDomain:(NSString *)domain type:(NSString *)type name:(NSString *)name
{
    return [self initWithDomain:domain type:type name:name port:-1];
}

- (void)dealloc
{
    if (_netService)
    {
        if (_reserved.activity != NSNetServiceIdle)
        {
            [self _endActivity];
        }
        CFRelease(_netService);
    }
    [_reserved release];
    [super dealloc];
}

- (id <NSNetServiceDelegate>)delegate
{
    return _delegate;
}

- (void)setDelegate:(id <NSNetServiceDelegate>)delegate
{
    _delegate = delegate;
}

- (void)scheduleInRunLoop:(NSRunLoop *)aRunLoop forMode:(NSString *)mode
{
    CFRunLoopRef rl = [aRunLoop getCFRunLoop];
    CFNetServiceScheduleWithRunLoop([self _internalNetService], rl, (CFStringRef)mode);
    for (id monitor in _reserved.monitors)
    {
        CFNetServiceMonitorScheduleWithRunLoop((CFNetServiceMonitorRef)monitor, rl, (CFStringRef)mode);
    }
}

- (void)removeFromRunLoop:(NSRunLoop *)aRunLoop forMode:(NSString *)mode
{
    CFRunLoopRef rl = [aRunLoop getCFRunLoop];
    CFNetServiceUnscheduleFromRunLoop([self _internalNetService], rl, (CFStringRef)mode);
    for (id monitor in _reserved.monitors)
    {
        CFNetServiceMonitorUnscheduleFromRunLoop((CFNetServiceMonitorRef)monitor, rl, (CFStringRef)mode);
    }
}

- (NSString *)domain
{
    if (_netService)
    {
        return (NSString *)CFNetServiceGetDomain([self _internalNetService]);
    }
    else
    {
        return nil;
    }
}

- (NSString *)type
{
    if (_netService)
    {
        return (NSString *)CFNetServiceGetType([self _internalNetService]);
    }
    else
    {
        return nil;
    }
}

- (NSString *)name
{
    if (_netService)
    {
        return (NSString *)CFNetServiceGetName([self _internalNetService]);
    }
    else
    {
        return nil;
    }
}

- (NSArray *)addresses
{

    if (_netService)
    {
        NSArray *array = (NSArray *)CFNetServiceGetAddressing([self _internalNetService]);
        return array != nil ? [[array copy] autorelease] : [NSArray array];
    }
    else
    {
        return [NSArray array];
    }
}

- (NSInteger)port
{
    if (_netService)
    {
        return CFNetServiceGetPortNumber(_netService);
    }
    else
    {
        return -1;
    }
}

- (void)publish
{
    [self publishWithOptions:[[self name] isEqual:@""] ? NSNetServiceNoAutoRename : 0];
}

- (void)publishWithOptions:(NSNetServiceOptions)options
{
    if ((options & 0x2) != 0)
    {
        [self publishWithServer:options];
    }
    else
    {
        [self _internal_publishWithOptions:options];
    }
}

- (void)resolve
{
    [self resolveWithTimeout:NSNetServiceDefaultTimeout];
}

- (void)stop
{
    // Only what is running ends, and only once: a stop from one of the end messages says nothing
    if (_reserved.activity == NSNetServiceIdle)
    {
        return;
    }
    [self _endActivity];
    if ([_delegate respondsToSelector:@selector(netServiceDidStop:)])
    {
        [_delegate netServiceDidStop:self];
    }
}

- (NSString *)hostName
{
    if (_netService)
    {
        return (NSString *)CFNetServiceGetTargetHost([self _internalNetService]);
    }
    else
    {
        return nil;
    }
}

static void _netServiceDispatchCallBack(CFNetServiceRef theService, CFStreamError *error, void *info)
{
    NSNetService *service = [(NSNetServicesWeakReference *)info newObject];
    [service _dispatchCallBackWithError:error];
    [service release];
}

static void _netServiceEventCallBack(CFNetServiceRef theService, CFIndex event, void *info)
{
    NSNetService *service = [(NSNetServicesWeakReference *)info newObject];
    [service _dispatchEvent:event];
    [service release];
}

- (void)resolveWithTimeout:(NSTimeInterval)timeout
{
    CFStreamError error = { 0, 0 };
    if (![self _beginActivity:NSNetServiceResolving error:&error])
    {
        [self _reportFailureOfActivity:NSNetServiceResolving error:&error];
    }
    else if (CFNetServiceResolveWithTimeout([self _internalNetService], timeout, &error))
    {
        if ([_delegate respondsToSelector:@selector(netServiceWillResolve:)])
        {
            [_delegate netServiceWillResolve:self];
        }
    }
    else
    {
        [self _endActivity];
        [self _reportFailureOfActivity:NSNetServiceResolving error:&error];
    }
}

- (BOOL)getInputStream:(out __strong NSInputStream **)inputStream outputStream:(out __strong NSOutputStream **)outputStream
{
    id delegate = [[self delegate] retain];
    CFStreamCreatePairWithSocketToNetService(kCFAllocatorDefault, [self _internalNetService], (CFReadStreamRef *)inputStream, (CFWriteStreamRef *)outputStream);
    [self setDelegate:delegate];
    [delegate release];
    if (inputStream != NULL && outputStream != NULL)
    {
        return (*inputStream != NULL) && (*outputStream != NULL);
    }
    else if (inputStream != NULL)
    {
        return *inputStream != NULL;
    }
    else if (outputStream != NULL)
    {
        return *outputStream != NULL;
    }
    return YES;
}

- (BOOL)setTXTRecordData:(NSData *)recordData
{
    return CFNetServiceSetTXTData([self _internalNetService], (CFDataRef)recordData);
}

- (NSData *)TXTRecordData
{
    NSData *data = (NSData *)CFNetServiceGetTXTData([self _internalNetService]);
    return data != nil ? [NSData dataWithData:data] : nil;
}

- (void)startMonitoring
{
    static BOOL logged;
    if (!logged)
    {
        logged = YES;
        NSLog(@"-[NSNetService startMonitoring]: TXT record monitoring is not supported");
    }
}

- (void)stopMonitoring
{
    for (id monitor in [self _monitors])
    {
        CFNetServiceMonitorStop((CFNetServiceMonitorRef)monitor, NULL);
    }
}

// A browser reports a removal with a new object, which has to match the one it reported before.
- (BOOL)isEqual:(id)other
{
    if (other == self)
    {
        return YES;
    }
    return [other isKindOfClass:[NSNetService class]] && [[self name] isEqual:[other name]]
        && [[self type] isEqual:[other type]] && [[self domain] isEqual:[other domain]];
}

// Without the name, which a publish may change while the object is in a set
- (NSUInteger)hash
{
    return [[self type] hash] ^ [[self domain] hash];
}

#pragma mark - Internal/Private methods

- (CFNetServiceRef)_internalNetService
{
    return _netService;
}

- (void)_scheduleInDefaultRunLoopForMode:(CFStringRef)mode
{
    CFRunLoopRef rl = CFRunLoopGetCurrent();
    CFNetServiceScheduleWithRunLoop([self _internalNetService], rl, mode);
    for (id monitor in _reserved.monitors)
    {
        CFNetServiceMonitorScheduleWithRunLoop((CFNetServiceMonitorRef)monitor, rl, mode);
    }
}

- (void)publishWithServer:(NSNetServiceOptions)options
{
    // Listening for connections is not implemented; it is for TCP only
    CFStreamError error = { kCFStreamErrorDomainNetServices, NSNetServicesUnknownError };
    NSString *type = [self type];
    if (![type hasSuffix:@"_tcp"] && ![type hasSuffix:@"_tcp."])
    {
        error.error = NSNetServicesBadArgumentError;
    }
    [self _reportFailureOfActivity:NSNetServicePublishing error:&error];
}

- (void)_internal_publishWithOptions:(NSNetServiceOptions)options
{
    CFStreamError error = { 0, 0 };
    if (![self _beginActivity:NSNetServicePublishing error:&error])
    {
        [self _reportFailureOfActivity:NSNetServicePublishing error:&error];
    }
    else if (CFNetServiceRegisterWithOptions([self _internalNetService], options, &error))
    {
        if ([_delegate respondsToSelector:@selector(netServiceWillPublish:)])
        {
            [_delegate netServiceWillPublish:self];
        }
    }
    else
    {
        [self _endActivity];
        [self _reportFailureOfActivity:NSNetServicePublishing error:&error];
    }
}

- (NSArray *)_monitors
{
    return [_reserved monitors];
}

- (BOOL)_beginActivity:(NSNetServiceActivity)activity error:(CFStreamError *)error
{
    if (_reserved.activity != NSNetServiceIdle)
    {
        error->domain = kCFStreamErrorDomainNetServices;
        error->error = NSNetServicesActivityInProgress;
        return NO;
    }
    CFNetServiceClientContext ctx = _netServicesContext(self);
    // Without a client no result can ever arrive
    if (_netService == NULL || !CFNetServiceSetClient(_netService, _netServiceDispatchCallBack, &ctx))
    {
        return NO;
    }
    _CFNetServiceSetEventCallBack(_netService, _netServiceEventCallBack);
    _reserved.activity = activity;
    return YES;
}

- (void)_endActivity
{
    _reserved.activity = NSNetServiceIdle;
    if (_netService)
    {
        CFNetServiceClientContext ctx = { .version = 0 };
        CFNetServiceSetClient(_netService, NULL, &ctx);
        CFNetServiceCancel(_netService);
    }
}

- (void)_reportFailureOfActivity:(NSNetServiceActivity)activity error:(const CFStreamError *)error
{
    if (activity == NSNetServicePublishing)
    {
        if ([_delegate respondsToSelector:@selector(netService:didNotPublish:)])
        {
            [_delegate netService:self didNotPublish:_netServicesErrorDictionary(error)];
        }
    }
    else if ([_delegate respondsToSelector:@selector(netService:didNotResolve:)])
    {
        [_delegate netService:self didNotResolve:_netServicesErrorDictionary(error)];
    }
}

// A callback without an error reports one more resolved address.
- (void)_dispatchCallBackWithError:(CFStreamError *)error
{
    // The delegate may release or stop the service from any of these messages
    NSNetServiceActivity activity = _reserved.activity;
    BOOL failed = error != NULL && error->error != 0;
    if (failed && activity != NSNetServiceIdle)
    {
        [self _endActivity];
        [self _reportFailureOfActivity:activity error:error];
    }
    else if (!failed && activity == NSNetServiceResolving
             && [_delegate respondsToSelector:@selector(netServiceDidResolveAddress:)])
    {
        [_delegate netServiceDidResolveAddress:self];
    }
}

- (void)_dispatchEvent:(CFIndex)event
{
    if (event == _kCFNetServiceEventRegistered && _reserved.activity == NSNetServicePublishing)
    {
        if ([_delegate respondsToSelector:@selector(netServiceDidPublish:)])
        {
            [_delegate netServiceDidPublish:self];
        }
    }
    else if (event == _kCFNetServiceEventResolveFinished && _reserved.activity == NSNetServiceResolving)
    {
        [self _endActivity];
        if ([_delegate respondsToSelector:@selector(netServiceDidStop:)])
        {
            [_delegate netServiceDidStop:self];
        }
    }
}

@end

@interface NSNetServiceBrowser ()

@property (nonatomic, assign) BOOL includesPeerToPeer;

- (void)_dispatchCallBack:(CFTypeRef)domainOrService flags:(CFOptionFlags)flags error:(CFStreamError *)error;
- (CFNetServiceBrowserRef)_internalNetServiceBrowser;

@end

@implementation NSNetServiceBrowser

static void _netServiceBrowserDispatchCallBack(CFNetServiceBrowserRef browser, CFOptionFlags flags, CFTypeRef domainOrService, CFStreamError *error, void *info) {
    NSNetServiceBrowser *client = [(NSNetServicesWeakReference *)info newObject];
    [client _dispatchCallBack:domainOrService flags:flags error:error];
    [client release];
}

- (id)init
{
    self = [super init];

    if (self)
    {
        CFNetServiceClientContext ctx = _netServicesContext(self);
        _netServiceBrowser = CFNetServiceBrowserCreate(kCFAllocatorDefault, &_netServiceBrowserDispatchCallBack, &ctx);
        CFNetServiceBrowserScheduleWithRunLoop([self _internalNetServiceBrowser], CFRunLoopGetCurrent(), kCFRunLoopCommonModes);
    }

    return self;
}

- (void)dealloc
{
    if (_netServiceBrowser)
    {
        CFNetServiceBrowserInvalidate(_netServiceBrowser);
        CFRelease(_netServiceBrowser);
    }
    NS_EXTRA_FREE(NSNetServiceBrowser, self);
    [super dealloc];
}

- (id <NSNetServiceBrowserDelegate>)delegate
{
    return _delegate;
}

- (void)setDelegate:(id <NSNetServiceBrowserDelegate>)delegate
{
    _delegate = delegate;
}

- (void)scheduleInRunLoop:(NSRunLoop *)aRunLoop forMode:(NSString *)mode
{
    CFRunLoopRef rl = [aRunLoop getCFRunLoop];
    CFNetServiceBrowserScheduleWithRunLoop([self _internalNetServiceBrowser], rl, (CFStringRef)mode);
}

- (void)removeFromRunLoop:(NSRunLoop *)aRunLoop forMode:(NSString *)mode
{
    CFRunLoopRef rl = [aRunLoop getCFRunLoop];
    CFNetServiceBrowserUnscheduleFromRunLoop([self _internalNetServiceBrowser], rl, (CFStringRef)mode);
}

- (void)searchForBrowsableDomains
{
    if (_netServiceBrowser)
    {
        CFStreamError err = { 0, 0 };
        if (CFNetServiceBrowserSearchForDomains([self _internalNetServiceBrowser], false, &err))
        {
            if ([_delegate respondsToSelector:@selector(netServiceBrowserWillSearch:)])
            {
                [_delegate netServiceBrowserWillSearch:self];
            }
        }
        else
        {
            if ([_delegate respondsToSelector:@selector(netServiceBrowser:didNotSearch:)])
            {
                [_delegate netServiceBrowser:self didNotSearch:_netServicesErrorDictionary(&err)];
            }
        }
    }
}

- (void)searchForRegistrationDomains
{
    if (_netServiceBrowser)
    {
        CFStreamError err = { 0, 0 };
        if (CFNetServiceBrowserSearchForDomains([self _internalNetServiceBrowser], true, &err))
        {
            if ([_delegate respondsToSelector:@selector(netServiceBrowserWillSearch:)])
            {
                [_delegate netServiceBrowserWillSearch:self];
            }
        }
        else
        {
            if ([_delegate respondsToSelector:@selector(netServiceBrowser:didNotSearch:)])
            {
                [_delegate netServiceBrowser:self didNotSearch:_netServicesErrorDictionary(&err)];
            }
        }
    }
}

- (void)searchForServicesOfType:(NSString *)type inDomain:(NSString *)domainString
{
    if (_netServiceBrowser)
    {
        CFStreamError err = { 0, 0 };
#warning TODO: searchForServicesOfType should invoke a private api to consume _includesPeerTOPeer via _CFNetServiceBrowserSearchForServices
        if (CFNetServiceBrowserSearchForServices([self _internalNetServiceBrowser], (CFStringRef)domainString, (CFStringRef)type, &err))
        {
            if ([_delegate respondsToSelector:@selector(netServiceBrowserWillSearch:)])
            {
                [_delegate netServiceBrowserWillSearch:self];
            }
        }
        else
        {
            if ([_delegate respondsToSelector:@selector(netServiceBrowser:didNotSearch:)])
            {
                [_delegate netServiceBrowser:self didNotSearch:_netServicesErrorDictionary(&err)];
            }
        }
    }
}

- (void)stop
{
    CFNetServiceBrowserStopSearch([self _internalNetServiceBrowser], NULL);
}

#pragma mark - Private

- (void)_dispatchCallBack:(CFTypeRef)domainOrService flags:(CFOptionFlags)flags error:(CFStreamError *)error
{
    // The delegate may release or stop the browser from any of these messages
    BOOL moreComing = (flags & kCFNetServiceFlagMoreComing) != 0;
    BOOL removed = (flags & kCFNetServiceFlagRemove) != 0;
    if (error != NULL && error->error != 0)
    {
        if (error->domain == kCFStreamErrorDomainNetServices && error->error == NSNetServicesCancelledError)
        {
            if ([_delegate respondsToSelector:@selector(netServiceBrowserDidStopSearch:)])
            {
                [_delegate netServiceBrowserDidStopSearch:self];
            }
        }
        else if ([_delegate respondsToSelector:@selector(netServiceBrowser:didNotSearch:)])
        {
            [_delegate netServiceBrowser:self didNotSearch:_netServicesErrorDictionary(error)];
        }
    }
    else if (domainOrService != NULL && (flags & kCFNetServiceFlagIsDomain) != 0)
    {
        NSString *domain = (NSString *)domainOrService;
        if (removed)
        {
            if ([_delegate respondsToSelector:@selector(netServiceBrowser:didRemoveDomain:moreComing:)])
            {
                [_delegate netServiceBrowser:self didRemoveDomain:domain moreComing:moreComing];
            }
        }
        else if ([_delegate respondsToSelector:@selector(netServiceBrowser:didFindDomain:moreComing:)])
        {
            [_delegate netServiceBrowser:self didFindDomain:domain moreComing:moreComing];
        }
    }
    else if (domainOrService != NULL)
    {
        CFNetServiceRef found = (CFNetServiceRef)domainOrService;
        NSNetService *service = [[[NSNetService alloc] initWithDomain:(NSString *)CFNetServiceGetDomain(found)
                                                                 type:(NSString *)CFNetServiceGetType(found)
                                                                 name:(NSString *)CFNetServiceGetName(found)] autorelease];
        if (removed)
        {
            if ([_delegate respondsToSelector:@selector(netServiceBrowser:didRemoveService:moreComing:)])
            {
                [_delegate netServiceBrowser:self didRemoveService:service moreComing:moreComing];
            }
        }
        else if ([_delegate respondsToSelector:@selector(netServiceBrowser:didFindService:moreComing:)])
        {
            [_delegate netServiceBrowser:self didFindService:service moreComing:moreComing];
        }
    }
}

- (CFNetServiceBrowserRef)_internalNetServiceBrowser
{
    return _netServiceBrowser;
}


@end

@implementation NSNetServiceBrowser (NSDeprecated)

- (void)searchForAllDomains
{
    [self searchForBrowsableDomains];
}

@end
