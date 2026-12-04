#import <Foundation/NSInvocation.h>

// implemented in CoreFoundation

@interface NSBlockInvocation : NSInvocation

@end

#if __BLOCKS__
id __NSMakeSpecialForwardingCaptureBlock(const char* signature, void (^proxyBlock)(NSBlockInvocation*));
#endif /* __BLOCKS__ */
