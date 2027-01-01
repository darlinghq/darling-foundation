#import <Foundation/NSObject.h>

@class NSArray, NSDictionary, NSError, NSAppleEventDescriptor, NSFileHandle, NSURL;

#if __BLOCKS__
typedef void (^NSUserScriptTaskCompletionHandler)(NSError *error);
typedef void (^NSUserUnixTaskCompletionHandler)(NSError *error);
typedef void (^NSUserAppleScriptTaskCompletionHandler)(NSAppleEventDescriptor * _Nullable result, NSError * _Nullable error);
typedef void (^NSUserAutomatorTaskCompletionHandler)(id _Nullable result, NSError * _Nullable error);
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
#if __BLOCKS__
- (void)executeWithAppleEvent:(nullable NSAppleEventDescriptor *)event completionHandler:(nullable NSUserAppleScriptTaskCompletionHandler)handler API_AVAILABLE(macos(10.8));
#endif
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
@property (nullable, copy) NSDictionary *variables;
#if __BLOCKS__
- (void)executeWithInput:(nullable id)input completionHandler:(nullable NSUserAutomatorTaskCompletionHandler)handler API_AVAILABLE(macos(10.8));
#endif
@end
