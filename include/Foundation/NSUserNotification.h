/*
 This file is part of Darling.

 Copyright (C) 2019 Lubos Dolezel
 Copyright (C) 2026 Darling developers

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

#import <Foundation/NSString.h>
#import <Foundation/NSDictionary.h>
#import <Foundation/NSArray.h>
#import <Foundation/NSDate.h>
#import <Foundation/NSAttributedString.h>
#import <Foundation/NSCalendar.h>
#import <Foundation/NSTimeZone.h>
#import <Foundation/NSLegacyIvarLayout.h>

typedef NS_ENUM(NSInteger, NSUserNotificationActivationType) {
    NSUserNotificationActivationTypeNone = 0,
    NSUserNotificationActivationTypeContentsClicked = 1,
    NSUserNotificationActivationTypeActionButtonClicked = 2,
    NSUserNotificationActivationTypeReplied = 3,
    NSUserNotificationActivationTypeAdditionalActionClicked = 4
};

@class NSImage, NSUserNotificationAction;

@interface NSUserNotification : NSObject <NSCopying, NSSecureCoding> {
@package
    NS_EXTRA_IVARS_BEGIN(NSUserNotification)
    NSString *_identifier;
    NSString *_title;
    NSString *_subtitle;
    NSString *_informativeText;
    NSString *_actionButtonTitle;
    NSString *_otherButtonTitle;
    NSString *_soundName;
    NSDictionary *_userInfo;
    NSDate *_deliveryDate;
    NSDate *_actualDeliveryDate;
    BOOL _hasActionButton;
    BOOL _hasReplyButton;
    BOOL _presented;
    BOOL _remote;
    NSUserNotificationActivationType _activationType;
    NSUserNotificationAction *_additionalActivationAction;
    NSArray<NSUserNotificationAction *> *_additionalActions;
    NSImage *_contentImage;
    NSString *_responsePlaceholder;
    NSTimeZone *_deliveryTimeZone;
    NSDateComponents *_deliveryRepeatInterval;
    NS_EXTRA_IVARS_END(NSUserNotification)
}

@property (copy) NSString *identifier;
@property (copy) NSString *title;
@property (copy) NSString *subtitle;
@property (copy) NSString *informativeText;
@property (copy) NSString *actionButtonTitle;
@property (copy) NSString *otherButtonTitle;
@property (copy) NSString *soundName;
@property (copy) NSDictionary *userInfo;
@property (copy) NSDate *deliveryDate;
@property (copy) NSTimeZone *deliveryTimeZone;
// At least a minute; raises NSInvalidArgumentException for less.
@property (copy) NSDateComponents *deliveryRepeatInterval;
@property (copy) NSDate *actualDeliveryDate;
@property (copy) NSImage *contentImage;
@property (copy) NSString *responsePlaceholder;
// The text of a NSUserNotificationActivationTypeReplied reply. Replies are not implemented: always nil.
@property (readonly, copy) NSAttributedString *response;
@property BOOL hasActionButton;
@property BOOL hasReplyButton;
@property (readonly, getter=isPresented) BOOL presented;
@property (readonly, getter=isRemote) BOOL remote;
@property (readonly) NSUserNotificationActivationType activationType;
@property (readonly, copy) NSUserNotificationAction *additionalActivationAction;
@property (copy) NSArray<NSUserNotificationAction *> *additionalActions;

@end

#define _NS_SIDE_NSUserNotificationAction 0, 1,
@interface NSUserNotificationAction : NSObject <NSCopying, NSSecureCoding> {
@package
    NS_EXTRA_IVARS_BEGIN(NSUserNotificationAction)
    NSString *_identifier;
    NSString *_title;
    NS_SIDE_IVARS_END(NSUserNotificationAction)
}

+ (instancetype)actionWithIdentifier:(NSString *)identifier title:(NSString *)title;

@property (readonly, copy) NSString *identifier;
@property (readonly, copy) NSString *title;

@end

@class NSUserNotificationCenter;

@protocol NSUserNotificationCenterDelegate <NSObject>
@optional
- (void)userNotificationCenter:(NSUserNotificationCenter *)center didDeliverNotification:(NSUserNotification *)notification;
- (void)userNotificationCenter:(NSUserNotificationCenter *)center didActivateNotification:(NSUserNotification *)notification;
- (BOOL)userNotificationCenter:(NSUserNotificationCenter *)center shouldPresentNotification:(NSUserNotification *)notification;
@end

@interface NSUserNotificationCenter : NSObject {
    NS_EXTRA_IVARS_BEGIN(NSUserNotificationCenter)
    id<NSUserNotificationCenterDelegate> _delegate;
    NSMutableArray<NSUserNotification *> *_deliveredNotifications;
    NSMutableArray<NSUserNotification *> *_scheduledNotifications;
    NS_EXTRA_IVARS_END(NSUserNotificationCenter)
}

@property(class, readonly, strong) NSUserNotificationCenter *defaultUserNotificationCenter;
@property(assign) id<NSUserNotificationCenterDelegate> delegate;
@property(readonly, copy) NSArray<NSUserNotification *> *deliveredNotifications;
@property(readonly, copy) NSArray<NSUserNotification *> *scheduledNotifications;

- (void)deliverNotification:(NSUserNotification *)notification;
- (void)removeDeliveredNotification:(NSUserNotification *)notification;
- (void)removeAllDeliveredNotifications;
- (void)scheduleNotification:(NSUserNotification *)notification;
- (void)removeScheduledNotification:(NSUserNotification *)notification;

@end

FOUNDATION_EXPORT NSString * const NSUserNotificationDefaultSoundName;
