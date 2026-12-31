//
//  NSProcessInfo.m
//  Foundation
//
//  Copyright (c) 2014 Apportable. All rights reserved.
//  Copyright (c) 2018 Lubos Dolezel
//

#include <mach-o/loader.h>
#import <Foundation/NSProcessInfo.h>
#include "CFOnce.h"
#import <Foundation/NSString.h>
#import <Foundation/NSArray.h>
#import <Foundation/NSDictionary.h>
#import <Foundation/NSPathUtilities.h>
#import <Foundation/NSUUID.h>
#import <CoreFoundation/CFPriv.h>
#import "NSConnectionInternal.h"
#import "NSObjectInternal.h"
#if !DARLING_NO_LIBDISPATCH
#import <dispatch/dispatch.h>
#endif
#import <crt_externs.h>
#import <sys/param.h>
#import <unistd.h>
#import <sys/utsname.h>
#import <sys/types.h>
#import <sys/sysctl.h>
#import <mach/mach_time.h>
#import <stdio.h>
#import <stdlib.h>
#include <pthread.h>
#import <objc/objc-internal.h>

extern char ***_NSGetEnviron();

static int hasPrefixCaseInsensitive(const char *s, const char *p)
{
    while (*p != '\0')
    {
        unsigned char a = (unsigned char)*s++;
        unsigned char b = (unsigned char)*p++;
        if (a >= 'A' && a <= 'Z') a = (unsigned char)(a + ('a' - 'A'));
        if (b >= 'A' && b <= 'Z') b = (unsigned char)(b + ('a' - 'A'));
        if (a != b) return 0;
    }
    return 1;
}

static pthread_mutex_t _processNameLock = PTHREAD_MUTEX_INITIALIZER;

/*
 TODO: this probably should be more thread safe since some of the underpinnings may not necessarily be
 guaranteed to be stable across all threads; ala setenv etc.
 */

extern uint32_t dyld_get_active_platform(void);

@implementation NSProcessInfo
// Declared in the header; the accessors are the methods of this class.
@dynamic arguments, hostName, processIdentifier, globallyUniqueString, operatingSystemVersionString, processorCount, activeProcessorCount, physicalMemory, systemUptime, operatingSystemVersion;

+ (NSProcessInfo *)processInfo
{
    static NSProcessInfo *processInfo = nil;
    static __CFOnceToken once = 0L;
    CF_ONCE_BEGIN(once)
        processInfo = [[NSProcessInfo alloc] init];
    CF_ONCE_END(once);
    return processInfo;
}

SINGLETON_RR()

- (NSDictionary *)environment
{
    char ***envp = _NSGetEnviron();
    char **env = envp != NULL ? *envp : NULL;
    if (env == NULL)
    {
        return [NSDictionary dictionary];
    }
    NSMutableDictionary *dict = [[NSMutableDictionary alloc] init];
    while (*env != NULL)
    {
        char *eq = strchr(*env, '=');
        if (eq == NULL)
        {
            env++;
            continue;
        }
        size_t len = (size_t)(eq - *env);
        NSString *key = [[NSString alloc] initWithBytes:*env length:len encoding:NSUTF8StringEncoding];
        NSString *value = [[NSString alloc] initWithUTF8String:eq + 1];
        if (key != nil && value != nil)
        {
            [dict setObject:value forKey:key];
        }
        [key release];
        [value release];
        env++;
    }
    NSDictionary *result = [dict copy];
    [dict release];
    return [result autorelease];
}

- (NSArray *)arguments
{
    static NSArray *cachedArgs = nil;
    static __CFOnceToken once = 0L;
    CF_ONCE_BEGIN(once)
        NSMutableArray *list = [[NSMutableArray alloc] init];
        char ***argvp = _NSGetArgv();
        char **argv = argvp != NULL ? *argvp : NULL;
        while (argv != NULL && *argv != NULL)
        {
            NSString *argument = [[NSString alloc] initWithUTF8String:*argv];
            if (argument == nil)
            {
                argument = [[NSString alloc] initWithCString:*argv encoding:NSISOLatin1StringEncoding];
            }
            if (argument != nil)
            {
                [list addObject:argument];
                [argument release];
            }
            argv++;
        }
        cachedArgs = [list copy];
        [list release];
    CF_ONCE_END(once);
    if (__atomic_load_n((void **)&arguments, __ATOMIC_ACQUIRE) == NULL)
    {
        __atomic_store_n((void **)&arguments, (void *)cachedArgs, __ATOMIC_RELEASE);
    }
    return cachedArgs;
}

