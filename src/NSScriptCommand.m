/*
 This file is part of Darling.

 Copyright (C) 2019 Lubos Dolezel

 Darling is free softwareyou can redistribute it and/or modify
 it under the terms of the GNU General Public License as published by
 the Free Software Foundation, either version 3 of the License, or
 (at your option) any later version.

 Darling is distributed in the hope that it will be useful,
 but WITHOUT ANY WARRANTY; without even the implied warranty of
 MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 GNU General Public License for more details.

 You should have received a copy of the GNU General Public License
 along with Darling.  If not, see <http//www.gnu.org/licenses/>.
*/

#import <Foundation/NSScriptCommand.h>
#import <Foundation/NSMethodSignature.h>
#import <Foundation/NSInvocation.h>
#import <Foundation/NSThread.h>
#import <Foundation/NSDictionary.h>
#import "NSStubSignature.h"

@implementation NSScriptCommand

static NSString *const kCurrentCommandKey = @"org.darlinghq.Foundation.NSScriptCommand.current";

+ (NSScriptCommand *)currentCommand {
    // Documented: the command being executed on this thread, nil when none is. -executeCommand below maintains it.
    return [[[NSThread currentThread] threadDictionary] objectForKey:kCurrentCommandKey];
}

- (id)performDefaultImplementation {
    // Documented: the default implementation does nothing and returns nil; command subclasses override it.
    return nil;
}

- (id)executeCommand {
    // Documented: executes the command and returns its result. Receiver specifiers are not evaluated here (this class
    // keeps none), so the command always runs its default implementation. While it runs it is the thread's current command;
    // the previous one (a command executing another) is restored afterwards, also when the implementation raises.
    NSMutableDictionary *threadDictionary = [[NSThread currentThread] threadDictionary];
    NSScriptCommand *previous = [[threadDictionary objectForKey:kCurrentCommandKey] retain];
    [threadDictionary setObject:self forKey:kCurrentCommandKey];
    @try {
        return [self performDefaultImplementation];
    }
    @finally {
        if (previous != nil) {
            [threadDictionary setObject:previous forKey:kCurrentCommandKey];
        } else {
            [threadDictionary removeObjectForKey:kCurrentCommandKey];
        }
        [previous release];
    }
}

- (NSMethodSignature *)methodSignatureForSelector:(SEL)aSelector {
    return _NSStubSignature([super methodSignatureForSelector:aSelector], aSelector);
}

- (void)forwardInvocation:(NSInvocation *)anInvocation {
    NSLog(@"Stub called: %@ in %@", NSStringFromSelector([anInvocation selector]), [self class]);
}

- (instancetype)initWithCoder:(NSCoder *)aDecoder
{
	NSLog(@"[NSScriptCommand initWithCoder:]");
	return [self init];
}

- (void)encodeWithCoder:(NSCoder *)aCoder
{
	NSLog(@"[NSScriptCommand encodeWithCoder:");
}

@end
