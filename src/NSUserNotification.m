#if !defined(__ppc__) /* WHOLE-FILE: NSUserNotification is Mac OS X 10.8 and later and talks XPC */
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

#import <Foundation/NSUserNotification.h>
#import <Foundation/NSLegacyIvarAccess.h>
#include "CFOnce.h"
#import <Foundation/NSBundle.h>
#import <Foundation/NSProcessInfo.h>
#import <Foundation/NSThread.h>
#import <Foundation/NSUUID.h>
#import <Foundation/NSCoder.h>
#import <Foundation/NSData.h>
#import <Foundation/NSException.h>
#import <Foundation/NSObjCRuntime.h>
#import <Foundation/NSSet.h>

#include <dlfcn.h>
#include <math.h>
#include <objc/message.h>
#include <xpc/xpc.h>
#if !DARLING_NO_LIBDISPATCH
#include <dispatch/dispatch.h>
#endif

#define USERNOTED_MACH_SERVICE "com.apple.usernoted"
#define USERNOTED_SERVICE_ENV "__USERNOTED_SERVICE_NAME"

#define UN_KEY_OP "darling-op"
#define UN_KEY_ERR "err"
#define UN_KEY_BUNDLE_ID "bundle-id"
#define UN_KEY_BUNDLE_PATH "bundle-path"
#define UN_KEY_EXEC_PATH "exec-path"
#define UN_KEY_NOTIFICATION_ID "notification-id"
#define UN_KEY_TITLE "title"
#define UN_KEY_SUBTITLE "subtitle"
#define UN_KEY_BODY "body"
#define UN_KEY_ACTIONS "actions"
#define UN_KEY_IMAGE_DATA "image-data"
#define UN_KEY_SOUND_FILE "sound-file"
#define UN_KEY_IS_NSUSER "is-nsuser"
#define UN_KEY_TRIGGER_TYPE "trigger-type"
#define UN_KEY_FIRE_DATE "fire-date"
#define UN_KEY_TIME_INTERVAL "time-interval"
#define UN_KEY_REPEATS "repeats"
#define UN_KEY_ACTION_KEY "action-key"
#define UN_KEY_FOREGROUND "foreground"
#define UN_KEY_PRESENT_OPTIONS "present-options"
#define UN_KEY_IDENTIFIERS "identifiers"

#define UN_OP_CHECKIN "checkin"
#define UN_OP_POST "post"
#define UN_OP_REMOVE_DELIVERED "remove-delivered"
#define UN_OP_REMOVE_ALL_DELIVERED "remove-all-delivered"
#define UN_OP_REMOVE_PENDING "remove-pending"
#define UN_OP_ACTION_INVOKED "action-invoked"
#define UN_OP_WILL_PRESENT "will-present"
#define UN_PRESENT_SOUND (1 << 1)
#define UN_PRESENT_ALERT (1 << 2)

// AppKit's, which Foundation does not link with: only a program that has AppKit has images.
@protocol NSUserNotificationImage
- (NSData *)TIFFRepresentation;
@end
@protocol NSUserNotificationBitmap
+ (NSArray *)imageRepsWithData:(NSData *)data;
- (NSInteger)pixelsWide;
- (NSData *)representationUsingType:(NSUInteger)type properties:(NSDictionary *)properties;
@end
enum { kBitmapTypePNG = 4 }; // NSBitmapImageFileTypePNG

// The length of a repeat interval in seconds, counted from now as a month and a year have no fixed length.
// usernoted then repeats after that fixed time, also when a later month is longer.
static NSTimeInterval secondsOfInterval(NSDateComponents *components)
{
    // QUIRK: with a day of the week any interval is long enough. Not documented. Evidence: black-box
    // observation on macOS 26 (tier 2). Test: tests/nsusernotification-properties.m
    if (components.weekday != NSDateComponentUndefined && components.weekday > 0)
        return 7 * 86400;

    // Whole seconds, so that the difference is exact
    NSDate *now = [NSDate dateWithTimeIntervalSinceReferenceDate:floor([NSDate timeIntervalSinceReferenceDate])];
    return [[[NSCalendar currentCalendar] dateByAddingComponents:components toDate:now options:0] timeIntervalSinceDate:now];
}

static BOOL sameObject(id a, id b)
{
    return a == b || [a isEqual:b];
}

@implementation NSUserNotification