- (NSString *)hostName
{
    static NSString *cachedHostName = nil;
    static __CFOnceToken once = 0L;
    CF_ONCE_BEGIN(once)
        char hname[MAXHOSTNAMELEN];
        if (gethostname(hname, MAXHOSTNAMELEN) == 0)
        {
            hname[MAXHOSTNAMELEN - 1] = '\0';
            NSString *created = [[NSString alloc] initWithUTF8String:hname];
            cachedHostName = created != nil ? created : @"localhost";
        }
        else
        {
            cachedHostName = @"localhost";
        }
    CF_ONCE_END(once);
    if (__atomic_load_n((void **)&hostName, __ATOMIC_ACQUIRE) == NULL)
    {
        __atomic_store_n((void **)&hostName, (void *)cachedHostName, __ATOMIC_RELEASE);
    }
    return cachedHostName;
}

- (NSString *)processName
{
    pthread_mutex_lock(&_processNameLock);
    NSString *snap = [name retain];
    pthread_mutex_unlock(&_processNameLock);
    if (snap != nil)
    {
        return [snap autorelease];
    }
    NSArray *args = [self arguments];
    NSString *defaultName = ([args count] > 0) ? ([[[args objectAtIndex:0] lastPathComponent] copy] ?: @"") : @"";
    pthread_mutex_lock(&_processNameLock);
    if (name == nil)
    {
        name = defaultName;
        defaultName = nil;
    }
    snap = [name retain];
    pthread_mutex_unlock(&_processNameLock);
    [defaultName release];
    return [snap autorelease];
}

- (int)processIdentifier
{
    return getpid();
}

- (void)setProcessName:(NSString *)newName
{
    NSString *copied = [newName copy];
    if (newName != nil && copied == nil)
    {
        return;
    }
    pthread_mutex_lock(&_processNameLock);
    if (name == copied || (name != nil && copied != nil && [name isEqualToString:copied]))
    {
        pthread_mutex_unlock(&_processNameLock);
        [copied release];
        return;
    }
    NSString *old = name;
    name = copied;
    pthread_mutex_unlock(&_processNameLock);
    [old release];
}

- (NSString *)globallyUniqueString
{
    NSString *unique = nil;
    char buffer[128];
    CFUUIDRef uuid = CFUUIDCreate(kCFAllocatorDefault);
    if (uuid == NULL)
    {
        return nil;
    }
    CFStringRef str = CFUUIDCreateString(kCFAllocatorDefault, uuid);
    if (str == NULL)
    {
        CFRelease(uuid);
        return nil;
    }
    if (CFStringGetCString(str, buffer, sizeof(buffer), kCFStringEncodingASCII))
    {
        size_t buffer_len = strlen(buffer);
        if (buffer_len < sizeof(buffer))
        {
            snprintf(buffer + buffer_len, sizeof(buffer) - buffer_len, "-%ld-%016llX", (long)getpid(), (unsigned long long)mach_absolute_time());
            unique = [NSString stringWithUTF8String:buffer];
        }
    }
    CFRelease(str);
    CFRelease(uuid);
    return unique;
}

- (NSUInteger)operatingSystem
{
    static NSUInteger cachedOS = 0;
    static __CFOnceToken once = 0L;
    CF_ONCE_BEGIN(once)
        struct utsname n;
        NSUInteger os = 0;
        if (uname(&n) == 0)
        {
            if (hasPrefixCaseInsensitive(n.sysname, "darwin"))
            {
                os = NSMACHOperatingSystem;
            }
            else if (hasPrefixCaseInsensitive(n.sysname, "android"))
            {
                os = NSAndroidOperatingSystem;
            }
            else if (hasPrefixCaseInsensitive(n.sysname, "mingw"))
            {
                os = NSWindowsNTOperatingSystem;
            }
            else if (hasPrefixCaseInsensitive(n.sysname, "solaris"))
            {
                os = NSSolarisOperatingSystem;
            }
            else if (hasPrefixCaseInsensitive(n.sysname, "hpux"))
            {
                os = NSHPUXOperatingSystem;
            }
            else if (hasPrefixCaseInsensitive(n.sysname, "osf"))
            {
                os = NSOSF1OperatingSystem;
            }
            else if (hasPrefixCaseInsensitive(n.sysname, "sunos"))
            {
                os = NSSunOSOperatingSystem;
            }
        }
        cachedOS = os;
    CF_ONCE_END(once);
    return cachedOS;
}

