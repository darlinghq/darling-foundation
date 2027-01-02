#import <Foundation/NSTask.h>
#import <Foundation/NSException.h>
#import <Foundation/NSArray.h>
#import <Foundation/NSString.h>
#import <Foundation/NSMutableDictionary.h>
#import <Foundation/NSMutableArray.h>
#import <Foundation/NSError.h>
#import <Foundation/NSPipe.h>
#import <Foundation/NSFileHandle.h>
#import <Foundation/NSPathUtilities.h>
#import <Foundation/FoundationErrors.h>
#import <Foundation/NSFileManager.h>
#import <Foundation/NSNotificationCenter.h>
#import <Foundation/NSURL.h>
#import <Foundation/NSProcessInfo.h>
#import <Foundation/NSThread.h>

#import <CoreFoundation/CFRunLoop.h>

#if !DARLING_NO_LIBDISPATCH
#if __BLOCKS__
#import <dispatch/dispatch.h>
#endif
#endif

#import <Foundation/NSData.h>
#import <objc/runtime.h>
#include <darlingserver/launch-requirement.h>

@interface NSObject (DarlingNSTaskLaunchRequirement)
@property (readonly) NSData* darlingLaunchRequirementData;
@end

#include <spawn.h>
#include <fcntl.h>
extern int posix_spawnattr_setmacpolicyinfo_np(posix_spawnattr_t*, const char*, void*, size_t);
extern int responsibility_spawnattrs_setdisclaim(posix_spawnattr_t*, int);
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <stdio.h>
#include <sys/wait.h>
#include <signal.h>
#if __BLOCKS__
#include <os/log.h>
#else
// Mac OS X 10.5 has no os_log: the debug messages are not written
typedef void *os_log_t;
#define os_log_create(subsystem, category) ((os_log_t)0)
#define os_log_debug(log, ...) ((void)(log))
#define os_log_info(log, ...) ((void)(log))
#endif
#include <pthread/private.h>

#import "NSObjectInternal.h"

extern char*** _NSGetEnviron();

const NSNotificationName NSTaskDidTerminateNotification = @"NSTaskDidTerminateNotification";

static NSString* const kArgs = @"_NSTaskArgumentArray";
static NSString* const kCWD = @"_NSTaskDirectoryPath";
static NSString* const kEnv = @"_NSTaskEnvironmentDictionary";
static NSString* const kExec = @"_NSTaskExecutablePath";
static NSString* const kRequirement = @"_NSTaskLaunchRequirementData";
static NSString* const kArchs = @"_NSTaskPreferredArchitectureArray";
static NSString* const kNoProcGroup = @"_NSTaskNoNewProcessGroup";
static NSString* const kDisclaimed = @"_NSTaskSpawnedProcessDisclaimed";
static NSString* const kStderr = @"_NSTaskDiagnosticFileHandle";
static NSString* const kStdin = @"_NSTaskInputFileHandle";
static NSString* const kStdout = @"_NSTaskOutputFileHandle";
static NSString* const kErrs = @"_NSTaskUseErrorsForRuntimeFailures";

// performs a shallow copy (i.e. duplicates only the array, not the strings).
// if length == SIZE_MAX, the array must have NULL as its last member (and the length will be automatically determined)
static const char** dupStringArray(const char** array, size_t length) {
	const char** result = NULL;

	if (length == SIZE_MAX) {
		length = 0;
		for (const char** ptr = array; *ptr != NULL; ++ptr) {
			++length;
		}
	}

	result = malloc(sizeof(const char*) * (length + 1));
	for (size_t i = 0; i < length; ++i) {
		result[i] = array[i];
	}
	result[length] = NULL;

	return result;
};

static os_log_t nstask_get_log(void) {
	static os_log_t logger = NULL;
	static __CFOnceToken token;
	CF_ONCE_BEGIN(token)
		logger = os_log_create("org.darlinghq.Foundation", "NSTask");
	CF_ONCE_END(token);
	return logger;
};