NS_EXTRA_SYNTHESIZE_COPY(NSUserNotification, identifier, _identifier, NSString *, identifier, setIdentifier:)
NS_EXTRA_SYNTHESIZE_COPY(NSUserNotification, title, _title, NSString *, title, setTitle:)
NS_EXTRA_SYNTHESIZE_COPY(NSUserNotification, subtitle, _subtitle, NSString *, subtitle, setSubtitle:)
NS_EXTRA_SYNTHESIZE_COPY(NSUserNotification, informativeText, _informativeText, NSString *, informativeText, setInformativeText:)
NS_EXTRA_SYNTHESIZE_COPY(NSUserNotification, actionButtonTitle, _actionButtonTitle, NSString *, actionButtonTitle, setActionButtonTitle:)
NS_EXTRA_SYNTHESIZE_COPY(NSUserNotification, otherButtonTitle, _otherButtonTitle, NSString *, otherButtonTitle, setOtherButtonTitle:)
NS_EXTRA_SYNTHESIZE_COPY(NSUserNotification, soundName, _soundName, NSString *, soundName, setSoundName:)
NS_EXTRA_SYNTHESIZE_COPY(NSUserNotification, userInfo, _userInfo, NSDictionary *, userInfo, setUserInfo:)
NS_EXTRA_SYNTHESIZE_COPY(NSUserNotification, deliveryDate, _deliveryDate, NSDate *, deliveryDate, setDeliveryDate:)
NS_EXTRA_SYNTHESIZE_COPY(NSUserNotification, actualDeliveryDate, _actualDeliveryDate, NSDate *, actualDeliveryDate, setActualDeliveryDate:)
NS_EXTRA_SYNTHESIZE_ASSIGN(NSUserNotification, hasActionButton, _hasActionButton, BOOL, hasActionButton, setHasActionButton:)
NS_EXTRA_SYNTHESIZE_ASSIGN(NSUserNotification, hasReplyButton, _hasReplyButton, BOOL, hasReplyButton, setHasReplyButton:)
NS_EXTRA_SYNTHESIZE_READONLY_ASSIGN(NSUserNotification, presented, _presented, BOOL, isPresented)
NS_EXTRA_SYNTHESIZE_READONLY_ASSIGN(NSUserNotification, remote, _remote, BOOL, isRemote)
NS_EXTRA_SYNTHESIZE_READONLY_ASSIGN(NSUserNotification, activationType, _activationType, NSUserNotificationActivationType, activationType)
NS_EXTRA_SYNTHESIZE_READONLY_OBJECT(NSUserNotification, additionalActivationAction, _additionalActivationAction, NSUserNotificationAction *, additionalActivationAction)
NS_EXTRA_SYNTHESIZE_COPY(NSUserNotification, additionalActions, _additionalActions, NSArray *, additionalActions, setAdditionalActions:)

NS_EXTRA_SYNTHESIZE_COPY(NSUserNotification, responsePlaceholder, _responsePlaceholder, NSString *, responsePlaceholder, setResponsePlaceholder:)
NS_EXTRA_SYNTHESIZE_COPY(NSUserNotification, deliveryTimeZone, _deliveryTimeZone, NSTimeZone *, deliveryTimeZone, setDeliveryTimeZone:)

- (NSImage *)contentImage
{
    @synchronized (self) {
        return [[NS_EXTRA(NSUserNotification, self)->_contentImage retain] autorelease];
    }
}

- (void)setContentImage:(NSImage *)image
{
    if (image != nil && ![(id)image isKindOfClass:NSClassFromString(@"NSImage")])
        [NSException raise:NSInvalidArgumentException format:@"The content image of a notification must be an NSImage"];
    image = [(id)image copy];
    @synchronized (self) {
        [NS_EXTRA(NSUserNotification, self)->_contentImage release];
        NS_EXTRA(NSUserNotification, self)->_contentImage = image;
    }
}

- (NSDateComponents *)deliveryRepeatInterval
{
    @synchronized (self) {
        return [[NS_EXTRA(NSUserNotification, self)->_deliveryRepeatInterval retain] autorelease];
    }
}

- (void)setDeliveryRepeatInterval:(NSDateComponents *)interval
{
    if (interval != nil && secondsOfInterval(interval) < 60)
        [NSException raise:NSInvalidArgumentException format:@"A notification can repeat once a minute at most"];
    interval = [interval copy];
    @synchronized (self) {
        [NS_EXTRA(NSUserNotification, self)->_deliveryRepeatInterval release];
        NS_EXTRA(NSUserNotification, self)->_deliveryRepeatInterval = interval;
    }
}

- (NSAttributedString *)response
{
    return nil;
}

- (BOOL)isEqual:(id)other
{
    if (self == other)
        return YES;
    if (![other isKindOfClass:[NSUserNotification class]])
        return NO;

    // QUIRK: what the program set makes two notifications equal, except the content image; the same
    // identifier is not enough. Not documented. Evidence: black-box observation on macOS 26 (tier 2).
    // Test: tests/nsusernotification-properties.m
    NSUserNotification *o = other;
    return sameObject(self.identifier, o.identifier) && sameObject(self.title, o.title) &&
           sameObject(self.subtitle, o.subtitle) && sameObject(self.informativeText, o.informativeText) &&
           sameObject(self.actionButtonTitle, o.actionButtonTitle) &&
           sameObject(self.otherButtonTitle, o.otherButtonTitle) && sameObject(self.soundName, o.soundName) &&
           sameObject(self.userInfo, o.userInfo) && sameObject(self.deliveryDate, o.deliveryDate) &&
           sameObject(self.deliveryTimeZone, o.deliveryTimeZone) &&
           sameObject(self.deliveryRepeatInterval, o.deliveryRepeatInterval) &&
           sameObject(self.responsePlaceholder, o.responsePlaceholder) &&
           sameObject(self.additionalActions, o.additionalActions) &&
           self.hasActionButton == o.hasActionButton && self.hasReplyButton == o.hasReplyButton;
}

- (NSUInteger)hash
{
    return [self.identifier hash] ^ [self.title hash] ^ [self.informativeText hash];
}

