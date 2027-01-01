//
//  NSPointerArray.m
//  Foundation
//
//  Copyright (c) 2014 Apportable. All rights reserved.
//

#import <Foundation/NSPointerArray.h>
#import <Foundation/NSCoder.h>
#import "NSPointerFunctionsArchiving.h"
#import "NSPointerFunctionsInternal.h"
#include <stdint.h>

extern id objc_loadWeakRetained(id *location);

CF_PRIVATE
@interface NSConcretePointerArray : NSPointerArray
#if !__OBJC2__
// On the legacy ABI an NSPointerArray is only its isa pointer, so that an
// application's subclass of it has the offsets it was compiled with.
{
    struct NSSlice slice;
    NSUInteger count;
    NSUInteger capacity;
    NSUInteger options;
    NSUInteger mutations;
    BOOL needsCompaction;
}
#endif
@end

#define NSPointerArraySubclassResponsibility() [NSException raise:@"NSPointerFunctionsAbstractImplementationError" format:@"%s is a subclass responsibility", sel_getName(_cmd)];

@implementation NSPointerArray

+ (BOOL)supportsSecureCoding
{
    return YES;
}

+ (id)allocWithZone:(NSZone *)zone
{
    return NSAllocateObject([NSConcretePointerArray class], 0, NSDefaultMallocZone());
}

+ (id)pointerArrayWithOptions:(NSPointerFunctionsOptions)options
{
    return [[[self alloc] initWithOptions:options] autorelease];
}

+ (id)pointerArrayWithPointerFunctions:(NSPointerFunctions *)functions
{
    return [[[self alloc] initWithPointerFunctions:functions] autorelease];
}

+ (id)pointerArrayWithStrongObjects
{
    return [[[NSConcretePointerArray alloc] init] autorelease];
}

+ (id)pointerArrayWithWeakObjects
{
    return [[[NSConcretePointerArray alloc] initWithOptions:NSPointerFunctionsZeroingWeakMemory] autorelease];
}

- (id)initWithOptions:(NSPointerFunctionsOptions)options
{
    [self release];
    NSPointerArraySubclassResponsibility();
    return nil;
}

- (id)init
{
    [self release];
    NSPointerArraySubclassResponsibility();
    return nil;
}

- (id)initWithPointerFunctions:(NSPointerFunctions *)functions
{
    [self release];
    NSPointerArraySubclassResponsibility();
    return nil;
}

- (id)initWithCoder:(NSCoder *)coder
{
    [self release];
    return [[NSConcretePointerArray alloc] initWithCoder:coder];
}

- (NSPointerFunctions *)pointerFunctions
{
    NSPointerArraySubclassResponsibility();
    return nil;
}

- (void *)pointerAtIndex:(NSUInteger)index
{
    NSPointerArraySubclassResponsibility();
    return NULL;
}

- (void)addPointer:(void *)pointer
{
    NSPointerArraySubclassResponsibility();
}

- (void)removePointerAtIndex:(NSUInteger)index
{
    NSPointerArraySubclassResponsibility();
}

- (void)insertPointer:(void *)item atIndex:(NSUInteger)index
{
    NSPointerArraySubclassResponsibility();
}

- (void)replacePointerAtIndex:(NSUInteger)index withPointer:(void *)item
{
    NSPointerArraySubclassResponsibility();
}

- (void)compact
{
    NSPointerArraySubclassResponsibility();
}

- (NSUInteger)count
{
    NSPointerArraySubclassResponsibility();
    return 0;
}

- (void)setCount:(NSUInteger)count
{
    NSPointerArraySubclassResponsibility();
}

- (id)copyWithZone:(NSZone *)zone
{
    NSPointerArraySubclassResponsibility();
    return nil;
}

@end

@implementation NSPointerArray (NSPointerArrayConveniences)

+ (id)strongObjectsPointerArray
{
    return [[[NSConcretePointerArray alloc] init] autorelease];
}

+ (id)weakObjectsPointerArray
{
    return [[[NSConcretePointerArray alloc] initWithOptions:NSPointerFunctionsWeakMemory] autorelease];
}

- (NSArray *)allObjects
{
    NSMutableArray *objects = [[NSMutableArray alloc] init];
    for (id object in self)
    {
        if (object != nil)
        {
            [objects addObject:object];
        }
    }
    return [objects autorelease];
}