#if __BLOCKS__
// Where a task's exit is handled: a serial queue of its own, so that it runs while the global queues' threads are all
// busy (a program's workers blocked on the task's output, as SwiftLint's are on SourceKitten's `xcrun -find swift`):
// a work item on a global queue waits for one of those threads, and the task's waiters wait for it
static dispatch_queue_t nstask_monitor_queue(void) {
	static dispatch_queue_t queue = NULL;
	static dispatch_once_t token;
	dispatch_once(&token, ^{
		queue = dispatch_queue_create("org.darlinghq.Foundation.NSTask.monitor", DISPATCH_QUEUE_SERIAL);
	});
	return queue;
}

#endif

@interface NSConcreteTask : NSTask {
	NSMutableDictionary* _launchInfo;
	pid_t _pid;
	NSQualityOfService _qos;
#if __BLOCKS__
	void (^_terminationHandler)(NSTask*);
#endif
	NSTaskTerminationReason _reason;
	int _code;
	NSInteger _suspensionCount;
	BOOL _launched;
#if __BLOCKS__
	dispatch_source_t _monitor;
#endif
	CFRunLoopSourceRef _waiter;
	NSMutableArray* _waitingLoops;
}

@property NSQualityOfService qualityOfService;

@end

// WEXITSTATUS reads 0 for a child that a signal ended, so such a task reports the signal number instead.
static int NSTaskStatusFromWaitStatus(int status)
{
	return WIFSIGNALED(status) ? WTERMSIG(status) : WEXITSTATUS(status);
}

static void setUpDescriptor(posix_spawn_file_actions_t* actions, int target, int fd)
{
	if (fd == -1) {
		// the handle of the null device has no descriptor
		posix_spawn_file_actions_addopen(actions, target, "/dev/null", O_RDWR, 0);
	} else if (fd != target) {
		posix_spawn_file_actions_adddup2(actions, fd, target);
	} else if (fcntl(target, F_GETFD) != -1) {
		// the descriptor is already in place; with POSIX_SPAWN_CLOEXEC_DEFAULT it must be marked as inherited
		posix_spawn_file_actions_addinherit_np(actions, target);
	}
}

@implementation NSConcreteTask

#if !__BLOCKS__
// The work that the dispatch source of the Block configuration does when the process exits
- (void)_waitForProcessExit
{
	NS_AUTORELEASEPOOL_BEGIN
		int status = 0;

		waitpid(_pid, &status, 0);

		@synchronized(self) {
			_code = NSTaskStatusFromWaitStatus(status);
			_reason = WIFSIGNALED(status) ? NSTaskTerminationReasonUncaughtSignal : NSTaskTerminationReasonExit;

			[[NSNotificationCenter defaultCenter] postNotificationName: NSTaskDidTerminateNotification object: self];

			// stop everyone that was waiting
			for (id runloop in _waitingLoops) {
				CFRunLoopRemoveSource((CFRunLoopRef)runloop, _waiter, kCFRunLoopDefaultMode);
				CFRunLoopWakeUp((CFRunLoopRef)runloop);
				CFRunLoopStop((CFRunLoopRef)runloop);
			}
			[_waitingLoops removeAllObjects];

			CFRunLoopSourceInvalidate(_waiter);
		}
	NS_AUTORELEASEPOOL_END
	[self release];
}
#endif


- (void)dealloc
{
	[_launchInfo release];
#if __BLOCKS__
	[_terminationHandler release];
#endif
#if __BLOCKS__
	[_monitor release];
#endif
	if (_waiter != NULL) {
		CFRelease(_waiter);
	}
	[_waitingLoops release];
	[super dealloc];
}

- (id)_getInfoForKey: (NSString*)key
{
	@synchronized(self) {
		id val = [_launchInfo objectForKey:key];
		if ([val respondsToSelector: @selector(copyWithZone:)]) {
			return [val copy];
		}
		return [val retain];
	}
}

- (void)_setInfo: (id)info forKey: (NSString*)key copy: (BOOL)copy
{
	@synchronized(self) {
		if (_launched) {
			return;
		}
		if (copy) {
			info = [info copy];
		}
		[_launchInfo setObject:info forKeyedSubscript:key];
	}
}

- (NSArray<NSString*>*)arguments
{
	return [self _getInfoForKey: kArgs];
}

- (void)setArguments: (NSArray<NSString*>*)arguments
{
	[self _setInfo: arguments forKey: kArgs copy: YES];
}