- (NSString *)operatingSystemName
{
    switch ([self operatingSystem])
    {
        case NSWindowsNTOperatingSystem:
            return @"NSWindowsNTOperatingSystem";
        case NSWindows95OperatingSystem:
            return @"NSWindows95OperatingSystem";
        case NSSolarisOperatingSystem:
            return @"NSSolarisOperatingSystem";
        case NSHPUXOperatingSystem:
            return @"NSHPUXOperatingSystem";
        case NSMACHOperatingSystem:
            return @"NSMACHOperatingSystem";
        case NSSunOSOperatingSystem:
            return @"NSSunOSOperatingSystem";
        case NSOSF1OperatingSystem:
            return @"NSOSF1OperatingSystem";
        case NSAndroidOperatingSystem:
            return @"NSAndroidOperatingSystem";
        default:
            return @"Unknown";
    }
}

- (NSString *)operatingSystemVersionString
{
#ifndef __APPLE__
    struct utsname n;
    if (uname(&n) == 0)
    {
        return [NSString stringWithUTF8String:n.version];
    }
    else
    {
        return @"Unknown";
    }
#else
	NSDictionary* dict = (NSDictionary*) _CFCopySystemVersionDictionary();
	NSString* string = [dict objectForKey: @"FullVersionString"];

	[string retain];
	[dict release];

	return [string autorelease];
#endif
}

- (NSUInteger)processorCount
{
    static NSUInteger cachedCount = 1;
    static __CFOnceToken once = 0L;
    CF_ONCE_BEGIN(once)
        int count = 1;
        size_t len = sizeof(int);
        if (sysctlbyname("hw.ncpu", &count, &len, 0, 0) != 0 || count <= 0)
        {
            count = 1; // reset it to a reasonable value if it fails...
        }
        cachedCount = (NSUInteger)count;
    CF_ONCE_END(once);
    return cachedCount;
}

- (NSUInteger)activeProcessorCount
{
    int count = 1;
    size_t len = sizeof(int);
    if (sysctlbyname("hw.availcpu", &count, &len, 0, 0) != 0 || count <= 0)
    {
        count = 1;
    }
    return (NSUInteger)count;
}

- (unsigned long long)physicalMemory
{
    unsigned long long amt = 1;
    size_t len = sizeof(unsigned long long);
    if (sysctlbyname("hw.memsize", &amt, &len, 0, 0) != 0)
    {
        amt = 1;
    }
    return amt;
}

- (NSTimeInterval)systemUptime
{
    // Time since the system started, on the same clock as mach_absolute_time().
    static mach_timebase_info_data_t timebase = { 0, 0 };
    static BOOL timebaseValid = NO;
    static __CFOnceToken once = 0L;
    CF_ONCE_BEGIN(once)
        timebaseValid = (mach_timebase_info(&timebase) == KERN_SUCCESS && timebase.denom != 0);
    CF_ONCE_END(once);
    if (!timebaseValid)
    {
        return 0.0;
    }
    return (NSTimeInterval) mach_absolute_time() * timebase.numer / timebase.denom / (NSTimeInterval) NSEC_PER_SEC;
}

- (NSOperatingSystemVersion)operatingSystemVersion
{
	// Like sysctl kern.osproductversion, the first version found stays for the life of the process.
	// _CFCopySystemVersionDictionary() reads SystemVersion.plist again for each call.
	static pthread_mutex_t lock = PTHREAD_MUTEX_INITIALIZER;
	static NSOperatingSystemVersion known = { 0, 0, 0 };

	pthread_mutex_lock(&lock);
	if (known.majorVersion == 0)
	{
		NSDictionary* dict = (NSDictionary*) _CFCopySystemVersionDictionary();
		NSArray* arr = [[dict objectForKey: @"ProductVersion"] componentsSeparatedByString:@"."];
		[dict release];

		if ([arr count] >= 1)
		{
			known.majorVersion = [[arr objectAtIndex: 0] integerValue];
			if ([arr count] >= 2)
			{
				known.minorVersion = [[arr objectAtIndex: 1] integerValue];

				if ([arr count] >= 3)
				{
					known.patchVersion = [[arr objectAtIndex: 2] integerValue];
				}
			}
		}
	}
	NSOperatingSystemVersion version = known;
	pthread_mutex_unlock(&lock);

	return version;
}

