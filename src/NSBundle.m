//
//  NSBundle.m
//  Foundation
//
//  Copyright (c) 2014 Apportable. All rights reserved.
//

#if !DARLING_NO_LIBDISPATCH
#import <dispatch/dispatch.h>
#include "CFOnce.h"
#endif
#import <CoreFoundation/CFBundle.h>
#import <CoreFoundation/CFBundlePriv.h>
#import <CoreFoundation/CFPropertyList.h>
#import <objc/runtime.h>
#import <Foundation/NSArray.h>
#import <Foundation/NSException.h>
#import <Foundation/NSString.h>
#import <Foundation/NSBundle.h>
#import <Foundation/NSProcessInfo.h>
#import <Foundation/NSURL.h>
#import <Foundation/NSDictionary.h>
#import <Foundation/NSFileManager.h>
#import <Foundation/NSNotification.h>
#include <dlfcn.h>

NSString *const NSBundleDidLoadNotification = @"NSBundleDidLoadNotification";
NSString *const NSLoadedClasses = @"NSLoadedClasses";

static NSMutableDictionary *bundlesByIdentifier = nil;
static NSBundle *mainBundle = nil;
// Keyed by the Class pointer itself: an NSDictionary would copy its keys, and a Swift class that
// does not inherit from NSObject (SwiftPM's resource BundleFinder, for one) cannot be copied.
static NSMutableDictionary *classToBundle = nil;
static NSMutableDictionary<NSString *, NSBundle *> *imagePathToBundle = nil;
static NSMutableDictionary<NSString *, NSBundle *> *bundlesByPath = nil;
static NSMutableDictionary<NSString *, NSBundle *> *frameworkBundlesByPath = nil;
static NSMutableDictionary<NSString *, NSBundle *> *otherBundlesByPath = nil;

static NSString *_nsBundlePathFromCopiedURL(CFURLRef url)
{
    if (url == NULL)
    {
        return nil;
    }
    NSString *path = [[(NSURL *)url path] retain];
    CFRelease(url);
    return [path autorelease];
}

__attribute__((visibility("hidden")))
NSString * _NSFrameworkPathFromLibraryPath(NSString *path)
{
	path = [path stringByResolvingSymlinksInPath];
	path = [path stringByDeletingLastPathComponent];
	NSString *extension = [path pathExtension];
	if ([extension compare:@"framework"] != NSOrderedSame)
	{
		path = [path stringByDeletingLastPathComponent];
		NSString *last = [path lastPathComponent];
		if ([last compare:@"Versions"] != NSOrderedSame)
		{
			return nil;
		}
		path = [path stringByDeletingLastPathComponent];
		NSString *extension = [path pathExtension];
		if ([extension compare:@"framework"] != NSOrderedSame)
		{
			return nil;
		}
		return path;
	}
	else
	{
		return path;
	}
}

__attribute__((visibility("hidden")))
NSString * _NSBundlePathFromExecutablePath(NSString *path)
{
	// Follow symlinks
	path = [path stringByResolvingSymlinksInPath];

	// Go up two levels
	NSString *oneGone = [path stringByDeletingLastPathComponent];
	path = [oneGone stringByDeletingLastPathComponent];

	NSString *last = [path lastPathComponent];

	while ([last compare:@"Contents"] != NSOrderedSame)
	{
		if ([last compare:@"Executables"] == NSOrderedSame)
		{
			return oneGone;
		}
		path = [path stringByDeletingLastPathComponent];
		last = [path lastPathComponent];
		if ([last compare:@"Support Files"] != NSOrderedSame)
		{
			return oneGone;
		}
	}
	return [path stringByDeletingLastPathComponent];
}

static NSString* frameworkPathForPath(NSString *filePath) {
    NSString *frameworkPath = _NSFrameworkPathFromLibraryPath(filePath);
    if (frameworkPath) {
        filePath = frameworkPath;
    } else {
        filePath = _NSBundlePathFromExecutablePath(filePath);
    }
    return filePath;
};

// Optional hook a class can implement to name its own bundle
@interface NSObject (NSBundleForClassHook)
+ (NSBundle *)bundleForClass;
@end

