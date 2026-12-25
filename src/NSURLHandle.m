/*
 This file is part of Darling.

 Copyright (C) 2026 Darling Team

 Darling is free software: you can redistribute it and/or modify
 it under the terms of the GNU General Public License as published by
 the Free Software Foundation, either version 3 of the License, or
 (at your option) any later version.

 Darling is distributed in the hope that it will be useful,
 but WITHOUT ANY WARRANTY; without even the implied warranty of
 MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 GNU General Public License for more details.

 You should have received a copy of the GNU General Public License
 along with Darling.  If not, see <http://www.gnu.org/licenses/>.
*/

// NSURLHandle (deprecated since macOS 10.4): the handle registry and cache, the load state machine and the
// client notifications, written against the public header. A built-in handle for any URL the system can
// read synchronously (+[NSData dataWithContentsOfURL:]) is registered first, so it has the lowest priority.
// QUIRK: the NSHTTPProperty* and NSFTPProperty* key values are the constant names (the header gives no values).
// Evidence: black-box observation on macOS 26.7.3 and 10.14.4 (tier 2): every key of the header is a string equal to its own
// constant name. Test: nsurlhandle.m (quirk: property key values).

#import <Foundation/NSURLHandle.h>
#import <Foundation/NSLegacyIvarAccess.h>
#import <Foundation/NSArray.h>
#import <Foundation/NSData.h>
#import <Foundation/NSDictionary.h>
#import <Foundation/NSError.h>
#import <Foundation/NSException.h>
#import <Foundation/NSMapTable.h>
#import <Foundation/NSRunLoop.h>
#import <Foundation/NSURL.h>
#import <Foundation/NSDate.h>
#import <Foundation/NSLock.h>

NSString * const NSHTTPPropertyStatusCodeKey = @"NSHTTPPropertyStatusCodeKey";
NSString * const NSHTTPPropertyStatusReasonKey = @"NSHTTPPropertyStatusReasonKey";
NSString * const NSHTTPPropertyServerHTTPVersionKey = @"NSHTTPPropertyServerHTTPVersionKey";
NSString * const NSHTTPPropertyRedirectionHeadersKey = @"NSHTTPPropertyRedirectionHeadersKey";
NSString * const NSHTTPPropertyErrorPageDataKey = @"NSHTTPPropertyErrorPageDataKey";
NSString * const NSHTTPPropertyHTTPProxy = @"NSHTTPPropertyHTTPProxy";

NSString * const NSFTPPropertyUserLoginKey = @"NSFTPPropertyUserLoginKey";
NSString * const NSFTPPropertyUserPasswordKey = @"NSFTPPropertyUserPasswordKey";
NSString * const NSFTPPropertyActiveTransferModeKey = @"NSFTPPropertyActiveTransferModeKey";
NSString * const NSFTPPropertyFileOffsetKey = @"NSFTPPropertyFileOffsetKey";
NSString * const NSFTPPropertyFTPProxy = @"NSFTPPropertyFTPProxy";

static NSLock *registryLock;
static NSMutableArray *registeredClasses;   // later registrations take precedence
static NSMapTable *handleCache;             // absolute URL string -> weak NSURLHandle

@interface _NSURLDataHandle : NSURLHandle
@end

@implementation NSURLHandle

+ (void)initialize
{
    if (self != [NSURLHandle class]) return;
    registryLock = [[NSLock alloc] init];
    registeredClasses = [[NSMutableArray alloc] init];
    handleCache = [[NSMapTable strongToWeakObjectsMapTable] retain];
    [registeredClasses addObject:[_NSURLDataHandle class]];
}

+ (void)registerURLHandleClass:(Class)cls
{
    if (!cls || ![cls isSubclassOfClass:[NSURLHandle class]])
        [NSException raise:NSInvalidArgumentException format:@"*** +[NSURLHandle registerURLHandleClass:]: %@ is not an NSURLHandle subclass", cls];
    [registryLock lock];
    [registeredClasses removeObjectIdenticalTo:cls];
    [registeredClasses addObject:cls];
    [registryLock unlock];
}

+ (Class)URLHandleClassForURL:(NSURL *)url
{
    [registryLock lock];
    NSArray *snapshot = [[registeredClasses copy] autorelease];
    [registryLock unlock];
    for (NSUInteger i = [snapshot count]; i > 0; i--) {
        Class c = [snapshot objectAtIndex:i - 1];
        if ([c canInitWithURL:url]) return c;
    }
    return Nil;
}

+ (BOOL)canInitWithURL:(NSURL *)url { return NO; }

+ (NSURLHandle *)cachedHandleForURL:(NSURL *)url
{
    NSString *key = [url absoluteString];
    if (!key) return nil;
    [registryLock lock];
    NSURLHandle *h = [[[handleCache objectForKey:key] retain] autorelease];
    [registryLock unlock];
    if (h) return h;
    Class c = [self URLHandleClassForURL:url];
    return c ? [[[c alloc] initWithURL:url cached:YES] autorelease] : nil;
}

- (id)initWithURL:(NSURL *)url cached:(BOOL)cached
{
    if ((self = [super init])) {
        _clients = [[NSMutableArray alloc] init];
        _status = NSURLHandleNotLoaded;
        NS_EXTRA(NSURLHandle, self)->_url = [url retain];
        if (cached && [url absoluteString]) {
            [registryLock lock];
            [handleCache setObject:self forKey:[url absoluteString]];
            [registryLock unlock];
        }
    }
    return self;
}

