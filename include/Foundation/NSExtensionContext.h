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
#import <Foundation/NSString.h>

FOUNDATION_EXPORT NSString * const NSExtensionItemsAndErrorsKey;

/* Undocumented */
FOUNDATION_EXPORT NSString * const NSExtensionPointName;
FOUNDATION_EXPORT NSString * const NSExtensionPointUIServices;
/* End undocumented */

/* Theres more constants but they are only for iOS */

@class NSArray, NSError, NSURL;

@interface NSExtensionContext : NSObject

@property (readonly, copy) NSArray *inputItems API_AVAILABLE(macos(10.10));
- (void)cancelRequestWithError:(NSError *)error API_AVAILABLE(macos(10.10));
#if __BLOCKS__
- (void)completeRequestReturningItems:(nullable NSArray *)items
                    completionHandler:(void (^ _Nullable)(BOOL expired))completionHandler API_AVAILABLE(macos(10.10));
- (void)openURL:(NSURL *)URL
completionHandler:(void (^ _Nullable)(BOOL success))completionHandler API_AVAILABLE(macos(10.10));
#endif

@end
