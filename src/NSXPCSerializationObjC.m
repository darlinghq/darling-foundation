#import "NSXPCSerializationObjC.h"
#import "NSXPCEncoder.h"
#import "NSXPCDecoder.h"

#import <Foundation/NSArray.h>
#import <Foundation/NSData.h>
#import <Foundation/NSInvocation.h>
#import <Foundation/NSException.h>
#import <Foundation/NSMethodSignature.h>
#import <CoreFoundation/NSObjCRuntimeInternal.h>
#import <CoreFoundation/NSInvocationInternal.h>

/**
 * About NSXPC's generic Objective-C type serialization
 * ----------------------------------------------------
 *
 * `NSXPCSerializationObjC.m` handles generic Objective-C type serialization.
 * This means interpreting the type encodings provided (as provided by method signatures) in order to determine the appropriate serialization format.
 * It also handles invocation argument arrays, though these are format-wise the same as other bplist16 arrays.
 *
 * How each type is handled:
 * - Objects are handed over to NSXPCEncoder/NSXPCDecoder for encoding/decoding as unkeyed objects.
 * - Classes have their names encoded as ASCII strings.
 * - Selectors are encoded as ASCII strings.
 * - C strings (i.e. `char*`) are encoded by first adding a boolean indicating whether they are null and then by encoding them as raw data (including their null terminators).
 * - Booleans are encoded as booleans.
 * - Floats and doubles are encoded as their respective bplist16 types.
 * - Pointers are encoded only by recording whether they're NULL or not. If they're NULL, they're encoded as null. Otherwise, they're encoded as an integer with value 0.
 * - Arrays are encoded as a sequence of values with the length specified in the type encoding.
 * - Structures are encoded as a sequence of values.
 * - Any other integral type (e.g. char, int, long, etc.) is encoded as an integer.
 */

void _NSXPCSerializationAddTypedObjCValuesToArray(
    NSXPCEncoder *encoder,
    struct NSXPCSerializer *serializer,
    const char *type,
    const void *addr
) {
    type = stripQualifiersAndComments(type);

    switch (type[0]) {
    case _C_ID:
        [encoder _encodeUnkeyedObject: *(id *) addr];
        break;

    case _C_CLASS:
        {
            Class class = *(Class *) addr;
            const char *className = class_getName(class);
            _NSXPCSerializationAddASCIIString(
                serializer,
                className,
                strlen(className)
            );
            break;
        }

    case _C_SEL:
        {
            SEL selector = *(SEL *) addr;
            const char *selectorName = sel_getName(selector);
            _NSXPCSerializationAddASCIIString(
                serializer,
                selectorName,
                strlen(selectorName)
            );
            break;
        }

    case _C_CHARPTR:
        {
            const char *str = *(const char **) addr;
            // Interestingly, we don't actually use
            // _NSXPCSerializationAddASCIIString()
            // for strings, instead we add them as
            // binary data.
            _NSXPCSerializationAddBool(serializer, str == NULL);
            _NSXPCSerializationAddRawData(serializer, str, strlen(str) + 1);
            break;
        }

    case _C_BOOL:
        _NSXPCSerializationAddBool(serializer, *(_Bool *) addr);
        break;

    case _C_FLT:
        _NSXPCSerializationAddFloat(serializer, *(float *) addr);
        break;

    case _C_DBL:
        _NSXPCSerializationAddDouble(serializer, *(double *) addr);
        break;

#define HANDLE_INTEGER(_c_type, type) \
    case _c_type: \
        { \
            type value = *(type *) addr; \
            _NSXPCSerializationAddInteger(serializer, value); \
            break; \
        }

    HANDLE_INTEGER(_C_CHR, char);
    HANDLE_INTEGER(_C_UCHR, unsigned char);
    HANDLE_INTEGER(_C_SHT, short);
    HANDLE_INTEGER(_C_USHT, unsigned short);
    HANDLE_INTEGER(_C_INT, int);
    HANDLE_INTEGER(_C_UINT, unsigned int);
    HANDLE_INTEGER(_C_LNG, long);
    HANDLE_INTEGER(_C_ULNG, unsigned long);
    HANDLE_INTEGER(_C_LNG_LNG, long long);
    HANDLE_INTEGER(_C_ULNG_LNG, unsigned long long);

#undef HANDLE_INTEGER

    case _C_PTR:
        {
            void *ptr = *(void **) addr;
            // We simply record whether the pointer was NULL or not
            // (no serializing the pointee). But even that we do in
            // a weird way: instead of just storing a boolean, we
            // store either NULL or 0. Go figure.
            if (ptr == NULL) {
                _NSXPCSerializationAddNull(serializer);
            } else {
                _NSXPCSerializationAddInteger(serializer, 0);
            }
            break;
        }

    case _C_ARY_B:
        {
            const char *itemType;
            NSUInteger count = strtol(type + 1, (char **) &itemType, 10);
            NSUInteger itemSize;
            NSGetSizeAndAlignment(itemType, &itemSize, NULL);

            uintptr_t item = (uintptr_t) addr;
            for (NSUInteger i = 0; i < count; i++) {
                _NSXPCSerializationAddTypedObjCValuesToArray(
                    encoder,
                    serializer,
                    itemType,
                    (void *) item
                );
                item += itemSize;
            }

            break;
        }

    case _C_STRUCT_B:
        {
            uintptr_t item = (uintptr_t) addr;
            for (
                const char *itemType = strchr(type, '=') + 1, *nextItemType;
                itemType[0] != _C_STRUCT_E;
                itemType = nextItemType
            ) {
                NSUInteger size, alignment;
                nextItemType = NSGetSizeAndAlignment(
                    itemType,
                    &size,
                    &alignment
                );
                item = (item + alignment - 1) / alignment * alignment;
                _NSXPCSerializationAddTypedObjCValuesToArray(
                    encoder,
                    serializer,
                    itemType,
                    (void *) item
                );
                item += size;
            }
            break;
        }

    case _C_VOID:
        [NSException raise: NSGenericException
                    format: @"unencodable type: %s", type];
        break;

    case _C_UNDEF:
        _NSXPCSerializationAddNull(serializer);
        break;

    default:
        NSLog(@"Unimplemented type: %s", type);
        break;
    }
}