- (instancetype)init
{
    self = [super init];
    if (self) {
        NS_EXTRA(NSUserNotification, self)->_hasActionButton = YES;
        NS_EXTRA(NSUserNotification, self)->_actionButtonTitle = [@"Show" retain];
        NS_EXTRA(NSUserNotification, self)->_otherButtonTitle = [@"Close" retain];
    }
    return self;
}

- (void)dealloc {
    [NS_EXTRA(NSUserNotification, self)->_identifier release];
    [NS_EXTRA(NSUserNotification, self)->_title release];
    [NS_EXTRA(NSUserNotification, self)->_subtitle release];
    [NS_EXTRA(NSUserNotification, self)->_informativeText release];
    [NS_EXTRA(NSUserNotification, self)->_actionButtonTitle release];
    [NS_EXTRA(NSUserNotification, self)->_otherButtonTitle release];
    [NS_EXTRA(NSUserNotification, self)->_soundName release];
    [NS_EXTRA(NSUserNotification, self)->_userInfo release];
    [NS_EXTRA(NSUserNotification, self)->_deliveryDate release];
    [NS_EXTRA(NSUserNotification, self)->_actualDeliveryDate release];
    [NS_EXTRA(NSUserNotification, self)->_additionalActivationAction release];
    [NS_EXTRA(NSUserNotification, self)->_additionalActions release];
    [NS_EXTRA(NSUserNotification, self)->_contentImage release];
    [NS_EXTRA(NSUserNotification, self)->_responsePlaceholder release];
    [NS_EXTRA(NSUserNotification, self)->_deliveryTimeZone release];
    [NS_EXTRA(NSUserNotification, self)->_deliveryRepeatInterval release];
    NS_EXTRA_FREE(NSUserNotification, self);
    [super dealloc];
}

- (id)copyWithZone:(NSZone *)zone
{
    NSUserNotification *copy = [[NSUserNotification allocWithZone:zone] init];
    copy.identifier = self.identifier;
    copy.title = self.title;
    copy.subtitle = self.subtitle;
    copy.informativeText = self.informativeText;
    copy.actionButtonTitle = self.actionButtonTitle;
    copy.otherButtonTitle = self.otherButtonTitle;
    copy.soundName = self.soundName;
    copy.userInfo = self.userInfo;
    copy.deliveryDate = self.deliveryDate;
    copy.actualDeliveryDate = self.actualDeliveryDate;
    copy.hasActionButton = self.hasActionButton;
    copy.hasReplyButton = self.hasReplyButton;
    NS_EXTRA(NSUserNotification, copy)->_presented = self.presented;
    NS_EXTRA(NSUserNotification, copy)->_remote = self.remote;
    NS_EXTRA(NSUserNotification, copy)->_activationType = self.activationType;
    NS_EXTRA(NSUserNotification, copy)->_additionalActivationAction = [self.additionalActivationAction copyWithZone:zone];
    copy.additionalActions = self.additionalActions;
    copy.contentImage = self.contentImage;
    copy.responsePlaceholder = self.responsePlaceholder;
    copy.deliveryTimeZone = self.deliveryTimeZone;
    // Checked already; a month is not as long every month
    NS_EXTRA(NSUserNotification, copy)->_deliveryRepeatInterval = [self.deliveryRepeatInterval copy];
    return copy;
}

+ (BOOL)supportsSecureCoding {
    return YES;
}

- (void)encodeWithCoder:(NSCoder *)coder {
    [coder encodeObject:NS_EXTRA(NSUserNotification, self)->_identifier forKey:@"identifier"];
    [coder encodeObject:NS_EXTRA(NSUserNotification, self)->_title forKey:@"title"];
    [coder encodeObject:NS_EXTRA(NSUserNotification, self)->_subtitle forKey:@"subtitle"];
    [coder encodeObject:NS_EXTRA(NSUserNotification, self)->_informativeText forKey:@"informativeText"];
    [coder encodeObject:NS_EXTRA(NSUserNotification, self)->_actionButtonTitle forKey:@"actionButtonTitle"];
    [coder encodeObject:NS_EXTRA(NSUserNotification, self)->_otherButtonTitle forKey:@"otherButtonTitle"];
    [coder encodeObject:NS_EXTRA(NSUserNotification, self)->_soundName forKey:@"soundName"];
    [coder encodeObject:NS_EXTRA(NSUserNotification, self)->_deliveryDate forKey:@"deliveryDate"];
    [coder encodeObject:NS_EXTRA(NSUserNotification, self)->_actualDeliveryDate forKey:@"actualDeliveryDate"];
    [coder encodeObject:NS_EXTRA(NSUserNotification, self)->_additionalActions forKey:@"additionalActions"];
    [coder encodeObject:NS_EXTRA(NSUserNotification, self)->_userInfo forKey:@"userInfo"];
    [coder encodeObject:NS_EXTRA(NSUserNotification, self)->_contentImage forKey:@"contentImage"];
    [coder encodeObject:NS_EXTRA(NSUserNotification, self)->_responsePlaceholder forKey:@"responsePlaceholder"];
    [coder encodeObject:NS_EXTRA(NSUserNotification, self)->_deliveryTimeZone forKey:@"deliveryTimeZone"];
    [coder encodeObject:NS_EXTRA(NSUserNotification, self)->_deliveryRepeatInterval forKey:@"deliveryRepeatInterval"];
    [coder encodeBool:NS_EXTRA(NSUserNotification, self)->_hasActionButton forKey:@"hasActionButton"];
    [coder encodeBool:NS_EXTRA(NSUserNotification, self)->_hasReplyButton forKey:@"hasReplyButton"];
}