- (void)dealloc
{
    if (NS_EXTRA(NSURLHandle, self)->_url && [NS_EXTRA(NSURLHandle, self)->_url absoluteString]) {
        [registryLock lock];
        // The cache holds handles weakly, so a lookup answers nil for this handle, which is being deallocated.
        id cached = [handleCache objectForKey:[NS_EXTRA(NSURLHandle, self)->_url absoluteString]];
        if (cached == nil || cached == self) [handleCache removeObjectForKey:[NS_EXTRA(NSURLHandle, self)->_url absoluteString]];
        [registryLock unlock];
    }
    [NS_EXTRA(NSURLHandle, self)->_url release];
    [_data release];
    [_clients release];
    [NS_EXTRA(NSURLHandle, self)->_failure release];
    NS_EXTRA_FREE(NSURLHandle, self);
    [super dealloc];
}

- (NSURLHandleStatus)status { return _status; }
- (NSString *)failureReason { return _status == NSURLHandleLoadFailed ? NS_EXTRA(NSURLHandle, self)->_failure : nil; }

- (void)addClient:(id <NSURLHandleClient>)client
{
    if (client && [_clients indexOfObjectIdenticalTo:client] == NSNotFound) [_clients addObject:client];
}

- (void)removeClient:(id <NSURLHandleClient>)client { [_clients removeObjectIdenticalTo:client]; }

- (void)notifyClients:(SEL)selector with:(id)arg
{
    for (id client in [[_clients copy] autorelease]) {
        if (![client respondsToSelector:selector]) continue;
        if (arg) [client performSelector:selector withObject:self withObject:arg];
        else [client performSelector:selector withObject:self];
    }
}

- (void)loadInBackground
{
    if (_status == NSURLHandleLoadInProgress) return;
    if (_status == NSURLHandleLoadSucceeded) {
        [self notifyClients:@selector(URLHandleResourceDidFinishLoading:) with:nil];
        return;
    }
    [NS_EXTRA(NSURLHandle, self)->_failure release]; NS_EXTRA(NSURLHandle, self)->_failure = nil;
    [_data release]; _data = [[NSMutableData alloc] init];
    _status = NSURLHandleLoadInProgress;
    [self notifyClients:@selector(URLHandleResourceDidBeginLoading:) with:nil];
    if (_status == NSURLHandleLoadInProgress) {
        [self beginLoadInBackground];
    }
}

- (void)beginLoadInBackground {}
- (void)endLoadInBackground {}

- (void)cancelLoadInBackground
{
    if (_status != NSURLHandleLoadInProgress) return;
    _status = NSURLHandleNotLoaded;
    [_data release]; _data = nil;
    [self endLoadInBackground];
    [self notifyClients:@selector(URLHandleResourceDidCancelLoading:) with:nil];
}

- (void)backgroundLoadDidFailWithReason:(NSString *)reason
{
    if (_status != NSURLHandleLoadInProgress) return;
    [NS_EXTRA(NSURLHandle, self)->_failure release];
    NS_EXTRA(NSURLHandle, self)->_failure = [reason copy];
    _status = NSURLHandleLoadFailed;
    [self endLoadInBackground];
    [self notifyClients:@selector(URLHandle:resourceDidFailLoadingWithReason:) with:reason ?: @""];
}

- (void)didLoadBytes:(NSData *)newBytes loadComplete:(BOOL)complete
{
    if (_status != NSURLHandleLoadInProgress) return;
    if ([newBytes length]) {
        [(NSMutableData *)_data appendData:newBytes];
        [self notifyClients:@selector(URLHandle:resourceDataDidBecomeAvailable:) with:newBytes];
    }
    if (complete) {
        _status = NSURLHandleLoadSucceeded;
        [self endLoadInBackground];
        [self notifyClients:@selector(URLHandleResourceDidFinishLoading:) with:nil];
    }
}

- (NSData *)availableResourceData { return _data ? [[_data copy] autorelease] : nil; }

- (long long)expectedResourceDataSize
{
    return (_status == NSURLHandleLoadSucceeded && _data) ? (long long)[_data length] : -1;
}

- (NSData *)loadInForeground
{
    // Wait for the load that -loadInBackground starts; a handle that completes synchronously returns at once.
    [self loadInBackground];
    while (_status == NSURLHandleLoadInProgress)
        [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
    return _status == NSURLHandleLoadSucceeded ? [[_data copy] autorelease] : nil;
}

- (NSData *)resourceData
{
    if (_status == NSURLHandleLoadSucceeded) return [[_data copy] autorelease];
    return [self loadInForeground];
}

- (void)flushCachedData
{
    [_data release]; _data = nil;
    if (_status != NSURLHandleLoadInProgress) _status = NSURLHandleNotLoaded;
}

- (id)propertyForKey:(NSString *)key { return [self propertyForKeyIfAvailable:key]; }
- (id)propertyForKeyIfAvailable:(NSString *)key { return nil; }
- (BOOL)writeProperty:(id)value forKey:(NSString *)key { return NO; }
- (BOOL)writeData:(NSData *)data { return NO; }

@end

@implementation _NSURLDataHandle

+ (BOOL)canInitWithURL:(NSURL *)url { return url != nil; }

- (void)beginLoadInBackground
{
    NSError *error = nil;
    NSData *data = [NSData dataWithContentsOfURL:NS_EXTRA(NSURLHandle, self)->_url options:0 error:&error];
    if (data) [self didLoadBytes:data loadComplete:YES];
    else [self backgroundLoadDidFailWithReason:[error localizedDescription] ?: @"The resource could not be loaded."];
}

- (BOOL)writeData:(NSData *)data
{
    return [NS_EXTRA(NSURLHandle, self)->_url isFileURL] && [data writeToURL:NS_EXTRA(NSURLHandle, self)->_url atomically:YES];
}

@end
