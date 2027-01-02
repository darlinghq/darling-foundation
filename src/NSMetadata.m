/*
 This file is part of Darling.

 Copyright (C) 2019 Lubos Dolezel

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

#import <Foundation/NSMetadata.h>
#import <Foundation/NSMethodSignature.h>
#import <Foundation/NSInvocation.h>
#import <Foundation/NSFileManager.h>
#import <Foundation/NSKeyValueCoding.h>
#import <Foundation/NSOperation.h>
#import <Foundation/NSURL.h>
#include <stdlib.h>

NSString * const NSMetadataQueryDidStartGatheringNotification = @"NSMetadataQueryDidStartGatheringNotification";
NSString * const NSMetadataQueryGatheringProgressNotification = @"NSMetadataQueryGatheringProgressNotification";
NSString * const NSMetadataQueryDidFinishGatheringNotification = @"NSMetadataQueryDidFinishGatheringNotification";
NSString * const NSMetadataQueryDidUpdateNotification = @"NSMetadataQueryDidUpdateNotification";
NSString * const NSMetadataQueryResultContentRelevanceAttribute = @"NSMetadataQueryResultContentRelevanceAttribute";
NSString * const NSMetadataQueryUbiquitousDocumentsScope = @"NSMetadataQueryUbiquitousDocumentsScope";
NSString * const NSMetadataQueryUbiquitousDataScope = @"NSMetadataQueryUbiquitousDataScope";
NSString * const NSMetadataItemFSNameKey = @"kMDItemFSName";
NSString * const NSMetadataItemDisplayNameKey = @"kMDItemDisplayName";
NSString * const NSMetadataItemURLKey = @"kMDItemURL";
NSString * const NSMetadataItemPathKey = @"kMDItemPath";
NSString * const NSMetadataItemFSSizeKey = @"kMDItemFSSize";
NSString * const NSMetadataItemFSCreationDateKey = @"kMDItemFSCreationDate";
NSString * const NSMetadataItemFSContentChangeDateKey = @"kMDItemFSContentChangeDate";
NSString * const NSMetadataItemIsUbiquitousKey = @"NSMetadataItemIsUbiquitousKey";
NSString * const NSMetadataUbiquitousItemHasUnresolvedConflictsKey = @"NSMetadataUbiquitousItemHasUnresolvedConflictsKey";
NSString * const NSMetadataUbiquitousItemIsDownloadedKey = @"NSMetadataUbiquitousItemIsDownloadedKey";
NSString * const NSMetadataUbiquitousItemIsDownloadingKey = @"NSMetadataUbiquitousItemIsDownloadingKey";
NSString * const NSMetadataUbiquitousItemIsUploadedKey = @"NSMetadataUbiquitousItemIsUploadedKey";
NSString * const NSMetadataUbiquitousItemIsUploadingKey = @"NSMetadataUbiquitousItemIsUploadingKey";
NSString * const NSMetadataUbiquitousItemPercentDownloadedKey = @"NSMetadataUbiquitousItemPercentDownloadedKey";
NSString * const NSMetadataUbiquitousItemPercentUploadedKey = @"NSMetadataUbiquitousItemPercentUploadedKey";
/* String values as observed on macOS 26.7.3 (the constants are opaque to callers). */
NSString * const NSMetadataUbiquitousItemDownloadingStatusKey = @"NSMetadataUbiquitousItemDownloadingStatusKey";
NSString * const NSMetadataUbiquitousItemDownloadingStatusNotDownloaded = @"NSMetadataUbiquitousItemDownloadingStatusNotDownloaded";
NSString * const NSMetadataUbiquitousItemDownloadingStatusDownloaded = @"NSMetadataUbiquitousItemDownloadingStatusDownloaded";
NSString * const NSMetadataUbiquitousItemDownloadingStatusCurrent = @"NSMetadataUbiquitousItemDownloadingStatusCurrent";
NSString * const NSMetadataQueryLocalComputerScope = @"kMDQueryScopeComputer";
NSString * const NSMetadataQueryUserHomeScope = @"kMDQueryScopeHome";
/* String values as observed on macOS 27 (the constants are opaque to callers). */
NSString * const NSMetadataQueryNetworkScope = @"kMDQueryScopeNetwork";

