#if !DARLING_NO_LIBDISPATCH /* xpc and its connections need Blocks and libdispatch */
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

#import <Foundation/NSObject.h>
#import <Foundation/NSObjCRuntime.h>
#import <Foundation/NSDate.h>
#import <Foundation/NSLegacyIvarLayout.h>
#if !DARLING_NO_LIBDISPATCH
#import <dispatch/dispatch.h>
#endif

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, NSBackgroundActivityResult) {
    NSBackgroundActivityResultFinished = 1,
    NSBackgroundActivityResultDeferred = 2,
};

#if __BLOCKS__
typedef void (^NSBackgroundActivityCompletionHandler)(NSBackgroundActivityResult result);
#endif /* __BLOCKS__ */

@interface NSBackgroundActivityScheduler : NSObject {
@private
    NS_EXTRA_IVARS_BEGIN(NSBackgroundActivityScheduler)
    NSString *_identifier;
    NSQualityOfService _qualityOfService;
    BOOL _repeats;
    NSTimeInterval _interval;
    NSTimeInterval _tolerance;

#if !DARLING_NO_LIBDISPATCH
    dispatch_queue_t _queue;
#endif /* !DARLING_NO_LIBDISPATCH */
#if !DARLING_NO_LIBDISPATCH
    dispatch_source_t _timer;
#endif /* !DARLING_NO_LIBDISPATCH */
#if __BLOCKS__
    void (^_block)(NSBackgroundActivityCompletionHandler);
#endif /* __BLOCKS__ */
    NSUInteger _generation;
    BOOL _executing;
    NS_EXTRA_IVARS_END(NSBackgroundActivityScheduler)
    NS_LEGACY_IVAR_PAD(_NSBackgroundActivitySchedulerReserved, 16)
}

- (instancetype)initWithIdentifier:(NSString *)identifier NS_DESIGNATED_INITIALIZER;

@property (readonly, copy) NSString *identifier;
@property NSQualityOfService qualityOfService;
@property BOOL repeats;
@property NSTimeInterval interval;
@property NSTimeInterval tolerance;

#if __BLOCKS__
- (void)scheduleWithBlock:(void (^)(NSBackgroundActivityCompletionHandler completionHandler))block;
#endif /* __BLOCKS__ */
- (void)invalidate;
@property (readonly) BOOL shouldDefer;

@end

NS_ASSUME_NONNULL_END
#endif /* !DARLING_NO_LIBDISPATCH */
