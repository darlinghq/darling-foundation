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

// NSItemProvider: registration of representations (data, file, item, object) and loading them back, from the public
// header and the documentation. The provider keeps its registrations in order; a load picks the first registration
// whose type identifier is the requested one, or else the first one that conforms to it.
//
// QUIRK: representations are only visible inside this process (there is no inter-process transfer behind this
// Foundation), so every visibility is treated as all. The expected value class a load handler is told about is Nil (the real implementation reads it from the completion block's signature). Evidence tier: inference.
// Test: tests/nsitemprovider-load-object.m

#import <Foundation/Foundation.h>
#import <dispatch/dispatch.h>
#include <dlfcn.h>
#include <limits.h>

// NSItemProvider.h declares the class only for the 64-bit Objective-C runtime, as on macOS; the i386 and ppc slices
// keep the empty class they had.
#if __OBJC2__

NSString * const NSExtensionJavaScriptPreprocessingResultsKey = @"NSExtensionJavaScriptPreprocessingResultsKey";
NSString * const NSItemProviderErrorDomain = @"NSItemProviderErrorDomain";

typedef NS_ENUM(NSInteger, DarlingProviderKind) { DarlingProviderData, DarlingProviderFile, DarlingProviderItem };

@interface _DarlingProviderEntry : NSObject
{
@public
    NSString *typeIdentifier;
    DarlingProviderKind kind;
    NSItemProviderFileOptions fileOptions;
    NSProgress *(^dataHandler)(void (^)(NSData *, NSError *));
    NSProgress *(^fileHandler)(void (^)(NSURL *, BOOL, NSError *));
    NSItemProviderLoadHandler itemHandler;
}
@end

@implementation _DarlingProviderEntry
- (void)dealloc
{
    [typeIdentifier release];
    [dataHandler release];
    [fileHandler release];
    [itemHandler release];
    [super dealloc];
}
@end

// The type database is part of LaunchServices, which links Foundation, so it is looked up when a type is first asked for.
#define LAUNCH_SERVICES_PATH "/System/Library/Frameworks/CoreServices.framework/Versions/A/Frameworks/LaunchServices.framework/Versions/A/LaunchServices"

static struct
{
    Boolean (*conformsTo)(CFStringRef type, CFStringRef to);
    CFArrayRef (*copyAllTags)(CFStringRef type, CFStringRef tagClass);
} types;

static void DarlingLoadTypes(void)
{
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        void *library = dlopen(LAUNCH_SERVICES_PATH, RTLD_LAZY);
        if (library == NULL)
            return;
        types.conformsTo = dlsym(library, "UTTypeConformsTo");
        types.copyAllTags = dlsym(library, "UTTypeCopyAllTagsWithClass");
    });
}

// Without the type database a type conforms only to itself.
static BOOL DarlingTypeConforms(NSString *type, NSString *to)
{
    if ([type isEqualToString:to])
        return YES;
    DarlingLoadTypes();
    return types.conformsTo != NULL && types.conformsTo((CFStringRef)type, (CFStringRef)to);
}

// QUIRK: the name of a temporary file ends with the preferred extension of its type, also when the suggested name has
// another extension. Undocumented; black-box observation on macOS 26.7.3 (tier 2). Test:
// tests/nsitemprovider-type-conformance.m
// GUESS: any extension of the type is left as it is, not only the preferred one.
static NSString *DarlingNameForType(NSString *name, NSString *type)
{
    DarlingLoadTypes();
    NSArray *extensions = types.copyAllTags ? [(NSArray *)types.copyAllTags((CFStringRef)type, CFSTR("public.filename-extension")) autorelease] : nil;
    NSString *preferred = [extensions count] > 0 ? [extensions objectAtIndex:0] : @"";
    // A dynamic type can hold any text as its extension; the name has to stay a name.
    if ([preferred length] == 0 || [preferred rangeOfString:@"/"].location != NSNotFound ||
        [preferred rangeOfCharacterFromSet:[NSCharacterSet characterSetWithRange:NSMakeRange(0, 1)]].location != NSNotFound)
        return name;
    for (NSString *extension in extensions)
        if ([[name pathExtension] caseInsensitiveCompare:extension] == NSOrderedSame)
            return name;
    return [name stringByAppendingFormat:@".%@", preferred];
}