- (instancetype)initWithCoder:(NSCoder *)coder {
    self = [super init];
    if (self) {
        Class imageClass = NSClassFromString(@"NSImage"); // none in a program without AppKit
        NS_EXTRA(NSUserNotification, self)->_identifier = [[coder decodeObjectForKey:@"identifier"] copy];
        NS_EXTRA(NSUserNotification, self)->_title = [[coder decodeObjectForKey:@"title"] copy];
        NS_EXTRA(NSUserNotification, self)->_subtitle = [[coder decodeObjectForKey:@"subtitle"] copy];
        NS_EXTRA(NSUserNotification, self)->_informativeText = [[coder decodeObjectForKey:@"informativeText"] copy];
        NS_EXTRA(NSUserNotification, self)->_actionButtonTitle = [[coder decodeObjectForKey:@"actionButtonTitle"] copy];
        NS_EXTRA(NSUserNotification, self)->_otherButtonTitle = [[coder decodeObjectForKey:@"otherButtonTitle"] copy];
        NS_EXTRA(NSUserNotification, self)->_soundName = [[coder decodeObjectForKey:@"soundName"] copy];
        NS_EXTRA(NSUserNotification, self)->_deliveryDate = [[coder decodeObjectOfClass:[NSDate class] forKey:@"deliveryDate"] copy];
        NS_EXTRA(NSUserNotification, self)->_actualDeliveryDate = [[coder decodeObjectOfClass:[NSDate class] forKey:@"actualDeliveryDate"] copy];
        NS_EXTRA(NSUserNotification, self)->_additionalActions = [[coder decodeObjectOfClasses:[NSSet setWithObjects:[NSArray class], [NSUserNotificationAction class], nil]
                                                                                                 forKey:@"additionalActions"] copy];
        NS_EXTRA(NSUserNotification, self)->_userInfo = [[coder decodePropertyListForKey:@"userInfo"] copy];
        NS_EXTRA(NSUserNotification, self)->_contentImage = imageClass ? [[coder decodeObjectOfClass:imageClass forKey:@"contentImage"] copy] : nil;
        NS_EXTRA(NSUserNotification, self)->_responsePlaceholder = [[coder decodeObjectForKey:@"responsePlaceholder"] copy];
        NS_EXTRA(NSUserNotification, self)->_deliveryTimeZone = [[coder decodeObjectOfClass:[NSTimeZone class] forKey:@"deliveryTimeZone"] copy];
        NS_EXTRA(NSUserNotification, self)->_deliveryRepeatInterval = [[coder decodeObjectOfClass:[NSDateComponents class] forKey:@"deliveryRepeatInterval"] copy];
        NS_EXTRA(NSUserNotification, self)->_hasActionButton = [coder decodeBoolForKey:@"hasActionButton"];
        NS_EXTRA(NSUserNotification, self)->_hasReplyButton = [coder decodeBoolForKey:@"hasReplyButton"];
    }
    return self;
}

@end

@implementation NSUserNotificationAction

NS_EXTRA_SYNTHESIZE_READONLY_OBJECT(NSUserNotificationAction, identifier, _identifier, NSString *, identifier)
NS_EXTRA_SYNTHESIZE_READONLY_OBJECT(NSUserNotificationAction, title, _title, NSString *, title)

+ (instancetype)actionWithIdentifier:(NSString *)identifier title:(NSString *)title
{
    NSUserNotificationAction *action = [[[self alloc] init] autorelease];
    NS_EXTRA(NSUserNotificationAction, action)->_identifier = [identifier copy];
    NS_EXTRA(NSUserNotificationAction, action)->_title = [title copy];
    return action;
}

+ (BOOL)supportsSecureCoding {
    return YES;
}

- (void)encodeWithCoder:(NSCoder *)coder {
    [coder encodeObject:NS_EXTRA(NSUserNotificationAction, self)->_identifier forKey:@"identifier"];
    [coder encodeObject:NS_EXTRA(NSUserNotificationAction, self)->_title forKey:@"title"];
}

- (instancetype)initWithCoder:(NSCoder *)coder {
    self = [super init];
    if (self) {
        NS_EXTRA(NSUserNotificationAction, self)->_identifier = [[coder decodeObjectForKey:@"identifier"] copy];
        NS_EXTRA(NSUserNotificationAction, self)->_title = [[coder decodeObjectForKey:@"title"] copy];
    }
    return self;
}

- (void)dealloc
{
    [NS_EXTRA(NSUserNotificationAction, self)->_identifier release];
    [NS_EXTRA(NSUserNotificationAction, self)->_title release];
    [super dealloc];
}

- (BOOL)isEqual:(id)other
{
    return self == other || ([other isKindOfClass:[NSUserNotificationAction class]] &&
                             sameObject(self.identifier, [other identifier]) && sameObject(self.title, [other title]));
}

