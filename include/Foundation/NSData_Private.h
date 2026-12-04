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

#ifndef _NSDATA_PRIVATE_H_
#define _NSDATA_PRIVATE_H_

// Uses NSUInteger, FOUNDATION_EXPORT and the NSData class, none of which it
// declared; it compiled only because every importer happened to include NSData.h first.
#import <Foundation/NSData.h>

#if __BLOCKS__
typedef void (^NSDataDeallocator)(void *bytes, NSUInteger length);
#endif /* __BLOCKS__ */

#if __BLOCKS__
FOUNDATION_EXPORT const NSDataDeallocator NSDataDeallocatorVM;
#endif /* __BLOCKS__ */
#if __BLOCKS__
FOUNDATION_EXPORT const NSDataDeallocator NSDataDeallocatorUnmap;
#endif /* __BLOCKS__ */
#if __BLOCKS__
FOUNDATION_EXPORT const NSDataDeallocator NSDataDeallocatorFree;
#endif /* __BLOCKS__ */
#if __BLOCKS__
FOUNDATION_EXPORT const NSDataDeallocator NSDataDeallocatorNone;
#endif /* __BLOCKS__ */

// not sure what to name this category
@interface NSData (NSDataPrivateStuff)

#if __BLOCKS__
+ (id)_newZeroingDataWithBytesNoCopy:(void *)bytes length:(NSUInteger)length deallocator:(NSDataDeallocator)deallocator;
#endif /* __BLOCKS__ */

@end

#endif // _NSDATA_PRIVATE_H_