@end

@implementation NSConcretePointerArray

+ (BOOL)supportsSecureCoding
{
    return YES;
}

static inline BOOL NSPointerArrayRangeCheck(NSUInteger index, NSUInteger count, NSString * const exceptionName)
{
    if (index >= count)
    {
        [NSException raise:exceptionName format:@"%lu is out of range of array", (unsigned long)index];
        return NO;
    }
    return YES;
}

static inline void *acquire(void *ptr, struct NSSlice *slice)
{
    if (ptr != NULL && slice->acquireFunction != NULL)
    {
        return slice->acquireFunction(ptr, slice->sizeFunction, slice->shouldCopyIn);
    }
    return ptr;
}

static inline void *readSlotInternal(struct NSSlice *slice, void **slot, BOOL *retainedOut)
{
    if (slice->usesWeak)
    {
        if (*slot == NULL)
        {
            *retainedOut = NO;
            return NULL;
        }
        id obj = objc_loadWeakRetained((id *)slot);
        *retainedOut = (obj != nil);
        return (void *)obj;
    }
    *retainedOut = NO;
    return slice->readAt(slot, NULL);
}

static inline void releaseSlotInternal(void *item, BOOL retained)
{
    if (retained)
    {
        [(id)item release];
    }
}

static inline void emptyAtIndex(struct NSSlice *slice, NSUInteger index)
{
    void **ptr = slice->items + index;
    void *item = (slice->relinquishFunction != NULL) ? slice->readAt(ptr, NULL) : NULL;
    slice->clearAt(ptr);
    if (item != NULL && slice->relinquishFunction != NULL)
    {
        slice->relinquishFunction(item, slice->sizeFunction);
    }
}

static inline BOOL allocate(struct NSSlice *slice, size_t count)
{
    if (count > SIZE_MAX / sizeof(void *))
    {
        return NO;
    }
    slice->items = slice->allocateFunction(count);
    return slice->items != NULL;
}

static inline NSConcretePointerArray *sharedInitialization(NSConcretePointerArray *pa)
{
    pa->capacity = 16;
    pa->mutations = 0;
    pa->needsCompaction = NO;

    [NSConcretePointerFunctions initializeBackingStore:&pa->slice sentinel:NO compactable:YES];

    if (!allocate(&pa->slice, pa->capacity))
    {
        [pa release];
        [NSException raise:NSMallocException format:@"Could not allocate buffer in NSPointerArray"];
        return nil;
    }

    return pa;
}

- (Class)classForCoder
{
    return [NSPointerArray self];
}

- (id)init
{
    return [self initWithOptions:NSPointerFunctionsStrongMemory];
}

- (id)initWithOptions:(NSPointerFunctionsOptions)opts
{
    options = opts;

    if (![NSConcretePointerFunctions initializeSlice:&slice withOptions:options])
    {
        [self release];
        [NSException raise:NSInternalInconsistencyException
                    format:@"Invalid set of options to initialize an NSPointerArray: %lx", (unsigned long)opts];
        return nil;
    }

    return sharedInitialization(self);
}

- (id)initWithPointerFunctions:(NSPointerFunctions *)pointerFunctions
{
    options = -1;

    slice = ((NSConcretePointerFunctions *)pointerFunctions)->slice;

    return sharedInitialization(self);
}

- (void)dealloc
{
    if (slice.items != NULL)
    {
        for (NSUInteger index = 0; index < count; index++)
        {
            emptyAtIndex(&slice, index);
        }
        if (slice.freeFunction != NULL)
        {
            slice.freeFunction(slice.items, capacity);
        }
        slice.items = NULL;
    }
    [super dealloc];
}

- (BOOL)isEqual:(id)other
{
    if (self == other)
    {
        return YES;
    }

    if (![other isKindOfClass:[NSPointerArray class]])
    {
        return NO;
    }

    if (count != [other count])
    {
        return NO;
    }

    for (NSUInteger index = 0; index < count; index++)
    {
        if (!slice.isEqualFunction(slice.readAt(slice.items + index, NULL), [other pointerAtIndex:index], slice.sizeFunction))
        {
            return NO;
        }
    }

    return YES;
}

- (NSUInteger)hash
{
    if (slice.usesWeak)
    {
        return (NSUInteger)self;
    }
    else
    {
        return count;
    }
}

