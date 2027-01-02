/*
 This file is part of Darling.

 Copyright (C) 2025 Darling Developers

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

#import <Foundation/NSPortNameServer.h>
#import <Foundation/NSArray.h>
#import <Foundation/NSDictionary.h>
#import <Foundation/NSPort.h>
#import <Foundation/NSSocketPort.h>
#import <Foundation/NSString.h>
#import <Foundation/NSValue.h>
#include "CFOnce.h"
#include <stdlib.h>

// QUIRK: the default port number. Not documented. Evidence: what macOS 10.14.4, 26.7.3 and 27.3 answer (tier 2).
// Test: remaining-foundation-apis.m
static const unsigned short kDefaultPortNumber = 2454;

// Local registrations do not need a listening name-server socket.
struct _NSSocketPortNameServerState {
    NSMutableDictionary *ports;
    unsigned short portNumber;
};

@implementation NSSocketPortNameServer

+ (NSSocketPortNameServer *)sharedInstance
{
    static __CFOnceToken once;
    static NSSocketPortNameServer *server;
    CF_ONCE_BEGIN(once)
        server = [[NSSocketPortNameServer alloc] init];
    CF_ONCE_END(once);
    return server;
}

- (id)init
{
    self = [super init];
    if (self != nil)
    {
        _state = calloc(1, sizeof(*_state));
        if (_state == NULL)
        {
            [self release];
            return nil;
        }
        _state->portNumber = kDefaultPortNumber;
        _state->ports = [[NSMutableDictionary alloc] init];
    }
    return self;
}

- (void)dealloc
{
    if (_state != NULL)
    {
        [_state->ports release];
        free(_state);
    }
    [super dealloc];
}

- (unsigned short)defaultNameServerPortNumber
{
    unsigned short number;
    @synchronized(self)
    {
        number = _state->portNumber;
    }
    return number;
}

- (void)setDefaultNameServerPortNumber:(unsigned short)number
{
    @synchronized(self)
    {
        _state->portNumber = number;
    }
}

static NSArray *portNameKey(NSString *name, unsigned short number)
{
    return [NSArray arrayWithObjects:[[name copy] autorelease], [NSNumber numberWithUnsignedShort:number], nil];
}

- (NSPort *)portForName:(NSString *)name
{
    return [self portForName:name host:nil nameServerPortNumber:[self defaultNameServerPortNumber]];
}

- (NSPort *)portForName:(NSString *)name host:(NSString *)host
{
    return [self portForName:name host:host nameServerPortNumber:[self defaultNameServerPortNumber]];
}

- (NSPort *)portForName:(NSString *)name host:(NSString *)host nameServerPortNumber:(unsigned short)number
{
    if ([name length] == 0 || ([host length] != 0 && ![host isEqualToString:@"localhost"]))
        return nil;

    NSPort *port;
    @synchronized(self)
    {
        NSArray *key = portNameKey(name, number);
        port = [_state->ports objectForKey:key];
        if (port != nil && ![port isValid])
        {
            [_state->ports removeObjectForKey:key];
            port = nil;
        }
        [port retain];
    }
    return [port autorelease];
}

- (BOOL)registerPort:(NSPort *)port name:(NSString *)name
{
    return [self registerPort:port name:name nameServerPortNumber:[self defaultNameServerPortNumber]];
}

- (BOOL)registerPort:(NSPort *)port name:(NSString *)name nameServerPortNumber:(unsigned short)number
{
    if ([name length] == 0 || ![port isKindOfClass:[NSSocketPort class]] || ![port isValid])
        return NO;

    BOOL registered = NO;
    @synchronized(self)
    {
        NSArray *key = portNameKey(name, number);
        if (![[_state->ports objectForKey:key] isValid])
        {
            [_state->ports setObject:port forKey:key];
            registered = YES;
        }
    }
    return registered;
}

- (BOOL)removePortForName:(NSString *)name
{
    if ([name length] == 0)
        return NO;

    BOOL found;
    @synchronized(self)
    {
        NSArray *key = portNameKey(name, _state->portNumber);
        found = [_state->ports objectForKey:key] != nil;
        [_state->ports removeObjectForKey:key];
    }
    return found;
}

@end

@implementation NSMessagePortNameServer

+ (NSMessagePortNameServer *)sharedInstance
{
    static __CFOnceToken once;
    static NSMessagePortNameServer *server;
    CF_ONCE_BEGIN(once)
        server = [[NSMessagePortNameServer alloc] init];
    CF_ONCE_END(once);
    return server;
}

- (NSPort *)portForName:(NSString *)name
{
    return [self portForName:name host:nil];
}

- (NSPort *)portForName:(NSString *)name host:(NSString *)host
{
    // NSMessagePort has no transport or registrations.
    return nil;
}

- (BOOL)registerPort:(NSPort *)port name:(NSString *)name
{
    return NO;
}

- (BOOL)removePortForName:(NSString *)name
{
    return NO;
}

@end