@implementation NSBundle
// Declared in the header; the accessors are the methods of this class.
@dynamic loaded, resourceURL, executableURL, privateFrameworksURL, sharedFrameworksURL, sharedSupportURL, builtInPlugInsURL, appStoreReceiptURL, resourcePath, executablePath, privateFrameworksPath, sharedFrameworksPath, sharedSupportPath, builtInPlugInsPath, principalClass, localizations, developmentLocalization, executableArchitectures;

+ (void)initialize
{
    static __CFOnceToken once = 0L;
    CF_ONCE_BEGIN(once)
        bundlesByIdentifier = [[NSMutableDictionary alloc] init];
        classToBundle = (NSMutableDictionary *) CFDictionaryCreateMutable(NULL, 0, NULL, &kCFTypeDictionaryValueCallBacks);
        imagePathToBundle = [[NSMutableDictionary alloc] init];
        bundlesByPath = [NSMutableDictionary new];
        frameworkBundlesByPath = [NSMutableDictionary new];
        otherBundlesByPath = [NSMutableDictionary new];
    CF_ONCE_END(once);
}

+ (NSBundle *)mainBundle
{
    static __CFOnceToken once = 0L;
    CF_ONCE_BEGIN(once)
        CFBundleRef cfBundle = CFBundleGetMainBundle();
        if (cfBundle != NULL) {
            mainBundle = [[NSBundle alloc] init];
            mainBundle->_cfBundle = (CFBundleRef) CFRetain(cfBundle);
            [mainBundle load];
        }
    CF_ONCE_END(once);

    return mainBundle;
}

- (BOOL)_isRegistered
{
    @synchronized(self) {
        return (_flags & NSBundleIsRegisteredFlag) != 0;
    }
}

- (void)_setIsRegistered: (BOOL)isRegistered
{
    @synchronized(self) {
        if (isRegistered) {
            _flags |= NSBundleIsRegisteredFlag;
        } else {
            _flags &= ~NSBundleIsRegisteredFlag;
        }
    }
}

- (void)_registerWithPath:(NSString *)bundlePath identifier:(NSString *)bundleIdentifier isMain:(BOOL)isMain isFramework:(BOOL)isFramework
{
    if (bundleIdentifier != nil) {
        @synchronized(bundlesByIdentifier) {
            [bundlesByIdentifier setObject:self forKeyedSubscript:bundleIdentifier];
        }
    }

    if (bundlePath != nil) {
        @synchronized(bundlesByPath) {
            [bundlesByPath setObject:self forKeyedSubscript:bundlePath];
        }

        if (!isMain && isFramework) {
            @synchronized(frameworkBundlesByPath) {
                [frameworkBundlesByPath setObject:self forKeyedSubscript:bundlePath];
            }
        } else if (!isMain) {
            // otherwise, it's not a framework and not the main bundle; it's some other bundle of code
            @synchronized(otherBundlesByPath) {
                [otherBundlesByPath setObject:self forKeyedSubscript:bundlePath];
            }
        }
    }

    [self _setIsRegistered: YES];
}

- (void)_addToGlobalTables
{
    BOOL isMain = (self == mainBundle);
    NSString *execPath = [self executablePath];
    BOOL isFramework = (!isMain && execPath != nil && _NSFrameworkPathFromLibraryPath(execPath) != nil);
    [self _registerWithPath:[self bundlePath]
                 identifier:[self bundleIdentifier]
                     isMain:isMain
                isFramework:isFramework];
}

- (void)_removeFromGlobalTables
{
    if (![self _isRegistered]) {
        return;
    }

    NSString* bundleIdentifier = [self bundleIdentifier];
    NSString* bundlePath = [self bundlePath];

    if (bundleIdentifier != nil) {
        @synchronized(bundlesByIdentifier) {
            if ([bundlesByIdentifier objectForKey:bundleIdentifier] == self) {
                [bundlesByIdentifier removeObjectForKey:bundleIdentifier];
            }
        }
    }

    if (bundlePath != nil) {
        @synchronized(bundlesByPath) {
            if ([bundlesByPath objectForKey:bundlePath] == self) {
                [bundlesByPath removeObjectForKey:bundlePath];
            }
        }
        @synchronized(frameworkBundlesByPath) {
            if ([frameworkBundlesByPath objectForKey:bundlePath] == self) {
                [frameworkBundlesByPath removeObjectForKey:bundlePath];
            }
        }
        @synchronized(otherBundlesByPath) {
            if ([otherBundlesByPath objectForKey:bundlePath] == self) {
                [otherBundlesByPath removeObjectForKey:bundlePath];
            }
        }
    }
    @synchronized(classToBundle) {
        NSArray *imgKeys = [imagePathToBundle allKeys];
        for (NSString *imgKey in imgKeys) {
            if ([imagePathToBundle objectForKey:imgKey] == self) {
                [imagePathToBundle removeObjectForKey:imgKey];
            }
        }
    }
    [self _setIsRegistered:NO];
}