- (id)copyWithZone:(NSZone *)zone
{
    NSConcretePointerArray *array = [[NSConcretePointerArray alloc] initWithPointerFunctions:[self pointerFunctions]];
    for (NSUInteger index = 0; index < count; index++)
    {
        [array addPointer:slice.readAt(slice.items + index, NULL)];
    }
    array->options = options;
    return array;
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    if (!NSPointerFunctionsOptionsAreArchivable(options))
    {
        [NSException raise:NSInvalidArgumentException format:@"NSPointerArray has invalid options for encoding"];
    }
    BOOL weak = NSPointerFunctionsOptionsAreWeak(options);
    int archivedOptions = (int)options;
    int archivedCount = (int)count;
    [coder encodeValueOfObjCType:"i" at:&archivedOptions];
    [coder encodeValueOfObjCType:"i" at:&archivedCount];
    for (NSUInteger index = 0; index < count; index++)
    {
        id obj = slice.readAt(slice.items + index, NULL);
        [coder encodeObject:(weak && obj != nil) ? NSPointerFunctionsWeakMemberPlaceholder : obj];
    }
    [coder encodeObject:nil];
}

- (id)initWithCoder:(NSCoder *)decoder
{
    int opts = -1;
    int num = -1;
    [decoder decodeValueOfObjCType:"i" at:&opts];
    [decoder decodeValueOfObjCType:"i" at:&num];
    if (num < 0 || !NSPointerFunctionsOptionsAreArchivable((NSPointerFunctionsOptions)opts))
    {
        [self release];
        return nil;
    }
    BOOL weak = NSPointerFunctionsOptionsAreWeak((NSPointerFunctionsOptions)opts);
    self = [self initWithOptions:(NSPointerFunctionsOptions)opts];
    if (self != nil)
    {
        for (int idx = 0; idx < num; idx++)
        {
            id obj = [decoder decodeObject];
            [self addPointer:weak ? NULL : obj];
        }
    }
    return self;
}

- (void)setCount:(NSUInteger)num
{
    if (num > capacity)
    {
        [self arrayGrow:num];
    }

    // Slots at or above count are always clear, so growing only moves count.
    for (NSUInteger index = num; index < count; index++)
    {
        emptyAtIndex(&slice, index);
    }

    if (num > count)
    {
        needsCompaction = YES;
    }
    count = num;
    mutations++;
}

- (NSUInteger)count
{
    return count;
}

static inline NSUInteger nextGrowthCapacity(NSUInteger current)
{
    if (current < 16)
    {
        return 16;
    }
    if (current >= NSUIntegerMax / 2)
    {
        return NSUIntegerMax;
    }
    return current * 2;
}

- (void)compact
{
    if (!needsCompaction && !slice.usesWeak)
    {
        return;
    }

    NSUInteger storeIdx = 0;
    for (NSUInteger readIdx = 0; readIdx < count; readIdx++)
    {
        BOOL retained = NO;
        void *item = readSlotInternal(&slice, slice.items + readIdx, &retained);
        if (item != NULL)
        {
            if (storeIdx != readIdx)
            {
                slice.storeAt(slice.items, item, storeIdx);
                slice.clearAt(slice.items + readIdx);
            }
            storeIdx++;
        }
        else
        {
            slice.clearAt(slice.items + readIdx);
        }
        releaseSlotInternal(item, retained);
    }
    needsCompaction = NO;
    if (storeIdx != count)
    {
        count = storeIdx;
        mutations++;
    }
}

- (void)replacePointerAtIndex:(NSUInteger)index withPointer:(void *)ptr
{
    if (!NSPointerArrayRangeCheck(index, count, NSInvalidArgumentException))
    {
        return;
    }

    void *acquired = acquire(ptr, &slice);
    void **slot = slice.items + index;
    void *oldItem = (slice.relinquishFunction != NULL) ? slice.readAt(slot, NULL) : NULL;
    slice.clearAt(slot);
    slice.storeAt(slice.items, acquired, index);

    if (acquired == NULL)
    {
        needsCompaction = YES;
    }

    mutations++;

    if (oldItem != NULL && slice.relinquishFunction != NULL)
    {
        slice.relinquishFunction(oldItem, slice.sizeFunction);
    }
}

