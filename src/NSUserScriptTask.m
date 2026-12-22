#import <Foundation/NSUserScriptTask.h>
#import <Foundation/NSDictionary.h>
#import <Foundation/NSError.h>
#import <Foundation/NSFileHandle.h>
#import <Foundation/NSFileManager.h>
#import <Foundation/NSInvocation.h>
#import <Foundation/NSMethodSignature.h>
#import <Foundation/NSString.h>
#import <Foundation/NSTask.h>
#import <Foundation/NSURL.h>
#import <Foundation/FoundationErrors.h>
#import "_NSFileErrors.h"
#if __BLOCKS__
#import <dispatch/dispatch.h>
#endif /* __BLOCKS__ */
#include <errno.h>
#include <limits.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

// Only Unix scripts are run. NSUserAppleScriptTask and NSUserAutomatorTask are not implemented (NSAppleScript executes
// nothing here and there is no workflow runner): the methods of their own are forwarded to a stub, which hands the
// caller nil/0/NO through an object-sized, zero-filled return slot. That only fits methods returning an object, an
// integer or a pointer; a void signature would leave the caller's return register undefined.
//
// App Sandbox: macOS requires the script of a sandboxed application to be in its Application Scripts folder. Darling
// records that a process applied a sandbox profile but confines nothing, and has no App Sandbox: that limit is not
// enforced here, and any application can start any program with NSTask anyway. A later implementation could hook in
// with sandbox_check(getpid(), NULL, SANDBOX_FILTER_NONE), which is 1 once the process or an ancestor applied a profile.

struct _NSUserScriptTaskState
{
    NSURL *scriptURL;
    BOOL executed;
    NSFileHandle *standardInput, *standardOutput, *standardError;
};

static NSError *_NSScriptError(NSInteger code, NSURL *url)
{
    NSDictionary *info = url != nil ? [NSDictionary dictionaryWithObjects:(id[]){ url } forKeys:(id[]){ NSURLErrorKey } count:1] : nil;
    return [NSError errorWithDomain:NSCocoaErrorDomain code:code userInfo:info];
}

#if __BLOCKS__
// The handler is never called on the caller's thread, so a caller may block while it waits for it.
static void _NSScriptReport(void (^handler)(NSError *), NSError *error)
{
    if (handler != nil)
    {
        dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
            handler(error);
        });
    }
}

// GUESS: a script that did not exit with status 0 gives a POSIX domain error whose code is its exit status, or the
// number of the signal that ended it. The code alone is ambiguous: exit status 2 looks like ENOENT, and exit status 15
// and SIGTERM give the same code. Only the failure reason tells which it was.
static NSError *_NSScriptStatusError(NSTask *task, NSURL *url)
{
    BOOL signalled = [task terminationReason] == NSTaskTerminationReasonUncaughtSignal;
    int status = [task terminationStatus];
    if (!signalled && status == 0)
    {
        return nil;
    }
    NSString *reason = signalled ? [NSString stringWithFormat:@"The script was ended by signal %d.", status]
                                 : [NSString stringWithFormat:@"The script exited with status %d.", status];
    return [NSError errorWithDomain:NSPOSIXErrorDomain code:status
                           userInfo:[NSDictionary dictionaryWithObjects:(id[]){ reason, url } forKeys:(id[]){ NSLocalizedFailureReasonErrorKey, NSURLErrorKey } count:2]];
}
#endif /* __BLOCKS__ */

@implementation NSUserScriptTask

// The rest of both initializers. Neither calls the other: a subclass may override -init to call -initWithURL:error:.
static NSUserScriptTask *_NSScriptTaskWithState(NSUserScriptTask *task, NSURL *url)
{
    if (task != nil)
    {
        task->_state = calloc(1, sizeof(*task->_state));
        if (task->_state == NULL)
        {
            [task release];
            return nil;
        }
        task->_state->scriptURL = [url copy];
    }
    return task;
}

- (instancetype)initWithURL:(NSURL *)url error:(NSError **)error
{
    NSError *failure = nil;
    struct stat info;
    if (![url isFileURL])
    {
        failure = _NSScriptError(NSFileReadUnsupportedSchemeError, url);
    }
    else if (stat([[url path] fileSystemRepresentation], &info) != 0)
    {
        failure = _NSFileErrorWithErrno(errno, [url path], YES, nil);
    }
    else
    {
        // GUESS: AppleScript and Automator files are known by their extensions, a Unix script is any other regular
        // file that may be executed, and NSFeatureUnsupportedError is the error for a file that cannot be run.
        NSString *extension = [[url pathExtension] lowercaseString];
        if ([extension isEqualToString:@"scpt"] || [extension isEqualToString:@"scptd"]
            || [extension isEqualToString:@"applescript"] || [extension isEqualToString:@"workflow"]
            || !S_ISREG(info.st_mode) || access([[url path] fileSystemRepresentation], X_OK) != 0)
        {
            failure = _NSScriptError(NSFeatureUnsupportedError, url);
        }
        else if ([self class] == [NSUserScriptTask class])
        {
            [self release];
            return [[NSUserUnixTask alloc] initWithURL:url error:error];
        }
        else if (![self isKindOfClass:[NSUserUnixTask class]])
        {
            failure = _NSScriptError(NSFeatureUnsupportedError, url);
        }
    }
    if (failure != nil)
    {
        if (error)
        {
            *error = failure;
        }
        [self release];
        return nil;
    }
    return _NSScriptTaskWithState([super init], url);
}

- (instancetype)init
{
    return _NSScriptTaskWithState([super init], nil);
}

