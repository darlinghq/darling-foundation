#import <Foundation/NSObject.h>

@class NSArray, NSDate, NSDictionary, NSError, NSPersonNameComponents, NSString, NSURL;

typedef NS_OPTIONS(NSUInteger, NSFileVersionAddingOptions) {
    NSFileVersionAddingByMoving = 1 << 0
};

typedef NS_OPTIONS(NSUInteger, NSFileVersionReplacingOptions) {
    NSFileVersionReplacingByMoving = 1 << 0
};

@interface NSFileVersion : NSObject {
@private
    NSURL *_URL;
    NSDate *_modificationDate;
    NSString *_persistentIdentifier;
    BOOL _resolved;
    BOOL _discardable;
}

@property (readonly) NSURL *URL;
@property (readonly) NSString *localizedName;
@property (readonly) NSString *localizedNameOfSavingComputer;
@property (readonly) NSDate *modificationDate;
@property (readonly) BOOL hasLocalContents API_AVAILABLE(macos(10.10));
@property (readonly) BOOL hasThumbnail API_AVAILABLE(macos(10.10));
@property (nullable, readonly, copy) NSPersonNameComponents *originatorNameComponents API_AVAILABLE(macos(10.11));
@property (readonly) id<NSCoding> persistentIdentifier;
@property (readonly, getter=isConflict) BOOL conflict;
@property (getter=isResolved) BOOL resolved;
@property (getter=isDiscardable) BOOL discardable;

+ (NSFileVersion *)currentVersionOfItemAtURL:(NSURL *)url;
+ (NSArray *)otherVersionsOfItemAtURL:(NSURL *)url;
#if __BLOCKS__
+ (void)getNonlocalVersionsOfItemAtURL:(NSURL *)url completionHandler:(void (^)(NSArray * _Nullable nonlocalFileVersions, NSError * _Nullable error))completionHandler API_AVAILABLE(macos(10.10));
#endif
+ (NSArray *)unresolvedConflictVersionsOfItemAtURL:(NSURL *)url;
+ (NSFileVersion *)versionOfItemAtURL:(NSURL *)url forPersistentIdentifier:(id)persistentIdentifier;
+ (NSFileVersion *)addVersionOfItemAtURL:(NSURL *)url withContentsOfURL:(NSURL *)contentsURL options:(NSFileVersionAddingOptions)options error:(NSError **)outError;
+ (NSURL *)temporaryDirectoryURLForNewVersionOfItemAtURL:(NSURL *)url;
+ (BOOL)removeOtherVersionsOfItemAtURL:(NSURL *)url error:(NSError **)outError;

- (NSURL *)replaceItemAtURL:(NSURL *)url options:(NSFileVersionReplacingOptions)options error:(NSError **)error;
- (BOOL)removeAndReturnError:(NSError **)outError;

@end