// The documented contract is that completion handlers run asynchronously on a background queue, whichever path
// produced the result (including "no such representation" and handlers that complete inline). Each wrapper copies the
// caller's handler and the result values (MRC: the dispatched block retains them) and hops to a global queue.
// Evidence tier: Apple documentation. Test: tests/nsitemprovider-load-object.m
static void DarlingAsync(void (^work)(void))
{
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_DEFAULT, 0), work);
}

typedef void (^DarlingDataDone)(NSData *, NSError *);
typedef void (^DarlingInPlaceDone)(NSURL *, BOOL, NSError *);

static DarlingDataDone DarlingAsyncData(DarlingDataDone handler)
{
    DarlingDataDone h = [[handler copy] autorelease];
    return [[^(NSData *data, NSError *error) { DarlingAsync(^{ h(data, error); }); } copy] autorelease];
}

static DarlingInPlaceDone DarlingAsyncInPlace(DarlingInPlaceDone handler)
{
    DarlingInPlaceDone h = [[handler copy] autorelease];
    return [[^(NSURL *url, BOOL inPlace, NSError *error) { DarlingAsync(^{ h(url, inPlace, error); }); } copy] autorelease];
}

// A nil handler stays nil-safe: the wrapper does nothing.
static NSItemProviderCompletionHandler DarlingAsyncItem(NSItemProviderCompletionHandler handler)
{
    NSItemProviderCompletionHandler h = [[handler copy] autorelease];
    return [[^(id<NSSecureCoding> item, NSError *error) { if (h) DarlingAsync(^{ h(item, error); }); } copy] autorelease];
}

static NSError *DarlingProviderError(NSItemProviderErrorCode code, NSString *description)
{
    return [NSError errorWithDomain:NSItemProviderErrorDomain code:code userInfo:@{NSLocalizedDescriptionKey: description}];
}

@interface NSItemProvider ()
{
    NSMutableArray *_registrations;
    NSString *_suggestedName;
    NSItemProviderLoadHandler _previewImageHandler;
}
@end

@implementation NSItemProvider

// Providers created without a sharing host have no presentation geometry.
- (NSRect)sourceFrame
{
    return NSZeroRect;
}

- (NSRect)containerFrame
{
    return NSZeroRect;
}

- (NSSize)preferredPresentationSize
{
    return NSZeroSize;
}

- (instancetype)init
{
    self = [super init];
    if (self)
        _registrations = [[NSMutableArray alloc] init];
    return self;
}

- (instancetype)initWithItem:(id<NSSecureCoding>)item typeIdentifier:(NSString *)typeIdentifier
{
    self = [super init];
    if (!self)
        return nil;
    _registrations = [[NSMutableArray alloc] init];
    if (typeIdentifier)
    {
        [self registerItemForTypeIdentifier:typeIdentifier loadHandler:^(NSItemProviderCompletionHandler completionHandler, Class expectedClass, NSDictionary *options) {
            completionHandler(item, nil);
        }];
    }
    return self;
}

// QUIRK: the file is offered as a file URL item and as a file representation under "public.data", since the type
// identifier of the content would need the system's type database. Evidence tier: inference.
- (instancetype)initWithContentsOfURL:(NSURL *)fileURL
{
    if (fileURL == nil)
    {
        [self release];
        return nil;
    }
    self = [self initWithItem:fileURL typeIdentifier:@"public.file-url"];
    if (self)
    {
        [self setSuggestedName:[fileURL lastPathComponent]];
        [self registerFileRepresentationForTypeIdentifier:@"public.data" fileOptions:NSItemProviderFileOptionOpenInPlace visibility:NSItemProviderRepresentationVisibilityAll loadHandler:^NSProgress *(void (^completionHandler)(NSURL *, BOOL, NSError *)) {
            completionHandler(fileURL, YES, nil);
            return nil;
        }];
    }
    return self;
}

