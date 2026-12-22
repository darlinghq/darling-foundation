#import <Foundation/NSObject.h>

@class NSArray, NSDate, NSDictionary, NSError, NSPersonNameComponents, NSString, NSURL;

typedef NS_OPTIONS(NSUInteger, NSFileVersionAddingOptions) {
    NSFileVersionAddingByMoving = 1 << 0
};

typedef NS_OPTIONS(NSUInteger, NSFileVersionReplacingOptions) {
    NSFileVersionReplacingByMoving = 1 << 0
};

// If both spellings of a name, precomposed and decomposed, exist as two files, the decomposed one is
// used. A path that mixes the spellings is reported as missing.
// macOS keeps versions in a store of its own. Darling keeps copies in the user's Application Support
// directory, which is not shared with macOS. Versions follow the path, not the file: they stay
// behind when an item is moved or renamed, and a new file at the path of a deleted one inherits its
// versions. Copies of deleted documents stay on disk, and nothing reclaims discardable ones.
// Versions are added by copy only: adding by moving and -replaceItemAtURL:options:error: are not
// implemented. Both answer nil with NSFeatureUnsupportedError and touch nothing.
// An added version is returned although the last flush of its directory failed; that is logged.
@interface NSFileVersion : NSObject {
@private
    struct NSFileVersionPrivate *_private;
}

@property (readonly) NSURL *URL;
@property (readonly) NSString *localizedName;
@property (readonly) NSString *localizedNameOfSavingComputer;
@property (readonly) NSDate *modificationDate;
@property (readonly) id<NSCoding> persistentIdentifier;
@property (readonly, getter=isConflict) BOOL conflict;
@property (getter=isResolved) BOOL resolved;
@property (getter=isDiscardable) BOOL discardable;
@property (readonly) BOOL hasLocalContents;
@property (readonly) BOOL hasThumbnail;
@property (readonly, copy) NSPersonNameComponents *originatorNameComponents;

+ (NSFileVersion *)currentVersionOfItemAtURL:(NSURL *)url;
+ (NSArray *)otherVersionsOfItemAtURL:(NSURL *)url;
+ (NSArray *)unresolvedConflictVersionsOfItemAtURL:(NSURL *)url;
+ (NSFileVersion *)versionOfItemAtURL:(NSURL *)url forPersistentIdentifier:(id)persistentIdentifier;
+ (NSFileVersion *)addVersionOfItemAtURL:(NSURL *)url withContentsOfURL:(NSURL *)contentsURL options:(NSFileVersionAddingOptions)options error:(NSError **)outError;
+ (NSURL *)temporaryDirectoryURLForNewVersionOfItemAtURL:(NSURL *)url;
#if __BLOCKS__
+ (void)getNonlocalVersionsOfItemAtURL:(NSURL *)url completionHandler:(void (^)(NSArray *nonlocalFileVersions, NSError *error))completionHandler;
#endif /* __BLOCKS__ */
+ (BOOL)removeOtherVersionsOfItemAtURL:(NSURL *)url error:(NSError **)outError;

- (NSURL *)replaceItemAtURL:(NSURL *)url options:(NSFileVersionReplacingOptions)options error:(NSError **)error;
- (BOOL)removeAndReturnError:(NSError **)outError;

@end