- (NSUInteger)hash
{
    return [self.identifier hash] ^ [self.title hash];
}

- (id)copyWithZone:(NSZone *)zone
{
    NSUserNotificationAction *copy = [[[self class] allocWithZone:zone] init];
    NS_EXTRA(NSUserNotificationAction, copy)->_identifier = [self.identifier copyWithZone:zone];
    NS_EXTRA(NSUserNotificationAction, copy)->_title = [self.title copyWithZone:zone];
    return copy;
}

@end

@implementation NSUserNotificationCenter

static NSUserNotificationCenter *_defaultUserNotificationCenter = nil;
static xpc_connection_t s_foundation_usernoted_conn = NULL;
static __CFOnceToken s_foundation_conn_once;

NS_EXTRA_SYNTHESIZE_ASSIGN(NSUserNotificationCenter, delegate, _delegate, id<NSUserNotificationCenterDelegate>, delegate, setDelegate:)

// The NSApplication if there is one, without making it, and whether it is active. The same as application_is_active() of
// UserNotifications (UNUserNotificationCenter.m).
static id application(void)
{
    id *pointer = dlsym(RTLD_DEFAULT, "NSApp");
    return pointer != NULL ? *pointer : nil;
}

static BOOL applicationIsActive(void)
{
    id app = application();
    return [app respondsToSelector:@selector(isActive)] && ((BOOL (*)(id, SEL))objc_msgSend)(app, @selector(isActive));
}

// A notification is due: whether to show it. The active application shows only what its delegate wants to show.
static BOOL shouldPresent(NSUserNotificationCenter *center, NSUserNotification *notification, BOOL active)
{
    id<NSUserNotificationCenterDelegate> delegate = center.delegate;
    BOOL present = !active ||
                   ([delegate respondsToSelector:@selector(userNotificationCenter:shouldPresentNotification:)] &&
                    [delegate userNotificationCenter:center shouldPresentNotification:notification]);

    notification.actualDeliveryDate = [NSDate date];
    NS_EXTRA(NSUserNotification, notification)->_presented = present;
    return present;
}

static BOOL isDelivered(NSUserNotificationCenter *center, NSUserNotification *notification)
{
    @synchronized (center) {
        return [NS_EXTRA(NSUserNotificationCenter, center)->_deliveredNotifications indexOfObjectIdenticalTo:notification] != NSNotFound;
    }
}

static void tellDelivered(NSUserNotificationCenter *center, NSUserNotification *notification)
{
    id<NSUserNotificationCenterDelegate> delegate = center.delegate;
    if ([delegate respondsToSelector:@selector(userNotificationCenter:didDeliverNotification:)])
        [delegate userNotificationCenter:center didDeliverNotification:notification];
}

#if __BLOCKS__
static NSUserNotification *notificationWithIdentifier(NSArray *notifications, NSString *identifier)
{
    for (NSUserNotification *notification in notifications) {
        if ([notification.identifier isEqualToString:identifier])
            return notification;
    }
    return nil;
}

// A scheduled notification is due; usernoted waits for the answer whether to show it.
static void handleDueNotification(xpc_object_t request)
{
    NSUserNotificationCenter *center = [NSUserNotificationCenter defaultUserNotificationCenter];
    const char *ident = xpc_dictionary_get_string(request, UN_KEY_NOTIFICATION_ID);
    NSString *identifier = ident ? [NSString stringWithUTF8String:ident] : @"";
    NSUserNotification *notification;

    @synchronized (center) {
        NSMutableArray *scheduled = NS_EXTRA(NSUserNotificationCenter, center)->_scheduledNotifications;
        NSMutableArray *delivered = NS_EXTRA(NSUserNotificationCenter, center)->_deliveredNotifications;
        notification = [[notificationWithIdentifier(scheduled, identifier) retain] autorelease];
        if (notification.deliveryRepeatInterval != nil)
            notification = [[notification copy] autorelease]; // it stays scheduled for the next time
        else if (notification != nil)
            [scheduled removeObjectAtIndex:[scheduled indexOfObjectIdenticalTo:notification]]; // only this time of it
        if (notification != nil) {
            NSUserNotification *earlier = notificationWithIdentifier(delivered, identifier);
            if (earlier != nil)
                [delivered removeObjectIdenticalTo:earlier];
            [delivered addObject:notification];
        }
    }

    // Not shown when the program has removed it, before or while the delegate was asked
    BOOL present = notification != nil && shouldPresent(center, notification, applicationIsActive());
    BOOL removed = notification == nil || !isDelivered(center, notification);
    xpc_object_t reply = xpc_dictionary_create_reply(request);
    if (reply != NULL) {
        xpc_dictionary_set_bool(reply, UN_KEY_FOREGROUND, true);
        xpc_dictionary_set_int64(reply, UN_KEY_PRESENT_OPTIONS, present && !removed ? UN_PRESENT_ALERT | UN_PRESENT_SOUND : 0);
        xpc_connection_send_message(s_foundation_usernoted_conn, reply);
        xpc_release(reply);
    }
    if (!removed)
        tellDelivered(center, notification);
}

