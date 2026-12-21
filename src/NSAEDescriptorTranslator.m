#import <Foundation/NSObject.h>
#include <dispatch/dispatch.h>

// macOS 26.1 probe P14: Foundation exports the class (superclass NSObject, instance size 24, no protocols).
@interface NSAEDescriptorTranslator : NSObject
+ (instancetype)sharedAEDescriptorTranslator;
@end

@implementation NSAEDescriptorTranslator {
	// Two words after isa, so class_getInstanceSize is 24 on 64-bit as on macOS.
	void *_reserved1;
	void *_reserved2;
}

+ (instancetype)sharedAEDescriptorTranslator
{
	static NSAEDescriptorTranslator *shared;
	static dispatch_once_t once;
	dispatch_once(&once, ^{ shared = [[self alloc] init]; });
	return shared;
}

@end
