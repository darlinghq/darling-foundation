#import <Foundation/NSObject.h>
#include <pthread.h>

// macOS 26.1 probe P14: Foundation exports the class (superclass NSObject, instance size 24, no protocols).
@interface NSAEDescriptorTranslator : NSObject
+ (instancetype)sharedAEDescriptorTranslator;
@end

@implementation NSAEDescriptorTranslator
#if __OBJC2__
{
	// Two words after isa, so class_getInstanceSize is 24 on 64-bit as on macOS. The fragile 32-bit ABI
	// (i386, ppc) allows no instance variables in @implementation, and nothing there depends on the size.
	void *_reserved1;
	void *_reserved2;
}
#endif

static NSAEDescriptorTranslator *sharedTranslator;

static void createSharedTranslator(void)
{
	sharedTranslator = [[NSAEDescriptorTranslator alloc] init];
}

// pthread_once rather than dispatch_once: the ppc slice has neither blocks nor libdispatch.
+ (instancetype)sharedAEDescriptorTranslator
{
	static pthread_once_t once = PTHREAD_ONCE_INIT;
	pthread_once(&once, createSharedTranslator);
	return sharedTranslator;
}

@end