static void handle_foundation_daemon_message(xpc_object_t msg)
{
    const char *op = xpc_dictionary_get_string(msg, UN_KEY_OP);
    if (op && strcmp(op, UN_OP_WILL_PRESENT) == 0) {
        if (!xpc_dictionary_get_bool(msg, UN_KEY_IS_NSUSER))
            return; // meant for UserNotifications
        xpc_retain(msg);
        dispatch_async(dispatch_get_main_queue(), ^{
            handleDueNotification(msg);
            xpc_release(msg);
        });
        return;
    }
    if (!op || strcmp(op, UN_OP_ACTION_INVOKED) != 0)
        return;

    const char *ident = xpc_dictionary_get_string(msg, UN_KEY_NOTIFICATION_ID);
    const char *action_key = xpc_dictionary_get_string(msg, UN_KEY_ACTION_KEY);
    const char *title = xpc_dictionary_get_string(msg, UN_KEY_TITLE);
    const char *subtitle = xpc_dictionary_get_string(msg, UN_KEY_SUBTITLE);
    const char *body = xpc_dictionary_get_string(msg, UN_KEY_BODY);

    NSUserNotificationCenter *center = [NSUserNotificationCenter defaultUserNotificationCenter];
    NSString *notification_id = ident ? [NSString stringWithUTF8String:ident] : @"";

    NSUserNotification *found;
    @synchronized (center) {
        found = [[notificationWithIdentifier(NS_EXTRA(NSUserNotificationCenter, center)->_deliveredNotifications, notification_id) copy] autorelease];
    }
    if (!found) {
        found = [[[NSUserNotification alloc] init] autorelease];
        found.identifier = notification_id;
        if (title) found.title = [NSString stringWithUTF8String:title];
        if (subtitle) found.subtitle = [NSString stringWithUTF8String:subtitle];
        if (body) found.informativeText = [NSString stringWithUTF8String:body];
    }

    if (!action_key || strcmp(action_key, "default") == 0) {
        NS_EXTRA(NSUserNotification, found)->_activationType = NSUserNotificationActivationTypeContentsClicked;
    } else if (found.actionButtonTitle && [found.actionButtonTitle isEqualToString:[NSString stringWithUTF8String:action_key]]) {
        NS_EXTRA(NSUserNotification, found)->_activationType = NSUserNotificationActivationTypeActionButtonClicked;
    } else {
        NS_EXTRA(NSUserNotification, found)->_activationType = NSUserNotificationActivationTypeAdditionalActionClicked;
        NS_EXTRA(NSUserNotification, found)->_additionalActivationAction = [[NSUserNotificationAction actionWithIdentifier:[NSString stringWithUTF8String:action_key]
                                                                                       title:[NSString stringWithUTF8String:action_key]] retain];
    }

    dispatch_async(dispatch_get_main_queue(), ^{
        id<NSUserNotificationCenterDelegate> del = center.delegate;
        if ([del respondsToSelector:@selector(userNotificationCenter:didActivateNotification:)]) {
            [del userNotificationCenter:center didActivateNotification:found];
        }
    });
}
#endif /* __BLOCKS__ */

#if __BLOCKS__
static xpc_connection_t get_foundation_usernoted_conn(void)
{
    CF_ONCE_BEGIN(s_foundation_conn_once)
        const char *service_name = getenv(USERNOTED_SERVICE_ENV);
        if (!service_name)
            service_name = USERNOTED_MACH_SERVICE;

        s_foundation_usernoted_conn = xpc_connection_create_mach_service(service_name,
            NULL, 0);

        xpc_connection_set_event_handler(s_foundation_usernoted_conn, ^(xpc_object_t event) {
            if (xpc_get_type(event) == XPC_TYPE_DICTIONARY) {
                handle_foundation_daemon_message(event);
            }
        });
        xpc_connection_resume(s_foundation_usernoted_conn);

        NSBundle *bundle = [NSBundle mainBundle];
        NSString *bid = [bundle bundleIdentifier] ? [bundle bundleIdentifier] : [[NSProcessInfo processInfo] processName];
        NSString *bpath = [bundle bundlePath];
        NSString *epath = [bundle executablePath];

        xpc_object_t checkin = xpc_dictionary_create(NULL, NULL, 0);
        xpc_dictionary_set_string(checkin, UN_KEY_OP, UN_OP_CHECKIN);
        if (bid) xpc_dictionary_set_string(checkin, UN_KEY_BUNDLE_ID, [bid UTF8String]);
        if (bpath) xpc_dictionary_set_string(checkin, UN_KEY_BUNDLE_PATH, [bpath UTF8String]);
        if (epath) xpc_dictionary_set_string(checkin, UN_KEY_EXEC_PATH, [epath UTF8String]);

        xpc_connection_send_message(s_foundation_usernoted_conn, checkin);
        xpc_release(checkin);
    CF_ONCE_END(s_foundation_conn_once);

    return s_foundation_usernoted_conn;
}
#endif /* __BLOCKS__ */

// The image as a PNG of its largest size.
static NSData *pngOfImage(id<NSUserNotificationImage> image)
{
    id<NSUserNotificationBitmap> largest = nil;

    for (id<NSUserNotificationBitmap> bitmap in [NSClassFromString(@"NSBitmapImageRep") imageRepsWithData:[image TIFFRepresentation]]) {
        if ([bitmap pixelsWide] > [largest pixelsWide])
            largest = bitmap;
    }
    return [largest representationUsingType:kBitmapTypePNG properties:[NSDictionary dictionary]];
}

