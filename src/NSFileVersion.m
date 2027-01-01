/*
 This file is part of Darling.

 Copyright (C) 2026 Lubos Dolezel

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

#import <Foundation/Foundation.h>
#if __BLOCKS__
#import <dispatch/dispatch.h>
#endif

// Darling keeps no version store: the only version of a file is its current one. The calls that would need
// stored versions find none, or fail with an error.

@implementation NSFileVersion

- (instancetype)_initWithURL:(NSURL *)url attributes:(NSDictionary *)attributes
{
    self = [super init];
    if (self != nil)
    {
        _URL = [url copy];
        _modificationDate = [[attributes fileModificationDate] retain];
        // Names the file together with its contents' state, so that it changes when the file is rewritten.
        _persistentIdentifier = [[NSString alloc] initWithFormat:@"%lu:%llu:%.6f",
            (unsigned long)[attributes fileSystemFileNumber], [attributes fileSize],
            [_modificationDate timeIntervalSinceReferenceDate]];
    }
    return self;
}

- (void)dealloc
{
    [_URL release];
    [_modificationDate release];
    [_persistentIdentifier release];
    [super dealloc];
}

static NSDictionary *itemAttributes(NSURL *url)
{
    if (![url isFileURL])
        return nil;
    return [[NSFileManager defaultManager] attributesOfItemAtPath:[url path] error:NULL];
}

static NSError *versionError(NSInteger code, NSURL *url)
{
    NSDictionary *info = url == nil ? nil : [NSDictionary dictionaryWithObject:url forKey:NSURLErrorKey];
    return [NSError errorWithDomain:NSCocoaErrorDomain code:code userInfo:info];
}

+ (NSFileVersion *)currentVersionOfItemAtURL:(NSURL *)url
{
    NSDictionary *attributes = itemAttributes(url);
    if (attributes == nil)
        return nil;
    return [[[self alloc] _initWithURL:url attributes:attributes] autorelease];
}

+ (NSArray *)otherVersionsOfItemAtURL:(NSURL *)url
{
    return itemAttributes(url) == nil ? nil : [NSArray array];
}

#if __BLOCKS__
+ (void)getNonlocalVersionsOfItemAtURL:(NSURL *)url completionHandler:(void (^)(NSArray *, NSError *))completionHandler
{
    if (completionHandler == nil)
        return;

    NSDictionary *attributes = nil;
    NSError *error = nil;
    if (![url isFileURL])
        error = versionError(NSFileReadUnsupportedSchemeError, url);
    else
        attributes = [[NSFileManager defaultManager] attributesOfItemAtPath:[url path] error:&error];

    // The local version store has no remote entries.
    NSArray *versions = attributes == nil ? nil : [NSArray array];
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        completionHandler(versions, error);
    });
}
#endif

+ (NSArray *)unresolvedConflictVersionsOfItemAtURL:(NSURL *)url
{
    return itemAttributes(url) == nil ? nil : [NSArray array];
}

+ (NSFileVersion *)versionOfItemAtURL:(NSURL *)url forPersistentIdentifier:(id)persistentIdentifier
{
    NSFileVersion *current = [self currentVersionOfItemAtURL:url];
    return [(id)[current persistentIdentifier] isEqual:persistentIdentifier] ? current : nil;
}

+ (NSFileVersion *)addVersionOfItemAtURL:(NSURL *)url withContentsOfURL:(NSURL *)contentsURL options:(NSFileVersionAddingOptions)options error:(NSError **)outError
{
    if (outError != NULL)
        *outError = versionError(NSFeatureUnsupportedError, url);
    return nil;
}

+ (NSURL *)temporaryDirectoryURLForNewVersionOfItemAtURL:(NSURL *)url
{
    NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:
        [[NSProcessInfo processInfo] globallyUniqueString]];
    if (![[NSFileManager defaultManager] createDirectoryAtPath:path withIntermediateDirectories:YES attributes:nil error:NULL])
        return nil;
    return [NSURL fileURLWithPath:path isDirectory:YES];
}

+ (BOOL)removeOtherVersionsOfItemAtURL:(NSURL *)url error:(NSError **)outError
{
    // An existing item has no other versions, so there is nothing left to remove.
    if (itemAttributes(url) != nil)
        return YES;
    if (outError != NULL)
        *outError = versionError(NSFileNoSuchFileError, url);
    return NO;
}

- (NSURL *)replaceItemAtURL:(NSURL *)url options:(NSFileVersionReplacingOptions)options error:(NSError **)error
{
    if (error != NULL)
        *error = versionError(NSFeatureUnsupportedError, url);
    return nil;
}

// Every version is a current one, which cannot be removed.
- (BOOL)removeAndReturnError:(NSError **)outError
{
    if (outError != NULL)
        *outError = versionError(NSFileWriteNoPermissionError, _URL);
    return NO;
}

- (NSURL *)URL
{
    return _URL;
}

- (NSString *)localizedName
{
    return [[NSFileManager defaultManager] displayNameAtPath:[_URL path]];
}

- (NSString *)localizedNameOfSavingComputer
{
    return nil;
}

- (BOOL)hasLocalContents
{
    return itemAttributes(_URL) != nil;
}

- (BOOL)hasThumbnail
{
    return NO;
}

- (NSPersonNameComponents *)originatorNameComponents
{
    // The file's attributes do not identify the author of the version.
    return nil;
}

- (NSDate *)modificationDate
{
    return _modificationDate;
}

- (id<NSCoding>)persistentIdentifier
{
    return _persistentIdentifier;
}

- (BOOL)isConflict
{
    return NO;
}

- (BOOL)isResolved
{
    return _resolved;
}

- (void)setResolved:(BOOL)resolved
{
    _resolved = resolved;
}

- (BOOL)isDiscardable
{
    return _discardable;
}

- (void)setDiscardable:(BOOL)discardable
{
    _discardable = discardable;
}

@end
