/*
 This file is part of Darling.

 Copyright (C) 2026 Lubos Dolezel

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

#import <Foundation/NSBundle.h>
#import <Foundation/NSObject.h>
#import <Foundation/NSProgress.h>
#import <Foundation/NSSet.h>
#import <Foundation/NSLegacyIvarLayout.h>

@class NSError;

FOUNDATION_EXPORT NSString * const NSBundleResourceRequestLowDiskSpaceNotification;
FOUNDATION_EXPORT double const NSBundleResourceRequestLoadingPriorityUrgent;

// Access to the on-demand resources that carry one of the given tags.
#define _NS_SIDE_NSBundleResourceRequest 0, 1,
@interface NSBundleResourceRequest : NSObject <NSProgressReporting>
{
    NS_EXTRA_IVARS_BEGIN(NSBundleResourceRequest)
    NSSet *_tags;
    NSBundle *_bundle;
    NSProgress *_progress;
    double _loadingPriority;
    NS_SIDE_IVARS_END(NSBundleResourceRequest)
}

- (instancetype)init NS_UNAVAILABLE;
- (instancetype)initWithTags:(NSSet<NSString *> *)tags;
- (instancetype)initWithTags:(NSSet<NSString *> *)tags bundle:(NSBundle *)bundle;

@property double loadingPriority;
@property(readonly, copy) NSSet<NSString *> *tags;
@property(readonly, strong) NSBundle *bundle;
@property(readonly, strong) NSProgress *progress;

#if __BLOCKS__
- (void)beginAccessingResourcesWithCompletionHandler:(void (^)(NSError *error))completionHandler;
- (void)conditionallyBeginAccessingResourcesWithCompletionHandler:(void (^)(BOOL resourcesAvailable))completionHandler;
#endif /* __BLOCKS__ */
- (void)endAccessingResources;

@end

@interface NSBundle (NSBundleResourceRequestAdditions)
- (void)setPreservationPriority:(double)priority forTags:(NSSet<NSString *> *)tags;
- (double)preservationPriorityForTag:(NSString *)tag;
@end