// What usernoted shows, now or later.
static xpc_object_t createPostMessage(NSUserNotification *notification)
{
	xpc_object_t msg = xpc_dictionary_create(NULL, NULL, 0);
	xpc_dictionary_set_string(msg, UN_KEY_OP, UN_OP_POST);
	xpc_dictionary_set_bool(msg, UN_KEY_IS_NSUSER, true);

	NSBundle *bundle = [NSBundle mainBundle];
	NSString *bid = [bundle bundleIdentifier] ? [bundle bundleIdentifier] : [[NSProcessInfo processInfo] processName];
	if (bid) xpc_dictionary_set_string(msg, UN_KEY_BUNDLE_ID, [bid UTF8String]);
	if (notification.identifier) xpc_dictionary_set_string(msg, UN_KEY_NOTIFICATION_ID, [notification.identifier UTF8String]);
	if (notification.title) xpc_dictionary_set_string(msg, UN_KEY_TITLE, [notification.title UTF8String]);
	if (notification.subtitle) xpc_dictionary_set_string(msg, UN_KEY_SUBTITLE, [notification.subtitle UTF8String]);
	if (notification.informativeText) xpc_dictionary_set_string(msg, UN_KEY_BODY, [notification.informativeText UTF8String]);
	if (notification.soundName) xpc_dictionary_set_string(msg, UN_KEY_SOUND_FILE, [notification.soundName UTF8String]);

	NSData *image = pngOfImage((id)notification.contentImage);
	if (image) xpc_dictionary_set_data(msg, UN_KEY_IMAGE_DATA, [image bytes], [image length]);

	if (notification.hasActionButton && notification.actionButtonTitle) {
		xpc_object_t act_arr = xpc_array_create(NULL, 0);
		xpc_array_set_string(act_arr, XPC_ARRAY_APPEND, [notification.actionButtonTitle UTF8String]);
		xpc_array_set_string(act_arr, XPC_ARRAY_APPEND, [notification.actionButtonTitle UTF8String]);

		for (NSUserNotificationAction *act in notification.additionalActions) {
			xpc_array_set_string(act_arr, XPC_ARRAY_APPEND, [act.identifier UTF8String]);
			xpc_array_set_string(act_arr, XPC_ARRAY_APPEND, [act.title UTF8String]);
		}
		xpc_dictionary_set_value(msg, UN_KEY_ACTIONS, act_arr);
		xpc_release(act_arr);
	}
	return msg;
}

+ (NSUserNotificationCenter *)defaultUserNotificationCenter {
	static __CFOnceToken onceToken;
	CF_ONCE_BEGIN(onceToken)
		_defaultUserNotificationCenter = [[NSUserNotificationCenter alloc] init];
	CF_ONCE_END(onceToken);
	return _defaultUserNotificationCenter;
}

- (instancetype)init {
	self = [super init];
	if (self) {
		NS_EXTRA(NSUserNotificationCenter, self)->_deliveredNotifications = [[NSMutableArray alloc] init];
		NS_EXTRA(NSUserNotificationCenter, self)->_scheduledNotifications = [[NSMutableArray alloc] init];
		get_foundation_usernoted_conn();
	}
	return self;
}

- (void)dealloc {
	[NS_EXTRA(NSUserNotificationCenter, self)->_deliveredNotifications release];
	[NS_EXTRA(NSUserNotificationCenter, self)->_scheduledNotifications release];
	NS_EXTRA_FREE(NSUserNotificationCenter, self);
	[super dealloc];
}

- (NSArray<NSUserNotification *> *)deliveredNotifications {
	@synchronized (self) {
		return [[NS_EXTRA(NSUserNotificationCenter, self)->_deliveredNotifications copy] autorelease];
	}
}

- (NSArray<NSUserNotification *> *)scheduledNotifications {
	@synchronized (self) {
		return [[NS_EXTRA(NSUserNotificationCenter, self)->_scheduledNotifications copy] autorelease];
	}
}

#if __BLOCKS__
// Sends the message and releases it
static void showNow(NSUserNotificationCenter *center, NSUserNotification *notification, xpc_object_t msg)
{
	xpc_connection_send_message_with_reply(get_foundation_usernoted_conn(), msg, dispatch_get_main_queue(), ^(xpc_object_t reply) {
		tellDelivered(center, notification);
	});
	xpc_release(msg);
}

- (void)deliverNotification:(NSUserNotification *)notification {
	if (!notification)
		return;

	if (!notification.identifier) {
		notification.identifier = [[NSUUID UUID] UUIDString];
	}

	@synchronized (self) {
		[NS_EXTRA(NSUserNotificationCenter, self)->_deliveredNotifications addObject:notification];
	}

	xpc_object_t msg = createPostMessage(notification);
	xpc_dictionary_set_int64(msg, UN_KEY_TRIGGER_TYPE, 0);

	// At once if there is nothing to ask, as a command line tool may exit next. The delegate and NSApp are for the main thread.
	if (application() == nil || ([NSThread isMainThread] && !applicationIsActive())) {
		shouldPresent(self, notification, NO);
		showNow(self, notification, msg);
		return;
	}
	dispatch_async(dispatch_get_main_queue(), ^{
		BOOL present = isDelivered(self, notification) && shouldPresent(self, notification, applicationIsActive());
		BOOL removed = !isDelivered(self, notification);
		if (present && !removed) {
			showNow(self, notification, msg);
			return;
		}
		xpc_release(msg);
		if (!removed)
			tellDelivered(self, notification);
	});
}
#endif /* __BLOCKS__ */

