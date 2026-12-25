#import <Foundation/NSXPCInterface.h>
#import <Foundation/NSLegacyIvarAccess.h>
#include "CFOnce.h"
#import <Foundation/NSString.h>
#import <Foundation/NSMethodSignature.h>
#import <Foundation/NSNull.h>
#import <Foundation/NSMutableArray.h>
#import <Foundation/NSException.h>
#import <Foundation/NSSet.h>
#import <Foundation/NSValue.h>
#import "_NSXPCDistantObject.h"

#import "NSXPCInterfaceInternal.h"
#import <CoreFoundation/NSObjCRuntimeInternal.h>

/**
 * The role of protocols and interfaces in NSXPC
 * ------------------------------
 *
 * Whereas the old NSDistantObject system only uses protocols as an optional optimization, protocols are required for NSXPC.
 * Apple has also added certain extensions to protocols compiled with Clang that provide essential information for NSXPC, such as
 * extended type encodings which carry more information than usual type encodings for parameters
 * (e.g. object classes, Block signatures, protocol names, and probably more that I haven't encountered).
 *
 * Interfaces describe the communication interface for each connection. They're generated from protocols, but can be extended with additional information.
 * For example, all objects are sent as copies by default, but users can choose to send certain parameters as proxies. To do so, they must create another interface
 * describing the object that will be sent or received as a proxy and set it as the interface for that particular parameter in the target selector of the interface.
 *
 * Thus, for NSXPC, NSXPCInterface mainly acts as an information store describing the messages that can be sent across the connection.
 */

// TODO: the parameter and reply parameter whitelists are supposed to be pre-populated when method info is derived

extern const char* _protocol_getMethodTypeEncoding(Protocol* proto, SEL sel, BOOL isRequiredMethod, BOOL isInstanceMethod);

@implementation _NSXPCInterfaceMethodInfo

@synthesize methodSignature = _methodSignature;
@synthesize replyBlockSignature = _replyBlockSignature;
@synthesize parameterClassesWhitelist = _parameterClassesWhitelist;
@synthesize replyParameterClassesWhitelist = _replyParameterClassesWhitelist;
@synthesize parameterInterfaces = _parameterInterfaces;
@synthesize replyParameterInterfaces = _replyParameterInterfaces;
@synthesize parameterXPCWhitelist = _parameterXPCWhitelist;
@synthesize replyParameterXPCWhitelist = _replyParameterXPCWhitelist;
@synthesize returnClass = _returnClass;

- (instancetype)initWithTypes: (const char*)extendedTypes
{
    if (self = [super init]) {
        NSUInteger parameterCount = 0;

        if (!extendedTypes) {
            // still no type information? there's nothing more we can do;
            // release ourselves and return
            [self release];
            return nil;
        }

        // okay, we've got our main method signature
        _methodSignature = [[NSMethodSignature signatureWithObjCTypes: extendedTypes] retain];
        if (!_methodSignature) {
            [self release];
            return nil;
        }

        // now let's see if we can find a reply block signature
        parameterCount = _methodSignature.numberOfArguments;

        for (NSUInteger i = 0; i < parameterCount; ++i) {
            const char* paramType = stripQualifiersAndComments([_methodSignature getArgumentTypeAtIndex: i]);
            size_t paramTypeLen = strlen(paramType);

            if (paramTypeLen > 1 && paramType[0] == '@' && paramType[1] == '?') {
                // found the block
                _replyBlockSignature = [[_methodSignature _signatureForBlockAtArgumentIndex: i + 1] retain];
                break;
            }
        }

        // alright, let's setup some empty arrays

        _parameterClassesWhitelist = [NSMutableArray new];
        _parameterInterfaces = [NSMutableArray new];
        _parameterXPCWhitelist = [NSMutableArray new];
        for (NSUInteger i = 2; i < parameterCount; ++i) {
            [_parameterClassesWhitelist addObject: (NSSet<Class>*)[NSNull null]];
            [_parameterInterfaces addObject: (NSXPCInterface*)[NSNull null]];
            [_parameterXPCWhitelist addObject: (Class)[NSNull null]];
        }

        if (_replyBlockSignature) {
            _replyParameterClassesWhitelist = [NSMutableArray new];
            _replyParameterInterfaces = [NSMutableArray new];
            _replyParameterXPCWhitelist = [NSMutableArray new];
            parameterCount = _replyBlockSignature.numberOfArguments;
            for (NSUInteger i = 1; i < parameterCount; ++i) {
                [_replyParameterClassesWhitelist addObject: (NSSet<Class>*)[NSNull null]];
                [_replyParameterInterfaces addObject: (NSXPCInterface*)[NSNull null]];
                [_replyParameterXPCWhitelist addObject: (Class)[NSNull null]];
            }
        }

        // determine the return class
        _returnClass = [_methodSignature _classForObjectAtArgumentIndex: 0];
    }
    return self;
}