+ (NSBundle *)bundleWithPath:(NSString *)path
{
    return [[[self alloc] initWithPath:path] autorelease];
}

+ (NSBundle *)bundleWithURL:(NSURL *)url
{
    return [[[self alloc] initWithURL:url] autorelease];
}

+ (NSBundle *)bundleForClass:(Class)aClass
{
    // Not [aClass respondsToSelector:]: a root class (a Swift class with no superclass, say) has no
    // NSObject methods to send.
    if (aClass != Nil && class_respondsToSelector(object_getClass(aClass), @selector(bundleForClass))) {
        return [aClass bundleForClass];
    }

    @synchronized (classToBundle) {
        NSBundle *bundle = (NSBundle *) CFDictionaryGetValue((CFDictionaryRef) classToBundle, aClass);
        if (bundle != nil) {
            return [[bundle retain] autorelease];
        }
    }

    const char *fileName = class_getImageName(aClass);
    if (fileName == NULL) {
        // According to Cocotron's implementation,
        // this is correct behaviour for Nil class.
        return [self mainBundle];
    }

    NSString *imagePath = [NSString stringWithUTF8String: fileName];
    if ([imagePath length] > 0) {
        @synchronized (classToBundle) {
            NSBundle *cached = [imagePathToBundle objectForKey:imagePath];
            if (cached != nil) {
                CFDictionarySetValue((CFMutableDictionaryRef) classToBundle, aClass, cached);
                return [[cached retain] autorelease];
            }
        }
    }

    NSString *resolvedPath = _NSFrameworkPathFromLibraryPath(imagePath);
    if (!resolvedPath)
    {
        resolvedPath = _NSBundlePathFromExecutablePath(imagePath);
        if (!resolvedPath) return nil;
    }

    NSBundle *bundle = [self bundleWithPath:resolvedPath];

    if (bundle != nil) {
        @synchronized (classToBundle) {
            CFDictionarySetValue((CFMutableDictionaryRef) classToBundle, aClass, bundle);
            if ([imagePath length] > 0 && [imagePathToBundle objectForKey:imagePath] == nil) {
                [imagePathToBundle setObject:bundle forKey:imagePath];
            }
        }
    }

    return bundle;
}

+ (NSBundle *)bundleWithIdentifier:(NSString *)identifier
{
    // The main bundle is never put in the tables by -initWithURL:, and a second NSBundle for the
    // same location can be, so it is checked before them.
    NSBundle *main = [self mainBundle];
    if (main != nil && [[main bundleIdentifier] isEqual:identifier]) {
        return main;
    }

    NSBundle *bundle = nil;
    @synchronized(bundlesByIdentifier)
    {
        bundle = [[bundlesByIdentifier objectForKey:identifier] retain];
    }
    if (bundle != nil) {
        return [bundle autorelease];
    }

    // No NSBundle exists for it yet, but CoreFoundation also finds the bundles of frameworks that
    // dyld has loaded. Creating the NSBundle for the one it found registers its identifier. No
    // NSBundle lock is held here: creating a bundle takes the path table lock and then the
    // identifier table lock.
    CFBundleRef cfBundle = CFBundleGetBundleWithIdentifier((CFStringRef)identifier);
    if (cfBundle == NULL) {
        return nil;
    }
    CFRetain(cfBundle);
    NSURL *url = (NSURL *)CFBundleCopyBundleURL(cfBundle);
    bundle = url != nil ? [self bundleWithURL:url] : nil;
    [url release];
    CFRelease(cfBundle);
    return bundle;
}