- (NSDictionary<NSString*, NSString*>*)environment
{
	return [self _getInfoForKey: kEnv];
}

- (void)setEnvironment: (NSDictionary<NSString*, NSString*>*)environment
{
	[self _setInfo: environment forKey: kEnv copy: YES];
}

- (NSString*)currentDirectoryPath
{
	return [self _getInfoForKey: kCWD];
}

- (void)setCurrentDirectoryPath: (NSString*)currentDirectoryPath
{
	[self _setInfo: currentDirectoryPath forKey: kCWD copy: YES];
}

- (id)standardInput
{
	return [self _getInfoForKey: kStdin];
}

- (void)setStandardInput: (id)standardInput
{
	[self _setInfo: standardInput forKey: kStdin copy: NO];
}

- (id)standardOutput
{
	return [self _getInfoForKey: kStdout];
}

- (void)setStandardOutput: (id)standardOutput
{
	[self _setInfo: standardOutput forKey: kStdout copy: NO];
}

- (id)standardError
{
	return [self _getInfoForKey: kStderr];
}

- (void)setStandardError: (id)standardError
{
	[self _setInfo: standardError forKey: kStderr copy: NO];
}

- (pid_t)processIdentifier
{
	@synchronized(self) {
		return _pid;
	}
}

- (BOOL)isRunning
{
	@synchronized(self) {
		return _pid != -1 && _reason == 0;
	}
}

- (int)terminationStatus
{
	@synchronized(self) {
		return _code;
	}
}

- (NSTaskTerminationReason)terminationReason
{
	@synchronized(self) {
		return _reason;
	}
}

#if __BLOCKS__
#if __BLOCKS__
- (void(^)(NSTask*))terminationHandler
{
	return [[_terminationHandler retain] autorelease];
}
#endif /* __BLOCKS__ */
#endif /* __BLOCKS__ */

#if __BLOCKS__
#if __BLOCKS__
- (void)setTerminationHandler: (void(^)(NSTask*))terminationHandler
{
	void (^oldHandler)(NSTask*) = _terminationHandler;
	_terminationHandler = [terminationHandler copy];
	[oldHandler release];
}
#endif /* __BLOCKS__ */
#endif /* __BLOCKS__ */

- (NSQualityOfService)qualityOfService
{
	@synchronized(self) {
		return _qos;
	}
}

- (void)setQualityOfService: (NSQualityOfService)qualityOfService
{
	@synchronized(self) {
		if (_launched) {
			return;
		}
		_qos = qualityOfService;
	}
}

- (NSString*)launchPath
{
	return [self _getInfoForKey: kExec];
}

- (void)setLaunchPath: (NSString*)launchPath
{
	[self _setInfo: launchPath forKey: kExec copy: YES];
}

- (BOOL)startsNewProcessGroup
{
	return ![self _getInfoForKey: kNoProcGroup];
}

- (void)setStartsNewProcessGroup: (BOOL)startsNewProcessGroup
{
	[self _setInfo: [NSNumber numberWithBool: !startsNewProcessGroup] forKey: kNoProcGroup copy: YES];
}

// QUIRK: whether the program is started as its own responsible process. Not in the public headers. Evidence (tier 2):
// black-box observation on macOS 26.7.3. Test: tests/nstask-spawned-process-disclaimed.m.
- (BOOL)isSpawnedProcessDisclaimed
{
	return [[self _getInfoForKey: kDisclaimed] boolValue];
}

- (void)setSpawnedProcessDisclaimed: (BOOL)disclaimed
{
	[self _setInfo: [NSNumber numberWithBool: disclaimed] forKey: kDisclaimed copy: YES];
}

- (instancetype)init
{
	if (self = [super init]) {
		_pid = -1;
		_code = -1;
		_qos = NSQualityOfServiceDefault;
		_launchInfo = [NSMutableDictionary new];
		_waitingLoops = [NSMutableArray new];
	}
	return self;
}

- (void)interrupt
{
	@synchronized(self) {
		if (!self.isRunning) {
			return;
		}
		kill(_pid, SIGINT);
	}
}

- (void)terminate
{
	@synchronized(self) {
		if (!self.isRunning) {
			return;
		}
		kill(_pid, SIGTERM);
	}
}

