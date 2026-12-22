#ifndef NSAPPLEEVENTDESCRIPTOR_H
#define NSAPPLEEVENTDESCRIPTOR_H
#include <TargetConditionals.h>
// Apple Events are macOS-only: iOS has no AE framework and no NSAppleEvent* classes.
#if TARGET_OS_OSX
#include <Foundation/NSObject.h>
#include <Foundation/NSData.h>
#include <Foundation/NSString.h>
#include <Foundation/NSDate.h>
#include <MacTypes.h>
#include <sys/types.h>

// AE is a subframework of CoreServices: <AE/AE.h> is only found through the umbrella.
#include <CoreServices/CoreServices.h>

@class NSURL, NSError;

// We have proper headers for AppleEvents now
/*
typedef int AEEventClass;
typedef int AEEventID;
typedef int AEReturnID;
typedef UInt32 AEKeyword;
typedef int AETransactionID;
typedef int DescType;

struct AEDesc;
*/

@interface NSAppleEventDescriptor : NSObject <NSCopying>
{
    AEDesc _desc;
}

+ (NSAppleEventDescriptor *)appleEventWithEventClass:(AEEventClass)eventClass
                                             eventID:(AEEventID)eventID
                                    targetDescriptor:(NSAppleEventDescriptor *)addressDescriptor
                                            returnID:(AEReturnID)returnID
                                       transactionID:(AETransactionID)transactionID;

+ (NSAppleEventDescriptor *)descriptorWithBoolean:(Boolean)boolean;
+ (NSAppleEventDescriptor *)descriptorWithDescriptorType:(DescType)descriptorType
                                                   bytes:(const void *)bytes
                                                  length:(NSUInteger)byteCount;

+ (NSAppleEventDescriptor *)descriptorWithDescriptorType:(DescType)descriptorType
                                                    data:(NSData *)data;

+ (NSAppleEventDescriptor *)descriptorWithEnumCode:(OSType)enumerator;
+ (NSAppleEventDescriptor *)descriptorWithInt32:(SInt32)signedInt;
+ (NSAppleEventDescriptor *)descriptorWithString:(NSString *)string;
+ (NSAppleEventDescriptor *)descriptorWithTypeCode:(OSType)typeCode;
+ (NSAppleEventDescriptor *)listDescriptor;
+ (NSAppleEventDescriptor *)nullDescriptor;
+ (NSAppleEventDescriptor *)recordDescriptor;

- (id)initListDescriptor;
- (id)initRecordDescriptor;
- (id)initWithAEDescNoCopy:(const struct AEDesc *)aeDesc;
- (id)initWithDescriptorType:(DescType)descriptorType
                       bytes:(const void *)bytes
                      length:(NSUInteger)byteCount;
- (id)initWithDescriptorType:(DescType)descriptorType
                        data:(NSData *)data;
- (id)initWithEventClass:(AEEventClass)eventClass
                 eventID:(AEEventID)eventID
        targetDescriptor:(NSAppleEventDescriptor *)addressDescriptor
                returnID:(AEReturnID)returnID
           transactionID:(AETransactionID)transactionID;

- (const struct AEDesc *)aeDesc;
- (NSAppleEventDescriptor *)attributeDescriptorForKeyword:(AEKeyword)keyword;

- (Boolean)booleanValue;
- (SInt32)int32Value;
- (NSString *)stringValue;

- (DescType)descriptorType;
- (OSType)enumCodeValue;
- (AEEventClass)eventClass;
- (AEEventID)eventID;
- (AETransactionID)transactionID;
- (OSType)typeCodeValue;

- (NSAppleEventDescriptor *)coerceToDescriptorType:(DescType)descriptorType;
- (NSData *)data;
- (NSAppleEventDescriptor *)descriptorAtIndex:(NSInteger)anIndex;
- (NSAppleEventDescriptor *)descriptorForKeyword:(AEKeyword)keyword;

- (void)insertDescriptor:(NSAppleEventDescriptor *)descriptor
                 atIndex:(NSInteger)anIndex;
- (void)removeDescriptorAtIndex:(NSInteger)anIndex;
- (void)removeDescriptorWithKeyword:(AEKeyword)keyword;
- (void)removeParamDescriptorWithKeyword:(AEKeyword)keyword;

- (AEKeyword)keywordForDescriptorAtIndex:(NSInteger)anIndex;
- (NSInteger)numberOfItems;
- (NSAppleEventDescriptor *)paramDescriptorForKeyword:(AEKeyword)keyword;
- (AEReturnID)returnID;

- (void)setAttributeDescriptor:(NSAppleEventDescriptor *)descriptor
                    forKeyword:(AEKeyword)keyword;
- (void)setDescriptor:(NSAppleEventDescriptor *)descriptor
           forKeyword:(AEKeyword)keyword;
- (void)setParamDescriptor:(NSAppleEventDescriptor *)descriptor
                forKeyword:(AEKeyword)keyword;

@end

typedef NS_OPTIONS(NSUInteger, NSAppleEventSendOptions) {
    NSAppleEventSendNoReply = 0x00000001,
    NSAppleEventSendQueueReply = 0x00000002,
    NSAppleEventSendWaitForReply = 0x00000003,
    NSAppleEventSendNeverInteract = 0x00000010,
    NSAppleEventSendCanInteract = 0x00000020,
    NSAppleEventSendAlwaysInteract = 0x00000030,
    NSAppleEventSendCanSwitchLayer = 0x00000040,
    NSAppleEventSendDontRecord = 0x00001000,
    NSAppleEventSendDontExecute = 0x00002000,
    NSAppleEventSendDontAnnotate = 0x00010000,
    NSAppleEventSendDefaultOptions = NSAppleEventSendWaitForReply | NSAppleEventSendCanInteract
};

@interface NSAppleEventDescriptor (NSAppleEventDescriptorValues)
+ (NSAppleEventDescriptor *)descriptorWithDouble:(double)doubleValue;
+ (NSAppleEventDescriptor *)descriptorWithDate:(NSDate *)date;
+ (NSAppleEventDescriptor *)descriptorWithFileURL:(NSURL *)fileURL;
+ (NSAppleEventDescriptor *)descriptorWithApplicationURL:(NSURL *)applicationURL;
+ (NSAppleEventDescriptor *)descriptorWithBundleIdentifier:(NSString *)bundleIdentifier;
+ (NSAppleEventDescriptor *)descriptorWithProcessIdentifier:(pid_t)processIdentifier;
+ (NSAppleEventDescriptor *)currentProcessDescriptor;
- (double)doubleValue;
- (NSDate *)dateValue;
- (NSURL *)fileURLValue;
- (BOOL)isRecordDescriptor;
- (NSAppleEventDescriptor *)sendEventWithOptions:(NSAppleEventSendOptions)sendOptions timeout:(NSTimeInterval)timeoutInSeconds error:(NSError **)error;
@end

#endif /* TARGET_OS_OSX */
#endif
