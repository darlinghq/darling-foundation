//
//  NSFileHandle.m
//  Foundation
//
//  Copyright (c) 2014 Apportable. All rights reserved.
//

#import <stdio.h>
#if defined(__ppc__) /* NSXPCCoder is post-10.5: nothing is such a coder there */
#define NSXPCCoderClass() Nil
#else
#define NSXPCCoderClass() [NSXPCCoder class]
#endif
#include <poll.h>
#include <pthread.h>
#import <sys/ioctl.h>
#import <sys/socket.h>
#import <sys/stat.h>
#if !DARLING_NO_LIBDISPATCH
#import <dispatch/dispatch.h>
#endif
#import <CoreFoundation/CFRunLoop.h>
#import <Foundation/NSFileHandle.h>
#import <Foundation/NSString.h>
#import <Foundation/NSPathUtilities.h>
#import <Foundation/NSNotification.h>
#import "NSCoderInternal.h"
#import "NSObjectInternal.h"
#import <Foundation/NSURL.h>
#import <Foundation/NSData.h>
#import <Foundation/NSError.h>
#import <Foundation/FoundationErrors.h>
#import <Foundation/NSProgress.h>
#import "_NSFileErrors.h"

NSString * const NSFileHandleConnectionAcceptedNotification = @"NSFileHandleConnectionAcceptedNotification";
NSString * const NSFileHandleReadCompletionNotification = @"NSFileHandleReadCompletionNotification";
NSString * const NSFileHandleReadToEndOfFileCompletionNotification = @"NSFileHandleReadToEndOfFileCompletionNotification";
NSString * const NSFileHandleDataAvailableNotification = @"NSFileHandleDataAvailableNotification";
NSString * const NSFileHandleNotificationFileHandleItem = @"NSFileHandleNotificationFileHandleItem";
NSString * const NSFileHandleNotificationDataItem = @"NSFileHandleNotificationDataItem";

typedef NS_OPTIONS(unsigned short, NSConcreteFileHandleFlags) {
    NSConcreteFileHandleIsStandardInput =    0x8000,
    NSConcreteFileHandleIsStandardOutput =   0x4000,
    NSConcreteFileHandleIsStandardError =    0x2000,
    NSConcreteFileHandleRunsHandler =        0x0008, // a readability or writeability handler is running
    NSConcreteFileHandleClosePending =       0x0004, // closed while it ran: the descriptor is closed when it returns
    NSConcreteFileHandleClosed =             0x0002,
    NSConcreteFileHandleOwnsFileDescriptor = 0x0001,
};

typedef NS_ENUM(unsigned int, NSFileHandleActivity) {
    NSFileHandleNoActivity,
    NSFileHandleAcceptConnectionActivity,
    NSFileHandleReadActivity,
    NSFileHandleReadToEndOfFileActivity,
    NSFileHandleWaitForDataActivity,
};

CF_PRIVATE
@interface NSConcreteFileHandle : NSFileHandle
{
  @public
    int _fd;
    unsigned short _flags;
    CFRunLoopSourceRef _source;
    CFRunLoopRef _rl;
    NSFileHandleActivity _activity;
    unsigned int _error;
    int _resultSocket;
    dispatch_source_t _dsrc;
    dispatch_data_t _resultData;
#if !__BLOCKS__
    NSData *_resultNSData; // what the thread that does the activity read
#endif
    dispatch_queue_t _fhQueue;
    
#if __BLOCKS__
void (^_readabilityHandler)(NSFileHandle *);

#if __BLOCKS__
#endif /* __BLOCKS__ */

    void (^_writeabilityHandler)(NSFileHandle *);
#endif /* __BLOCKS__ */

    dispatch_source_t _readMonitoringSource;
    dispatch_source_t _writeMonitoringSource;
    dispatch_queue_t _monitoringQueue;
}
@end

CF_PRIVATE
@interface _NSStdIOFileHandle : NSConcreteFileHandle
@end

CF_PRIVATE
@interface NSNullFileHandle : NSFileHandle
@end

@interface NSFileHandle ()
@end

@interface NSConcreteFileHandle ()
@end

CF_PRIVATE
@interface NSConcreteFileHandleARCWeakRef : NSObject
{
    NSConcreteFileHandle *ref;
}
- (void)storeWeak:(NSConcreteFileHandle *)fh;
- (id)loadWeak;
@end

static NSString * const _NSFileHandleErrnoKey = @"_NSFileHandleErrno";

// reportedErrno is the POSIX error the error-returning methods report; 0 means errno as it is now.
static void _NSFileHandleRaiseOperationExceptionWithErrno(id object, SEL selector, int reportedErrno)
{
    int code = errno;
    NSString *reason = [NSString stringWithFormat:@"%@: %s", _NSMethodExceptionProem(object, selector),
        code ? strerror(code) : "unknown error"];
    NSDictionary *userInfo = [NSDictionary dictionaryWithObjects:(id[]){ [NSNumber numberWithInt:reportedErrno != 0 ? reportedErrno : (code != 0 ? code : EIO)] } forKeys:(id[]){ _NSFileHandleErrnoKey } count:1];
    [[NSException exceptionWithName:@"NSFileHandleOperationException" reason:reason userInfo:userInfo] raise];
}

static void _NSFileHandleRaiseOperationException(id object, SEL selector)
{
    _NSFileHandleRaiseOperationExceptionWithErrno(object, selector, 0);
}

static int _NSOpenFileDescriptor(const char *path, int flags, NSInteger createMode)
{
    int fd = open(path, flags, (mode_t)createMode);

    if (fd != -1) {
        struct stat sbuf;

        if (fstat(fd, &sbuf) < 0) {
            int savedErrno = errno;
            close(fd);
            errno = savedErrno;
            fd = -1;
        } else if (S_ISDIR(sbuf.st_mode)) {
            close(fd);
            errno = EISDIR;
            fd = -1;
        }
    }
    return fd;
}

static NSInteger _NSCloseFileDescriptor(int fd)
{
    return close(fd);
}

static size_t _NSPreferredChunkSizeForFileDescriptor(int fd)
{
    struct stat sbuf;
#if 0
    struct statfs sfsbuf;

    if (fstatfs(fd, &sfsbuf) != -1) {
        return sfsbuf.f_iosize;
    } else
#endif
    if (fstat(fd, &sbuf) != -1) {
        return sbuf.st_blksize;
    }
    return -1;
}

#define FD_PROGRESS_BODY(rw) \
{ \
    size_t remainingBytes = nbytes; \
    NSProgress *progress = nil; \
    size_t chunkSize = nbytes; \
    int result = 0; \
    if (nbytes == 0) \
    { \
        return 0; \
    } \
    if (useProgress && [NSProgress currentProgress] != nil && (progress = [NSProgress progressWithTotalUnitCount:nbytes])) \
    { \
        chunkSize = _NSPreferredChunkSizeForFileDescriptor(fd); \
        if (chunkSize == -1) \
        { \
            chunkSize = nbytes; \
        } \
    } \
    if (nbytes == 0) \
    { \
        return 0; \
    } \
    int realChunk = MIN(chunkSize, INT_MAX); \
    do { \
        if ([progress isCancelled]) \
        { \
            return -1; \
        } \
        int rwThisMuch = MIN(realChunk, remainingBytes); \
        if ([progress isCancelled]) { \
            return -1; \
        } \
        do { \
            result = rw(fd, bytes, rwThisMuch); \
        } while (result < 0 && errno == EINTR); \
        if (result < 0) \
        { \
            return -1;                           \
        } \
        else if (result == 0) \
        { \
            return nbytes - remainingBytes; \
        } \
        remainingBytes -= result; \
        [progress setCompletedUnitCount:nbytes - remainingBytes]; \
        if (result < rwThisMuch) \
        { \
            return nbytes - remainingBytes; \
        } \
        bytes = (char *)bytes + result; \
    } while (remainingBytes > 0); \
    return nbytes; \
}