#ifdef __ppc__
// the other architectures re-export these from the Metadata framework (reexport_metadata.exp)
NSString * const NSMetadataItemContentTypeKey = @"kMDItemContentType";
NSString * const NSMetadataQueryIndexedLocalComputerScope = @"kMDQueryScopeComputerIndexed";
NSString * const NSMetadataQueryIndexedNetworkScope = @"kMDQueryScopeNetworkIndexed";
#endif

struct _NSMetadataQueryOptions {
    NSArray *searchItems;
    NSOperationQueue *operationQueue;
};

@implementation NSMetadataQuery

- (void)dealloc
{
    if (_queryOptions != NULL)
    {
        [_queryOptions->searchItems release];
        [_queryOptions->operationQueue release];
        free(_queryOptions);
    }
    [super dealloc];
}

- (NSOperationQueue *)operationQueue
{
    NSOperationQueue *value;
    @synchronized(self)
    {
        value = [_queryOptions->operationQueue retain];
    }
    return [value autorelease];
}

- (void)setOperationQueue:(NSOperationQueue *)queue
{
    @synchronized(self)
    {
        [queue retain];
        [_queryOptions->operationQueue release];
        _queryOptions->operationQueue = queue;
    }
}

- (NSArray *)searchItems
{
    NSArray *value;
    @synchronized(self)
    {
        value = [_queryOptions->searchItems retain];
    }
    return [value autorelease];
}

- (void)setSearchItems:(NSArray *)items
{
    NSArray *copy = [items copy];
    @synchronized(self)
    {
        [_queryOptions->searchItems release];
        _queryOptions->searchItems = copy;
    }
}

#if __BLOCKS__
- (void)enumerateResultsUsingBlock:(void (^)(id, NSUInteger, BOOL *))block
{
    [self enumerateResultsWithOptions:0 usingBlock:block];
}

- (void)enumerateResultsWithOptions:(NSEnumerationOptions)options usingBlock:(void (^)(id, NSUInteger, BOOL *))block
{
    // A snapshot lets the callback query or change the search independently.
    NSArray *results = [[self results] copy];
    @try
    {
        [results enumerateObjectsWithOptions:options usingBlock:block];
    }
    @finally
    {
        [results release];
    }
}
#endif
// Declared in the header; the accessors are the methods of this class.
@dynamic delegate, predicate, sortDescriptors, valueListAttributes, groupingAttributes, notificationBatchingInterval, searchScopes, started, gathering, stopped, resultCount, results, valueLists, groupedResults;

- (id)init
{
    self = [super init];
    if (self != nil)
    {
        _queryOptions = calloc(1, sizeof(*_queryOptions));
        if (_queryOptions == NULL)
        {
            [self release];
            return nil;
        }
    }
    return self;
}

- (id <NSMetadataQueryDelegate>)delegate
{
    NSLog(@"STUB: [%@ %@]", [self description], NSStringFromSelector(_cmd));
    return nil;
}

- (void)setDelegate:(id <NSMetadataQueryDelegate>)delegate
{
    NSLog(@"STUB: [%@ %@]", [self description], NSStringFromSelector(_cmd));
}

- (NSPredicate *)predicate
{
    NSLog(@"STUB: [%@ %@]", [self description], NSStringFromSelector(_cmd));
    return nil;
}

- (void)setPredicate:(NSPredicate *)predicate
{
    NSLog(@"STUB: [%@ %@]", [self description], NSStringFromSelector(_cmd));
}

- (NSArray *)sortDescriptors
{
    NSLog(@"STUB: [%@ %@]", [self description], NSStringFromSelector(_cmd));
    return nil;
}