- (void)dealloc
{
    if (_state != NULL)
    {
        [_state->scriptURL release];
        [_state->standardInput release];
        [_state->standardOutput release];
        [_state->standardError release];
        free(_state);
    }
    [super dealloc];
}

- (NSURL *)scriptURL
{
    return [[_state->scriptURL retain] autorelease];
}

#if __BLOCKS__
// NSUserUnixTask overrides this; no other kind of script can be run.
- (void)executeWithCompletionHandler:(NSUserScriptTaskCompletionHandler)handler
{
    _NSScriptReport(handler, _NSScriptError(NSFeatureUnsupportedError, _state->scriptURL));
}
#endif /* __BLOCKS__ */

@end

@implementation NSUserAppleScriptTask

- (NSMethodSignature *)methodSignatureForSelector:(SEL)aSelector
{
    return [NSMethodSignature signatureWithObjCTypes: "@@:"];
}

- (void)forwardInvocation:(NSInvocation *)anInvocation
{
    NSLog(@"Stub called: %@ in %@", NSStringFromSelector([anInvocation selector]), [self class]);
}

@end

static NSFileHandle *_NSScriptStream(id task, NSFileHandle **slot)
{
    @synchronized(task)
    {
        return [[*slot retain] autorelease];
    }
}

static void _NSScriptSetStream(id task, NSFileHandle **slot, NSFileHandle *handle)
{
    @synchronized(task)
    {
        [handle retain];
        [*slot release];
        *slot = handle;
    }
}

@implementation NSUserUnixTask

- (NSFileHandle *)standardInput
{
    return _NSScriptStream(self, &_state->standardInput);
}

- (void)setStandardInput:(NSFileHandle *)handle
{
    _NSScriptSetStream(self, &_state->standardInput, handle);
}

- (NSFileHandle *)standardOutput
{
    return _NSScriptStream(self, &_state->standardOutput);
}

- (void)setStandardOutput:(NSFileHandle *)handle
{
    _NSScriptSetStream(self, &_state->standardOutput, handle);
}

- (NSFileHandle *)standardError
{
    return _NSScriptStream(self, &_state->standardError);
}

- (void)setStandardError:(NSFileHandle *)handle
{
    _NSScriptSetStream(self, &_state->standardError, handle);
}

#if __BLOCKS__
- (void)executeWithCompletionHandler:(NSUserScriptTaskCompletionHandler)handler
{
    [self executeWithArguments:nil completionHandler:handler];
}

- (void)executeWithArguments:(NSArray *)arguments completionHandler:(NSUserUnixTaskCompletionHandler)handler
{
    // GUESS: the script of an instance runs once; asking again only gives the handler an error.
    BOOL again;
    @synchronized(self)
    {
        again = _state->executed;
        _state->executed = YES;
    }
    if (again)
    {
        _NSScriptReport(handler, _NSScriptError(NSExecutableLoadError, _state->scriptURL));
        return;
    }
    // The directory's canonical path, as NSTask would otherwise resolve ".." by name and might run another file. The
    // last component stays: a script that is a symbolic link sees the link's name in $0.
    NSString *given = [_state->scriptURL path];
    char directory[PATH_MAX];
    if (realpath([[given stringByDeletingLastPathComponent] fileSystemRepresentation], directory) == NULL)
    {
        _NSScriptReport(handler, _NSFileErrorWithErrno(errno, given, YES, nil));
        return;
    }
    NSString *path = [[[NSFileManager defaultManager] stringWithFileSystemRepresentation:directory length:strlen(directory)]
        stringByAppendingPathComponent:[given lastPathComponent]];
    struct stat info;
    if (stat([path fileSystemRepresentation], &info) != 0)
    {
        _NSScriptReport(handler, _NSFileErrorWithErrno(errno, given, YES, nil));
        return;
    }

    // The script is the executable and the arguments are its argument vector: no shell reads them. A stream that is
    // nil is /dev/null.
    // GUESS: the script inherits this process's environment and working directory. The handles stay the caller's: a
    // pipe's writing end is the caller's to close.
    NSFileHandle *input = [self standardInput], *output = [self standardOutput], *errorOutput = [self standardError];
    if (input == nil || output == nil || errorOutput == nil)
    {
        NSError *openError = nil;
        NSFileHandle *nullDevice = [NSFileHandle fileHandleForUpdatingURL:[NSURL fileURLWithPath:@"/dev/null"] error:&openError];
        if (nullDevice == nil)
        {
            _NSScriptReport(handler, openError);
            return;
        }
        input = input != nil ? input : nullDevice;
        output = output != nil ? output : nullDevice;
        errorOutput = errorOutput != nil ? errorOutput : nullDevice;
    }
    NSTask *task = [[NSTask alloc] init];
    [task setLaunchPath:path];
    [task setArguments:arguments];
    [task setStandardInput:input];
    [task setStandardOutput:output];
    [task setStandardError:errorOutput];
    // The block keeps what it needs, so the caller may release this object while the script runs.
    NSURL *url = _state->scriptURL;
    [task setTerminationHandler:^(NSTask *ended) {
        if (handler != nil)
        {
            handler(_NSScriptStatusError(ended, url));
        }
    }];
    NSError *error = nil;
    if (![task launchAndReturnError:&error])
    {
        _NSScriptReport(handler, error);
    }
    [task release];
}
#endif /* __BLOCKS__ */

@end

@implementation NSUserAutomatorTask

- (NSMethodSignature *)methodSignatureForSelector:(SEL)aSelector
{
    return [NSMethodSignature signatureWithObjCTypes: "@@:"];
}

- (void)forwardInvocation:(NSInvocation *)anInvocation
{
    NSLog(@"Stub called: %@ in %@", NSStringFromSelector([anInvocation selector]), [self class]);
}

@end