static ssize_t _NSWriteToFileDescriptorWithProgress(int fd, void *bytes, size_t nbytes, BOOL useProgress) FD_PROGRESS_BODY(write)

static ssize_t _NSWriteToFileDescriptor(int fd, void *bytes, size_t nbytes)
{
    return _NSWriteToFileDescriptorWithProgress(fd, bytes, nbytes, NO);
}

static ssize_t _NSReadFromFileDescriptorWithProgress(int fd, void *bytes, size_t nbytes, BOOL useProgress) FD_PROGRESS_BODY(read)

static ssize_t _NSReadFromFileDescriptor(int fd, void *bytes, size_t nbytes)
{
    return _NSReadFromFileDescriptorWithProgress(fd, bytes, nbytes, NO);
}

@implementation NSFileHandle
// Declared in the header; the accessors are the methods of this class.
@dynamic availableData, offsetInFile;

+ (id)fileHandleWithStandardInput
{
    static __CFOnceToken onceToken;
    static NSFileHandle *__NSFileHandleStandardInput = nil;

    CF_ONCE_BEGIN(onceToken)
        __NSFileHandleStandardInput = [[_NSStdIOFileHandle alloc] initWithFileDescriptor:STDIN_FILENO closeOnDealloc:NO];
        if (__NSFileHandleStandardInput != nil) {
            ((NSConcreteFileHandle *)__NSFileHandleStandardInput)->_flags |= NSConcreteFileHandleIsStandardInput;
        } else {
            __NSFileHandleStandardInput = [self fileHandleWithNullDevice];
        }
    CF_ONCE_END(onceToken);
    return __NSFileHandleStandardInput;
}

+ (id)fileHandleWithStandardOutput
{
    static __CFOnceToken onceToken;
    static NSFileHandle *__NSFileHandleStandardOutput = nil;

    CF_ONCE_BEGIN(onceToken)
        __NSFileHandleStandardOutput = [[_NSStdIOFileHandle alloc] initWithFileDescriptor:STDOUT_FILENO closeOnDealloc:NO];
        if (__NSFileHandleStandardOutput != nil) {
            ((NSConcreteFileHandle *)__NSFileHandleStandardOutput)->_flags |= NSConcreteFileHandleIsStandardOutput;
        } else {
            __NSFileHandleStandardOutput = [self fileHandleWithNullDevice];
        }
    CF_ONCE_END(onceToken);
    return __NSFileHandleStandardOutput;
}

+ (id)fileHandleWithStandardError
{
    static __CFOnceToken onceToken;
    static NSFileHandle *__NSFileHandleStandardError = nil;

    CF_ONCE_BEGIN(onceToken)
        __NSFileHandleStandardError = [[_NSStdIOFileHandle alloc] initWithFileDescriptor:STDERR_FILENO closeOnDealloc:NO];
        if (__NSFileHandleStandardError != nil) {
            ((NSConcreteFileHandle *)__NSFileHandleStandardError)->_flags |= NSConcreteFileHandleIsStandardError;
        } else {
            __NSFileHandleStandardError = [self fileHandleWithNullDevice];
        }
    CF_ONCE_END(onceToken);
    return __NSFileHandleStandardError;
}

+ (id)fileHandleWithNullDevice
{
    static __CFOnceToken onceToken;
    static NSFileHandle *__NSNullFileHandle = nil;

    CF_ONCE_BEGIN(onceToken)
        __NSNullFileHandle = [[NSNullFileHandle alloc] init];
    CF_ONCE_END(onceToken);
    return __NSNullFileHandle;
}

+ (id)allocWithZone:(NSZone *)zone
{
    if (self == [NSFileHandle class])
    {
        return NSAllocateObject([NSConcreteFileHandle self], 0, zone);
    }
    else
    {
        return NSAllocateObject(self, 0, zone);
    }
}

+ (id)fileHandleForReadingAtPath:(NSString *)path
{
    return [[[self alloc] initWithPath:path flags:O_RDONLY createMode:0] autorelease];
}

+ (id)fileHandleForWritingAtPath:(NSString *)path
{
    return [[[self alloc] initWithPath:path flags:O_WRONLY createMode:0] autorelease];
}

+ (id)fileHandleForUpdatingAtPath:(NSString *)path
{
    return [[[self alloc] initWithPath:path flags:O_RDWR createMode:0] autorelease];
}

+ (id)fileHandleForReadingFromURL:(NSURL *)url error:(NSError **)error
{
    return [[[self alloc] initWithURL:url flags:O_RDONLY createMode:0 error:error] autorelease];
}

+ (id)fileHandleForWritingToURL:(NSURL *)url error:(NSError **)error
{
    return [[[self alloc] initWithURL:url flags:O_WRONLY createMode:0 error:error] autorelease];
}

+ (id)fileHandleForUpdatingURL:(NSURL *)url error:(NSError **)error
{
    return [[[self alloc] initWithURL:url flags:O_RDWR createMode:0 error:error] autorelease];
}

+ (id)fileHandleForReadingFromURL:(NSURL *)url mode:(NSInteger)mode error:(NSError **)error
{
    return [[[self alloc] initWithURL:url flags:O_RDONLY|O_CREAT createMode:mode error:error] autorelease];
}

+ (id)fileHandleForWritingToURL:(NSURL *)url mode:(NSInteger)mode error:(NSError **)error
{
    return [[[self alloc] initWithURL:url flags:O_WRONLY|O_CREAT createMode:mode error:error] autorelease];
}

+ (id)fileHandleForUpdatingURL:(NSURL *)url mode:(NSInteger)mode error:(NSError **)error
{
    return [[[self alloc] initWithURL:url flags:O_RDWR|O_CREAT createMode:mode error:error] autorelease];
}

+ (BOOL)supportsSecureCoding
{
    return YES;
}

- (id)initWithPath:(NSString *)path flags:(NSInteger)flags createMode:(NSInteger)createMode
{
    NSRequestConcreteImplementation();
    return nil;
}

- (id)initWithPath:(NSString *)path flags:(NSInteger)flags createMode:(NSInteger)createMode error:(NSError **)error
{
    NSRequestConcreteImplementation();
    return nil;
}

- (id)initWithURL:(NSURL *)url flags:(NSInteger)flags createMode:(NSInteger)mode error:(NSError **)error
{
    NSString *path;
    if ([url isFileURL])
    {
        path = [url path];
    }
    else
    {
        path = nil;
    }

    return [self initWithPath:path flags:flags createMode:mode error:error];
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    NSRequestConcreteImplementation();
}

- (id)initWithCoder:(NSCoder *)decoder
{
    if (![decoder isKindOfClass:NSXPCCoderClass()])
    {
        [self release];
        [NSException raise:NSInvalidArgumentException format:@"File handles can only be decoded by xpc coders"];
        return nil;
    }

#warning TODO xpc coders
    DEBUG_BREAK();
    [self release];
    return nil;
}

- (Class)classForCoder
{
    return [NSFileHandle self];
}

- (NSData *)availableData
{
    NSRequestConcreteImplementation();
    return nil;
}

- (NSData *)readDataToEndOfFile
{
    NSRequestConcreteImplementation();
    return nil;
}

- (NSData *)readDataOfLength:(NSUInteger)length
{
    NSRequestConcreteImplementation();
    return nil;
}

- (void)writeData:(NSData *)data
{
    NSRequestConcreteImplementation();
}

- (unsigned long long)offsetInFile
{
    NSRequestConcreteImplementation();
    return 0ULL;
}

- (unsigned long long)seekToEndOfFile
{
    NSRequestConcreteImplementation();
    return 0ULL;
}

- (void)seekToFileOffset:(unsigned long long)offset
{
    NSRequestConcreteImplementation();
}

- (void)truncateFileAtOffset:(unsigned long long)offset
{
    NSRequestConcreteImplementation();
}

- (void)synchronizeFile
{
    NSRequestConcreteImplementation();
}

- (void)closeFile
{
    NSRequestConcreteImplementation();
}