+ (NSArray *)allBundles
{
    NSArray *allBundles = nil;
    @synchronized(otherBundlesByPath)
    {
        allBundles = [[otherBundlesByPath allValues] copy];
    }
    return [allBundles autorelease];
}

+ (NSArray *)allFrameworks
{
    static __CFOnceToken onceToken = 0;
    CF_ONCE_BEGIN(onceToken)
        unsigned int imageCount = 0;
        const char **imageNames = objc_copyImageNames(&imageCount);
        if (imageNames != nil) {
            for (unsigned int i = 0; i < imageCount; ++i) {
                NS_AUTORELEASEPOOL_BEGIN
                    NSString *path = [[NSFileManager defaultManager] stringWithFileSystemRepresentation: imageNames[i] length: strlen(imageNames[i])];
                    NSString *frameworkPath = frameworkPathForPath(path);
                    if (frameworkPath != nil) {
                        [NSBundle bundleWithPath: frameworkPath];
                        // the bundle will automatically register itself to the framework table if it refers to one
                    }
                NS_AUTORELEASEPOOL_END
            }
            free(imageNames);
        }
    CF_ONCE_END(onceToken);

    NSArray *allFrameworks = nil;
    @synchronized(frameworkBundlesByPath) {
        allFrameworks = [[frameworkBundlesByPath allValues] copy];
    }

    return [allFrameworks autorelease];
}

- (id)initWithPath:(NSString *)path
{
    // nil and the empty string name no directory: there is no file URL to make of them.
    if ([path length] == 0)
    {
        [self release];
        return nil;
    }
    NSURL *url = [[NSURL alloc] initFileURLWithPath:path isDirectory:YES];
    self = [self initWithURL:url];
    [url release];
    return self;
}

- (id)initWithURL:(NSURL *)url
{
    self = [super init];
    if (!self)
    {
        return nil;
    }
    if (url == nil)
    {
        [self release];
        [NSException raise:NSInvalidArgumentException format:@"*** -[NSBundle initWithURL:]: nil URL argument"];
    }
    if (![url isFileURL])
    {
        [self release];
        [NSException raise:NSInvalidArgumentException format:@"*** -[NSBundle initWithURL:]: non-file URL argument"];
    }

    NSString *urlPath = [url path];
    if (urlPath != nil)
    {
        NSBundle *cached = nil;
        @synchronized(bundlesByPath) {
            cached = [[bundlesByPath objectForKey:urlPath] retain];
        }
        if (cached != nil)
        {
            [self release];
            return cached;
        }
    }

    _cfBundle = CFBundleCreate(kCFAllocatorDefault, (CFURLRef)url);
    if (!_cfBundle)
    {
        [self release];
        return nil;
    }

    // Resolve paths and identifier outside bundlesByPath lock; compare mainBundle directly to avoid CF_ONCE deadlock.
    NSString *bundlePath = [self bundlePath];
    NSString *bundleIdentifier = [self bundleIdentifier];
    BOOL isMain = (self == mainBundle);
    NSString *execPath = [self executablePath];
    BOOL isFramework = (!isMain && execPath != nil && _NSFrameworkPathFromLibraryPath(execPath) != nil);

    NSBundle *existingOne = nil;
    @synchronized(bundlesByPath) {
        if (bundlePath != nil) {
            existingOne = [[bundlesByPath objectForKey:bundlePath] retain];
        }
        if (existingOne == nil && urlPath != nil && ![urlPath isEqualToString:bundlePath]) {
            existingOne = [[bundlesByPath objectForKey:urlPath] retain];
        }
        if (existingOne == nil) {
            [self _registerWithPath:bundlePath
                         identifier:bundleIdentifier
                             isMain:isMain
                        isFramework:isFramework];
        }
    }
    if (existingOne != nil) {
        [self release];
        return existingOne;
    }
    return self;
}

static void __NSBundleMainBundleDealloc()
{
    RELEASE_LOG("Attempt to dealloc [NSBundle mainBundle], ignored.");
}

- (void)dealloc
{
    if (self == mainBundle) {
        __NSBundleMainBundleDealloc();
        return;
    }

    [self _removeFromGlobalTables];
    if (_cfBundle)
    {
        CFRelease(_cfBundle);
    }
    [super dealloc];
}

