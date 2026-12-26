#import <Foundation/NSObject.h>
#import <Foundation/NSArray.h>
#import <Foundation/NSRange.h>

FOUNDATION_EXPORT NSString * const NSFileHandleOperationException;
FOUNDATION_EXPORT NSString * const NSFileHandleReadCompletionNotification;
FOUNDATION_EXPORT NSString * const NSFileHandleReadToEndOfFileCompletionNotification;
FOUNDATION_EXPORT NSString * const NSFileHandleConnectionAcceptedNotification;
FOUNDATION_EXPORT NSString * const NSFileHandleDataAvailableNotification;
FOUNDATION_EXPORT NSString * const NSFileHandleNotificationDataItem;
FOUNDATION_EXPORT NSString * const NSFileHandleNotificationFileHandleItem;
FOUNDATION_EXPORT NSString * const NSFileHandleNotificationMonitorModes;

@class NSString, NSData, NSError;

@interface NSFileHandle : NSObject <NSSecureCoding>

@property (readonly, copy) NSData *availableData;
- (NSData *)readDataToEndOfFile;
- (NSData *)readDataOfLength:(NSUInteger)length;
- (void)writeData:(NSData *)data;
@property (readonly) unsigned long long offsetInFile;
- (unsigned long long)seekToEndOfFile;
- (void)seekToFileOffset:(unsigned long long)offset;
- (void)truncateFileAtOffset:(unsigned long long)offset;
- (void)synchronizeFile;
- (void)closeFile;

- (NSData *)readDataToEndOfFileAndReturnError:(out NSError **)error;
- (NSData *)readDataUpToLength:(NSUInteger)length error:(out NSError **)error;
- (BOOL)writeData:(NSData *)data error:(out NSError **)error;
- (BOOL)getOffset:(out unsigned long long *)offsetInFile error:(out NSError **)error;
- (BOOL)seekToEndReturningOffset:(out unsigned long long *)offsetInFile error:(out NSError **)error;
- (BOOL)seekToOffset:(unsigned long long)offset error:(out NSError **)error;
- (BOOL)truncateAtOffset:(unsigned long long)offset error:(out NSError **)error;
- (BOOL)synchronizeAndReturnError:(out NSError **)error;
- (BOOL)closeAndReturnError:(out NSError **)error;

@end

@interface NSFileHandle (NSFileHandleCreation)

+ (id)fileHandleWithStandardInput;
+ (id)fileHandleWithStandardOutput;
+ (id)fileHandleWithStandardError;
+ (id)fileHandleWithNullDevice;
+ (nullable instancetype)fileHandleForReadingAtPath:(NSString *)path;
+ (nullable instancetype)fileHandleForWritingAtPath:(NSString *)path;
+ (nullable instancetype)fileHandleForUpdatingAtPath:(NSString *)path;
+ (nullable instancetype)fileHandleForReadingFromURL:(NSURL *)url error:(NSError **)error;
+ (nullable instancetype)fileHandleForWritingToURL:(NSURL *)url error:(NSError **)error;
+ (nullable instancetype)fileHandleForUpdatingURL:(NSURL *)url error:(NSError **)error;

@end

@interface NSFileHandle (NSFileHandleAsynchronousAccess)

#if __BLOCKS__
@property (copy) void (^readabilityHandler)(NSFileHandle *);
#endif /* __BLOCKS__ */
#if __BLOCKS__
@property (copy) void (^writeabilityHandler)(NSFileHandle *);
#endif /* __BLOCKS__ */

- (void)readInBackgroundAndNotifyForModes:(NSArray *)modes;
- (void)readInBackgroundAndNotify;
- (void)readToEndOfFileInBackgroundAndNotifyForModes:(NSArray *)modes;
- (void)readToEndOfFileInBackgroundAndNotify;
- (void)acceptConnectionInBackgroundAndNotifyForModes:(NSArray *)modes;
- (void)acceptConnectionInBackgroundAndNotify;
- (void)waitForDataInBackgroundAndNotifyForModes:(NSArray *)modes;
- (void)waitForDataInBackgroundAndNotify;

@end

@interface NSFileHandle (NSFileHandlePlatformSpecific)

- (id)initWithFileDescriptor:(int)fd closeOnDealloc:(BOOL)closeopt;
- (id)initWithFileDescriptor:(int)fd;
- (int)fileDescriptor;

@end

@interface NSPipe : NSObject

+ (NSPipe * _Nonnull)pipe;
- (instancetype _Nonnull)init;
@property (readonly, retain) NSFileHandle * _Nonnull fileHandleForReading;
@property (readonly, retain) NSFileHandle * _Nonnull fileHandleForWriting;

@end