- (BOOL)isOperatingSystemAtLeastVersion:(NSOperatingSystemVersion)version
{
	NSOperatingSystemVersion curver = [self operatingSystemVersion];
	if (curver.majorVersion < version.majorVersion)
		return FALSE;
	else if (curver.majorVersion > version.majorVersion)
		return TRUE;
	else
	{
		if (curver.minorVersion < version.minorVersion)
			return FALSE;
		else if (curver.minorVersion > version.minorVersion)
			return TRUE;
		else
		{
			if (curver.patchVersion < version.patchVersion)
				return FALSE;
			else
				return TRUE;
		}
	}
}

- (BOOL)isLowPowerModeEnabled
{
	/* Linux has no low power mode for Darling to follow, so it is never on and
	 * NSProcessInfoPowerStateDidChangeNotification is never posted. */
	return NO;
}

- (NSProcessInfoThermalState)thermalState
{
	/* There is no thermal-pressure source on Linux; report Nominal, so
	 * NSProcessInfoThermalStateDidChangeNotification is never posted. */
	return NSProcessInfoThermalStateNominal;
}

@end

// Darling has no sudden-termination mechanism, so track the balance in a process-wide atomic counter. A process
// starts with one disable outstanding: it is not suddenly terminable until it says so (AppKit enables it at launch
// for an application whose Info.plist sets NSSupportsSuddenTermination to YES).
static volatile NSInteger _suddenTerminationDisablingCount = 1;
// Set once the count has been 0, for -_suddenTerminationDisablingCount.
static volatile int _suddenTerminationWasEnabled;

@implementation NSProcessInfo (NSSuddenTermination)

- (void)enableSuddenTermination
{
    NSInteger cur = __atomic_load_n(&_suddenTerminationDisablingCount, __ATOMIC_RELAXED);
    while (cur > 0 && !__atomic_compare_exchange_n(
            &_suddenTerminationDisablingCount, &cur, cur - 1,
            1, __ATOMIC_ACQ_REL, __ATOMIC_RELAXED)) {
    }
    if (cur <= 0) {
        NSLog(@"-[NSProcessInfo enableSuddenTermination] has been invoked more times than necessary to balance "
              @"invocations of -[NSProcessInfo disableSuddenTermination]. Ignoring.");
    } else if (cur == 1) {
        __atomic_store_n(&_suddenTerminationWasEnabled, 1, __ATOMIC_RELEASE);
    }
}

- (void)disableSuddenTermination
{
    __atomic_fetch_add(&_suddenTerminationDisablingCount, 1, __ATOMIC_ACQ_REL);
}

// QUIRK: the private -[NSProcessInfo _suddenTerminationDisablingCount] reads 1 from the start of the
// process until the disabling count first reaches 0, and 0 from then on, whatever later
// -disableSuddenTermination calls do. It does not follow the count. Not documented.
// Evidence: black-box observation (tier 2) on macOS 10.14.4 (x86_64) with a tool (also with an
// embedded Info.plist that sets NSSupportsSuddenTermination: that key is AppKit's): it reads 1; after five -disableSuddenTermination calls it still reads 1;
// the first five balancing -enableSuddenTermination calls leave it at 1 and the sixth makes it 0; in another
// run the first -enableSuddenTermination makes it 0, and later disable and enable calls keep it 0. An enable
// without a disable to balance is logged and ignored. macOS 26.7.3 reads 1 through every such sequence
// (an unbounded run of enables never changes it), so this follows the older system.
// Test: tests/process-info-activities.m
- (NSInteger)_suddenTerminationDisablingCount
{
    if (__atomic_load_n(&_suddenTerminationWasEnabled, __ATOMIC_ACQUIRE))
        return 0;
    return __atomic_load_n(&_suddenTerminationDisablingCount, __ATOMIC_ACQUIRE) > 0 ? 1 : 0;
}