- (CFBundleRef)_cfBundle
{
    return _cfBundle;
}

- (NSString *) description {
    return  [[super description] stringByAppendingFormat: @" <%@>%@", [self bundlePath], [self isLoaded] ? @" (loaded)":@""];
}

- (NSURL *)URLForResource:(NSString *)name withExtension:(NSString *)ext
{
    return [self URLForResource:name withExtension:ext subdirectory:nil];
}

- (NSURL *)URLForResource:(NSString *)name withExtension:(NSString *)ext subdirectory:(NSString *)subpath
{
    return [(NSURL *)CFBundleCopyResourceURL(_cfBundle, (CFStringRef)name, (CFStringRef)ext, (CFStringRef)subpath) autorelease];
}

- (NSURL *)URLForResource:(NSString *)name withExtension:(NSString *)ext subdirectory:(NSString *)subpath localization:(NSString *)localizationName
{
    return [(NSURL *)CFBundleCopyResourceURLForLocalization(_cfBundle, (CFStringRef)name, (CFStringRef)ext, (CFStringRef)subpath, (CFStringRef)localizationName) autorelease];
}

- (NSString *)pathForResource:(NSString *)name ofType:(NSString *)ext
{
    return [[self URLForResource:name withExtension:ext subdirectory:nil] path];
}

- (NSString *)pathForResource:(NSString *)name ofType:(NSString *)ext inDirectory:(NSString *)subpath
{
    return [[self URLForResource:name withExtension:ext subdirectory:subpath] path];
}

- (NSString *)pathForResource:(NSString *)name ofType:(NSString *)ext inDirectory:(NSString *)subpath forLocalization:(NSString *)localizationName
{
    return [[self URLForResource:name withExtension:ext subdirectory:subpath localization:localizationName] path];
}

- (NSDictionary *)infoDictionary
{
    return (NSDictionary *)CFBundleGetInfoDictionary(_cfBundle);
}

- (NSDictionary *)localizedInfoDictionary
{
    CFBundleRef bundle = [self _cfBundle];
    if (bundle != NULL)
    {
        return (NSDictionary *)CFBundleGetLocalInfoDictionary(bundle);
    }
    else
    {
        return nil;
    }
}

- (NSArray *)URLsForResourcesWithExtension:(NSString *)ext subdirectory:(NSString *)subpath
{
    return [self URLsForResourcesWithExtension:ext subdirectory:subpath localization:nil];
}

- (NSArray *)URLsForResourcesWithExtension:(NSString *)ext subdirectory:(NSString *)subpath localization:(NSString *)localizationName
{
    return [(NSArray *)CFBundleCopyResourceURLsOfTypeForLocalization(_cfBundle, (CFStringRef)ext, (CFStringRef)subpath, (CFStringRef)localizationName) autorelease];
}

+ (NSArray *)pathsForResourcesOfType:(NSString *)ext inDirectory:(NSString *)bundlePath
{
    NSMutableArray *matches = [NSMutableArray array];
    NSArray *files = [[NSFileManager defaultManager] contentsOfDirectoryAtPath:bundlePath error:NULL];
    for (NSString *file in files)
    {
        if (ext == nil || [[file pathExtension] caseInsensitiveCompare:ext] == NSOrderedSame)
        {
            [matches addObject:[bundlePath stringByAppendingPathComponent:file]];
        }
    }
    return matches;
}

- (NSArray *)pathsForResourcesOfType:(NSString *)ext inDirectory:(NSString *)subpath
{
    return [self pathsForResourcesOfType:ext inDirectory:subpath forLocalization:nil];
}

- (NSArray *)pathsForResourcesOfType:(NSString *)ext inDirectory:(NSString *)subpath forLocalization:(NSString *)localizationName
{
    NSMutableArray *paths = [[NSMutableArray alloc] init];
    NSArray *urls = [self URLsForResourcesWithExtension:ext subdirectory:subpath localization:localizationName];
    for (NSURL *url in urls)
    {
        [paths addObject:[url path]];
    }
    return [paths autorelease];
}