- (void)setSortDescriptors:(NSArray *)descriptors
{
    NSLog(@"STUB: [%@ %@]", [self description], NSStringFromSelector(_cmd));
}

- (NSArray *)valueListAttributes
{
    NSLog(@"STUB: [%@ %@]", [self description], NSStringFromSelector(_cmd));
    return nil;
}

- (void)setValueListAttributes:(NSArray *)attrs
{
    NSLog(@"STUB: [%@ %@]", [self description], NSStringFromSelector(_cmd));
}

- (NSArray *)groupingAttributes
{
    NSLog(@"STUB: [%@ %@]", [self description], NSStringFromSelector(_cmd));
    return nil;
}

- (void)setGroupingAttributes:(NSArray *)attrs
{
    NSLog(@"STUB: [%@ %@]", [self description], NSStringFromSelector(_cmd));
}

- (NSTimeInterval)notificationBatchingInterval
{
    NSLog(@"STUB: [%@ %@]", [self description], NSStringFromSelector(_cmd));
    return 0;
}

- (void)setNotificationBatchingInterval:(NSTimeInterval)ti
{
    NSLog(@"STUB: [%@ %@]", [self description], NSStringFromSelector(_cmd));
}

- (NSArray *)searchScopes
{
    NSLog(@"STUB: [%@ %@]", [self description], NSStringFromSelector(_cmd));
    return nil;
}

- (void)setSearchScopes:(NSArray *)scopes
{
    NSLog(@"STUB: [%@ %@]", [self description], NSStringFromSelector(_cmd));
}

- (BOOL)startQuery
{
    NSLog(@"STUB: [%@ %@]", [self description], NSStringFromSelector(_cmd));
    return NO;
}

- (void)stopQuery
{
    NSLog(@"STUB: [%@ %@]", [self description], NSStringFromSelector(_cmd));
}

- (BOOL)isStarted
{
    NSLog(@"STUB: [%@ %@]", [self description], NSStringFromSelector(_cmd));
    return NO;
}

- (BOOL)isGathering
{
    NSLog(@"STUB: [%@ %@]", [self description], NSStringFromSelector(_cmd));
    return NO;
}

- (BOOL)isStopped
{
    NSLog(@"STUB: [%@ %@]", [self description], NSStringFromSelector(_cmd));
    return NO;
}

- (void)disableUpdates
{
    NSLog(@"STUB: [%@ %@]", [self description], NSStringFromSelector(_cmd));
}

- (void)enableUpdates
{
    NSLog(@"STUB: [%@ %@]", [self description], NSStringFromSelector(_cmd));
}

- (NSUInteger)resultCount
{
    NSLog(@"STUB: [%@ %@]", [self description], NSStringFromSelector(_cmd));
    return 0;
}

- (id)resultAtIndex:(NSUInteger)idx
{
    NSLog(@"STUB: [%@ %@]", [self description], NSStringFromSelector(_cmd));
    return nil;
}

- (NSArray *)results
{
    NSLog(@"STUB: [%@ %@]", [self description], NSStringFromSelector(_cmd));
    return nil;
}

- (NSUInteger)indexOfResult:(id)result
{
    NSLog(@"STUB: [%@ %@]", [self description], NSStringFromSelector(_cmd));
    return 0;
}

- (NSDictionary *)valueLists
{
    NSLog(@"STUB: [%@ %@]", [self description], NSStringFromSelector(_cmd));
    return nil;
}

- (NSArray *)groupedResults
{
    NSLog(@"STUB: [%@ %@]", [self description], NSStringFromSelector(_cmd));
    return nil;
}

- (id)valueOfAttribute:(NSString *)attrName forResultAtIndex:(NSUInteger)idx
{
    NSLog(@"STUB: [%@ %@]", [self description], NSStringFromSelector(_cmd));
    return nil;
}

@end

@implementation NSMetadataItem