- (void)removeDeliveredNotification:(NSUserNotification *)notification {
	if (!notification)
		return;

	@synchronized (self) {
		[NS_EXTRA(NSUserNotificationCenter, self)->_deliveredNotifications removeObject:notification];
	}

	xpc_connection_t conn = get_foundation_usernoted_conn();
	xpc_object_t msg = xpc_dictionary_create(NULL, NULL, 0);
	xpc_dictionary_set_string(msg, UN_KEY_OP, UN_OP_REMOVE_DELIVERED);

	NSBundle *bundle = [NSBundle mainBundle];
	NSString *bid = [bundle bundleIdentifier] ? [bundle bundleIdentifier] : [[NSProcessInfo processInfo] processName];
	if (bid) xpc_dictionary_set_string(msg, UN_KEY_BUNDLE_ID, [bid UTF8String]);

	if (notification.identifier) {
		xpc_object_t arr = xpc_array_create(NULL, 0);
		xpc_array_set_string(arr, XPC_ARRAY_APPEND, [notification.identifier UTF8String]);
		xpc_dictionary_set_value(msg, UN_KEY_IDENTIFIERS, arr);
		xpc_release(arr);
	}

	xpc_connection_send_message(conn, msg);
	xpc_release(msg);
}

- (void)removeAllDeliveredNotifications {
	@synchronized (self) {
		[NS_EXTRA(NSUserNotificationCenter, self)->_deliveredNotifications removeAllObjects];
	}

	xpc_connection_t conn = get_foundation_usernoted_conn();
	xpc_object_t msg = xpc_dictionary_create(NULL, NULL, 0);
	xpc_dictionary_set_string(msg, UN_KEY_OP, UN_OP_REMOVE_ALL_DELIVERED);

	NSBundle *bundle = [NSBundle mainBundle];
	NSString *bid = [bundle bundleIdentifier] ? [bundle bundleIdentifier] : [[NSProcessInfo processInfo] processName];
	if (bid) xpc_dictionary_set_string(msg, UN_KEY_BUNDLE_ID, [bid UTF8String]);

	xpc_connection_send_message(conn, msg);
	xpc_release(msg);
}

- (void)scheduleNotification:(NSUserNotification *)notification {
	if (!notification)
		return;

	if (!notification.identifier) {
		notification.identifier = [[NSUUID UUID] UUIDString];
	}

	@synchronized (self) {
		[NS_EXTRA(NSUserNotificationCenter, self)->_scheduledNotifications addObject:notification];
	}

	xpc_connection_t conn = get_foundation_usernoted_conn();
	xpc_object_t msg = createPostMessage(notification);
	xpc_dictionary_set_int64(msg, UN_KEY_TRIGGER_TYPE, 1);
	if (notification.deliveryDate) {
		xpc_dictionary_set_double(msg, UN_KEY_FIRE_DATE, [notification.deliveryDate timeIntervalSince1970]);
	}
	if (notification.deliveryRepeatInterval) {
		xpc_dictionary_set_double(msg, UN_KEY_TIME_INTERVAL, secondsOfInterval(notification.deliveryRepeatInterval));
		xpc_dictionary_set_bool(msg, UN_KEY_REPEATS, true);
	}

	xpc_connection_send_message(conn, msg);
	xpc_release(msg);
}

- (void)removeScheduledNotification:(NSUserNotification *)notification {
	if (!notification)
		return;

	@synchronized (self) {
		[NS_EXTRA(NSUserNotificationCenter, self)->_scheduledNotifications removeObject:notification];
	}

	xpc_connection_t conn = get_foundation_usernoted_conn();
	xpc_object_t msg = xpc_dictionary_create(NULL, NULL, 0);
	xpc_dictionary_set_string(msg, UN_KEY_OP, UN_OP_REMOVE_PENDING);

	NSBundle *bundle = [NSBundle mainBundle];
	NSString *bid = [bundle bundleIdentifier] ? [bundle bundleIdentifier] : [[NSProcessInfo processInfo] processName];
	if (bid) xpc_dictionary_set_string(msg, UN_KEY_BUNDLE_ID, [bid UTF8String]);

	if (notification.identifier) {
		xpc_object_t arr = xpc_array_create(NULL, 0);
		xpc_array_set_string(arr, XPC_ARRAY_APPEND, [notification.identifier UTF8String]);
		xpc_dictionary_set_value(msg, UN_KEY_IDENTIFIERS, arr);
		xpc_release(arr);
	}

	xpc_connection_send_message(conn, msg);
	xpc_release(msg);
}

@end

NSString * const NSUserNotificationDefaultSoundName = @"DefaultSoundName";
#endif /* !__ppc__ */
