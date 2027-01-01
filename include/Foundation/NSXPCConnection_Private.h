#if !DARLING_NO_LIBDISPATCH /* xpc and its connections need Blocks and libdispatch */
/*
 This file is part of Darling.

 Copyright (C) 2020 Lubos Dolezel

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

#include <mach/mach.h>
#include <xpc/private.h>
#import <Foundation/NSXPCConnection.h>

@interface NSXPCListenerEndpoint (NSXPCPrivateStuff)

@property(retain) xpc_endpoint_t _endpoint;

- (instancetype)_initWithConnection: (xpc_connection_t)connection;

@end

@interface NSXPCConnection (NSXPCPrivateStuff)

// Not a declared property on macOS (26.7.3), which has only the two methods; not retained.
@property(assign) id delegate;

@property(readonly) audit_token_t auditToken;

- (id)valueForEntitlement: (NSString*)entitlement;

@end
#endif /* !DARLING_NO_LIBDISPATCH */