- (BOOL)suspend
{
	@synchronized(self) {
		if (!self.isRunning || _suspensionCount > 0) {
			return NO;
		}
		if (kill(_pid, SIGSTOP) == 0) {
			++_suspensionCount;
			return YES;
		}
		return NO;
	}
}

- (BOOL)resume
{
	@synchronized(self) {
		if (_suspensionCount < 0) {

		}
		if (!self.isRunning || _suspensionCount == 0) {
			return NO;
		}
		if (kill(_pid, SIGCONT) == 0) {
			--_suspensionCount;
			return YES;
		}
		return NO;
	}
}

- (void)waitUntilExit
{
	@synchronized(self) {
		// if reason is not 0, the task has already exited
		if (_reason != 0) {
			return;
		}

		// if PID is -1, the task has not been launched yet
		if (_pid == -1) {
			[NSException raise: NSInvalidArgumentException format: @"Task has not been launched"];
		}

		CFRunLoopRef runloop = CFRunLoopGetCurrent();
		CFRunLoopAddSource(runloop, _waiter, kCFRunLoopDefaultMode);
		[_waitingLoops addObject: (id)runloop];

		os_log_debug(nstask_get_log(), "going to wait for PID %d with runloop %@", _pid, (id)runloop);
	}

	// Other sources can stop the run loop while the child is still running.
	// Check its state after each run, and bound the wait in case it exits
	// just before we enter the run loop and the wakeup has already occurred.
	while (self.isRunning) {
		CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.1, false);
	}
}

static void waiterCallback(void* info) {
	// we don't really have anything to do here
	// (in fact, this should never be called)
	os_log_info(nstask_get_log(), "CFRunLoopSource waiter callback fired (this should never happen)");
};

// Kept for the program and not enforced: there is no code signing policy that could check it, so the task starts as it would
// without a requirement.
- (NSData*)launchRequirementData
{
    return [self _getInfoForKey: kRequirement];
}

- (void)setLaunchRequirementData: (NSData*)requirement
{
    [self _setInfo: requirement forKey: kRequirement copy: YES];
}