- (void)insertPointer:(void *)ptr atIndex:(NSUInteger)index
{
    if (!NSPointerArrayRangeCheck(index, count + 1, NSInvalidArgumentException))
    {
        return;
    }
    if (count + 1 > capacity)
    {
        [self arrayGrow:nextGrowthCapacity(capacity)];
    }

    void *acquired = acquire(ptr, &slice);

    for (NSUInteger idx = count; idx > index; idx--)
    {
        BOOL retained = NO;
        void *item = readSlotInternal(&slice, slice.items + idx - 1, &retained);
        slice.storeAt(slice.items, item, idx);
        slice.clearAt(slice.items + idx - 1);
        releaseSlotInternal(item, retained);
    }
    slice.storeAt(slice.items, acquired, index);

    if (acquired == NULL)
    {
        needsCompaction = YES;
    }

    count++;
    mutations++;
}

- (void)removePointerAtIndex:(NSUInteger)index
{
    if (!NSPointerArrayRangeCheck(index, count, NSInvalidArgumentException))
    {
        return;
    }

    void **slot = slice.items + index;
    void *oldItem = (slice.relinquishFunction != NULL) ? slice.readAt(slot, NULL) : NULL;
    slice.clearAt(slot);

    for (NSUInteger idx = index; idx + 1 < count; idx++)
    {
        BOOL retained = NO;
        void *item = readSlotInternal(&slice, slice.items + idx + 1, &retained);
        slice.storeAt(slice.items, item, idx);
        slice.clearAt(slice.items + idx + 1);
        releaseSlotInternal(item, retained);
    }

    count--;
    mutations++;

    if (oldItem != NULL && slice.relinquishFunction != NULL)
    {
        slice.relinquishFunction(oldItem, slice.sizeFunction);
    }
}

- (void)addPointer:(void *)ptr
{
    if (count + 1 > capacity)
    {
        [self arrayGrow:nextGrowthCapacity(capacity)];
    }
    void *acquired = acquire(ptr, &slice);
    slice.storeAt(slice.items, acquired, count);

    if (acquired == NULL)
    {
        needsCompaction = YES;
    }

    count++;
    mutations++;
}

- (void *)pointerAtIndex:(NSUInteger)index
{
    if (!NSPointerArrayRangeCheck(index, count, NSRangeException))
    {
        return NULL;
    }
    return slice.readAt(slice.items + index, NULL);
}

- (void)arrayGrow:(NSUInteger)newCapacity
{
    if (newCapacity > SIZE_MAX / sizeof(void *))
    {
        [NSException raise:NSMallocException format:@"Could not allocate buffer in NSPointerArray"];
        return;
    }

    void **newItems = slice.allocateFunction(newCapacity);
    if (newItems == NULL)
    {
        [NSException raise:NSMallocException format:@"Could not allocate buffer in NSPointerArray"];
        return;
    }

    void **oldItems = slice.items;
    for (NSUInteger idx = 0; idx < count; idx++)
    {
        BOOL retained = NO;
        void *item = readSlotInternal(&slice, oldItems + idx, &retained);
        slice.storeAt(newItems, item, idx);
        releaseSlotInternal(item, retained);
    }

    slice.items = newItems;
    NSUInteger oldCapacity = capacity;
    capacity = newCapacity;
    slice.freeFunction(oldItems, oldCapacity);
}

- (NSPointerFunctions *)pointerFunctions
{
    NSConcretePointerFunctions *funcs = [NSConcretePointerFunctions alloc];
    memcpy(&funcs->slice, &slice, sizeof(struct NSSlice));
    [funcs _setBarriersFromSlice];
    return [funcs autorelease];
}


- (NSUInteger)countByEnumeratingWithState:(NSFastEnumerationState *)state objects:(id __unsafe_unretained [])buffer count:(NSUInteger)len
{
    if (state->state == count)
    {
        return 0;
    }

    NSUInteger num = 0;
    NSUInteger curr = state->state;
    while (num < len && curr < count)
    {
        buffer[num] = slice.readAt(slice.items + curr, NULL);
        num++;
        curr++;
    }
    state->state = curr;
    state->itemsPtr = buffer;
    if (state->mutationsPtr == NULL)
    {
        state->mutationsPtr = (unsigned long *)&mutations;
    }

    return num;
}

@end