#if __BLOCKS__
- (void (^)(NSFileHandle *))readabilityHandler
{
    NSRequestConcreteImplementation();
    return nil;
}
#endif /* __BLOCKS__ */

#if __BLOCKS__
- (void)setReadabilityHandler:(void (^)(NSFileHandle *))handler
{
    NSRequestConcreteImplementation();
}
#endif /* __BLOCKS__ */

#if __BLOCKS__
- (void (^)(NSFileHandle *))writeabilityHandler
{
    NSRequestConcreteImplementation();
    return nil;
}
#endif /* __BLOCKS__ */

#if __BLOCKS__
- (void)setWriteabilityHandler:(void (^)(NSFileHandle *))handler
{
    NSRequestConcreteImplementation();
}
#endif /* __BLOCKS__ */

/* The Cocoa error for a POSIX error of a file handle operation: the file error codes that exist
   for it, else the unknown read or write error (reading and positioning count as reading;
   writing, truncating and synchronizing as writing). */
static NSInteger _NSFileHandleCocoaCode(int posix, BOOL reading)
{
    switch (posix)
    {
        case ENOENT: return reading ? NSFileReadNoSuchFileError : NSFileNoSuchFileError;
        case EACCES:
        case EPERM: return reading ? NSFileReadNoPermissionError : NSFileWriteNoPermissionError;
        case ENOSPC: return reading ? NSFileReadUnknownError : NSFileWriteOutOfSpaceError;
        case EROFS: return reading ? NSFileReadUnknownError : NSFileWriteVolumeReadOnlyError;
        default: return reading ? NSFileReadUnknownError : NSFileWriteUnknownError;
    }
}

/* The error-returning forms (macOS 10.15) run the exception-raising ones. A failure comes back
   as an NSCocoaErrorDomain error with the POSIX error of the failed call as its underlying
   error (and no other user info). The operation exception records that POSIX error in its user
   info, as errno does not survive the raise. */
#if __BLOCKS__ /* the error-returning forms are Mac OS X 10.15 */
static BOOL NSFileHandleRun(NSError **error, BOOL reading, void (^body)(void))
{
    @try {
        body();
        return YES;
    } @catch (NSException *exception) {
        if (![[exception name] isEqualToString:@"NSFileHandleOperationException"])
        {
            @throw;
        }
        if (error != NULL) {
            NSNumber *posix = [[exception userInfo] objectForKey:_NSFileHandleErrnoKey];
            int code = posix != nil ? [posix intValue] : EIO;
            NSError *underlying = [NSError errorWithDomain:NSPOSIXErrorDomain code:code userInfo:nil];
            *error = [NSError errorWithDomain:NSCocoaErrorDomain code:_NSFileHandleCocoaCode(code, reading)
                                     userInfo:[NSDictionary dictionaryWithObjects:(id[]){ underlying } forKeys:(id[]){ NSUnderlyingErrorKey } count:1]];
        }
        return NO;
    }
}
#endif /* __BLOCKS__ */

#if __BLOCKS__ /* the error-returning forms are Mac OS X 10.15 */
- (NSData *)readDataToEndOfFileAndReturnError:(NSError **)error
{
    __block NSData *data = nil;
    return NSFileHandleRun(error, YES, ^{ data = [self readDataToEndOfFile]; }) ? data : nil;
}
#endif /* __BLOCKS__ */

#if __BLOCKS__ /* the error-returning forms are Mac OS X 10.15 */
- (NSData *)readDataUpToLength:(NSUInteger)length error:(NSError **)error
{
    __block NSData *data = nil;
    return NSFileHandleRun(error, YES, ^{ data = [self readDataOfLength:length]; }) ? data : nil;
}
#endif /* __BLOCKS__ */

#if __BLOCKS__ /* the error-returning forms are Mac OS X 10.15 */
- (BOOL)writeData:(NSData *)data error:(NSError **)error
{
    return NSFileHandleRun(error, NO, ^{ [self writeData:data]; });
}
#endif /* __BLOCKS__ */

#if __BLOCKS__ /* the error-returning forms are Mac OS X 10.15 */
- (BOOL)getOffset:(unsigned long long *)offsetInFile error:(NSError **)error
{
    __block unsigned long long offset = 0;
    BOOL ok = NSFileHandleRun(error, YES, ^{ offset = [self offsetInFile]; });
    if (ok && offsetInFile != NULL)
        *offsetInFile = offset;
    return ok;
}
#endif /* __BLOCKS__ */

#if __BLOCKS__ /* the error-returning forms are Mac OS X 10.15 */
- (BOOL)seekToEndReturningOffset:(unsigned long long *)offsetInFile error:(NSError **)error
{
    __block unsigned long long offset = 0;
    BOOL ok = NSFileHandleRun(error, YES, ^{ offset = [self seekToEndOfFile]; });
    if (ok && offsetInFile != NULL)
        *offsetInFile = offset;
    return ok;
}
#endif /* __BLOCKS__ */

#if __BLOCKS__ /* the error-returning forms are Mac OS X 10.15 */
- (BOOL)seekToOffset:(unsigned long long)offset error:(NSError **)error
{
    return NSFileHandleRun(error, YES, ^{ [self seekToFileOffset:offset]; });
}
#endif /* __BLOCKS__ */

#if __BLOCKS__ /* the error-returning forms are Mac OS X 10.15 */
- (BOOL)truncateAtOffset:(unsigned long long)offset error:(NSError **)error
{
    return NSFileHandleRun(error, NO, ^{ [self truncateFileAtOffset:offset]; });
}
#endif /* __BLOCKS__ */

#if __BLOCKS__ /* the error-returning forms are Mac OS X 10.15 */
- (BOOL)synchronizeAndReturnError:(NSError **)error
{
    return NSFileHandleRun(error, NO, ^{ [self synchronizeFile]; });
}
#endif /* __BLOCKS__ */

- (BOOL)closeAndReturnError:(NSError **)error
{
    // Closing never fails, and closing a closed handle again succeeds.
    [self closeFile];
    return YES;
}

- (int)fileDescriptor
{
    NSRequestConcreteImplementation();
    return -1;
}

@end

@implementation NSConcreteFileHandle

#if __BLOCKS__
static char _NSConcreteFileHandleQueueKey;

static dispatch_queue_t _NSFileHandleCreateQueue(NSConcreteFileHandle *handle)
{
    dispatch_queue_t q = dispatch_queue_create("NSFileHandle", NULL);
    if (q != NULL)
    {
        dispatch_queue_set_specific(q, &_NSConcreteFileHandleQueueKey, handle, NULL);
    }
    return q;
}

- (void)_runOnFHQueue:(void (^)(void))block
{
    if (_fhQueue != nil && dispatch_get_specific(&_NSConcreteFileHandleQueueKey) != self)
    {
        dispatch_sync(_fhQueue, block);
    }
    else
    {
        block();
    }
}
#endif /* __BLOCKS__ */

#define FAIL() _NSFileHandleRaiseOperationException(self, _cmd)

// An operation on a closed handle reports EBADF as the underlying POSIX error of the error-returning
// forms. (macOS reports whatever errno held at the time, so only the Cocoa error is comparable.)
#define FAIL_IF_CLOSED(retval) \
if ((_flags & NSConcreteFileHandleClosed) != 0) \
{ \
    _NSFileHandleRaiseOperationExceptionWithErrno(self, _cmd, EBADF); \
    return retval; \
}

- (id)initWithPath:(NSString *)path flags:(NSInteger)flags createMode:(NSInteger)createMode
{
    return [self initWithPath:path flags:flags createMode:createMode error:NULL];
}

- (id)initWithPath:(NSString *)path flags:(NSInteger)flags createMode:(NSInteger)createMode error:(NSError **)error
{
    if ([path length] == 0)
    {
        if (error != NULL)
        {
            BOOL reading = ((flags & O_ACCMODE) == O_RDONLY);
            *error = _NSErrorWithFilePathErrnoAndVariant(ENOENT, path, reading, nil);
        }
        _fd = -1;
        [self release];
        return nil;
    }

    return [self initWithURL:[NSURL fileURLWithPath:path] flags:flags createMode:createMode error:error];
}

