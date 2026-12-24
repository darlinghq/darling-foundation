#import <Foundation/NSObject.h>

@class NSArray, NSError, NSFileHandle, NSURL;

#if __BLOCKS__
typedef void (^NSUserScriptTaskCompletionHandler)(NSError *error);
typedef void (^NSUserUnixTaskCompletionHandler)(NSError *error);
#endif /* __BLOCKS__ */

@interface NSUserScriptTask : NSObject {
    // Apple's instance variable layout is not known: all state of this class and of NSUserUnixTask is behind this.
    struct _NSUserScriptTaskState *_state;
}

- (instancetype)initWithURL:(NSURL *)url error:(NSError **)error;
@property (readonly, copy) NSURL *scriptURL;
#if __BLOCKS__
- (void)executeWithCompletionHandler:(NSUserScriptTaskCompletionHandler)handler;
#endif /* __BLOCKS__ */

@end

@interface NSUserAppleScriptTask : NSUserScriptTask {}
@end

@interface NSUserUnixTask : NSUserScriptTask {}

@property (retain) NSFileHandle *standardInput;
@property (retain) NSFileHandle *standardOutput;
@property (retain) NSFileHandle *standardError;
#if __BLOCKS__
- (void)executeWithArguments:(NSArray *)arguments completionHandler:(NSUserUnixTaskCompletionHandler)handler;
#endif /* __BLOCKS__ */

@end

@interface NSUserAutomatorTask : NSUserScriptTask {}
@end