- (instancetype)initWithProtocol: (Protocol*)protocol selector: (SEL)selector
{
    const char* extendedTypes = _protocol_getMethodTypeEncoding(protocol, selector, YES, YES);
    if (!extendedTypes) {
        extendedTypes = _protocol_getMethodTypeEncoding(protocol, selector, NO, YES);
    }
    return [self initWithTypes: extendedTypes];
}

- (instancetype)initWithProtocol: (Protocol*)protocol selector: (SEL)selector isRequired: (BOOL)isRequired fallbackTypes: (const char*)fallbackTypes
{
    const char* extendedTypes = _protocol_getMethodTypeEncoding(protocol, selector, isRequired, YES);
    if (!extendedTypes) {
        extendedTypes = fallbackTypes;
    }
    return [self initWithTypes: extendedTypes];
}

- (void)dealloc
{
    [_methodSignature release];
    [_replyBlockSignature release];
    [_parameterClassesWhitelist release];
    [_replyParameterClassesWhitelist release];
    [_parameterInterfaces release];
    [_replyParameterInterfaces release];
    [_parameterXPCWhitelist release];
    [_replyParameterXPCWhitelist release];
    [super dealloc];
}

@end

@implementation NSXPCInterface

NS_EXTRA_SYNTHESIZE_READONLY_ASSIGN(NSXPCInterface, _distantObjectClass, _distantObjectClass, Class, _distantObjectClass)

+ (instancetype) interfaceWithProtocol: (Protocol *) protocol {
    NSXPCInterface *interface = [[NSXPCInterface alloc] init];
    [interface setProtocol: protocol];
    return [interface autorelease];
}

- (void)dealloc
{
    [NS_EXTRA(NSXPCInterface, self)->_methods release];
    NS_EXTRA_FREE(NSXPCInterface, self);
    [super dealloc];
}

- (Protocol *) protocol {
    return _protocol;
}

- (void)_populateMethodInfoForProtocol: (Protocol*)protocol required: (BOOL)isRequired visited: (NSMutableSet<NSValue*>*)visited
{
    if (!protocol) {
        return;
    }

    NSValue* protoKey = [NSValue valueWithPointer: protocol];
    if ([visited containsObject: protoKey]) {
        return;
    }
    [visited addObject: protoKey];

    // Instance methods of the wanted kind declared directly on protocol.
    unsigned int count = 0;
    struct objc_method_description* methods = protocol_copyMethodDescriptionList(protocol, isRequired, YES, &count);
    if (methods) {
        @try {
            for (unsigned int i = 0; i < count; ++i) {
                SEL failedSel = NULL;
                NS_AUTORELEASEPOOL_BEGIN
                    NSString* selKey = NSStringFromSelector(methods[i].name);
                    if (![NS_EXTRA(NSXPCInterface, self)->_methods objectForKey: selKey]) {
                        _NSXPCInterfaceMethodInfo* info = [[_NSXPCInterfaceMethodInfo alloc] initWithProtocol: protocol selector: methods[i].name isRequired: isRequired fallbackTypes: methods[i].types];
                        if (!info) {
                            failedSel = methods[i].name;
                        } else {
                            [NS_EXTRA(NSXPCInterface, self)->_methods setObject: info forKey: selKey];
                            [info release];
                        }
                    }
                NS_AUTORELEASEPOOL_END
                if (failedSel) {
                    [NSException raise: NSInternalInconsistencyException format: @"Failed to populate method information for %s (this should be impossible)", sel_getName(failedSel)];
                }
            }
        } @finally {
            free(methods);
        }
    }

    unsigned int protoCount = 0;
    Protocol** adopted = protocol_copyProtocolList(protocol, &protoCount);
    if (adopted) {
        @try {
            for (unsigned int i = 0; i < protoCount; ++i) {
                if (protocol_isEqual(adopted[i], @protocol(NSObject))) {
                    continue;
                }
                [self _populateMethodInfoForProtocol: adopted[i] required: isRequired visited: visited];
            }
        } @finally {
            free(adopted);
        }
    }
}