- (id)initWithURL:(NSURL *)url flags:(NSInteger)flags createMode:(NSInteger)createMode error:(NSError **)error
{
    self = [super init];
    if (!self)
    {
        return nil;
    }

    char fsRep[PATH_MAX + 2];
    BOOL reading = ((flags & O_ACCMODE) == O_RDONLY);
    _fd = -1;

    if (url != nil && ![url isFileURL])
    {
        if (error != NULL)
        {
            *error = [NSError errorWithDomain:NSCocoaErrorDomain
                                         code:reading ? NSFileReadUnsupportedSchemeError : NSFileWriteUnsupportedSchemeError
                                     userInfo:[NSDictionary dictionaryWithObjects:(id[]){ url } forKeys:(id[]){ NSURLErrorKey } count:1]];
        }
        [self release];
        return nil;
    }

    if (url == nil || ![url getFileSystemRepresentation:fsRep maxLength:PATH_MAX + 2])
    {
        if (error != NULL)
        {
            *error = _NSErrorWithFilePathErrnoAndVariant(ENOENT, [url path], reading, nil);
        }
        [self release];
        return nil;
    }

    _fd = _NSOpenFileDescriptor(fsRep, (int)flags, createMode);
    if (_fd < 0)
    {
        int savedErrno = errno;
        if (error != NULL)
        {
            *error = _NSErrorWithFilePathErrnoAndVariant(savedErrno, [url path], reading, nil);
        }
        [self release];
        return nil;
    }
    _flags |= NSConcreteFileHandleOwnsFileDescriptor;
#if __BLOCKS__
    _fhQueue = _NSFileHandleCreateQueue(self);
#endif /* __BLOCKS__ */
    return self;
}

- (id)init
{
    _fd = -1;
    [self release];
    return nil;
}

- (id)initWithFileDescriptor:(int)fd
{
    return [self initWithFileDescriptor:fd closeOnDealloc:NO];
}

- (id)initWithFileDescriptor:(int)fd closeOnDealloc:(BOOL)cloDealloc
{
    self = [super init];
    if (!self)
    {
        return nil;
    }
    _fd = fd;
#if __BLOCKS__
    _fhQueue = _NSFileHandleCreateQueue(self);
#endif /* __BLOCKS__ */
    if (cloDealloc) {
        _flags |= NSConcreteFileHandleOwnsFileDescriptor;
    }

    return self;
}

- (void)writeData:(NSData *)data
{
    if ([data length] == 0)
    {
        return;
    }

    FAIL_IF_CLOSED();

    
#if __BLOCKS__
[data enumerateByteRangesUsingBlock: ^ (const void *bytes, NSRange byteRange, BOOL *stop) {
        if (byteRange.length == 0)
        {
            return;
        }

        NSUInteger n = 0;
        while (n < byteRange.length)
        {
            ssize_t r = _NSWriteToFileDescriptor(_fd, (uint8_t *)bytes + n, byteRange.length - n);
            if (r <= 0)
            {
                if (r == 0)
                {
                    errno = EIO;
                }
                FAIL();
            }
            n += (NSUInteger)r;
        }
    }];
#else
    // without Blocks: the bytes of the data in one range
    uint8_t *bytes = (uint8_t *)[data bytes];
    NSUInteger length = [data length];
    NSUInteger n = 0;
    while (n < length)
    {
        ssize_t r = _NSWriteToFileDescriptor(_fd, bytes + n, length - n);
        if (r <= 0)
        {
            if (r == 0)
            {
                errno = EIO;
            }
            FAIL();
        }
        n += (NSUInteger)r;
    }
#endif /* __BLOCKS__ */
}

- (NSData *)readDataToEndOfFile
{
    return [self readDataOfLength:(NSUInteger)-1];
}

- (NSData *)readDataOfLength:(NSUInteger)length
{
    FAIL_IF_CLOSED(nil);

    struct stat sbuf;
    int ret = fstat(_fd, &sbuf);
    if (ret != 0)
    {
        FAIL();
        return nil;
    }

    if (S_ISREG(sbuf.st_mode))
    {
        off_t offset = lseek(_fd, 0, SEEK_CUR);
        if (offset < 0)
        {
            FAIL();
            return nil;
        }
        if (sbuf.st_size <= offset)
        {
            return [NSData data];
        }
        uint64_t available = (uint64_t)(sbuf.st_size - offset);
        size_t dataSize = available < (uint64_t)length ? (size_t)available : (size_t)length;
        if (dataSize == 0)
        {
            return [NSData data];
        }
        char *buf = malloc(dataSize);
        if (buf == NULL)
        {
            FAIL();
            return nil;
        }
        size_t remainingSize = dataSize;
        size_t totalReadSize = 0;
        do {
            ssize_t readSize = _NSReadFromFileDescriptor(_fd, buf + totalReadSize, remainingSize);
            if (readSize < 0)
            {
                free(buf);
                FAIL();
                return nil;
            }
            if (readSize == 0)
            {
                break;
            }
            totalReadSize += (size_t)readSize;
            remainingSize -= (size_t)readSize;
        } while (remainingSize > 0);
        if (totalReadSize == 0)
        {
            free(buf);
            return [NSData data];
        }
        return [NSData dataWithBytesNoCopy:buf length:totalReadSize];
    }
    else
    {
        // A pipe, socket or terminal has no size: read until EOF or until `length` bytes have arrived.
        if (length == 0)
        {
            return [NSData data];
        }
        const size_t CHUNK = 4096;
        size_t totalReadSize = 0;
        size_t bufSize = MIN(CHUNK, length);
        char *buf = malloc(bufSize);
        if (buf == NULL)
        {
            FAIL();
            return nil;
        }
        while (totalReadSize < length)
        {
            if (totalReadSize == bufSize)
            {
                size_t newSize = bufSize > length / 2 ? length : bufSize * 2;
                char *grown = realloc(buf, newSize);
                if (grown == NULL)
                {
                    free(buf);
                    FAIL();
                    return nil;
                }
                buf = grown;
                bufSize = newSize;
            }
            ssize_t readSize = _NSReadFromFileDescriptor(_fd, buf + totalReadSize, bufSize - totalReadSize);
            if (readSize < 0)
            {
                free(buf);
                FAIL();
                return nil;
            }
            if (readSize == 0)
            {
                break;
            }
            totalReadSize += (size_t)readSize;
        }
        if (totalReadSize == 0)
        {
            free(buf);
            return [NSData data];
        }
        return [NSData dataWithBytesNoCopy:buf length:totalReadSize];
    }
}

- (unsigned long long)offsetInFile
{
    FAIL_IF_CLOSED(0ULL);

    off_t offset = lseek(_fd, 0, SEEK_CUR);
    if (offset < 0)
    {
        FAIL();
        return -1;
    }
    return offset;
}

- (unsigned long long)seekToEndOfFile
{
    FAIL_IF_CLOSED(0ULL);

    off_t offset = lseek(_fd, 0ULL, SEEK_END);
    if (offset == -1)
    {
        FAIL();
        return 0ULL;
    }
    return offset;
}

- (void)seekToFileOffset:(unsigned long long)offset
{
    FAIL_IF_CLOSED();

    if (lseek(_fd, offset, SEEK_SET) == -1)
    {
        FAIL();
    }
}

- (void)truncateFileAtOffset:(unsigned long long)offset
{
    FAIL_IF_CLOSED();

    if (ftruncate(_fd, offset) < 0)
    {
        FAIL();
    }
    if (lseek(_fd, offset, SEEK_SET) < 0)
    {
        FAIL();
    }
}

- (void)synchronizeFile
{
    FAIL_IF_CLOSED();

    if (fsync(_fd) < 0)
    {
        FAIL();
    }
}