- (instancetype)initWithObject:(id<NSItemProviderWriting>)object
{
    self = [self init];
    if (self)
        [self registerObject:object visibility:NSItemProviderRepresentationVisibilityAll];
    return self;
}

- (void)dealloc
{
    [_registrations release];
    [_suggestedName release];
    [_previewImageHandler release];
    [super dealloc];
}

- (id)copyWithZone:(NSZone *)zone
{
    NSItemProvider *copy = [[[self class] allocWithZone:zone] init];
    @synchronized(self)
    {
        [copy->_registrations addObjectsFromArray:_registrations];
    }
    [copy setSuggestedName:[self suggestedName]];
    [copy setPreviewImageHandler:[self previewImageHandler]];
    return copy;
}

// The property is atomic: the getter hands back a retained-autoreleased value so a concurrent setter cannot free it.
- (NSString *)suggestedName
{
    @synchronized(self)
    {
        return [[_suggestedName retain] autorelease];
    }
}

- (void)setSuggestedName:(NSString *)name
{
    NSString *copied = [name copy];
    @synchronized(self)
    {
        [_suggestedName release];
        _suggestedName = copied;
    }
}

#pragma mark Registration

- (void)_addEntry:(_DarlingProviderEntry *)entry
{
    @synchronized(self)
    {
        [_registrations addObject:entry];
    }
    [entry release];
}

- (void)registerDataRepresentationForTypeIdentifier:(NSString *)typeIdentifier visibility:(NSItemProviderRepresentationVisibility)visibility loadHandler:(NSProgress *(^)(void (^)(NSData *, NSError *)))loadHandler
{
    _DarlingProviderEntry *e = [[_DarlingProviderEntry alloc] init];
    e->typeIdentifier = [typeIdentifier copy];
    e->kind = DarlingProviderData;
    e->dataHandler = [loadHandler copy];
    [self _addEntry:e];
}

- (void)registerFileRepresentationForTypeIdentifier:(NSString *)typeIdentifier fileOptions:(NSItemProviderFileOptions)fileOptions visibility:(NSItemProviderRepresentationVisibility)visibility loadHandler:(NSProgress *(^)(void (^)(NSURL *, BOOL, NSError *)))loadHandler
{
    _DarlingProviderEntry *e = [[_DarlingProviderEntry alloc] init];
    e->typeIdentifier = [typeIdentifier copy];
    e->kind = DarlingProviderFile;
    e->fileOptions = fileOptions;
    e->fileHandler = [loadHandler copy];
    [self _addEntry:e];
}

- (void)registerItemForTypeIdentifier:(NSString *)typeIdentifier loadHandler:(NSItemProviderLoadHandler)loadHandler
{
    _DarlingProviderEntry *e = [[_DarlingProviderEntry alloc] init];
    e->typeIdentifier = [typeIdentifier copy];
    e->kind = DarlingProviderItem;
    e->itemHandler = [loadHandler copy];
    [self _addEntry:e];
}

- (void)registerObject:(id<NSItemProviderWriting>)object visibility:(NSItemProviderRepresentationVisibility)visibility
{
    // The instance list is optional in NSItemProviderWriting; without it the class list applies.
    NSArray<NSString *> *types = [object respondsToSelector:@selector(writableTypeIdentifiersForItemProvider)]
        ? [object writableTypeIdentifiersForItemProvider]
        : [[(NSObject *)object class] writableTypeIdentifiersForItemProvider];
    for (NSString *type in types)
    {
        [self registerDataRepresentationForTypeIdentifier:type visibility:visibility loadHandler:^NSProgress *(void (^completionHandler)(NSData *, NSError *)) {
            return [object loadDataWithTypeIdentifier:type forItemProviderCompletionHandler:completionHandler];
        }];
    }
}

