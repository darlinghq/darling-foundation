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

// Darling has no on-demand resource delivery: everything a bundle ships is already on disk, so every request
// succeeds at once.

#import <Foundation/NSBundleResourceRequest.h>
#import <Foundation/NSDictionary.h>
#import <Foundation/NSString.h>
#import <Foundation/NSValue.h>
#import <dispatch/dispatch.h>
#import <objc/runtime.h>

NSString * const NSBundleResourceRequestLowDiskSpaceNotification = @"NSBundleResourceRequestLowDiskSpaceNotification";
double const NSBundleResourceRequestLoadingPriorityUrgent = 1.0;

static char NSBundlePreservationPrioritiesKey;

@implementation NSBundleResourceRequest

@synthesize loadingPriority = _loadingPriority;
@synthesize tags = _tags;
@synthesize bundle = _bundle;
@synthesize progress = _progress;

- (instancetype)initWithTags:(NSSet *)tags
{
    return [self initWithTags:tags bundle:[NSBundle mainBundle]];
}

- (instancetype)initWithTags:(NSSet *)tags bundle:(NSBundle *)bundle
{
    if ((self = [super init]) != nil) {
        _tags = [tags copy];
        _bundle = [bundle retain];
        _progress = [[NSProgress alloc] initWithParent:nil userInfo:nil];
        _loadingPriority = 0.5;
    }
    return self;
}

- (void)dealloc
{
    [_tags release];
    [_bundle release];
    [_progress release];
    [super dealloc];
}

#if __BLOCKS__
- (void)beginAccessingResourcesWithCompletionHandler:(void (^)(NSError *))completionHandler
{
    [_progress setTotalUnitCount:1];
    [_progress setCompletedUnitCount:1];
    if (completionHandler != nil) {
        void (^handler)(NSError *) = [[completionHandler copy] autorelease];
        dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
            handler(nil);
        });
    }
}

- (void)conditionallyBeginAccessingResourcesWithCompletionHandler:(void (^)(BOOL))completionHandler
{
    if (completionHandler != nil) {
        void (^handler)(BOOL) = [[completionHandler copy] autorelease];
        dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
            handler(YES);
        });
    }
}
#endif /* __BLOCKS__ */

- (void)endAccessingResources
{
}

@end

@implementation NSBundle (NSBundleResourceRequestAdditions)

- (void)setPreservationPriority:(double)priority forTags:(NSSet *)tags
{
    @synchronized (self) {
        NSMutableDictionary *priorities = objc_getAssociatedObject(self, &NSBundlePreservationPrioritiesKey);
        if (priorities == nil) {
            priorities = [NSMutableDictionary dictionary];
            objc_setAssociatedObject(self, &NSBundlePreservationPrioritiesKey, priorities, OBJC_ASSOCIATION_RETAIN);
        }
        for (NSString *tag in tags) {
            [priorities setObject:[NSNumber numberWithDouble:priority] forKey:tag];
        }
    }
}

- (double)preservationPriorityForTag:(NSString *)tag
{
    @synchronized (self) {
        NSDictionary *priorities = objc_getAssociatedObject(self, &NSBundlePreservationPrioritiesKey);
        return [[priorities objectForKey:tag] doubleValue];
    }
}

@end