- (void)_populateMethodInfo
{
    // A required declaration anywhere in the hierarchy wins over an optional one; among
    // declarations of the same kind the adopting protocol wins (observed on macOS 26.7.3).
    for (int pass = 0; pass < 2; ++pass) {
        NSMutableSet<NSValue*>* visited = [NSMutableSet new];
        @try {
            [self _populateMethodInfoForProtocol: _protocol required: (pass == 0) visited: visited];
        } @finally {
            [visited release];
        }
    }
}

- (void) setProtocol: (Protocol *) protocol {
    if (_protocol == protocol) {
        return;
    }

    @synchronized(self) {
        _protocol = protocol;

        // Find or create a subclass of _NSXPCDistantObject.
        NSString *className =
            [NSString stringWithFormat: @"__NSXPCInterfaceProxy_%s",
                    protocol_getName(protocol)];

        // populate method information
        [NS_EXTRA(NSXPCInterface, self)->_methods release];
        NS_EXTRA(NSXPCInterface, self)->_methods = [NSMutableDictionary new];
        [self _populateMethodInfo];

        // The class is shared by every interface of this protocol, so the find-or-create step is serialized across
        // interfaces: two threads creating interfaces for the same protocol must not both try to register the class.
        @synchronized([NSXPCInterface class]) {
            NS_EXTRA(NSXPCInterface, self)->_distantObjectClass = NSClassFromString(className);
            if (NS_EXTRA(NSXPCInterface, self)->_distantObjectClass == nil) {
                NS_EXTRA(NSXPCInterface, self)->_distantObjectClass = objc_allocateClassPair(
                    [_NSXPCDistantObject class],
                    [className UTF8String],
                    0
                );
                if (NS_EXTRA(NSXPCInterface, self)->_distantObjectClass == nil) {
                    _protocol = nil;   // leave the interface unset so a later -setProtocol: with the same protocol retries
                    [NSException raise: NSInternalInconsistencyException format: @"Failed to create the proxy class %@", className];
                }
                // Attach the protocol before registration so -conformsToProtocol: and Swift `as?` casts succeed.
                if (protocol != nil) {
                    class_addProtocol(NS_EXTRA(NSXPCInterface, self)->_distantObjectClass, protocol);
                }
                objc_registerClassPair(NS_EXTRA(NSXPCInterface, self)->_distantObjectClass);
            }
        }
    }
}

- (NSMethodSignature *) _methodSignatureForRemoteSelector: (SEL) selector {
    _NSXPCInterfaceMethodInfo* info = nil;

    @synchronized(self) {
        info = NS_EXTRA(NSXPCInterface, self)->_methods[NSStringFromSelector(selector)];
    }

    if (!info) {
        return nil;
    }

    return [[info.methodSignature retain] autorelease];
}

- (NSMethodSignature*)replyBlockSignatureForSelector: (SEL)selector
{
    _NSXPCInterfaceMethodInfo* info = nil;
    
    @synchronized(self) {
        info = NS_EXTRA(NSXPCInterface, self)->_methods[NSStringFromSelector(selector)];
    }

    if (!info) {
        return nil;
    }

    return [[info.replyBlockSignature retain] autorelease];
}

// GUESS: NSNull is not in the set (the header does not mention it); needs a Mac probe.
static NSSet<Class>* _NSXPCInterfaceDefaultClasses(void)
{
    static NSSet<Class>* classes;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        classes = [[NSSet alloc] initWithObjects: [NSString class], [NSNumber class], [NSData class], [NSDate class], [NSArray class], [NSDictionary class], nil];
    });
    return classes;
}

- (NSSet<Class>*)classesForSelector: (SEL)selector argumentIndex: (NSUInteger)argumentIndex ofReply: (BOOL)isReply
{
    _NSXPCInterfaceMethodInfo* info = nil;
    NSMutableArray<NSSet<Class>*>* target = nil;

    @synchronized(self) {
        info = NS_EXTRA(NSXPCInterface, self)->_methods[NSStringFromSelector(selector)];
    }

    if (!info) {
        [NSException raise: NSInvalidArgumentException format: @"No method was found for selector %s", sel_getName(selector)];
    }

    target = isReply ? info.replyParameterClassesWhitelist : info.parameterClassesWhitelist;

    if (argumentIndex >= target.count) {
        [NSException raise: NSInvalidArgumentException format: @"Given argument index (%lu) is greater than or equal to number of parameters (%lu)", (long)argumentIndex, (long)target.count];
    }

    @synchronized(target) {
        NSSet<Class>* classes = target[argumentIndex];
        // The header allows property list types by default, and callers do get, setByAddingObject:, set. The stored
        // value stays NSNull so the decoder still treats an unset argument as allow-all.
        return (classes == (NSSet<Class>*)[NSNull null]) ? _NSXPCInterfaceDefaultClasses() : classes;
    }
}