- (void)registerObjectOfClass:(Class<NSItemProviderWriting>)aClass visibility:(NSItemProviderRepresentationVisibility)visibility loadHandler:(NSProgress * _Nullable (^)(void (^completionHandler)(__kindof id<NSItemProviderWriting> _Nullable object, NSError * _Nullable error)))loadHandler
{
    for (NSString *type in [(Class)aClass writableTypeIdentifiersForItemProvider])
    {
        [self registerDataRepresentationForTypeIdentifier:type visibility:visibility loadHandler:^NSProgress *(void (^completionHandler)(NSData *, NSError *)) {
            return loadHandler(^(id<NSItemProviderWriting> object, NSError *error) {
                if (object == nil)
                    completionHandler(nil, error);
                else
                    [object loadDataWithTypeIdentifier:type forItemProviderCompletionHandler:completionHandler];
            });
        }];
    }
}

#pragma mark Queries

- (NSArray *)registeredTypeIdentifiers
{
    return [self registeredTypeIdentifiersWithFileOptions:0];
}

// With NSItemProviderFileOptionOpenInPlace only the file representations that can be opened in place are listed;
// otherwise every registered type is, since any representation can be loaded as a file.
- (NSArray *)registeredTypeIdentifiersWithFileOptions:(NSItemProviderFileOptions)fileOptions
{
    NSMutableArray *types = [NSMutableArray array];
    @synchronized(self)
    {
        for (_DarlingProviderEntry *e in _registrations)
        {
            if ((fileOptions & NSItemProviderFileOptionOpenInPlace) && !(e->kind == DarlingProviderFile && (e->fileOptions & NSItemProviderFileOptionOpenInPlace)))
                continue;
            if (![types containsObject:e->typeIdentifier])
                [types addObject:e->typeIdentifier];
        }
    }
    return types;
}

- (BOOL)hasItemConformingToTypeIdentifier:(NSString *)typeIdentifier
{
    return [self hasRepresentationConformingToTypeIdentifier:typeIdentifier fileOptions:0];
}

- (BOOL)hasRepresentationConformingToTypeIdentifier:(NSString *)typeIdentifier fileOptions:(NSItemProviderFileOptions)fileOptions
{
    for (NSString *type in [self registeredTypeIdentifiersWithFileOptions:fileOptions])
        if (DarlingTypeConforms(type, typeIdentifier))
            return YES;
    return NO;
}

// QUIRK: a registration of the requested type itself comes before an earlier one that only conforms to it. Undocumented;
// black-box observation on macOS 26.7.3 (tier 2). Test: tests/nsitemprovider-type-conformance.m
- (_DarlingProviderEntry *)_entryConformingTo:(NSString *)typeIdentifier kind:(int)kind
{
    NSArray *entries;
    @synchronized(self)
    {
        entries = [[_registrations copy] autorelease];
    }
    for (_DarlingProviderEntry *e in entries)
        if ([e->typeIdentifier isEqualToString:typeIdentifier] && (kind < 0 || (int)e->kind == kind))
            return e;
    for (_DarlingProviderEntry *e in entries)
        if ((kind < 0 || (int)e->kind == kind) && DarlingTypeConforms(e->typeIdentifier, typeIdentifier))
            return e;
    return nil;
}

#pragma mark Loading

// For a handler that gives neither a file nor an error.
static NSError *DarlingFileError(NSError *error)
{
    return error ?: DarlingProviderError(NSItemProviderItemUnavailableError, @"The file is not available.");
}

static NSProgress *DarlingFinishedProgress(NSProgress *given)
{
    if (given)
        return given;
    NSProgress *p = [NSProgress progressWithTotalUnitCount:1];
    [p setCompletedUnitCount:1];
    return p;
}