- (NSString*)bundlePath
{
    CFBundleRef bundle = [self _cfBundle];
    if (bundle == NULL)
    {
        return nil;
    }
    return _nsBundlePathFromCopiedURL(CFBundleCopyBundleURL(bundle));
}

- (NSURL *)bundleURL
{
    return [(NSURL *)CFBundleCopyBundleURL(_cfBundle) autorelease];
}

- (NSString *)resourcePath
{
    return [[self resourceURL] path];
}

- (NSString *)executablePath
{
    CFBundleRef bundle = [self _cfBundle];
    return bundle != NULL ? _nsBundlePathFromCopiedURL(CFBundleCopyExecutableURL(bundle)) : nil;
}

- (NSString *)pathForAuxiliaryExecutable:(NSString *)executableName
{
    CFBundleRef bundle = [self _cfBundle];
    return bundle != NULL ? _nsBundlePathFromCopiedURL(CFBundleCopyAuxiliaryExecutableURL(bundle, (CFStringRef)executableName)) : nil;
}

- (NSString *)privateFrameworksPath
{
    CFBundleRef bundle = [self _cfBundle];
    return bundle != NULL ? _nsBundlePathFromCopiedURL(CFBundleCopyPrivateFrameworksURL(bundle)) : nil;
}

- (NSString *)sharedFrameworksPath
{
    CFBundleRef bundle = [self _cfBundle];
    return bundle != NULL ? _nsBundlePathFromCopiedURL(CFBundleCopySharedFrameworksURL(bundle)) : nil;
}

- (NSString *)sharedSupportPath
{
    CFBundleRef bundle = [self _cfBundle];
    return bundle != NULL ? _nsBundlePathFromCopiedURL(CFBundleCopySharedSupportURL(bundle)) : nil;
}

- (NSString *)builtInPlugInsPath
{
    CFBundleRef bundle = [self _cfBundle];
    return bundle != NULL ? _nsBundlePathFromCopiedURL(CFBundleCopyBuiltInPlugInsURL(bundle)) : nil;
}

- (NSURL *)resourceURL
{
    return [(NSURL *)CFBundleCopyResourcesDirectoryURL(_cfBundle) autorelease];
}

- (NSURL *)executableURL
{
    return [(NSURL*)CFBundleCopyExecutableURL(_cfBundle) autorelease];
}

- (NSURL *)URLForAuxiliaryExecutable:(NSString *)executableName
{
    CFBundleRef bundle = [self _cfBundle];
    if (bundle != NULL)
    {
        return [(NSURL *)CFBundleCopyAuxiliaryExecutableURL(bundle, (CFStringRef)executableName) autorelease];
    }
    else
    {
        return nil;
    }
}

- (NSURL *)privateFrameworksURL
{
    CFBundleRef bundle = [self _cfBundle];
    if (bundle != NULL)
    {
        return [(NSURL *)CFBundleCopyPrivateFrameworksURL(bundle) autorelease];
    }
    else
    {
        return nil;
    }
}

- (NSURL *)sharedFrameworksURL
{
    CFBundleRef bundle = [self _cfBundle];
    if (bundle != NULL)
    {
        return [(NSURL *)CFBundleCopySharedFrameworksURL(bundle) autorelease];
    }
    else
    {
        return nil;
    }
}

- (NSURL *)sharedSupportURL
{
    CFBundleRef bundle = [self _cfBundle];
    if (bundle != NULL)
    {
        return [(NSURL *)CFBundleCopySharedSupportURL(bundle) autorelease];
    }
    else
    {
        return nil;
    }
}

- (NSURL *)builtInPlugInsURL
{
    CFBundleRef bundle = [self _cfBundle];
    if (bundle != NULL)
    {
        return [(NSURL *)CFBundleCopyBuiltInPlugInsURL(bundle) autorelease];
    }
    else
    {
        return nil;
    }
}

- (NSURL *)appStoreReceiptURL
{
    NSURL *url = [self bundleURL];
    if (url != nil)
    {
        url = [[url URLByDeletingLastPathComponent] URLByAppendingPathComponent:@"StoreKit" isDirectory:YES];
    }
    return [url URLByAppendingPathComponent:@"receipt" isDirectory:NO];
}


