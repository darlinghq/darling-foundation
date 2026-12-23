/*
 This file is part of Darling.

 Copyright (C) 2019 Lubos Dolezel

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

#import <Foundation/NSObject.h>
#import <Foundation/NSObjCRuntime.h>
#import <Foundation/NSScriptClassDescription.h>

@implementation NSObject (NSScriptClassDescription)

 - (NSString *)className {
    return NSStringFromClass([self class]);
}

 @end

@implementation NSObject (NSScriptClassCode)

- (FourCharCode)classCode
{
    // GUESS: a class takes the code of its closest described superclass, and 0 stands for none.
    // https://developer.apple.com/documentation/objectivec/nsobject-swift.class/classcode
    return [[NSScriptClassDescription classDescriptionForClass:[self class]] appleEventCode];
}

@end