#if __BLOCKS__
// QUIRK: closing a handle while its readability or writeability handler runs does not wait for the handler. The handle
// stays usable until the handler returns, and only then is the descriptor closed; no handler starts after the close.
// Not documented. Evidence: black-box observation on macOS 26.7.3 (tier 2).
// Test: tests/nsfilehandle-close-in-handler.m
- (void)closeFile
{
    // Not on the queue: cancelling the sources releases the handlers there, and an object that only a handler retained
    // may close the handle again from its -dealloc.
    if ((_flags & NSConcreteFileHandleClosed) != 0)
    {
        return;
    }
    __block BOOL closes = NO;
    __block int fdToClose = -1;
    [self _runOnFHQueue:^{
        if ((_flags & NSConcreteFileHandleRunsHandler) != 0)
        {
            _flags |= NSConcreteFileHandleClosePending;
        }
        else if ((_flags & NSConcreteFileHandleClosed) == 0)
        {
            _flags |= NSConcreteFileHandleClosed;
            fdToClose = _fd;
            closes = YES;
        }
    }];
    [self retain];
    @try
    {
        [self _cancelDispatchSources];
        if (closes && fdToClose >= 0)
        {
            _NSCloseFileDescriptor(fdToClose);
        }
    }
    @finally
    {
        [self release];
    }
}

// Both handlers run on the one serial monitoring queue, so at most one runs at a time.
- (BOOL)_beginHandler
{
    __block BOOL begins;
    dispatch_sync(_fhQueue, ^{
        begins = (_flags & NSConcreteFileHandleClosed) == 0;
        if (begins)
        {
            _flags |= NSConcreteFileHandleRunsHandler;
        }
    });
    return begins;
}

- (void)_endHandler
{
    __block BOOL closes;
    dispatch_sync(_fhQueue, ^{
        closes = (_flags & NSConcreteFileHandleClosePending) != 0;
        _flags &= ~(NSConcreteFileHandleRunsHandler | NSConcreteFileHandleClosePending);
    });
    if (closes)
    {
        [self closeFile];
    }
}
#else
- (void)closeFile
{
    if ((_flags & NSConcreteFileHandleClosed) != 0)
    {
        return;
    }

    _flags |= NSConcreteFileHandleClosed;
    [self _cancelDispatchSources];
    if (_fd >= 0)
    {
        _NSCloseFileDescriptor(_fd);
    }
}
#endif /* __BLOCKS__ */

#if __BLOCKS__
- (void (^)(NSFileHandle *))readabilityHandler
{
    __block void (^handler)(NSFileHandle *);
    dispatch_sync(_fhQueue, ^{
        handler = [_readabilityHandler retain];
    });
    return [handler autorelease];
}
#endif /* __BLOCKS__ */

#if __BLOCKS__
- (void)setReadabilityHandler:(void (^)(NSFileHandle *))handler
{
    void (^copy)(NSFileHandle *) = [handler copy];
    dispatch_sync(_fhQueue, ^{
        [self _locked_clearHandler:&_readabilityHandler forSource:&_readMonitoringSource];
        _readabilityHandler = copy;
        // QUIRK: a closed handle keeps the handler and does not raise. Not documented. Evidence: black-box observation
        // on macOS 26.7.3 (tier 2). Test: tests/nsfilehandle-handler-when-closed.m
        // The handler is not called. macOS calls it over and over for another file that has got the descriptor's number
        // since; that is not followed, as nothing can be read or written through a closed handle.
        if (_readabilityHandler != nil && (_flags & NSConcreteFileHandleClosed) == 0)
        {
            _readMonitoringSource = [self _monitor:NO];
        }
    });
}
#endif /* __BLOCKS__ */

#if __BLOCKS__
- (void (^)(NSFileHandle *))writeabilityHandler
{
    __block void (^handler)(NSFileHandle *);
    dispatch_sync(_fhQueue, ^{
        handler = [_writeabilityHandler retain];
    });
    return [handler autorelease];
}
#endif /* __BLOCKS__ */

#if __BLOCKS__
- (void)setWriteabilityHandler:(void (^)(NSFileHandle *))handler
{
    void (^copy)(NSFileHandle *) = [handler copy];
    dispatch_sync(_fhQueue, ^{
        [self _locked_clearHandler:&_writeabilityHandler forSource:&_writeMonitoringSource];
        _writeabilityHandler = copy;
        // As for reading.
        if (_writeabilityHandler != nil && (_flags & NSConcreteFileHandleClosed) == 0)
        {
            _writeMonitoringSource = [self _monitor:YES];
        }
    });
}
#endif /* __BLOCKS__ */

#if !__BLOCKS__
struct NSFileHandleActivityWork {
    NSConcreteFileHandle *handle;
    NSFileHandleActivity activity;
    int descriptor;
    int originalDescriptor;
    CFRunLoopSourceRef source;
    CFRunLoopRef runLoop;
};

static void *NSFileHandleActivityMain(void *info)
{
    struct NSFileHandleActivityWork *work = (struct NSFileHandleActivityWork *)info;
    NSConcreteFileHandle *fh = work->handle;

    NS_AUTORELEASEPOOL_BEGIN
        switch (work->activity)
        {
            case NSFileHandleNoActivity:
                break;

            case NSFileHandleAcceptConnectionActivity:
                fh->_resultSocket = accept(work->originalDescriptor, NULL, NULL);
                if (fh->_resultSocket < 0)
                {
                    fh->_error = errno;
                }
                break;

            case NSFileHandleWaitForDataActivity:
            {
                struct pollfd pfd = { work->descriptor, POLLIN, 0 };
                if (poll(&pfd, 1, -1) < 0)
                {
                    fh->_error = errno;
                }
                break;
            }

            case NSFileHandleReadActivity:
            {
                char buffer[4096];
                ssize_t length = read(work->descriptor, buffer, sizeof(buffer));
                if (length < 0)
                {
                    fh->_error = errno;
                }
                else
                {
                    fh->_resultNSData = [[NSData alloc] initWithBytes:buffer length:length];
                }
                break;
            }

            case NSFileHandleReadToEndOfFileActivity:
            {
                NSMutableData *result = [[NSMutableData alloc] init];
                char buffer[4096];
                ssize_t length;
                while ((length = read(work->descriptor, buffer, sizeof(buffer))) > 0)
                {
                    [result appendBytes:buffer length:length];
                }
                if (length < 0)
                {
                    fh->_error = errno;
                }
                fh->_resultNSData = result;
                break;
            }
        }
    NS_AUTORELEASEPOOL_END

    close(work->descriptor);
    CFRunLoopSourceSignal(work->source);
    CFRunLoopWakeUp(work->runLoop);
    CFRelease(work->runLoop);
    free(work);
    return NULL;
}
#endif