void _NSXPCSerializationDecodeTypedObjCValuesFromArray(
    NSXPCDecoder *decoder,
    struct NSXPCDeserializer *deserializer,
    const char *type,
    void *addr,
    BOOL unknown1,
    const struct NSXPCObject *containerObject,
    struct NSXPCObject *object,
    NSInvocation *invocation,
    NSSet *classes
) {
    type = stripQualifiersAndComments(type);

    switch (type[0]) {
    case _C_ID:
        {
            id obj = [decoder _decodeObjectOfClasses: classes
                                            atObject: object];
            *(id *) addr = obj;
            if (invocation) {
                [invocation _addAttachedObject: obj];
            } else {
                [obj retain];
            }
            break;
        }

    case _C_CLASS:
        {
            const char *className = _NSXPCSerializationASCIIStringForObject(
                deserializer,
                object
            );
            Class class = Nil;
            if (className != NULL) {
                class = objc_getClass(className);
            }
            *(Class *) addr = class;
            break;
        }

    case _C_SEL:
        {
            const char *selectorName = _NSXPCSerializationASCIIStringForObject(
                deserializer,
                object
            );
            SEL selector = (SEL) NULL;
            if (selectorName != NULL) {
                selector = sel_registerName(selectorName);
            }
            *(SEL *) addr = selector;
            break;
        }

    case _C_CHARPTR:
        {
            BOOL isNull = _NSXPCSerializationBoolForObject(
                 deserializer,
                 object
            );
            const char *str = NULL;
            if (!isNull) {
                object->offset = _NSXPCSerializationEndOffsetForObject(
                    deserializer,
                    object
                ) + 1;
                NSData *data = (NSData *) _NSXPCSerializationDataForObject(
                    deserializer,
                    object
                );
                if (invocation) {
                    str = [data bytes];
                    [invocation _addAttachedObject: data];
                } else {
                    str = malloc([data length]);
                    [data getBytes: str length: [data length]];
                }
            }
            *(const char **) addr = str;
            break;
        }

    case _C_BOOL:
        *(_Bool *) addr = _NSXPCSerializationBoolForObject(
            deserializer,
            object
        );
        break;

    case _C_FLT:
        *(float *) addr = _NSXPCSerializationFloatForObject(
            deserializer,
            object
        );
        break;

    case _C_DBL:
        *(double *) addr = _NSXPCSerializationDoubleForObject(
            deserializer,
            object
        );
        break;

#define HANDLE_INTEGER(_c_type, type) \
    case _c_type: \
        *(type *) addr = _NSXPCSerializationIntegerForObject( \
            deserializer, \
            object \
        ); \
        break;

    HANDLE_INTEGER(_C_CHR, char);
    HANDLE_INTEGER(_C_UCHR, unsigned char);
    HANDLE_INTEGER(_C_SHT, short);
    HANDLE_INTEGER(_C_USHT, unsigned short);
    HANDLE_INTEGER(_C_INT, int);
    HANDLE_INTEGER(_C_UINT, unsigned int);
    HANDLE_INTEGER(_C_LNG, long);
    HANDLE_INTEGER(_C_ULNG, unsigned long);
    HANDLE_INTEGER(_C_LNG_LNG, long long);
    HANDLE_INTEGER(_C_ULNG_LNG, unsigned long long);

#undef HANDLE_INTEGER

    case _C_PTR:
        {
            BOOL isNull = _NSXPCSerializationNullForObject(
                deserializer,
                object
            );
            if (isNull) {
                *(void **) addr = NULL;
            } else {
                // We haven't saved any information about the
                // pointee, so just fill it with a bunch of zero
                // bytes and hope for the better.
                NSUInteger pointeeSize;
                NSGetSizeAndAlignment(type + 1, &pointeeSize, NULL);
                NSMutableData *data =
                    [NSMutableData dataWithLength: pointeeSize];
                // FIXME: attach
                *(void **) addr = [data mutableBytes];
            }
            break;
        }

    case _C_ARY_B:
        {
            const char *itemType;
            NSUInteger count = strtol(type + 1, (char **) &itemType, 10);
            NSUInteger itemSize;
            NSGetSizeAndAlignment(itemType, &itemSize, NULL);

            uintptr_t item = (uintptr_t) addr;
            for (NSUInteger i = 0; i < count; i++) {
                _NSXPCSerializationDecodeTypedObjCValuesFromArray(
                    decoder,
                    deserializer,
                    itemType,
                    (void *) item,
                    unknown1,
                    containerObject,
                    object,
                    invocation,
                    classes
                );
                item += itemSize;
                // We want to leave object pointing to the start offset
                // of the last value we consume. Thus, we advance it to
                // point immediately after the consumed item, except when
                // processing the very last item.
                if (i < count - 1) {
                    object->offset = _NSXPCSerializationEndOffsetForObject(
                        deserializer,
                        object
                    ) + 1;
                }
            }

            break;
        }

    case _C_STRUCT_B:
        {
            uintptr_t item = (uintptr_t) addr;
            for (
                const char *itemType = strchr(type, '=') + 1, *nextItemType;
                itemType[0] != _C_STRUCT_E;
                itemType = nextItemType
            ) {
                NSUInteger size, alignment;
                nextItemType = NSGetSizeAndAlignment(
                    itemType,
                    &size,
                    &alignment
                );
                item = (item + alignment - 1) / alignment * alignment;
                _NSXPCSerializationDecodeTypedObjCValuesFromArray(
                    decoder,
                    deserializer,
                    itemType,
                    (void *) item,
                    NO,
                    containerObject,
                    object,
                    invocation,
                    classes
                );
                item += size;
                // Same as above.
                if (nextItemType[0] != _C_STRUCT_E) {
                    object->offset = _NSXPCSerializationEndOffsetForObject(
                        deserializer,
                        object
                    ) + 1;
                }
            }
            break;
        }

    case _C_VOID:
        [NSException raise: NSGenericException
                    format: @"undecodable type: %s", type];
        break;

    case _C_UNDEF:
        break;

    default:
        NSLog(@"Unimplemented type: %s", type);
        break;
    }
}