@end

// Nothing in Darling terminates an idle app, so the calls only have to exist and the flag round-trips.
// NSProcessInfo is a process-wide singleton, so the flag lives in a static instead of a new ivar.
static BOOL _automaticTerminationSupportEnabled;

@implementation NSProcessInfo (NSProcessInfoAutomaticTermination)

- (BOOL)automaticTerminationSupportEnabled
{
    return _automaticTerminationSupportEnabled;
}

- (void)setAutomaticTerminationSupportEnabled: (BOOL) enabled
{
    _automaticTerminationSupportEnabled = enabled;
}

- (void)disableAutomaticTermination: (NSString *) reason
{
}

- (void)enableAutomaticTermination: (NSString *) reason
{
}

@end

@implementation NSProcessInfo (NSProcessInfoPlatform)
// YES for a program built for Mac Catalyst. Its other half, an iOS program that a Mac runs as it is, doesn't exist here.
-(BOOL)isMacCatalystApp {
    return dyld_get_active_platform() == PLATFORM_MACCATALYST;
}

-(BOOL)isiOSAppOnMac {
    return NO;
}

@end

#ifdef DARLING

FOUNDATION_EXPORT
__attribute__((constructor))
void __NSInitializeProcess(int argc,const char *argv[]) {
    // This is a Cocotron addition that they use to save the argc/argv of the
    // current process to be later retrieved using NSProcessInfo. Our
    // Foundation instead uses _NSGetArgc/_NSGetArgv directly, so we don't
    // need to do anything here.

    // Instead, we use this function to otherwise initialize Foundation. In
    // particular, we process the NSObjCMessageLoggingEnabled env variable. See
    // http://www.dribin.org/dave/blog/archives/2006/04/22/tracing_objc/
    // for some more details.

    // Note that the upstream Cocotron calls this function from NSApplicationMain();
    // we patch that out and make this function a constructor instead, because
    // there are apps and programs that don't call NSApplicationMain(), but we
    // still want to initialize Foundation properly for them.

    char *messageLoggingEnabled = getenv("NSObjCMessageLoggingEnabled");
    if (messageLoggingEnabled != NULL && strcmp(messageLoggingEnabled, "YES") == 0) {
        instrumentObjcMessageSends(YES);
    }

    char *doLoggingEnabled = getenv("NSDOLoggingEnabled");
    if (doLoggingEnabled != NULL && strcmp(doLoggingEnabled, "YES") == 0) {
        NSDOLoggingEnabled = YES;
    }
}
#endif

NSString *const NSProcessInfoThermalStateDidChangeNotification = @"NSProcessInfoThermalStateDidChangeNotification";
NSString *const NSProcessInfoPowerStateDidChangeNotification = @"NSProcessInfoPowerStateDidChangeNotification";

@interface _NSProcessActivityToken : NSObject {
    NSActivityOptions _options;
    NSString *_reason;
}
- (instancetype)initWithOptions:(NSActivityOptions)options reason:(NSString *)reason;
@end

@implementation _NSProcessActivityToken
- (instancetype)initWithOptions:(NSActivityOptions)options reason:(NSString *)reason {
    if ((self = [super init])) {
        _options = options;
        _reason = [reason copy];
    }
    return self;
}
- (void)dealloc {
    [_reason release];
    [super dealloc];
}
@end

@implementation NSProcessInfo (NSProcessInfoActivityGeneration)

- (id<NSObject>)beginActivityWithOptions:(NSActivityOptions)options reason:(NSString *)reason {
    return [[[_NSProcessActivityToken alloc] initWithOptions:options reason:reason] autorelease];
}

- (void)endActivity:(id<NSObject>)activity {
}

#if __BLOCKS__
- (void)performActivityWithOptions:(NSActivityOptions)options reason:(NSString *)reason usingBlock:(void (^)(void))block {
    id<NSObject> activity = [self beginActivityWithOptions:options reason:reason];
    if (block) {
        block();
    }
    [self endActivity:activity];
}
#endif /* __BLOCKS__ */

#if __BLOCKS__
- (void)performExpiringActivityWithReason:(NSString *)reason usingBlock:(void (^)(BOOL expired))block {
    if (block) {
        block(NO);
    }
}
#endif /* __BLOCKS__ */

@end
