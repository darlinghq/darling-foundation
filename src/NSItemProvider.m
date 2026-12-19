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
// whose type identifier matches the requested one.
//
// QUIRK: representations are only visible inside this process (there is no inter-process transfer behind this
// Foundation), so every visibility is treated as all. Type identifier conformance (public.png conforms to
// public.image) is not evaluated: only exact equality matches. The expected value class a load handler is told about
// is Nil (the real implementation reads it from the completion block's signature). Evidence tier: inference.
// Test: tests/nsitemprovider-load-object.m

#import <Foundation/Foundation.h>
#import <dispatch/dispatch.h>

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

// Exact type identifier equality. QUIRK: conformance (public.png conforms to public.image) is not evaluated: the
// system's UTTypeConformsTo needs the LaunchServices daemon, which a guest does not reliably have. Evidence tier:
// inference. Test: tests/nsitemprovider.m
static BOOL DarlingTypeConforms(NSString *type, NSString *to)
{
    return [type isEqualToString:to];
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

- (instancetype)init
{
    self = [super init];
    if (self)
        _registrations = [[NSMutableArray alloc] init];
    return self;
}

- (instancetype)initWithItem:(id<NSSecureCoding>)item typeIdentifier:(NSString *)typeIdentifier
{
    self = [self init];
    if (self && typeIdentifier)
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
    for (NSString *type in [object writableTypeIdentifiersForItemProvider])
    {
        [self registerDataRepresentationForTypeIdentifier:type visibility:visibility loadHandler:^NSProgress *(void (^completionHandler)(NSData *, NSError *)) {
            return [object loadDataWithTypeIdentifier:type forItemProviderCompletionHandler:completionHandler];
        }];
    }
}

- (void)registerObjectOfClass:(Class<NSItemProviderWriting>)aClass visibility:(NSItemProviderRepresentationVisibility)visibility loadHandler:(NSProgress *(^)(void (^)(id<NSItemProviderWriting>, NSError *)))loadHandler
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

- (_DarlingProviderEntry *)_entryConformingTo:(NSString *)typeIdentifier kind:(int)kind
{
    @synchronized(self)
    {
        for (_DarlingProviderEntry *e in _registrations)
            if (DarlingTypeConforms(e->typeIdentifier, typeIdentifier) && (kind < 0 || (int)e->kind == kind))
                return e;
    }
    return nil;
}

@end