static BOOL isBlockArgumentType(const char *type) {
    type = stripQualifiersAndComments(type);
    return type[0] == '@' && type[1] == '?';
}

void _NSXPCSerializationAddInvocationArgumentsArray(
    NSInvocation *invocation,
    NSMethodSignature *signature,
    NSXPCEncoder *encoder,
    struct NSXPCSerializer *serializer,
    bool isReply
) {
    _NSXPCSerializationStartArrayWrite(serializer);

    for (CFIndex index = isReply ? 1 : 2; index < [signature numberOfArguments]; index++) {
        NSMethodType *arg = [signature _argInfo: index + 1];
        if (!isReply && isBlockArgumentType(arg->type)) {
            // Reply block slots are signaled via ExpectsReply/replysig, not serialized on the wire.
            continue;
        }
        // The public accessor, since an argument need not be contiguous in the invocation's frame.
        NSUInteger size;
        NSGetSizeAndAlignment(arg->type, &size, NULL);
        NSMutableData *value = [NSMutableData dataWithLength: size];
        [invocation getArgument: [value mutableBytes] atIndex: index];
        _NSXPCSerializationAddTypedObjCValuesToArray(
            encoder,
            serializer,
            arg->type,
            [value mutableBytes]
        );
    }

    _NSXPCSerializationEndArrayWrite(serializer);
}