- (BOOL)launchWithDictionary: (NSDictionary*)info error: (NSError**)outError
{
	@synchronized(self) {
		NSMutableDictionary* oldInfo = nil;
		BOOL useErrors = ((NSNumber*)[info objectForKey:kErrs]).boolValue;
		NSString* execPath = nil;
		NSString* cwd = nil;
		NSArray<NSString*>* args = nil;
		NSDictionary<NSString*, NSString*>* env = nil;
		NSFileHandle* stdin = nil;
		NSFileHandle* stdout = nil;
		NSFileHandle* stderrHandle = nil;
		BOOL setProcessGroup = YES;

		const char** cArgs = NULL;
		const char** cEnv = NULL;
		// What is not set is inherited, as Apple documents.
		int cStdin = 0;
		int cStdout = 1;
		int cStderr = 2;
		int previousCWD = -1;

		posix_spawn_file_actions_t actions;
		posix_spawnattr_t attrs;
		sigset_t sigmask;

		BOOL spawned = NO;
		int savedErrno = 0;

		CFRunLoopSourceContext waiterContext = {0};

		if (_launched) {
			if (useErrors) {
				if (outError) {
					*outError = [NSError errorWithDomain: NSCocoaErrorDomain code: NSExecutableLoadError userInfo: nil];
				}
			} else {
				[NSException raise: NSInvalidArgumentException format: @"Task already launched"];
			}
			return NO;
		}

		// replace the stored launch info with the info that's actually going to be used
		oldInfo = _launchInfo;
		_launchInfo = [info mutableCopy];
		[oldInfo release];

		execPath = ((NSString*)[info objectForKey:kExec]).stringByStandardizingPath;
		cwd = ((NSString*)[info objectForKey:kCWD]).stringByStandardizingPath;
		args = [info objectForKey:kArgs];
		env = [info objectForKey:kEnv];
		stdin = [info objectForKey:kStdin];
		stdout = [info objectForKey:kStdout];
		stderrHandle = [info objectForKey:kStderr];
		setProcessGroup = !((NSNumber*)[info objectForKey:kNoProcGroup]).boolValue;

		if ([stdin isKindOfClass: [NSPipe class]]) {
			stdin = [(NSPipe*)stdin fileHandleForReading];
		}

		if ([stdout isKindOfClass: [NSPipe class]]) {
			stdout = [(NSPipe*)stdout fileHandleForWriting];
		}

		if ([stderrHandle isKindOfClass: [NSPipe class]]) {
			stderrHandle = [(NSPipe*)stderrHandle fileHandleForWriting];
		}

		// make sure the executable can actually be executed
		if (![[NSFileManager defaultManager] isExecutableFileAtPath: execPath]) {
			if (useErrors) {
				if (outError) {
					NSDictionary* info = nil;
					if (execPath) {
						info = [NSDictionary dictionaryWithObjects:(id[]){ execPath } forKeys:(id[]){ NSFilePathErrorKey } count:1];
					}
					*outError = [NSError errorWithDomain: NSCocoaErrorDomain code: NSFileNoSuchFileError userInfo: info];
				}
			} else {
				[NSException raise: NSInvalidArgumentException format: @"Executable path cannot be executed (permissions/existence error)"];
			}
			return NO;
		}

		// also make sure the working directory exists (if given)
		if (cwd && ![[NSFileManager defaultManager] fileExistsAtPath: cwd]) {
			if (useErrors) {
				if (outError) {
					*outError = [NSError errorWithDomain: NSCocoaErrorDomain code: NSFileNoSuchFileError userInfo: [NSDictionary dictionaryWithObjects:(id[]){ cwd } forKeys:(id[]){ NSFilePathErrorKey } count:1]];
				}
			} else {
				[NSException raise: NSInvalidArgumentException format: @"Working directory cannot be accessed (permissions/existence error)"];
			}
			return NO;
		}

		// make sure these are file handles (or pipes, which we already converted before)
		if ((stdin && ![stdin isKindOfClass: [NSFileHandle class]]) || (stdout && ![stdout isKindOfClass: [NSFileHandle class]]) || (stderrHandle && ![stderrHandle isKindOfClass: [NSFileHandle class]])) {
			if (useErrors) {
				if (outError) {
					// this is probably the wrong error code
					*outError = [NSError errorWithDomain: NSCocoaErrorDomain code: NSFileNoSuchFileError userInfo: nil];
				}
			} else {
				[NSException raise: NSInvalidArgumentException format: @"One or more of stdin, stdout, or stderr was not a file handle or pipe"];
			}
			return NO;
		}

		// convert the arguments into something posix_spawn likes
		if (args) {
			cArgs = malloc(sizeof(const char*) * (args.count + 2));
			size_t index = 1;
			for (NSString* arg in args) {
				// NOTE: this assumes that the string will live long enough for posix_spawn to see it.
				// QUIRK: an empty string reaches the program as an empty argument, although the documented conversion,
				// fileSystemRepresentation, raises for a string with no characters.
				// Evidence: black-box observation through NSTask on macOS 10.14.4 (tier 2).
				// Test: tests/nstask-empty-argument.m
				cArgs[index++] = arg.length == 0 ? "" : arg.fileSystemRepresentation;
			}
			cArgs[index] = NULL;
		} else {
			cArgs = malloc(sizeof(const char*) * 2);
			cArgs[1] = NULL;
		}
		cArgs[0] = execPath.fileSystemRepresentation;

		// FOR DEBUGGING ONLY
#if 0
		{
			NSMutableDictionary* tmp = [NSProcessInfo processInfo].environment.mutableCopy;
			tmp[@"DYLD_INSERT_LIBRARIES"] = @"/usr/lib/darling/libxtrace.dylib";
			tmp[@"XTRACE_KPRINTF"] = @"1";
			env = tmp;
		}
#endif

		if (env) {
			cEnv = malloc(sizeof(const char*) * (env.count + 1));
			size_t index = 0;
			for (NSString* key in env) {
				// ditto
				cEnv[index++] = [[NSString stringWithFormat: @"%@=%@", key, [env objectForKey:key]] fileSystemRepresentation];
			}
			cEnv[index] = NULL;
		} else {
			cEnv = dupStringArray(*_NSGetEnviron(), SIZE_MAX);
		}

		if (stdin) {
			cStdin = stdin.fileDescriptor;
			os_log_debug(nstask_get_log(), "using %d for stdin", cStdin);
		}

		if (stdout) {
			cStdout = stdout.fileDescriptor;
			os_log_debug(nstask_get_log(), "using %d for stdout", cStdout);
		}

		if (stderrHandle) {
			cStderr = stderrHandle.fileDescriptor;
			os_log_debug(nstask_get_log(), "using %d for stderr", cStderr);
		}

		// set everything up to spawn the process

		// FIXME: this part needs more error handling

		posix_spawn_file_actions_init(&actions);

		setUpDescriptor(&actions, 0, cStdin);
		setUpDescriptor(&actions, 1, cStdout);
		setUpDescriptor(&actions, 2, cStderr);

		if (cwd) {
			posix_spawn_file_actions_addchdir_np(&actions, cwd.fileSystemRepresentation);
		}

		posix_spawnattr_init(&attrs);

		sigemptyset(&sigmask);
		posix_spawnattr_setsigmask(&attrs, &sigmask);

		sigfillset(&sigmask);
		posix_spawnattr_setsigdefault(&attrs, &sigmask);

		posix_spawnattr_setpgroup(&attrs, 0);

		posix_spawnattr_setflags(&attrs, POSIX_SPAWN_CLOEXEC_DEFAULT | POSIX_SPAWN_SETSIGMASK | POSIX_SPAWN_SETSIGDEF | (setProcessGroup ? POSIX_SPAWN_SETPGROUP : 0));

		os_log_debug(nstask_get_log(), "going to spawn process %s", cArgs[0]);

		// alright, it's finally time to start the process
		NSObject* requirement = objc_getAssociatedObject(self, sel_getName(sel_registerName("_darlingNSTaskLaunchRequirement")));
		NSData* policy = requirement.darlingLaunchRequirementData;
		int spawn_rc = policy ? posix_spawnattr_setmacpolicyinfo_np(&attrs, DSERVER_LAUNCH_REQUIREMENT_POLICY,
			(void*)policy.bytes, policy.length) : 0;
		if (spawn_rc == 0 && [[info objectForKey: kDisclaimed] boolValue]) {
#ifdef __ppc__
			spawn_rc = ENOTSUP; // there is no ppc libquarantine
#else
			spawn_rc = responsibility_spawnattrs_setdisclaim(&attrs, 1);
#endif
		}
		if (spawn_rc == 0) {
			spawn_rc = posix_spawn(&_pid, cArgs[0], &actions, &attrs, cArgs, cEnv);
		}
		spawned = (spawn_rc == 0);
		savedErrno = spawned ? 0 : spawn_rc;

		// do some cleanup regardless of whether we failed or not
		// If the caller supplied an NSPipe, close the child-side handle in the parent process
		// so that readDataToEndOfFile gets EOF when the child terminates.
		// If the caller supplied an NSFileHandle (including standard I/O singletons),
		// do not close it — caller retains ownership.
		if ([[info objectForKey:kStdin] isKindOfClass: [NSPipe class]]) {
			[stdin closeFile];
		}
		if ([[info objectForKey:kStdout] isKindOfClass: [NSPipe class]]) {
			[stdout closeFile];
		}
		if ([[info objectForKey:kStderr] isKindOfClass: [NSPipe class]]) {
			[stderrHandle closeFile];
		}

		posix_spawn_file_actions_destroy(&actions);
		posix_spawnattr_destroy(&attrs);

		free(cArgs);
		free(cEnv);

		// report failure
		if (!spawned) {
			if (useErrors) {
				if (outError) {
					*outError = [NSError errorWithDomain: NSPOSIXErrorDomain code: savedErrno userInfo: nil];
				}
			} else {
				[NSException raise: NSInternalInconsistencyException format: @"Failed to spawn process"];
			}
			return NO;
		}

		// only now: a task whose launch failed can be changed and launched again
		_launched = YES;

		// otherwise, everything's good and we need to setup a monitor and a waiter for the process

		os_log_debug(nstask_get_log(), "process successfully spawned with PID %d", _pid);

		// the waiter is used to allow users to wait for the process to exit.
		// it's just a dummy source to force the run loop to go to sleep if it has nothing else to do
		waiterContext.info = nil;
		waiterContext.perform = waiterCallback;
		_waiter = CFRunLoopSourceCreate(kCFAllocatorDefault, 0, &waiterContext);

		// the monitor is used to actually monitor the state of the process and get notified by the system when it exits
#if __BLOCKS__
		_monitor = dispatch_source_create(DISPATCH_SOURCE_TYPE_PROC, _pid, DISPATCH_PROC_EXIT, nstask_monitor_queue());

		dispatch_source_set_event_handler(_monitor, ^{
			int status = 0;

			os_log_debug(nstask_get_log(), "libdispatch reported that process with PID %d died", _pid);

			waitpid(_pid, &status, 0);

			@synchronized(self) {
				_code = NSTaskStatusFromWaitStatus(status);
				_reason = WIFSIGNALED(status) ? NSTaskTerminationReasonUncaughtSignal : NSTaskTerminationReasonExit;

				// if we have a termination handler, call it
				if (_terminationHandler) {
					dispatch_async(dispatch_get_global_queue(QOS_CLASS_DEFAULT, 0), ^{
						os_log_debug(nstask_get_log(), "calling out to termination handler");
						_terminationHandler(self);
					});
				} else {
					// otherwise, post a notification
					os_log_debug(nstask_get_log(), "posting notification to default notification center");
					[[NSNotificationCenter defaultCenter] postNotificationName: NSTaskDidTerminateNotification object: self];
				}

				// stop everyone that was waiting
				for (id runloop in _waitingLoops) {
					os_log_debug(nstask_get_log(), "waking up/stopping runloop %@", runloop);
					CFRunLoopRemoveSource((CFRunLoopRef)runloop, _waiter, kCFRunLoopDefaultMode);
					CFRunLoopWakeUp((CFRunLoopRef)runloop);
					CFRunLoopStop((CFRunLoopRef)runloop);
				}
				[_waitingLoops removeAllObjects];

				CFRunLoopSourceInvalidate(_waiter);
				dispatch_source_cancel(_monitor);
			}
		});

		dispatch_resume(_monitor);
#else
		// without libdispatch the exit of the process is waited for by a thread of its own
		[self retain];
		[NSThread detachNewThreadSelector: @selector(_waitForProcessExit) toTarget: self withObject: nil];
#endif /* __BLOCKS__ */

		return YES;
	}
}

