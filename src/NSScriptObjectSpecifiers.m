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

#import <Foundation/NSScriptObjectSpecifiers.h>
#import <Foundation/NSMethodSignature.h>
#import <Foundation/NSInvocation.h>
#import "NSStubSignature.h"

@implementation NSScriptObjectSpecifier

- (NSMethodSignature *)methodSignatureForSelector:(SEL)aSelector {
    return _NSStubSignature([super methodSignatureForSelector:aSelector], aSelector);
}

- (void)forwardInvocation:(NSInvocation *)anInvocation {
    NSLog(@"Stub called: %@ in %@", NSStringFromSelector([anInvocation selector]), [self class]);
}

- (instancetype)initWithCoder:(NSCoder *)aDecoder
{
	return [self init];
}

- (void)encodeWithCoder:(NSCoder *)aCoder
{
}

+ (BOOL)supportsSecureCoding
{
	return YES;
}

@end

@implementation NSObject (NSScriptObjectSpecifiers)
@end

@implementation NSIndexSpecifier
@end

@implementation NSMiddleSpecifier
@end

@implementation NSNameSpecifier
@end

@implementation NSPositionalSpecifier

- (NSMethodSignature *)methodSignatureForSelector:(SEL)aSelector {
    return _NSStubSignature([super methodSignatureForSelector:aSelector], aSelector);
}

- (void)forwardInvocation:(NSInvocation *)anInvocation {
    NSLog(@"Stub called: %@ in %@", NSStringFromSelector([anInvocation selector]), [self class]);
}

@end

@implementation NSPropertySpecifier
@end

@implementation NSRandomSpecifier
@end

@implementation NSRangeSpecifier
@end

@implementation NSRelativeSpecifier
@end

@implementation NSUniqueIDSpecifier
@end

@implementation NSWhoseSpecifier
@end
