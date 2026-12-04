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
// documentation. -setCodeSigningRequirement: and -setConnectionCodeSigningRequirement: are not implemented: they
// restrict who may connect, and there is no code signature check behind this Foundation to enforce them, so accepting
// them silently would give a false assurance.

#import <Foundation/Foundation.h>
#include "CFOnce.h"
#import <Foundation/NSXPCConnection.h>

extern void xpc_connection_send_barrier(xpc_connection_t connection, dispatch_block_t barrier);

@implementation NSXPCConnection (NSXPCConnectionActivation)

// Documented: a connection starts inactive, -activate starts it, and activating an active one has no effect.
// xpc_connection_activate tracks activation separately from the suspension count, so resume->activate and
// suspend->activate->resume both work.
- (void)activate
{
    xpc_connection_activate(_xpcConnection);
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
    xpc_connection_send_barrier(_xpcConnection, block);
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