// Data: from a data registration, a file registration (the file's contents), or an item registration that yields data
// or a file URL.
- (NSProgress *)loadDataRepresentationForTypeIdentifier:(NSString *)typeIdentifier completionHandler:(void (^)(NSData *, NSError *))completionHandler
{
    return [self _loadDataOfEntry:[self _entryConformingTo:typeIdentifier kind:-1] completionHandler:completionHandler];
}

- (NSProgress *)_loadDataOfEntry:(_DarlingProviderEntry *)e completionHandler:(void (^)(NSData *, NSError *))completionHandler
{
    completionHandler = DarlingAsyncData(completionHandler);
    if (!e)
    {
        completionHandler(nil, DarlingProviderError(NSItemProviderItemUnavailableError, @"No representation is registered for the type."));
        return DarlingFinishedProgress(nil);
    }
    switch (e->kind)
    {
        case DarlingProviderData:
            return DarlingFinishedProgress(e->dataHandler(completionHandler));
        case DarlingProviderFile:
            return DarlingFinishedProgress(e->fileHandler(^(NSURL *url, BOOL coordinated, NSError *error) {
                NSData *data = url ? [NSData dataWithContentsOfURL:url options:0 error:&error] : nil;
                completionHandler(data, data ? nil : DarlingFileError(error));
            }));
        default:
            e->itemHandler(^(id item, NSError *error) {
                NSData *data = [item isKindOfClass:[NSData class]] ? item : ([item isKindOfClass:[NSURL class]] ? [NSData dataWithContentsOfURL:item] : nil);
                completionHandler(data, data ? nil : (error ?: DarlingProviderError(NSItemProviderUnavailableCoercionError, @"The item cannot be coerced to data.")));
            }, Nil, nil);
            return DarlingFinishedProgress(nil);
    }
}

// Makes a file in a directory of its own, before this returns: the program can remove its own file right afterwards.
// Then calls the handler on a background queue and removes the directory. With a type, the name gets its extension.
static void DarlingWithTemporaryFile(NSString *name, NSString *type, BOOL (^make)(NSURL *url, NSError **error), void (^handler)(NSURL *, NSError *))
{
    NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:[[NSUUID UUID] UUIDString]];
    [[NSFileManager defaultManager] createDirectoryAtPath:path withIntermediateDirectories:YES attributes:@{NSFilePosixPermissions: @0700} error:NULL];
    // The suggested name is the caller's and may hold a path; the file has to stay inside the directory.
    // GUESS: a name with "/" in it is cut to its last component.
    name = [name lastPathComponent];
    // The conversion fails for no name, an empty or too long one and a NUL inside it, which would make
    // +fileURLWithPath: raise below. It lets trailing NULs through, so look for those too.
    char representation[NAME_MAX + 1];
    if (![name getFileSystemRepresentation:representation maxLength:sizeof(representation)] ||
        [name rangeOfCharacterFromSet:[NSCharacterSet characterSetWithRange:NSMakeRange(0, 1)]].location != NSNotFound ||
        [name isEqualToString:@"."] || [name isEqualToString:@".."] || [name isEqualToString:@"/"])
        name = @"item";
    NSString *extended = type ? DarlingNameForType(name, type) : name;
    // GUESS: a name that has no room for the extension stays as it is.
    if ([extended getFileSystemRepresentation:representation maxLength:sizeof(representation)])
        name = extended;
    NSURL *url = [NSURL fileURLWithPath:[path stringByAppendingPathComponent:name]];
    NSError *error = nil;
    if (!make(url, &error))
        url = nil;
    void (^h)(NSURL *, NSError *) = [[handler copy] autorelease];
    DarlingAsync(^{
        h(url, url ? nil : error);
        [[NSFileManager defaultManager] removeItemAtPath:path error:NULL];
    });
}

