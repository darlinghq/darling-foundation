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

// NSObject +poseAsClass: and -autoContentAccessingProxy, from the public NSObject header documentation.

#import <Foundation/Foundation.h>

// A proxy that holds a content access (see NSDiscardableContent) on its target for its whole life and forwards
// every message to it: -autoContentAccessingProxy documents exactly this behaviour.
@interface _DarlingContentAccessProxy : NSProxy
{
    id _target;
}
- (instancetype)initWithTarget:(id)target;
@end

@implementation _DarlingContentAccessProxy

- (instancetype)initWithTarget:(id)target
{
    if (![(id<NSDiscardableContent>)target beginContentAccess])
    {
        [self release];
        return nil;
    }
    _target = [target retain];
    return self;
}

- (void)dealloc
{
    if (_target != nil)
    {
        [(id<NSDiscardableContent>)_target endContentAccess];
        [_target release];
    }
    [super dealloc];
}

- (NSMethodSignature *)methodSignatureForSelector:(SEL)selector
{
    return [_target methodSignatureForSelector:selector];
}

- (void)forwardInvocation:(NSInvocation *)invocation
{
    [invocation invokeWithTarget:_target];
}

@end

@implementation NSObject (NSObjectLegacyCompletions)

// QUIRK: the header says "Posing no longer supported" and the method has no documented behaviour; it raises rather than
// pretending a class was replaced, since code relying on posing would silently misbehave. Evidence tier: inference.
// Test: tests/nsobject-legacy-completions.m
+ (void)poseAsClass:(Class)aClass
{
    [NSException raise:NSInvalidArgumentException format:@"+[NSObject poseAsClass:]: posing is no longer supported"];
}

// Documented: the proxy begins content access on the receiver (a class implementing NSDiscardableContent) and ends it
// when the proxy is released. QUIRK: the documentation does not say what an object that does not implement the protocol
// gets; it is returned itself. Evidence tier: inference.
- (id)autoContentAccessingProxy
{
    if (![self conformsToProtocol:@protocol(NSDiscardableContent)])
        return self;
    return [[[_DarlingContentAccessProxy alloc] initWithTarget:self] autorelease];
}

@end