- (NSString *)localizedStringForKey:(NSString *)key value:(NSString *)value table:(NSString *)tableName
{
    return [(NSString *)CFBundleCopyLocalizedString(_cfBundle, (CFStringRef)key, (CFStringRef)value, (CFStringRef)tableName) autorelease];
}

- (NSDictionary *)localizedStringsForTable:(NSString *)tableName localization:(NSString *)localizationName
{
    if ([tableName length] == 0)
        tableName = @"Localizable";

    // QUIRK: a table or localization the bundle lacks yields an empty dictionary: neither nil nor
    // a fallback to the search-list localization. Not documented; the method is private API.
    // Evidence: black-box observation on macOS 27, arm64 (tier 2),
    // vd-upstream/mac-probes/nsbundle-strings-for-table.m.
    // Test: tests/nsbundle-localized-strings-for-table.m (missing localization, absent table).
    CFDictionaryRef table = CFBundleCopyLocalizedStringTableForLocalization(_cfBundle, (CFStringRef)tableName, (CFStringRef)localizationName);
    return [(NSDictionary *)table autorelease];
}

- (id)objectForInfoDictionaryKey:(NSString *)key
{
    return (id)CFBundleGetValueForInfoDictionaryKey(_cfBundle, (CFStringRef)key);
}

- (NSString *)bundleIdentifier
{
    return [[self infoDictionary] objectForKey:@"CFBundleIdentifier"];
}

- (BOOL)load
{
    return [self loadAndReturnError:NULL];
}

- (BOOL)isLoaded
{
    @synchronized(self) {
        return (_flags & NSBundleIsLoadedFlag) != 0;
    }
}

- (void)_setIsLoaded: (BOOL)isLoaded
{
    @synchronized(self) {
        if (isLoaded) {
            _flags |= NSBundleIsLoadedFlag;
        } else {
            _flags &= ~NSBundleIsLoadedFlag;
        }
    }
}

- (BOOL)unload
{
    // Not supported
    return NO;
}

- (BOOL)preflightAndReturnError:(NSError **)error
{
    if (error != NULL)
    {
        *error = nil;
    }
    CFErrorRef cfError = NULL;
    BOOL ok = CFBundlePreflightExecutable(_cfBundle, error != NULL ? &cfError : NULL);
    if (!ok && error != NULL && cfError != NULL)
    {
        *error = [(NSError *)cfError autorelease];
    }
    return ok;
}

// CFBundleIsExecutableLoaded only knows about loads that went through this
// CFBundle (and the main bundle), not about images dyld already has, such as
// linked frameworks, so dyld is asked too.
- (BOOL)_isExecutableInProcess
{
    if (CFBundleIsExecutableLoaded(_cfBundle))
    {
        return YES;
    }

    NSString *executablePath = [self executablePath];
    if (executablePath == nil)
    {
        return NO;
    }
    void *handle = dlopen([executablePath fileSystemRepresentation], RTLD_LAZY | RTLD_NOLOAD);
    if (handle == NULL)
    {
        return NO;
    }
    dlclose(handle);
    return YES;
}

// The names of the classes in the executable's image, to be freed by the caller.
- (const char **)_copyExecutableClassNames:(unsigned int *)classCount
{
    *classCount = 0;
    NSString *executablePath = [self executablePath];
    if (executablePath == nil)
    {
        return NULL;
    }
    const char **classNames = objc_copyClassNamesForImage([executablePath fileSystemRepresentation], classCount);
    if (classNames == NULL)
    {
        NSString *resolvedPath = [executablePath stringByResolvingSymlinksInPath];
        if (resolvedPath != nil && ![resolvedPath isEqualToString:executablePath])
        {
            classNames = objc_copyClassNamesForImage([resolvedPath fileSystemRepresentation], classCount);
        }
    }
    return classNames;
}

- (void)_postDidLoadNotification
{
    unsigned int classCount = 0;
    const char **classNames = [self _copyExecutableClassNames:&classCount];
    NSMutableArray *loadedClasses = [NSMutableArray arrayWithCapacity:classCount];
    if (classNames != NULL)
    {
        for (unsigned int i = 0; i < classCount; i++)
        {
            [loadedClasses addObject:[NSString stringWithUTF8String:classNames[i]]];
        }
        free(classNames);
    }

    [[NSNotificationCenter defaultCenter] postNotificationName:NSBundleDidLoadNotification
                                                        object:self
                                                      userInfo:[NSDictionary dictionaryWithObject:loadedClasses forKey:NSLoadedClasses]];
}