static void NSConcreteFileHandlePerform(void *info)
{
    static NSString * const NSFileHandleError = @"NSFileHandleError";

    NSConcreteFileHandle *fh = info;

    NSDictionary *userInfo = nil;
    NSString *notification = nil;

    NS_AUTORELEASEPOOL_BEGIN
        switch (fh->_activity)
        {
            case NSFileHandleNoActivity:
                break;

            case NSFileHandleAcceptConnectionActivity:
            {
                notification = NSFileHandleConnectionAcceptedNotification;

                if (fh->_resultSocket < 0)
                {
                    userInfo = [NSDictionary dictionaryWithObjects:(id[]){ [NSNumber numberWithUnsignedInt:fh->_error] } forKeys:(id[]){ NSFileHandleError } count:1];
                }
                else
                {
                    NSFileHandle *fhCopy = [[NSFileHandle alloc] initWithFileDescriptor:fh->_resultSocket closeOnDealloc:YES];
                    userInfo = [NSDictionary dictionaryWithObjects:(id[]){ fhCopy } forKeys:(id[]){ NSFileHandleNotificationFileHandleItem } count:1];
                    [fhCopy release];
                }

                break;
            }

            case NSFileHandleReadActivity:
            case NSFileHandleReadToEndOfFileActivity:
            {
                if (fh->_activity == NSFileHandleReadActivity)
                {
                    notification = NSFileHandleReadCompletionNotification;
                }
                else
                {
                    notification = NSFileHandleReadToEndOfFileCompletionNotification;
                }

                if (fh->_error != 0)
                {
                    userInfo = [NSDictionary dictionaryWithObjects:(id[]){ [NSNumber numberWithUnsignedInt:fh->_error], [NSData data] } forKeys:(id[]){ NSFileHandleError, NSFileHandleNotificationDataItem } count:2];
#if __BLOCKS__
                    if (fh->_resultData != nil)
                    {
                        dispatch_release(fh->_resultData);
                        fh->_resultData = nil;
                    }
#else
                    [fh->_resultNSData release];
                    fh->_resultNSData = nil;
#endif
                }
                else
                {
#if __BLOCKS__
                    NSData *data = nil;
                    if (fh->_resultData != nil)
                    {
                        // dispatch_data_t is not an NSData on every architecture (on i386 sending -length to it raises),
                        // so the bytes are mapped and the NSData keeps the mapping alive.
                        const void *bytes = NULL;
                        size_t size = 0;
                        dispatch_data_t mapped = dispatch_data_create_map(fh->_resultData, &bytes, &size);
                        if (mapped != NULL && size == 0)
                        {
                            dispatch_release(mapped);
                        }
                        else if (mapped != NULL)
                        {
                            data = [[[NSData alloc] initWithBytesNoCopy:(void *)bytes length:size deallocator:^(void *b, NSUInteger l) {
                                dispatch_release(mapped);
                            }] autorelease];
                        }
                    }
                    if (data == nil)
                    {
                        data = [NSData data];
                    }

                    userInfo = [NSDictionary dictionaryWithObjects:(id[]){ data } forKeys:(id[]){ NSFileHandleNotificationDataItem } count:1];

                    if (fh->_resultData != nil)
                    {
                        dispatch_release(fh->_resultData);
                    }

                    fh->_resultData = nil;
#else
                    NSData *data = fh->_resultNSData;
                    if (data == nil)
                    {
                        data = [NSData data];
                    }

                    userInfo = [NSDictionary dictionaryWithObjects:(id[]){ data } forKeys:(id[]){ NSFileHandleNotificationDataItem } count:1];

                    [fh->_resultNSData autorelease];
                    fh->_resultNSData = nil;
#endif
                }

                break;
            }

            case NSFileHandleWaitForDataActivity:
            {
                notification = NSFileHandleDataAvailableNotification;

                if (fh->_error != 0)
                {
                    userInfo = [NSDictionary dictionaryWithObjects:(id[]){ [NSNumber numberWithUnsignedInt:fh->_error] } forKeys:(id[]){ NSFileHandleError } count:1];
                }
                else
                {
                    userInfo = [NSDictionary dictionary];
                }

                break;
            }
        }

        CFRunLoopSourceInvalidate(fh->_source);
        CFRelease(fh->_source);
        fh->_source = nil;

        fh->_activity = NSFileHandleNoActivity;

        [userInfo retain];
    NS_AUTORELEASEPOOL_END

    if (notification != nil)
    {
        [[NSNotificationCenter defaultCenter] postNotificationName:notification object:fh userInfo:userInfo];
    }

    [userInfo release];
    [fh release];
}

- (void)performActivity:(NSFileHandleActivity)activityType modes:(NSArray *)modes
{
    if (_activity != NSFileHandleNoActivity && _activity != activityType)
    {
        [NSException raise:NSInvalidArgumentException format:@"Activity already in progress on file handle %@", self];
        return;
    }

    int originalFd = -1;
    int dupFd = -1;
    if (_activity == NSFileHandleNoActivity)
    {
        originalFd = [self fileDescriptor];
#if __BLOCKS__
        // on the queue, so that closeFile cannot close the number and have it reused before the dup
        __block int copy = -1;
        __block int copyError = EBADF;
        [self _runOnFHQueue:^{
            if ((_flags & NSConcreteFileHandleClosed) == 0)
            {
                copy = dup(originalFd);
                copyError = errno;
            }
        }];
        dupFd = copy;
        errno = copyError;
#else
        dupFd = dup(originalFd);
#endif
        if (dupFd < 0)
        {
            FAIL();
            return;
        }
    }

    if (modes == nil)
    {
        modes = [[NSArray alloc] initWithObjects:(id)kCFRunLoopDefaultMode, nil];
    }
    else
    {
        [modes retain];
    }

    if (_activity == NSFileHandleNoActivity)
    {
        CFRunLoopRef currentRunLoop = CFRunLoopGetCurrent();
        CFRetain(currentRunLoop);

        CFRunLoopSourceContext sourceContext = {
            .info = [self retain],
            .perform = NSConcreteFileHandlePerform,
        };
        CFRunLoopSourceRef runLoopSource = CFRunLoopSourceCreate(kCFAllocatorDefault, 0, &sourceContext);
        if (runLoopSource == NULL)
        {
            close(dupFd);
            CFRelease(currentRunLoop);
            [self release];
            [modes release];
            return;
        }
        _activity = activityType;
        _source = runLoopSource;
        _error = 0;

        for (NSString *mode in modes)
        {
            CFRunLoopAddSource(currentRunLoop, runLoopSource, (CFStringRef)mode);
        }

#if __BLOCKS__
        switch (activityType)
        {
            case NSFileHandleNoActivity:
                break;

            case NSFileHandleAcceptConnectionActivity:
            case NSFileHandleWaitForDataActivity:
            {
                dispatch_source_t acceptSource = dispatch_source_create(DISPATCH_SOURCE_TYPE_READ, dupFd, 0, _fhQueue);
                if (acceptSource == NULL)
                {
                    _error = ENOMEM;
                    _resultSocket = -1;
                    close(dupFd);
                    CFRunLoopSourceSignal(runLoopSource);
                    CFRunLoopWakeUp(currentRunLoop);
                    CFRelease(currentRunLoop);
                    break;
                }

                dispatch_source_set_cancel_handler(acceptSource, ^{
                    CFRelease(currentRunLoop);
                    close(dupFd);
                    dispatch_release(acceptSource);
                });

                dispatch_source_set_event_handler(acceptSource, ^{
                    if (_dsrc != acceptSource)
                    {
                        return;
                    }
                    _dsrc = nil;
                    dispatch_source_cancel(acceptSource);
                    if (_activity == NSFileHandleAcceptConnectionActivity)
                    {
                        _resultSocket = accept(originalFd, NULL, NULL);
                        if (_resultSocket < 0)
                        {
                            _error = errno;
                        }
                    }

                    CFRunLoopSourceSignal(runLoopSource);
                    CFRunLoopWakeUp(currentRunLoop);
                });

                __block BOOL closedDuringSetup = NO;
                [self _runOnFHQueue:^{
                    if ((_flags & NSConcreteFileHandleClosed) != 0)
                    {
                        closedDuringSetup = YES;
                        if (_source == runLoopSource)
                        {
                            CFRunLoopSourceInvalidate(_source);
                            CFRelease(_source);
                            _source = NULL;
                        }
                        _activity = NSFileHandleNoActivity;
                        dispatch_source_cancel(acceptSource);
                        dispatch_resume(acceptSource);
                    }
                    else
                    {
                        _dsrc = acceptSource;
                        dispatch_resume(acceptSource);
                    }
                }];
                if (closedDuringSetup)
                {
                    [self release];
                }
                break;
            }

            case NSFileHandleReadActivity:
            {
                const size_t readSize = 4096;
                
                dispatch_read(dupFd, readSize, _fhQueue, ^(dispatch_data_t data, int error) {
                    if (error != 0)
                    {
                        _error = error;
                    }

                    if (data != NULL)
                    {
                        dispatch_retain(data);
                    }
                    _resultData = data;

                    CFRunLoopSourceSignal(runLoopSource);
                    CFRunLoopWakeUp(currentRunLoop);

                    close(dupFd);
                    CFRelease(currentRunLoop);
                });

                break;
            }

            case NSFileHandleReadToEndOfFileActivity:
            {
                dispatch_io_t channel = dispatch_io_create(DISPATCH_IO_STREAM, dupFd, _fhQueue, ^(int error) {
                    close(dupFd);
                });

                if (channel == NULL)
                {
                    _error = ENOMEM;
                    close(dupFd);
                    CFRunLoopSourceSignal(runLoopSource);
                    CFRunLoopWakeUp(currentRunLoop);
                    CFRelease(currentRunLoop);
                    break;
                }

                dispatch_io_set_low_water(channel, SIZE_MAX);

                dispatch_io_read(channel, 0, SIZE_MAX, _fhQueue, ^(bool done, dispatch_data_t data, int error) {
                    if (error != 0)
                    {
                        _error = error;
                    }

                    if (data != NULL && data != dispatch_data_empty)
                    {
                        if (_resultData == NULL)
                        {
                            _resultData = dispatch_data_empty;
                        }

                        dispatch_data_t newData = dispatch_data_create_concat(_resultData, data);
                        dispatch_release(_resultData);
                        _resultData = newData;
                    }

                    // The last call has no data when the end of the file or an error comes by itself.
                    if (done)
                    {
                        dispatch_release(channel);

                        CFRunLoopSourceSignal(runLoopSource);
                        CFRunLoopWakeUp(currentRunLoop);

                        CFRelease(currentRunLoop);
                    }
                });

                break;
            }
        }
#else
        // without libdispatch a thread does the work and then signals the run loop source
        struct NSFileHandleActivityWork *work = malloc(sizeof(*work));
        if (work == NULL)
        {
            _error = ENOMEM;
            _resultSocket = -1;
            close(dupFd);
            CFRunLoopSourceSignal(runLoopSource);
            CFRunLoopWakeUp(currentRunLoop);
            CFRelease(currentRunLoop);
        }
        else
        {
            work->handle = self;
            work->activity = activityType;
            work->descriptor = dupFd;
            work->originalDescriptor = originalFd;
            work->source = runLoopSource;
            work->runLoop = currentRunLoop;
            pthread_t thread;
            pthread_attr_t attr;
            pthread_attr_init(&attr);
            pthread_attr_setdetachstate(&attr, PTHREAD_CREATE_DETACHED);
            int err = pthread_create(&thread, &attr, NSFileHandleActivityMain, work);
            if (err != 0)
            {
                _error = err;
                _resultSocket = -1;
                close(dupFd);
                CFRunLoopSourceSignal(runLoopSource);
                CFRunLoopWakeUp(currentRunLoop);
                CFRelease(currentRunLoop);
                free(work);
            }
            pthread_attr_destroy(&attr);
        }
#endif

    }
    else
    {
#if __BLOCKS__
        __block CFRunLoopSourceRef existingSource = NULL;
        [self _runOnFHQueue:^{
            if (_source != NULL)
            {
                existingSource = (CFRunLoopSourceRef)CFRetain(_source);
            }
        }];
        if (existingSource != NULL)
        {
            CFRunLoopRef rl = CFRunLoopGetCurrent();
            for (NSString *mode in modes)
            {
                CFRunLoopAddSource(rl, existingSource, (CFStringRef)mode);
            }
            CFRelease(existingSource);
        }
#else
        if (_source != NULL)
        {
            CFRunLoopRef rl = CFRunLoopGetCurrent();
            for (NSString *mode in modes)
            {
                CFRunLoopAddSource(rl, _source, (CFStringRef)mode);
            }
        }
#endif
    }

    [modes release];
}