- (BOOL)launchAndReturnError:(out NSError**)error
{
	@synchronized(self) {
		NSMutableDictionary* dict = [_launchInfo mutableCopy];
		[dict setObject:[NSNumber numberWithBool: YES] forKey:kErrs];
		return [self launchWithDictionary: dict error: error];
	}
}

- (void)launch
{
	@synchronized(self) {
		[self launchWithDictionary: [_launchInfo copy] error: nil];
	}
}

@end

@implementation NSTask

@dynamic launchRequirementData;

+ (id)allocWithZone:(NSZone *)zone
{
	Class class = [self class];
	if (class == [NSTask class]) {
		class = [NSConcreteTask class];
	}
	return NSAllocateObject(class, 0, zone);
}

#if __BLOCKS__
+ (NSTask*)launchedTaskWithExecutableURL: (NSURL*)executableURL arguments: (NSArray<NSString*>*)arguments error: (out NSError**)error terminationHandler: (void (^)(NSTask*))terminationHandler
{
	NSTask* task = [[[NSTask alloc] init] autorelease];

	task.executableURL = executableURL;
	task.arguments = arguments;
	task.terminationHandler = terminationHandler;

	if (![task launchAndReturnError: error]) {
		task = nil;
	}

	return task;
}
#endif /* __BLOCKS__ */