- (NSXPCInterface *) interfaceForSelector: (SEL)selector argumentIndex: (NSUInteger)argumentIndex ofReply: (BOOL)isReply
{
    _NSXPCInterfaceMethodInfo* info = nil;
    NSMutableArray<NSXPCInterface*>* target = nil;

    @synchronized(self) {
        info = NS_EXTRA(NSXPCInterface, self)->_methods[NSStringFromSelector(selector)];
    }

    if (!info) {
        [NSException raise: NSInvalidArgumentException format: @"No method was found for selector %s", sel_getName(selector)];
    }

    target = isReply ? info.replyParameterInterfaces : info.parameterInterfaces;

    if (argumentIndex >= target.count) {
        [NSException raise: NSInvalidArgumentException format: @"Given argument index (%lu) is greater than or equal to number of parameters (%lu)", (long)argumentIndex, (long)target.count];
    }

    @synchronized(target) {
        return (target[argumentIndex] == [NSNull null]) ? nil : target[argumentIndex];
    }
}

- (xpc_type_t) XPCTypeForSelector: (SEL)selector argumentIndex: (NSUInteger)argumentIndex ofReply: (BOOL)isReply
{
    _NSXPCInterfaceMethodInfo* info = nil;
    NSMutableArray<NSSet<Class>*>* target = nil;

    @synchronized(self) {
        info = NS_EXTRA(NSXPCInterface, self)->_methods[NSStringFromSelector(selector)];
    }

    if (!info) {
        [NSException raise: NSInvalidArgumentException format: @"No method was found for selector %s", sel_getName(selector)];
    }

    target = isReply ? info.replyParameterClassesWhitelist : info.parameterClassesWhitelist;

    if (argumentIndex >= target.count) {
        [NSException raise: NSInvalidArgumentException format: @"Given argument index (%lu) is greater than or equal to number of parameters (%lu)", (long)argumentIndex, (long)target.count];
    }

    @synchronized(target) {
        return (xpc_type_t)((target[argumentIndex] == [NSNull null]) ? nil : target[argumentIndex]);
    }
}

- (void) setClass: (Class)klass forSelector: (SEL)selector argumentIndex: (NSUInteger)argumentIndex ofReply: (BOOL)isReply
{
    return [self setClasses: [NSSet setWithObject: klass] forSelector: selector argumentIndex: argumentIndex ofReply: isReply];
}

- (void) setClasses: (NSSet<Class> *)classes forSelector: (SEL)selector argumentIndex: (NSUInteger)argumentIndex ofReply: (BOOL)isReply
{
    _NSXPCInterfaceMethodInfo* info = nil;
    NSMutableArray<NSSet<Class>*>* target = nil;

    @synchronized(self) {
        info = NS_EXTRA(NSXPCInterface, self)->_methods[NSStringFromSelector(selector)];
    }

    if (!info) {
        [NSException raise: NSInvalidArgumentException format: @"No method was found for selector %s", sel_getName(selector)];
    }

    target = isReply ? info.replyParameterClassesWhitelist : info.parameterClassesWhitelist;

    if (argumentIndex >= target.count) {
        [NSException raise: NSInvalidArgumentException format: @"Given argument index (%lu) is greater than or equal to number of parameters (%lu)", (long)argumentIndex, (long)target.count];
    }

    if (classes == nil) {
        // GUESS: macOS behaviour for a nil set is unprobed; fail loudly rather than store nil.
        [NSException raise: NSInvalidArgumentException format: @"-[NSXPCInterface setClasses:forSelector:argumentIndex:ofReply:]: nil classes for selector %s", sel_getName(selector)];
    }

    @synchronized(target) {
        target[argumentIndex] = classes;
    }
}

- (void) setInterface: (NSXPCInterface *)interface forSelector: (SEL) selector argumentIndex: (NSUInteger)argumentIndex ofReply: (BOOL)isReply
{
    _NSXPCInterfaceMethodInfo* info = nil;
    NSMutableArray<NSXPCInterface*>* target = nil;

    @synchronized(self) {
        info = NS_EXTRA(NSXPCInterface, self)->_methods[NSStringFromSelector(selector)];
    }

    if (!info) {
        [NSException raise: NSInvalidArgumentException format: @"No method was found for selector %s", sel_getName(selector)];
    }

    target = isReply ? info.replyParameterInterfaces : info.parameterInterfaces;

    if (argumentIndex >= target.count) {
        [NSException raise: NSInvalidArgumentException format: @"Given argument index (%lu) is greater than or equal to number of parameters (%lu)", (long)argumentIndex, (long)target.count];
    }

    @synchronized(target) {
        target[argumentIndex] = interface;
    }
}