- (void)readInBackgroundAndNotifyForModes:(NSArray *)modes
{
    [self performActivity:NSFileHandleReadActivity modes:modes];
}

- (void)readInBackgroundAndNotify
{
    [self readInBackgroundAndNotifyForModes:nil];
}

- (void)readToEndOfFileInBackgroundAndNotifyForModes:(NSArray *)modes
{
    [self performActivity:NSFileHandleReadToEndOfFileActivity modes:modes];
}

- (void)readToEndOfFileInBackgroundAndNotify
{
    [self readToEndOfFileInBackgroundAndNotifyForModes:nil];
}

- (void)acceptConnectionInBackgroundAndNotifyForModes:(NSArray *)modes
{
    [self performActivity:NSFileHandleAcceptConnectionActivity modes:modes];
}

- (void)acceptConnectionInBackgroundAndNotify
{
    [self acceptConnectionInBackgroundAndNotifyForModes:nil];
}

- (void)waitForDataInBackgroundAndNotifyForModes:(NSArray *)modes
{
    [self performActivity:NSFileHandleWaitForDataActivity modes:modes];
}

- (void)waitForDataInBackgroundAndNotify
{
    [self waitForDataInBackgroundAndNotifyForModes:nil];
}

#if __BLOCKS__
- (void)_locked_clearHandler:(void (^*)(NSFileHandle *))handlerPtr forSource:(dispatch_source_t *)sourcePtr
{
    dispatch_source_t source = *sourcePtr;
    *sourcePtr = nil;
    if (source != nil)
    {
        dispatch_source_cancel(source);
        dispatch_release(source);
    }

    void (^handler)(NSFileHandle *) = *handlerPtr;
    *handlerPtr = nil;
    [handler release];
}
#endif /* __BLOCKS__ */

#if __BLOCKS__
- (dispatch_source_t)_monitor:(BOOL)write
{
    void (^handler)(NSFileHandle *) = write ? _writeabilityHandler : _readabilityHandler;

    int dupFd = dup(_fd);
    if (dupFd == -1)
    {
        // QUIRK: a handler for a descriptor that is not open is kept and not called. Not documented. Evidence: black-box
        // observation on macOS 26.7.3 (tier 2). Test: tests/nsfilehandle-handler-when-closed.m
        if (errno == EBADF)
        {
            return NULL;
        }
        FAIL();
        return NULL;
    }

    if (_monitoringQueue == nil)
    {
        _monitoringQueue = dispatch_queue_create("file handle monitor", NULL);
    }

    dispatch_source_type_t type = write ? DISPATCH_SOURCE_TYPE_WRITE : DISPATCH_SOURCE_TYPE_READ;
    dispatch_source_t source = dispatch_source_create(type, dupFd, 0, _monitoringQueue);

    NSConcreteFileHandleARCWeakRef *weakSelf = [[NSConcreteFileHandleARCWeakRef alloc] init];
    [weakSelf storeWeak:self];

    dispatch_source_set_event_handler(source, ^{
        // Also called at end of file and hangup, where the source reports no data: the handler reads empty data.
        NS_AUTORELEASEPOOL_BEGIN
            NSConcreteFileHandle *myself = [weakSelf loadWeak];
            if (myself != nil && [myself _beginHandler])
            {
                handler(myself);
                [myself _endHandler];
            }
        NS_AUTORELEASEPOOL_END
    });

    [weakSelf release];

    // The source keeps its target queue alive; the handle releases the queue it created once, in dealloc.
    dispatch_source_set_cancel_handler(source, ^{
        close(dupFd);
    });

    dispatch_resume(source);

    return source;
}
#endif /* __BLOCKS__ */

- (id)copyWithZone:(NSZone *)zone
{
    return [self retain];
}

- (void)dealloc
{
    [self _cancelDispatchSources];

    if (_source != NULL)
    {
        CFRunLoopSourceInvalidate(_source);
        CFRelease(_source);
    }

    if (_fd >= 0 && ((_flags & NSConcreteFileHandleOwnsFileDescriptor) != 0) && ((_flags & NSConcreteFileHandleClosed) == 0))
    {
        _NSCloseFileDescriptor(_fd);
    }

#if __BLOCKS__
    if (_resultData != nil)
    {
        dispatch_release(_resultData);
        _resultData = nil;
    }
    if (_fhQueue != nil)
    {
        dispatch_queue_set_specific(_fhQueue, &_NSConcreteFileHandleQueueKey, NULL, NULL);
        dispatch_release(_fhQueue);
    }
    if (_monitoringQueue != nil)
    {
        dispatch_release(_monitoringQueue);
    }
#else
    [_resultNSData release];
    _resultNSData = nil;
#endif /* __BLOCKS__ */

    [super dealloc];
}