+ (NSTask*)launchedTaskWithLaunchPath: (NSString*)launchPath arguments: (NSArray<NSString*>*)arguments
{
	NSTask* task = [[[NSTask alloc] init] autorelease];

	task.launchPath = launchPath;
	task.arguments = arguments;

	[task launch];

	return task;
}

- (instancetype)init
{
	return [super init];
}

- (BOOL)launchAndReturnError: (out NSError**)error
{
	NSRequestConcreteImplementation();
	return NO;
}

- (void)interrupt
{
	NSRequestConcreteImplementation();
}

- (void)terminate
{
	NSRequestConcreteImplementation();
}

- (BOOL)suspend
{
	NSRequestConcreteImplementation();
	return NO;
}

- (BOOL)resume
{
	NSRequestConcreteImplementation();
	return NO;
}

- (void)waitUntilExit
{
	NSRequestConcreteImplementation();
}

- (void)launch
{
	NSRequestConcreteImplementation();
}

- (NSURL*)executableURL
{
	return [NSURL fileURLWithPath: self.launchPath isDirectory: NO];
}

- (void)setExecutableURL: (NSURL*)executableURL
{
	if (!executableURL.isFileURL) {
		[NSException raise: NSInvalidArgumentException format: @"URL (%@) was not a file URL", executableURL];
	}
	self.launchPath = executableURL.standardizedURL.path;
}