// A copy of a registered file.
static void DarlingWithCopyOfFile(NSURL *source, NSString *name, NSString *type, NSError *error, void (^handler)(NSURL *, NSError *))
{
    if (source == nil)
    {
        void (^h)(NSURL *, NSError *) = [[handler copy] autorelease];
        NSError *reason = DarlingFileError(error);
        DarlingAsync(^{ h(nil, reason); });
        return;
    }
    DarlingWithTemporaryFile(name, type, ^BOOL(NSURL *url, NSError **copyError) {
        // Of a link, the file it leads to.
        return [[NSFileManager defaultManager] copyItemAtURL:[source URLByResolvingSymlinksInPath] toURL:url error:copyError];
    }, handler);
}

// The URL handed to the handler is a file that exists for the duration of the call: the registered file itself when it
// can be opened in place, otherwise a temporary copy that is removed afterwards.
- (NSProgress *)_loadFileForType:(NSString *)typeIdentifier inPlace:(BOOL)wantInPlace handler:(void (^)(NSURL *, BOOL, NSError *))handler
{
    _DarlingProviderEntry *e = [self _entryConformingTo:typeIdentifier kind:DarlingProviderFile];
    if (e && wantInPlace && (e->fileOptions & NSItemProviderFileOptionOpenInPlace))
    {
        DarlingInPlaceDone asyncHandler = DarlingAsyncInPlace(handler);
        return DarlingFinishedProgress(e->fileHandler(^(NSURL *url, BOOL coordinated, NSError *error) { asyncHandler(url, url && (e->fileOptions & NSItemProviderFileOptionOpenInPlace), url ? error : DarlingFileError(error)); }));
    }
    NSString *suggested = [self suggestedName];
    e = [self _entryConformingTo:typeIdentifier kind:-1];
    if (e && e->kind == DarlingProviderFile)
    {
        return DarlingFinishedProgress(e->fileHandler(^(NSURL *url, BOOL coordinated, NSError *error) {
            BOOL named = [suggested length] > 0;
            DarlingWithCopyOfFile(url, named ? suggested : [url lastPathComponent], named ? e->typeIdentifier : nil, error, ^(NSURL *copy, NSError *copyError) { handler(copy, NO, copyError); });
        }));
    }
    return [self _loadDataOfEntry:e completionHandler:^(NSData *data, NSError *error) {
        if (!data)
        {
            handler(nil, NO, error);
            return;
        }
        DarlingWithTemporaryFile(suggested, e->typeIdentifier, ^BOOL(NSURL *url, NSError **writeError) {
            return [data writeToURL:url options:0 error:writeError];
        }, ^(NSURL *url, NSError *writeError) { handler(url, NO, writeError); });
    }];
}

- (NSProgress *)loadFileRepresentationForTypeIdentifier:(NSString *)typeIdentifier completionHandler:(void (^)(NSURL *, NSError *))completionHandler
{
    return [self _loadFileForType:typeIdentifier inPlace:NO handler:^(NSURL *url, BOOL inPlace, NSError *error) { completionHandler(url, error); }];
}

- (NSProgress *)loadInPlaceFileRepresentationForTypeIdentifier:(NSString *)typeIdentifier completionHandler:(void (^)(NSURL *, BOOL, NSError *))completionHandler
{
    return [self _loadFileForType:typeIdentifier inPlace:YES handler:completionHandler];
}

- (void)loadItemForTypeIdentifier:(NSString *)typeIdentifier options:(NSDictionary *)options completionHandler:(NSItemProviderCompletionHandler)completionHandler
{
    NSItemProviderCompletionHandler done = DarlingAsyncItem(completionHandler);
    _DarlingProviderEntry *e = [self _entryConformingTo:typeIdentifier kind:-1];
    if (!e)
    {
        done(nil, DarlingProviderError(NSItemProviderItemUnavailableError, @"No item is registered for the type."));
        return;
    }
    switch (e->kind)
    {
        case DarlingProviderItem:
            e->itemHandler(done, Nil, options);
            break;
        case DarlingProviderData:
            e->dataHandler(^(NSData *data, NSError *error) { done((id<NSSecureCoding>)data, error); });
            break;
        default:
            // QUIRK: the item of a file that may not be opened in place is a temporary copy with the name of the
            // file. Undocumented; black-box observation on macOS 26.7.3 (tier 2). Test:
            // tests/nsitemprovider-type-conformance.m
            if (e->fileOptions & NSItemProviderFileOptionOpenInPlace)
                e->fileHandler(^(NSURL *url, BOOL coordinated, NSError *error) { done((id<NSSecureCoding>)url, url ? error : DarlingFileError(error)); });
            else if (completionHandler)
                e->fileHandler(^(NSURL *url, BOOL coordinated, NSError *error) {
                    DarlingWithCopyOfFile(url, [url lastPathComponent], nil, error, ^(NSURL *copy, NSError *copyError) { completionHandler((id<NSSecureCoding>)copy, copyError); });
                });
    }
}

