#import <Foundation/NSFileManager.h>

@class NSString;
struct stat;

// The bytes under which `path` exists: its file system representation, or else the path as given.
// NULL, with errno set, if neither is found.
CF_PRIVATE
const char *_NSFileManagerExistingSpelling(NSString *path, struct stat *s, BOOL followLinks);

@interface NSFileManager (Internal)
- (BOOL)getFileSystemRepresentation:(char *)buffer maxLength:(NSUInteger)maxLength withPath:(NSString *)path;
@end