- (void) setXPCType: (xpc_type_t)type forSelector: (SEL)selector argumentIndex: (NSUInteger)argumentIndex ofReply: (BOOL)isReply
{
    _NSXPCInterfaceMethodInfo* info = nil;
    NSMutableArray<Class>* target = nil;

    @synchronized(self) {
        info = NS_EXTRA(NSXPCInterface, self)->_methods[NSStringFromSelector(selector)];
    }

    if (!info) {
        [NSException raise: NSInvalidArgumentException format: @"No method was found for selector %s", sel_getName(selector)];
    }

    target = isReply ? info.replyParameterXPCWhitelist : info.parameterXPCWhitelist;

    if (argumentIndex >= target.count) {
        [NSException raise: NSInvalidArgumentException format: @"Given argument index (%lu) is greater than or equal to number of parameters (%lu)", (long)argumentIndex, (long)target.count];
    }

    @synchronized(target) {
        // XPC types are Objective-C classes (true for both our libxpc and the official libxpc)
        target[argumentIndex] = (Class)type;
    }
}

- (NSXPCInterface*)_interfaceForArgument: (NSUInteger)argumentIndex ofSelector: (SEL)selector reply: (BOOL)isReply
{
    _NSXPCInterfaceMethodInfo* info = nil;
    NSMutableArray<NSXPCInterface*>* target = nil;

    @synchronized(self) {
        info = NS_EXTRA(NSXPCInterface, self)->_methods[NSStringFromSelector(selector)];
    }

    if (!info) {
        return nil;
    }

    target = isReply ? info.replyParameterInterfaces : info.parameterInterfaces;

    if (argumentIndex >= target.count) {
        return nil;
    }

    @synchronized(target) {
        return (target[argumentIndex] == [NSNull null]) ? nil : target[argumentIndex];
    }
}

- (BOOL)_hasProxiesInReplyBlockArgumentsOfSelector: (SEL)selector
{
    _NSXPCInterfaceMethodInfo* info = nil;
    NSMutableArray<NSXPCInterface*>* target = nil;

    @synchronized(self) {
        info = NS_EXTRA(NSXPCInterface, self)->_methods[NSStringFromSelector(selector)];
    }

    if (!info) {
        return NO;
    }

    target = info.replyParameterInterfaces;

    @synchronized(target) {
        for (NSUInteger i = 0; i < target.count; ++i) {
            // if any one of them is set, then we do have proxies
            if (target[i] != [NSNull null]) {
                return YES;
            }
        }
    }

    return NO;
}

- (Class)_returnClassForSelector: (SEL)selector
{
    _NSXPCInterfaceMethodInfo* info = nil;

    @synchronized(self) {
        info = NS_EXTRA(NSXPCInterface, self)->_methods[NSStringFromSelector(selector)];
    }

    if (!info) {
        return nil;
    }

    return info.returnClass;
}

- (NSArray<NSSet*>*)_allowedClassesForSelector: (SEL)selector reply: (BOOL)isReply
{
    _NSXPCInterfaceMethodInfo* info = nil;
    NSMutableArray<NSSet<Class>*>* target = nil;

    @synchronized(self) {
        info = NS_EXTRA(NSXPCInterface, self)->_methods[NSStringFromSelector(selector)];
    }

    if (!info) {
        [NSException raise: NSInvalidArgumentException format: @"No method was found for selector %s", sel_getName(selector)];
    }

    target = isReply ? info.replyParameterClassesWhitelist : info.parameterClassesWhitelist;

    return [[target copy] autorelease];
}

- (char)_respondsToRemoteSelector: (SEL)selector
{
    _NSXPCInterfaceMethodInfo* info = nil;

    @synchronized(self) {
        info = NS_EXTRA(NSXPCInterface, self)->_methods[NSStringFromSelector(selector)];
    }

    if (!info) {
        // method info not found? remote does not respond to the selector.
        return 1;
    }

    // TODO: check for version incompatibility

    // method info found and version are compatible -> we do respond to that selector.
    return 0;
}

@end