- (instancetype)initWithURL:(NSURL *)url
{
    // QUIRK: the path of the URL is looked up whatever the scheme is. Not documented.
    // Evidence: macOS 26.7.3 and 27.3 (tier 2). Test: remaining-foundation-apis.m
    NSString *path = [url path];
    NSFileManager *manager = [NSFileManager defaultManager];
    NSDictionary *file = path == nil ? nil : [manager attributesOfItemAtPath:path error:NULL];
    if (file == nil)
    {
        [self release];
        return nil;
    }
    self = [super init];
    if (self != nil)
    {
        // Only local filesystem attributes are available without a metadata index.
        NSMutableDictionary *attributes = [NSMutableDictionary dictionary];
        [attributes setObject:[NSURL fileURLWithPath:path] forKey:NSMetadataItemURLKey];
        [attributes setObject:path forKey:NSMetadataItemPathKey];
        [attributes setObject:[path lastPathComponent] forKey:NSMetadataItemFSNameKey];
        [attributes setValue:[manager displayNameAtPath:path] forKey:NSMetadataItemDisplayNameKey];
        [attributes setValue:[file objectForKey:NSFileSize] forKey:NSMetadataItemFSSizeKey];
        [attributes setValue:[file objectForKey:NSFileCreationDate] forKey:NSMetadataItemFSCreationDateKey];
        [attributes setValue:[file objectForKey:NSFileModificationDate] forKey:NSMetadataItemFSContentChangeDateKey];
        [attributes setValue:[file objectForKey:NSFileOwnerAccountID] forKey:@"kMDItemFSOwnerUserID"];
        [attributes setValue:[file objectForKey:NSFileGroupOwnerAccountID] forKey:@"kMDItemFSOwnerGroupID"];
        _itemAttributes = [attributes copy];
    }
    return self;
}

- (void)dealloc
{
    [_itemAttributes release];
    [super dealloc];
}

- (id)valueForAttribute:(NSString *)key
{
    return [_itemAttributes objectForKey:key];
}

- (NSDictionary *)valuesForAttributes:(NSArray *)keys
{
    NSMutableDictionary *values = [NSMutableDictionary dictionary];
    for (NSString *key in keys)
    {
        id value = [self valueForAttribute:key];
        if (value != nil)
            [values setObject:value forKey:key];
    }
    return [[values copy] autorelease];
}

- (NSArray *)attributes
{
    return [_itemAttributes allKeys];
}

@end

@implementation NSMetadataQueryAttributeValueTuple

- (NSString *)attribute
{
    NSLog(@"STUB: [%@ %@]", [self description], NSStringFromSelector(_cmd));
    return nil;
}

- (id)value
{
    NSLog(@"STUB: [%@ %@]", [self description], NSStringFromSelector(_cmd));
    return nil;
}

- (NSUInteger)count
{
    NSLog(@"STUB: [%@ %@]", [self description], NSStringFromSelector(_cmd));
    return 0;
}

@end

@implementation NSMetadataQueryResultGroup

- (NSString *)attribute
{
    NSLog(@"STUB: [%@ %@]", [self description], NSStringFromSelector(_cmd));
    return nil;
}

- (id)value
{
    NSLog(@"STUB: [%@ %@]", [self description], NSStringFromSelector(_cmd));
    return nil;
}

- (NSArray *)subgroups
{
    NSLog(@"STUB: [%@ %@]", [self description], NSStringFromSelector(_cmd));
    return nil;
}

- (NSUInteger)resultCount
{
    NSLog(@"STUB: [%@ %@]", [self description], NSStringFromSelector(_cmd));
    return 0;
}

- (id)resultAtIndex:(NSUInteger)idx
{
    NSLog(@"STUB: [%@ %@]", [self description], NSStringFromSelector(_cmd));
    return nil;
}

- (NSArray *)results
{
    NSLog(@"STUB: [%@ %@]", [self description], NSStringFromSelector(_cmd));
    return nil;
}

@end