#pragma mark Objects

- (BOOL)canLoadObjectOfClass:(Class<NSItemProviderReading>)aClass
{
    for (NSString *type in [(Class)aClass readableTypeIdentifiersForItemProvider])
        if ([self hasItemConformingToTypeIdentifier:type])
            return YES;
    return NO;
}

- (NSProgress *)loadObjectOfClass:(Class<NSItemProviderReading>)aClass completionHandler:(void (^)(__kindof id<NSItemProviderReading> _Nullable object, NSError * _Nullable error))completionHandler
{
    // A load that matches no readable type fails with NSItemProviderUnavailableCoercionError (black-box observation on
    // macOS 26.7.3: "Could not coerce an item to class ..."; test_missing_type in tests/nsitemprovider-load-object.m passes there).
    // QUIRK: the order of the class's types decides, not the order of the registrations, and the class is asked with
    // its own type, not the more specific registered one. Undocumented; black-box observation on macOS 26.7.3 (tier 2).
    // Test: tests/nsitemprovider-type-conformance.m
    for (NSString *type in [(Class)aClass readableTypeIdentifiersForItemProvider])
    {
        if (![self hasItemConformingToTypeIdentifier:type])
            continue;
        return [self loadDataRepresentationForTypeIdentifier:type completionHandler:^(NSData *data, NSError *error) {
            if (!data)
            {
                completionHandler(nil, error);
                return;
            }
            NSError *decodeError = nil;
            id object = [(Class)aClass objectWithItemProviderData:data typeIdentifier:type error:&decodeError];
            completionHandler(object, object ? nil : (decodeError ?: DarlingProviderError(NSItemProviderUnexpectedValueClassError, @"The data could not be turned into an object.")));
        }];
    }
    void (^handler)(id<NSItemProviderReading>, NSError *) = [[completionHandler copy] autorelease];
    NSError *missing = DarlingProviderError(NSItemProviderUnavailableCoercionError, [NSString stringWithFormat:@"Could not coerce an item to class %@", NSStringFromClass((Class)aClass)]);
    DarlingAsync(^{ handler(nil, missing); });
    return DarlingFinishedProgress(nil);
}

#pragma mark Preview

- (NSItemProviderLoadHandler)previewImageHandler
{
    @synchronized(self)
    {
        return [[_previewImageHandler retain] autorelease];
    }
}

- (void)setPreviewImageHandler:(NSItemProviderLoadHandler)handler
{
    NSItemProviderLoadHandler copied = [handler copy];
    @synchronized(self)
    {
        [_previewImageHandler release];
        _previewImageHandler = copied;
    }
}

- (void)loadPreviewImageWithOptions:(NSDictionary *)options completionHandler:(NSItemProviderCompletionHandler)completionHandler
{
    NSItemProviderCompletionHandler done = DarlingAsyncItem(completionHandler);
    NSItemProviderLoadHandler preview = [self previewImageHandler];
    if (preview)
        preview(done, Nil, options);
    else
        done(nil, DarlingProviderError(NSItemProviderItemUnavailableError, @"There is no preview image."));
}

@end

#else

@implementation NSItemProvider
@end

#endif