- (BOOL)loadAndReturnError:(NSError **)error
{
    if (error != NULL)
    {
        *error = nil;
    }
    // Already-loaded code counts as success, as on macOS.
    Boolean loaded = true;
    BOOL loadedByThisCall = NO;
    CFErrorRef cfError = NULL;
    // synchronize this entire block to prevent simultaneous loads
    @synchronized(self)
    {
        if (![self isLoaded])
        {
            BOOL wasInProcess = [self _isExecutableInProcess];
            loaded = CFBundleLoadExecutableAndReturnError(_cfBundle, error != NULL ? &cfError : NULL);
            if (loaded)
            {
                [self _setIsLoaded: YES];
                loadedByThisCall = !wasInProcess;
            }
        }
    }

    if (!loaded && error != NULL && cfError != NULL)
    {
        *error = [(NSError *)cfError autorelease];
    }

    // GUESS: nothing is posted when the code was already in the process, as this
    // call loaded nothing.
    // Posted outside the lock, so that observers can use the bundle from other threads.
    if (loadedByThisCall)
    {
        [self _postDidLoadNotification];
    }

    return loaded;
}

- (Class)classNamed:(NSString *)className
{
    if (![self load])
    {
        return Nil;
    }
#warning TODO: classNamed should lookup by images
    return NSClassFromString(className);
}

- (Class)_firstClassInLoadableBundle
{
    // A program is not a loadable bundle, although one without an Info.plist has the package type BNDL.
    if (self == mainBundle)
    {
        return Nil;
    }

    UInt32 packageType;
    CFBundleGetPackageInfo(_cfBundle, &packageType, NULL);
    if (packageType != 'BNDL' || ![self isLoaded])
    {
        return Nil;
    }

    unsigned int classCount = 0;
    const char **classNames = [self _copyExecutableClassNames:&classCount];

    Class firstClass = (classNames != NULL && classCount > 0) ? objc_lookUpClass(classNames[0]) : Nil;
    free(classNames);
    return firstClass;
}

- (Class)principalClass
{
    if (![self isLoaded] && ![self load])
    {
        return Nil;
    }
    Class cached = Nil;
    @synchronized(self)
    {
        cached = _principalClass;
    }
    if (cached != Nil)
    {
        return cached;
    }

    NSString *principalClassName = [[self infoDictionary] objectForKey:@"NSPrincipalClass"];
    Class cls = principalClassName != nil ? NSClassFromString(principalClassName) : Nil;
    if (cls == Nil)
    {
        // A loadable bundle with no resolvable class name uses its first class.
        cls = [self _firstClassInLoadableBundle];
    }
    if (cls != Nil)
    {
        // A designated Objective-C root class can lack +self. Initialize
        // classes that implement it without discarding other valid classes.
        cls = class_respondsToSelector(object_getClass(cls), @selector(self)) ? [cls self] : cls;
        @synchronized(self)
        {
            if (_principalClass == Nil)
            {
                _principalClass = cls;
            }
            cached = _principalClass;
        }
    }
    return cached;
}

- (NSArray *)localizations
{
    return [(NSArray *)CFBundleCopyBundleLocalizations(_cfBundle) autorelease];
}

- (NSArray *)preferredLocalizations
{
    return [NSBundle preferredLocalizationsFromArray:[self localizations]];
}

- (NSString *)developmentLocalization
{
    CFBundleRef bundle = [self _cfBundle];
    if (bundle == NULL)
    {
        return nil;
    }
    CFStringRef region = CFBundleGetDevelopmentRegion(bundle);
    return region != NULL ? [[(NSString *)region retain] autorelease] : nil;
}

+ (NSArray *)preferredLocalizationsFromArray:(NSArray *)localizationsArray
{
    return [(NSArray *)CFBundleCopyPreferredLocalizationsFromArray((CFArrayRef)localizationsArray) autorelease];
}

- (NSArray *)executableArchitectures
{
    return [(NSArray *)CFBundleCopyExecutableArchitectures(_cfBundle) autorelease];
}

@end
