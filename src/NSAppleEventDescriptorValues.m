/*
 This file is part of Darling.

 Copyright (C) 2026 Darling Team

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

// NSAppleEventDescriptor: descriptors for doubles, dates, file and application URLs, bundle identifiers and process
// identifiers, their accessors, -isRecordDescriptor and -sendEventWithOptions:timeout:error:, from the public header
// documentation. The descriptor types are the Apple Event Manager type codes.

#import <Foundation/Foundation.h>
#include "CFOnce.h"
#import <Foundation/NSAppleEventDescriptor.h>
#if !DARLING_NO_LIBDISPATCH
#include <dispatch/dispatch.h>
#endif
#include <dlfcn.h>
#include <limits.h>
#include <math.h>
#include <string.h>
#include <unistd.h>

#define DARLING_AE_TYPE(a, b, c, d) ((((DescType)(a)) << 24) | (((DescType)(b)) << 16) | (((DescType)(c)) << 8) | ((DescType)(d)))

enum {
    DarlingTypeApplicationURL = DARLING_AE_TYPE('a', 'p', 'r', 'l'),
    DarlingTypeProcessSerialNumber = DARLING_AE_TYPE('p', 's', 'n', ' '),
};

// Seconds from 1904-01-01 (the Apple Event epoch) to 1970-01-01.
static const int64_t DarlingAEEpochTo1970 = 2082844800LL;

// Foundation cannot link directly against AE (AE links against Foundation), so resolve the additional AE functions at
// runtime from AE.framework just like NSAppleEventDescriptor.m does.
#define AE_PATH "/System/Library/Frameworks/CoreServices.framework/Versions/A/Frameworks/AE.framework/Versions/A/AE"

static struct {
    __typeof__(AEInitializeDesc) *initializeDesc;
    __typeof__(AEDisposeDesc) *disposeDesc;
    __typeof__(AECheckIsRecord) *checkIsRecord;
    __typeof__(AESendMessage) *sendMessage;
} aeExtras;

static void loadAEExtras(void)
{
    static __CFOnceToken once;
    CF_ONCE_BEGIN(once)
        void *h = dlopen(AE_PATH, RTLD_LAZY | RTLD_GLOBAL);
        if (h == NULL)
            return;
        aeExtras.initializeDesc = dlsym(h, "AEInitializeDesc");
        aeExtras.disposeDesc = dlsym(h, "AEDisposeDesc");
        aeExtras.checkIsRecord = dlsym(h, "AECheckIsRecord");
        aeExtras.sendMessage = dlsym(h, "AESendMessage");
    CF_ONCE_END(once);
}

@implementation NSAppleEventDescriptor (NSAppleEventDescriptorValues)

+ (NSAppleEventDescriptor *)descriptorWithDouble:(double)doubleValue
{
    return [self descriptorWithDescriptorType:typeIEEE64BitFloatingPoint bytes:&doubleValue length:sizeof(doubleValue)];
}

// A date is a LongDateTime: whole seconds since 1904-01-01 in local time, as a signed 64-bit integer.
+ (NSAppleEventDescriptor *)descriptorWithDate:(NSDate *)date
{
    if (date == nil)
        return nil;
    NSTimeInterval since1970 = [date timeIntervalSince1970];
    int64_t local = (int64_t)floor(since1970) + (int64_t)[[NSTimeZone localTimeZone] secondsFromGMTForDate:date] + DarlingAEEpochTo1970;
    return [self descriptorWithDescriptorType:typeLongDateTime bytes:&local length:sizeof(local)];
}

+ (NSAppleEventDescriptor *)descriptorWithFileURL:(NSURL *)fileURL
{
    NSData *data = [[fileURL absoluteString] dataUsingEncoding:NSUTF8StringEncoding];
    return data ? [self descriptorWithDescriptorType:typeFileURL data:data] : nil;
}

+ (NSAppleEventDescriptor *)descriptorWithApplicationURL:(NSURL *)applicationURL
{
    NSData *data = [[applicationURL absoluteString] dataUsingEncoding:NSUTF8StringEncoding];
    return data ? [self descriptorWithDescriptorType:DarlingTypeApplicationURL data:data] : nil;
}

+ (NSAppleEventDescriptor *)descriptorWithBundleIdentifier:(NSString *)bundleIdentifier
{
    NSData *data = [bundleIdentifier dataUsingEncoding:NSUTF8StringEncoding];
    return data ? [self descriptorWithDescriptorType:typeApplicationBundleID data:data] : nil;
}

+ (NSAppleEventDescriptor *)descriptorWithProcessIdentifier:(pid_t)processIdentifier
{
    return [self descriptorWithDescriptorType:typeKernelProcessID bytes:&processIdentifier length:sizeof(processIdentifier)];
}

// A process serial number with the "current process" low word.
+ (NSAppleEventDescriptor *)currentProcessDescriptor
{
    UInt32 psn[2] = { 0, 2 };
    return [self descriptorWithDescriptorType:DarlingTypeProcessSerialNumber bytes:psn length:sizeof(psn)];
}

- (double)doubleValue
{
    NSAppleEventDescriptor *coerced = [self coerceToDescriptorType:typeIEEE64BitFloatingPoint];
    NSData *data = [coerced data];
    if ([data length] != sizeof(double))
        return 0;
    double v = 0;
    memcpy(&v, [data bytes], sizeof(v));
    return v;
}

- (NSDate *)dateValue
{
    NSAppleEventDescriptor *coerced = [self coerceToDescriptorType:typeLongDateTime];
    NSData *data = [coerced data];
    if ([data length] != sizeof(int64_t))
        return nil;
    int64_t local;
    memcpy(&local, [data bytes], sizeof(local));
    NSTimeZone *tz = [NSTimeZone localTimeZone];
    NSTimeInterval base = (NSTimeInterval)(local - DarlingAEEpochTo1970);
    NSTimeInterval candidate = base;
    // Converge on the UTC timestamp whose local timezone offset maps back to `base`, even across DST transitions.
    for (int i = 0; i < 4; i++)
    {
        NSDate *date = [NSDate dateWithTimeIntervalSince1970:candidate];
        NSTimeInterval next = base - (NSTimeInterval)[tz secondsFromGMTForDate:date];
        if (next == candidate)
            return date;
        candidate = next;
    }
    return [NSDate dateWithTimeIntervalSince1970:candidate];
}

- (NSURL *)fileURLValue
{
    NSAppleEventDescriptor *coerced = [self coerceToDescriptorType:typeFileURL];
    if (coerced == nil)
        return nil;
    NSString *string = [[[NSString alloc] initWithData:[coerced data] encoding:NSUTF8StringEncoding] autorelease];
    return string ? [NSURL URLWithString:string] : nil;
}

- (BOOL)isRecordDescriptor
{
    loadAEExtras();
    if (aeExtras.checkIsRecord != NULL)
        return aeExtras.checkIsRecord([self aeDesc]) ? YES : NO;
    return [self descriptorType] == typeAERecord;
}

- (NSAppleEventDescriptor *)sendEventWithOptions:(NSAppleEventSendOptions)sendOptions timeout:(NSTimeInterval)timeoutInSeconds error:(NSError **)error
{
    loadAEExtras();
    if (aeExtras.sendMessage == NULL || aeExtras.disposeDesc == NULL || aeExtras.initializeDesc == NULL)
    {
        if (error)
            *error = [NSError errorWithDomain:NSCocoaErrorDomain code:NSFeatureUnsupportedError userInfo:[NSDictionary dictionaryWithObjects:(id[]){ @"Sending Apple events is not supported." } forKeys:(id[]){ NSLocalizedDescriptionKey } count:1]];
        return nil;
    }
    long ticks;
    if (timeoutInSeconds == (NSTimeInterval)kNoTimeOut)
        ticks = kNoTimeOut;
    else if (timeoutInSeconds < 0)
        ticks = kAEDefaultTimeout;
    else if (timeoutInSeconds >= (NSTimeInterval)LONG_MAX / 60.0)
        ticks = LONG_MAX;
    else
        ticks = (long)llround(timeoutInSeconds * 60.0);

    AppleEvent reply;
    aeExtras.initializeDesc(&reply);
    OSStatus status = aeExtras.sendMessage([self aeDesc], &reply, (AESendMode)sendOptions, ticks);
    if (status != noErr)
    {
        aeExtras.disposeDesc(&reply);
        if (error)
            *error = [NSError errorWithDomain:NSOSStatusErrorDomain code:status userInfo:nil];
        return nil;
    }
    if ((sendOptions & 3) == NSAppleEventSendNoReply || reply.descriptorType == typeNull)
    {
        aeExtras.disposeDesc(&reply);
        return [NSAppleEventDescriptor nullDescriptor];
    }
    return [[[NSAppleEventDescriptor alloc] initWithAEDescNoCopy:&reply] autorelease];
}

@end