void _NSXPCSerializationDecodeInvocationArgumentArray(
    NSInvocation *invocation,
    NSMethodSignature *signature,
    NSXPCDecoder *decoder,
    struct NSXPCDeserializer *deserializer,
    const struct NSXPCObject *object,
    NSArray<NSSet *> *classesForArguments,
    bool isReply
) {
    unsigned char marker = 0;
    if (!_NSXPCSerializationTypeOfObject(deserializer, (struct NSXPCObject *)object, &marker) || marker != NSXPC_ARRAY) {
        [NSException raise: NSInvalidArgumentException
                    format: @"Expected argument array"];
    }

    NSUInteger numberOfArguments = [signature numberOfArguments];
    NSUInteger startIndex = isReply ? 1 : 2;
    NSUInteger nonBlockCount = 0;
    for (NSUInteger i = startIndex; i < numberOfArguments; i++) {
        NSMethodType *arg = [signature _argInfo: i + 1];
        if (isReply || !isBlockArgumentType(arg->type)) {
            nonBlockCount++;
        }
    }

    __block NSUInteger wireCount = 0;
    _NSXPCSerializationIterateArrayObject(
        deserializer,
        object,
        ^Boolean(struct NSXPCObject *item) {
            wireCount++;
            return YES;
        }
    );

    // Apple's wire payload omits @? reply block arguments; legacy peers may still send an explicit NSXPC_NULL slot.
    BOOL skipBlockSlots = (!isReply && wireCount == nonBlockCount && nonBlockCount < numberOfArguments - startIndex);
    __block CFIndex index = startIndex;

    _NSXPCSerializationIterateArrayObject(
        deserializer,
        object,
        ^Boolean(struct NSXPCObject *item) {
            while (skipBlockSlots && index < numberOfArguments && isBlockArgumentType([signature _argInfo: index + 1]->type)) {
                index++;
            }
            if (index >= numberOfArguments) {
                [NSException raise: NSInvalidArgumentException
                            format: @"Too many arguments: "
                                     "expected %lu",
                                     (unsigned long) numberOfArguments];
            }
            NSMethodType *arg = [signature _argInfo: index + 1];
            if (!isReply && isBlockArgumentType(arg->type)) {
                if (!_NSXPCSerializationNullForObject(deserializer, item)) {
                    [NSException raise: NSInvalidArgumentException
                                format: @"Expected null placeholder for reply block argument"];
                }
                index++;
                return YES;
            }
            NSSet *classes = nil;
            if (index - startIndex < [classesForArguments count]) {
                classes = classesForArguments[index - startIndex];
            }
            NSUInteger size;
            NSGetSizeAndAlignment(arg->type, &size, NULL);
            NSMutableData *value = [NSMutableData dataWithLength: size];
            _NSXPCSerializationDecodeTypedObjCValuesFromArray(
                decoder,
                deserializer,
                arg->type,
                [value mutableBytes],
                NO,
                object,
                item,
                invocation,
                classes
            );
            [invocation setArgument: [value mutableBytes] atIndex: index];
            index++;
            return YES;
        }
    );
    while (skipBlockSlots && index < numberOfArguments && isBlockArgumentType([signature _argInfo: index + 1]->type)) {
        index++;
    }
    if (index < numberOfArguments) {
        [NSException raise: NSInvalidArgumentException
                    format: @"Not enough arguments"];
    }
}