- (NSArray<NSString*>*)arguments
{
	NSRequestConcreteImplementation();
	return nil;
}

- (void)setArguments: (NSArray<NSString*>*)arguments
{
	NSRequestConcreteImplementation();
}

- (NSDictionary<NSString*, NSString*>*)environment
{
	NSRequestConcreteImplementation();
	return nil;
}

- (void)setEnvironment: (NSDictionary<NSString*, NSString*>*)environment
{
	NSRequestConcreteImplementation();
}

- (NSString*)currentDirectoryPath
{
	NSRequestConcreteImplementation();
	return nil;
}

- (void)setCurrentDirectoryPath: (NSString*)currentDirectoryPath
{
	NSRequestConcreteImplementation();
}

- (NSURL*)currentDirectoryURL
{
	return [NSURL fileURLWithPath: self.currentDirectoryPath isDirectory: YES];
}

- (void)setCurrentDirectoryURL: (NSURL*)currentDirectoryURL
{
	if (!currentDirectoryURL.isFileURL) {
		[NSException raise: NSInvalidArgumentException format: @"URL (%@) was not a file URL", currentDirectoryURL];
	}
	self.currentDirectoryPath = currentDirectoryURL.standardizedURL.path;
}

- (id)standardInput
{
	NSRequestConcreteImplementation();
	return nil;
}

- (void)setStandardInput: (id)standardInput
{
	NSRequestConcreteImplementation();
}

- (id)standardOutput
{
	NSRequestConcreteImplementation();
	return nil;
}

- (void)setStandardOutput: (id)standardOutput
{
	NSRequestConcreteImplementation();
}

- (id)standardError
{
	NSRequestConcreteImplementation();
	return nil;
}

- (void)setStandardError: (id)standardError
{
	NSRequestConcreteImplementation();
}

- (pid_t)processIdentifier
{
	NSRequestConcreteImplementation();
	return -1;
}

- (BOOL)isRunning
{
	NSRequestConcreteImplementation();
	return NO;
}

- (int)terminationStatus
{
	NSRequestConcreteImplementation();
	return -1;
}

- (NSTaskTerminationReason)terminationReason
{
	NSRequestConcreteImplementation();
	return 0;
}

#if __BLOCKS__
#if __BLOCKS__
- (void(^)(NSTask*))terminationHandler
{
	NSRequestConcreteImplementation();
	return nil;
}
#endif /* __BLOCKS__ */
#endif /* __BLOCKS__ */

#if __BLOCKS__
#if __BLOCKS__
- (void)setTerminationHandler: (void(^)(NSTask*))terminationHandler
{
	NSRequestConcreteImplementation();
}
#endif /* __BLOCKS__ */
#endif /* __BLOCKS__ */

- (NSQualityOfService)qualityOfService
{
	NSRequestConcreteImplementation();
	return NSQualityOfServiceDefault;
}

- (void)setQualityOfService: (NSQualityOfService)qualityOfService
{
	NSRequestConcreteImplementation();
}

- (NSString*)launchPath
{
	NSRequestConcreteImplementation();
	return nil;
}

- (void)setLaunchPath: (NSString*)launchPath
{
	NSRequestConcreteImplementation();
}

@end