- (void)setPort:(id)port
{
}

- (id)port
{
    return nil;
}

#if __BLOCKS__
- (void)_cancelDispatchSources
{
    __block BOOL cancelledPending = NO;
    [self _runOnFHQueue:^{
        if (_dsrc != nil)
        {
            dispatch_source_t src = _dsrc;
            _dsrc = nil;
            dispatch_source_cancel(src);
            if (_source != NULL)
            {
                CFRunLoopSourceInvalidate(_source);
                CFRelease(_source);
                _source = NULL;
            }
            _activity = NSFileHandleNoActivity;
            cancelledPending = YES;
        }
        [self _locked_clearHandler:&_readabilityHandler forSource:&_readMonitoringSource];
        [self _locked_clearHandler:&_writeabilityHandler forSource:&_writeMonitoringSource];
    }];

    if (cancelledPending)
    {
        [self release];
    }
}
#else
- (void)_cancelDispatchSources
{
    // there are no dispatch sources
}
#endif /* __BLOCKS__ */

- (NSUInteger)readDataOfLength:(NSUInteger)length buffer:(char *)buffer
{
    FAIL_IF_CLOSED(0ULL);

    struct stat sbuf;
    int ret = fstat(_fd, &sbuf);
    if (ret < 0)
    {
        FAIL();
        return 0ULL;
    }

    if (S_ISREG(sbuf.st_mode))
    {
        off_t offset = lseek(_fd, 0, SEEK_CUR);
        if (offset < 0)
        {
            FAIL();
            return 0ULL;
        }
        if (sbuf.st_size <= offset || length == 0)
        {
            return 0ULL;
        }
        uint64_t available = (uint64_t)(sbuf.st_size - offset);
        size_t remainingSize = available < (uint64_t)length ? (size_t)available : (size_t)length;
        NSUInteger totalReadSize = 0;
        while (remainingSize > 0)
        {
            ssize_t amountRead = _NSReadFromFileDescriptor(_fd, buffer + totalReadSize, remainingSize);
            if (amountRead < 0)
            {
                FAIL();
                return 0ULL;
            }
            if (amountRead == 0)
            {
                break;
            }
            totalReadSize += (NSUInteger)amountRead;
            remainingSize -= (size_t)amountRead;
        }
        return totalReadSize;
    }
    else
    {
        if (length == 0)
        {
            return 0ULL;
        }
        NSUInteger totalReadSize = 0;
        do {
            size_t readSize = MIN(length, PAGE_SIZE);
            ssize_t amountRead = _NSReadFromFileDescriptor(_fd, buffer + totalReadSize, readSize);
            if (amountRead < 0)
            {
                FAIL();
                return 0ULL;
            }
            if (amountRead == 0)
            {
                break;
            }
            length -= (NSUInteger)amountRead;
            totalReadSize += (NSUInteger)amountRead;
        } while (length > 0);
        return totalReadSize;
    }
}

- (NSData *)availableData
{
    FAIL_IF_CLOSED(nil);

    struct stat sbuf;
    int ret = fstat(_fd, &sbuf);
    if (ret < 0)
    {
        FAIL();
        return nil;
    }

    if (S_ISREG(sbuf.st_mode))
    {
        NSData *data = [self readDataToEndOfFile];
        if (data == nil)
        {
            data = [NSData data];
        }
        return data;
    }
    else
    {
        void *buf = malloc(PAGE_SIZE);
        if (buf == NULL)
        {
            return nil;
        }
        ssize_t length = _NSReadFromFileDescriptor(_fd, buf, PAGE_SIZE);
        if (length < 0)
        {
            free(buf);
            FAIL();
            return nil;
        }
        if (length == 0)
        {
            // End of file on a pipe or socket is an empty NSData, not an error.
            free(buf);
            return [NSData data];
        }
        return [NSData dataWithBytesNoCopy:buf length:length];
    }
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    if (![coder isKindOfClass:NSXPCCoderClass()])
    {
        [NSException raise:NSInvalidArgumentException format:@"File handles can only be encoded by xpc coders"];
        return;
    }

#warning TODO xpc coders
    DEBUG_BREAK();
}

- (int)fileDescriptor
{
    FAIL_IF_CLOSED(-1);

    return _fd;
}

@end

@implementation NSNullFileHandle

- (NSData *)availableData
{
    return [NSData data];
}

- (NSData *)readDataToEndOfFile
{
    return [NSData data];
}

- (NSData *)readDataOfLength:(NSUInteger)length
{
    return [NSData data];
}

- (void)writeData:(NSData *)data
{
}

- (unsigned long long)offsetInFile
{
    return 0;
}

- (unsigned long long)seekToEndOfFile
{
    return 0;
}

- (void)seekToFileOffset:(unsigned long long)offset
{
}

- (void)truncateFileAtOffset:(unsigned long long)offset
{
}

- (void)synchronizeFile
{
}

- (void)closeFile
{
}

- (int)fileDescriptor
{
    return -1;
}

#if __BLOCKS__
- (void (^)(NSFileHandle *))readabilityHandler
{
    return nil;
}
#endif /* __BLOCKS__ */

#if __BLOCKS__
- (void)setReadabilityHandler:(void (^)(NSFileHandle *))handler
{
}
#endif /* __BLOCKS__ */

#if __BLOCKS__
- (void (^)(NSFileHandle *))writeabilityHandler
{
    return nil;
}
#endif /* __BLOCKS__ */

#if __BLOCKS__
- (void)setWriteabilityHandler:(void (^)(NSFileHandle *))handler
{
}
#endif /* __BLOCKS__ */

@end

@implementation _NSStdIOFileHandle

// This may define extra methods, but not accidentally
// dealloc'ing these seems worth the divergence.
SINGLETON_RR()

@end

@implementation NSConcreteFileHandleARCWeakRef

- (void)storeWeak:(NSConcreteFileHandle *)fh
{
    objc_storeWeak(&ref, fh);
}

- (NSConcreteFileHandle *)loadWeak
{
    return objc_loadWeak(&ref);
}

- (void)dealloc
{
    objc_storeWeak(&ref, nil);
    [super dealloc];
}

@end

CF_PRIVATE
@interface NSConcretePipe : NSPipe {
	NSFileHandle* _readHandle;
	NSFileHandle* _writeHandle;
}

@end

@implementation NSConcretePipe

- (void)dealloc
{
	[_readHandle release];
	[_writeHandle release];
	[super dealloc];
}

- (instancetype)init
{
	if (self = [super init]) {
		int fds[2];

		if (pipe(fds) < 0) {
			[self release];
			return nil;
		}

		_readHandle = [[NSFileHandle alloc] initWithFileDescriptor: fds[0] closeOnDealloc: YES];
		if (!_readHandle) {
			close(fds[0]);
			close(fds[1]);
			[self release];
			return nil;
		}

		_writeHandle = [[NSFileHandle alloc] initWithFileDescriptor: fds[1] closeOnDealloc: YES];
		if (!_writeHandle) {
			close(fds[1]);
			[self release];
			return nil;
		}
	}
	return self;
}

- (NSFileHandle*)fileHandleForReading
{
	return [[_readHandle retain] autorelease];
}

- (NSFileHandle*)fileHandleForWriting
{
	return [[_writeHandle retain] autorelease];
}

@end

@implementation NSPipe

+ (id)allocWithZone:(NSZone *)zone
{
	Class class = [self class];
	if (class == [NSPipe class]) {
		class = [NSConcretePipe class];
	}
	return NSAllocateObject(class, 0, zone);
}

+ (NSPipe *)pipe {
	return [[[self alloc] init] autorelease];
}

- (NSFileHandle*)fileHandleForReading
{
	NSRequestConcreteImplementation();
	return nil;
}

- (NSFileHandle*)fileHandleForWriting
{
	NSRequestConcreteImplementation();
	return nil;
}

@end
