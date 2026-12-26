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

// NSXPCConnection and NSXPCListener -activate, and NSXPCConnection -scheduleSendBarrierBlock:, from the public header
// documentation, and the code signing requirements, which libxpc enforces.

#import <Foundation/Foundation.h>
#include "CFOnce.h"
#import <Foundation/NSXPCConnection.h>
#include <objc/runtime.h>
#include <errno.h>
#import "NSXPCConnectionInternal.h"

extern void xpc_connection_send_barrier(xpc_connection_t connection, dispatch_block_t barrier);

static char requirementKey;

// Whether the string is a requirement, found by giving it to a connection that
// is never used.
static void raiseUnlessRequirement(NSString *requirement)
{
    xpc_connection_t scratch = xpc_connection_create(NULL, NULL);
    xpc_connection_set_event_handler(scratch, ^(xpc_object_t object) {});
    int error = requirement == nil ? EINVAL : xpc_connection_set_peer_code_signing_requirement(scratch, requirement.UTF8String);
    xpc_connection_resume(scratch);
    xpc_connection_cancel(scratch);
    xpc_release(scratch);
    if (error != 0)
        [NSException raise:NSInvalidArgumentException format:@"Invalid code signing requirement: %@", requirement];
}

@implementation NSXPCConnection (NSXPCConnectionActivation)

// Documented: a connection starts inactive, -activate starts it, and activating an active one has no effect.
// xpc_connection_activate tracks activation separately from the suspension count, so resume->activate and
// suspend->activate->resume both work.
- (void)activate
{
    if (_xpcConnection != NULL)
        xpc_connection_activate(_xpcConnection);
    else
        [_transport activate];
}

// Documented: the block runs once the messages sent before the call have been sent. QUIRK: that is what
// xpc_connection_send_barrier does; the documentation does not say on which queue the block runs (it runs on the
// connection's queue here). Evidence tier: documentation for the ordering, inference for the queue.
// Test: tests/nsxpc-activation.m
#if __BLOCKS__
- (void)scheduleSendBarrierBlock:(void (^)(void))block
{
    if (!block)
        return;
    if (_xpcConnection != NULL)
        xpc_connection_send_barrier(_xpcConnection, block);
    else
        [_transport sendBarrierBlock: block];
}
#endif /* __BLOCKS__ */

@end

@implementation NSXPCListener (NSXPCListenerActivation)

// The shared serviceListener has _xpcConnection == NULL and starts via xpc_main in -resume; all other listeners
// wrap an xpc_connection_t and use xpc_connection_activate.
- (void)activate
{
    if (self == [NSXPCListener serviceListener])
    {
        static __CFOnceToken once;
        CF_ONCE_BEGIN(once)
            [self resume];
        CF_ONCE_END(once);
        return;
    }
    xpc_connection_activate(_xpcConnection);
}

@end

@implementation NSXPCConnection (NSXPCConnectionCodeSigning)

- (void)setCodeSigningRequirement:(NSString *)requirement
{
    raiseUnlessRequirement(requirement);
    // raises for a custom transport, which can't enforce it (macOS crashes)
    xpc_connection_set_peer_code_signing_requirement([self _xpcConnection], requirement.UTF8String);
}

@end

@implementation NSXPCListener (NSXPCListenerCodeSigning)

- (NSString *)_connectionCodeSigningRequirement
{
    return objc_getAssociatedObject(self, &requirementKey);
}

- (void)setConnectionCodeSigningRequirement:(NSString *)requirement
{
    raiseUnlessRequirement(requirement);
    objc_setAssociatedObject(self, &requirementKey, requirement, OBJC_ASSOCIATION_COPY);
    // The service listener has no connection of its own; see process_connection.
    if (_xpcConnection != NULL)
        xpc_connection_set_peer_code_signing_requirement(_xpcConnection, requirement.UTF8String);
}

@end
