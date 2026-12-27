#import <Foundation/NSObject.h>
#import <Foundation/NSSet.h>
#import <Foundation/NSArray.h>
#import <Foundation/NSFileCoordinator.h>

#import "XPCObject.h"

/**
 * Represents an individual request to access a file or directory to perform a given operation.
 *
 * It waits until no other access conflicts with it, asks the presenters of the item, lets the client perform its
 * operation, and tells the presenters that it is over.
 */
@interface FileAccessRequest : NSObject {
	NSString* _path;
	NSUInteger _options;
	XPCMessage* _reply;
	NSString* _purposeIdentifier;
	NSString* _accessIdentifier;
	BOOL _isOngoing;
}

@property(copy) NSString* path;
@property() NSUInteger options;
@property(strong) XPCMessage* reply;
@property(copy) NSString* purposeIdentifier;
@property(readonly) BOOL isReadOperation;
@property(readonly) BOOL isWriteOperation;
@property() BOOL isOngoing;
@property(readonly) XPCObject* initialPresenterMessageDetails;
@property(readonly) XPCObject* finalPresenterMessageDetails;
@property(readonly) NSFileCoordinatorReadingOptions readingOptions;
@property(readonly) NSFileCoordinatorWritingOptions writingOptions;

- (instancetype)initForPath: (NSString*)path withOptions: (NSUInteger)options reply: (XPCMessage*)reply purposeIdentifier: (NSString*)purposeIdentifier;
+ (instancetype)requestForPath: (NSString*)path withOptions: (NSUInteger)options reply: (XPCMessage*)reply purposeIdentifier: (NSString*)purposeIdentifier;

- (void)start;
- (void)cancel;

@end
