#import <Foundation/NSUserScriptTask.h>
#import <Foundation/NSDictionary.h>
#import <Foundation/NSError.h>
#import <Foundation/NSException.h>
#import <Foundation/NSFileHandle.h>
#import <Foundation/NSFileManager.h>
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

// The user-script runner executes Unix scripts. Other task kinds report an unsupported feature.
//
// App Sandbox: macOS requires the script of a sandboxed application to be in its Application Scripts folder. Darling
// records that a process applied a sandbox profile but confines nothing, and has no App Sandbox: that limit is not
// enforced here, and any application can start any program with NSTask anyway. A later implementation could hook in
// with sandbox_check(getpid(), NULL, SANDBOX_FILTER_NONE), which is 1 once the process or an ancestor applied a profile.

struct _NSUserScriptTaskState
{
    NSURL *scriptURL;
    BOOL executed;
    NSDictionary *variables;
    NSFileHandle *standardInput, *standardOutput, *standardError;
};

static NSError *_NSScriptError(NSString *domain, NSInteger code, NSURL *url)
{
    NSDictionary *info = url != nil ? [NSDictionary dictionaryWithObjects:(id[]){ url } forKeys:(id[]){ NSURLErrorKey } count:1] : nil;
    return [NSError errorWithDomain:domain code:code userInfo:info];
}

#if __BLOCKS__
// Calls the handler on another thread, for a script that was not started.
static void _NSScriptReport(void (^handler)(NSError *), NSError *error)
{
    if (handler != nil)
    {
        dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
            handler(error);
        });
    }
}

// QUIRK: a script that exits with a status other than 0 gives the POSIX domain code 2 whatever the status, which is
// only in the failure reason; one ended by a signal gives the signal's number as the code and no reason of its own.
// Undocumented; observed with NSUserUnixTask on macOS 26.7.3 by a public-API program (black box):
// https://github.com/cristim/darling/actions/runs/51249785941. Test: tests/nsuser-script-task.m.
static NSError *_NSScriptStatusError(NSTask *task, NSURL *url)
{
    int status = [task terminationStatus];
    if ([task terminationReason] == NSTaskTerminationReasonUncaughtSignal)
    {
        return _NSScriptError(NSPOSIXErrorDomain, status, url);
    }
    if (status == 0)
    {
        return nil;
    }
    NSString *reason = [NSString stringWithFormat:@"The script returned %d instead of 0", status];
    return [NSError errorWithDomain:NSPOSIXErrorDomain code:2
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
        failure = _NSScriptError(NSCocoaErrorDomain, NSFileReadUnsupportedSchemeError, url);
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
            failure = _NSScriptError(NSCocoaErrorDomain, NSFeatureUnsupportedError, url);
        }
        else if ([self class] == [NSUserScriptTask class])
        {
            [self release];
            return [[NSUserUnixTask alloc] initWithURL:url error:error];
        }
        else if (![self isKindOfClass:[NSUserUnixTask class]])
        {
            failure = _NSScriptError(NSCocoaErrorDomain, NSFeatureUnsupportedError, url);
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
        [_state->variables release];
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
    _NSScriptReport(handler, _NSScriptError(NSCocoaErrorDomain, NSFeatureUnsupportedError, _state->scriptURL));
}
#endif /* __BLOCKS__ */

@end

@implementation NSUserAppleScriptTask

#if __BLOCKS__
- (void)executeWithAppleEvent:(NSAppleEventDescriptor *)event completionHandler:(NSUserAppleScriptTaskCompletionHandler)handler
{
    // There is no user-script service to execute this Apple event.
    if (handler != nil)
        _NSScriptReport(^(NSError *error) { handler(nil, error); },
            _NSScriptError(NSCocoaErrorDomain, NSFeatureUnsupportedError, [self scriptURL]));
}
#endif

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
    BOOL again;
    @synchronized(self)
    {
        again = _state->executed;
        _state->executed = YES;
    }
    // QUIRK: a second execution raises; the handler is not called. Apple says an instance is to be executed once, not
    // what else happens. Observed with NSUserUnixTask on macOS 26.7.3 by a public-API program (black box):
    // https://github.com/cristim/darling/actions/runs/51249785941. Test: tests/nsuser-script-task.m.
    // GUESS: it also raises after an execution that could not start; measured only after one that ran.
    if (again)
    {
        [NSException raise:NSInternalInconsistencyException format:@"%@ has been run already; use a new one for each run", self];
    }
    // The directory's canonical path, as NSTask would otherwise resolve ".." by name and might run another file. The
    // last component stays: a script that is a symbolic link sees the link's name in $0. macOS 26.7.3 gives $0 the path
    // as given; here it differs when the directory is named through a link, "..", or the like.
    NSString *given = [_state->scriptURL path];
    char directory[PATH_MAX];
    NSString *path = nil;
    if (realpath([[given stringByDeletingLastPathComponent] fileSystemRepresentation], directory) != NULL)
    {
        path = [[[NSFileManager defaultManager] stringWithFileSystemRepresentation:directory length:strlen(directory)]
            stringByAppendingPathComponent:[given lastPathComponent]];
    }
    struct stat info;
    if (path == nil || stat([path fileSystemRepresentation], &info) != 0)
    {
        // QUIRK: for a script removed since -init, the handler is called on the calling thread, before this method
        // returns, with a POSIX error that has only the URL. Undocumented; observed with NSUserUnixTask on macOS 26.7.3
        // by a public-API program (black box): https://github.com/cristim/darling/actions/runs/51249785941.
        // Other errors of realpath() and stat() are reported the same way (inferred). Test: tests/nsuser-script-task.m.
        if (handler != nil)
        {
            handler(_NSScriptError(NSPOSIXErrorDomain, errno, _state->scriptURL));
        }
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

- (NSDictionary *)variables
{
    NSDictionary *variables;
    @synchronized(self)
    {
        variables = [_state->variables retain];
    }
    return [variables autorelease];
}

- (void)setVariables:(NSDictionary *)variables
{
    NSDictionary *copy = [variables copy];
    @synchronized(self)
    {
        [_state->variables release];
        _state->variables = copy;
    }
}

#if __BLOCKS__
- (void)executeWithInput:(id)input completionHandler:(NSUserAutomatorTaskCompletionHandler)handler
{
    // There is no workflow runner to execute the task.
    if (handler != nil)
        _NSScriptReport(^(NSError *error) { handler(nil, error); },
            _NSScriptError(NSCocoaErrorDomain, NSFeatureUnsupportedError, [self scriptURL]));
}
#endif

@end
