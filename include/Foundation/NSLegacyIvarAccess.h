/*
 This file is part of Darling.

 Copyright (C) 2026 Lubos Dolezel

 Darling is free software: you can redistribute it and/or modify
 it under the terms of the GNU General Public License as published by
 the Free Software Foundation, either version 3 of the License, or
 (at your option) any later version.

 Darling is distributed in the hope that it will be useful,
 but WITHOUT ANY WARRANTY; without even the implied warranty of
 MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 GNU General Public License for more details.

 You should have received a copy of the GNU General Public License
 along with Darling.  If not, see <http://www.gnu.org/licenses/>.
*/

// Accessors for the classes declared with <Foundation/NSLegacyIvarLayout.h>,
// which documents them. For the frameworks' own sources only.

#ifndef NS_LEGACY_IVAR_ACCESS_H
#define NS_LEGACY_IVAR_ACCESS_H

#import <Foundation/NSLegacyIvarLayout.h>

#if !__OBJC2__

#include <CoreFoundation/CFData.h>
#import <objc/runtime.h>
#include <stdlib.h>
#include <string.h>

// The accessors are only used by the frameworks' own (manual reference counting)
// sources; ARC code that includes the AppKit headers needs only the
// declaration macros above.
#if !__has_feature(objc_arc)
// The first use of an object's extras may happen on two threads at once, and
// both must end up with the same block: the pointer is published with a
// compare-and-swap (the loser frees its block and uses the winner's), and the
// side storage is created under the object's @synchronized lock. The fast path
// for an existing block is a single acquire load (a plain load on x86) or the
// association lookup.
static inline void *_NSExtraIvarsPointer(void **slot, size_t size) {
    void *block = __atomic_load_n(slot, __ATOMIC_ACQUIRE);
    if (__builtin_expect(block == NULL, 0)) {
        void *fresh = calloc(1, size);
        // on failure block is set to the pointer another thread stored first
        if (__atomic_compare_exchange_n(slot, &block, fresh, 0,
                                        __ATOMIC_ACQ_REL, __ATOMIC_ACQUIRE))
            block = fresh;
        else
            free(fresh);
    }
    return block;
}

// (the object is passed as a plain pointer: callers may have a variable named id)
static inline void *_NSExtraIvarsSide(const void *pointer, SEL key, size_t size) {
    id object = (id) pointer;
    CFMutableDataRef storage = (CFMutableDataRef) objc_getAssociatedObject(object, (const void *) key);
    if (__builtin_expect(storage == NULL, 0)) {
        @synchronized(object) {
            storage = (CFMutableDataRef) objc_getAssociatedObject(object, (const void *) key);
            if (storage == NULL) {
                storage = CFDataCreateMutable(NULL, 0);
                CFDataSetLength(storage, size); // zero-filled
                objc_setAssociatedObject(object, (const void *) key, (id) storage,
                                         OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                CFRelease(storage);
            }
        }
    }
    return CFDataGetMutableBytePtr(storage);
}

static inline BOOL _NSExtraIvarsSideExists(const void *pointer, SEL key) {
    id object = (id) pointer;
    return objc_getAssociatedObject(object, (const void *) key) != nil;
}

static inline void _NSExtraIvarsUnshare(void **slot, size_t size) {
    void *shared = *slot;
    *slot = NULL;
    if (shared != NULL) {
        *slot = malloc(size);
        memcpy(*slot, shared, size);
    }
}

#endif

// _NS_SIDE_<cls> is defined as "0, 1," by a class with side storage, so the
// second of the arguments below is 1 for it and 0 for any other class.
#define _NS_SIDE_SECOND(a, b, ...) b
#define _NS_SIDE_PROBE(...) _NS_SIDE_SECOND(__VA_ARGS__)
#define _NS_EXTRA_IS_SIDE(cls) _NS_SIDE_PROBE(_NS_SIDE_##cls, 0, 0)
#define _NS_EXTRA_SLOT_0(cls, obj) ((void **) &((cls *) (obj))->_##cls##Extra)
// never evaluated: side storage has no pointer; only has to compile
#define _NS_EXTRA_SLOT_1(cls, obj) ((void **) (obj))
#define _NS_EXTRA_SLOT_PASTE(side, cls, obj) _NS_EXTRA_SLOT_##side(cls, obj)
// the extra level expands the side argument before it is pasted
#define _NS_EXTRA_SLOT_PICK(side, cls, obj) _NS_EXTRA_SLOT_PASTE(side, cls, obj)
#define _NS_EXTRA_SLOT(cls, obj)                                               \
    _NS_EXTRA_SLOT_PICK(_NS_EXTRA_IS_SIDE(cls), cls, obj)
#define _NS_EXTRA_KEY(cls) @selector(cls##ExtraIvars)

#define NS_EXTRA(cls, obj)                                                     \
    ((struct cls##ExtraIvars *) __builtin_choose_expr(                         \
            _NS_EXTRA_IS_SIDE(cls),                                            \
            _NSExtraIvarsSide((const void *) (obj), _NS_EXTRA_KEY(cls),                  \
                              sizeof(struct cls##ExtraIvars)),                 \
            _NSExtraIvarsPointer(_NS_EXTRA_SLOT(cls, obj),                     \
                                 sizeof(struct cls##ExtraIvars))))

// whether the extras were ever touched (for -dealloc: don't create them there)
#define NS_EXTRA_ALLOCATED(cls, obj)                                           \
    (_NS_EXTRA_IS_SIDE(cls)                                                    \
             ? _NSExtraIvarsSideExists((const void *) (obj), _NS_EXTRA_KEY(cls))       \
             : *_NS_EXTRA_SLOT(cls, obj) != NULL)

// side storage goes away with the object's associations
#define NS_EXTRA_FREE(cls, obj)                                                \
    do {                                                                       \
        if (!_NS_EXTRA_IS_SIDE(cls)) {                                         \
            free(*_NS_EXTRA_SLOT(cls, obj));                                   \
            *_NS_EXTRA_SLOT(cls, obj) = NULL;                                  \
        }                                                                      \
    } while (0)

// NSCopyObject() copies the pointer (shared block) but not the side storage
#define NS_EXTRA_COPY(cls, dst, src)                                           \
    do {                                                                       \
        if (_NS_EXTRA_IS_SIDE(cls))                                            \
            memcpy(NS_EXTRA(cls, dst), NS_EXTRA(cls, src),                     \
                   sizeof(struct cls##ExtraIvars));                            \
        else                                                                   \
            _NSExtraIvarsUnshare(_NS_EXTRA_SLOT(cls, dst),                     \
                                 sizeof(struct cls##ExtraIvars));              \
    } while (0)

// for a class without a -dealloc of its own
#define NS_EXTRA_DEALLOC(cls)                                                  \
    -(void) dealloc {                                                          \
        NS_EXTRA_FREE(cls, self);                                              \
        [super dealloc];                                                       \
    }

// All properties using these macros are atomic (the default) in their
// declarations. Preserve that contract on the fragile ABI too. Retain a
// getter's result while holding the lock; release replaced values outside it.
// The object's final release/copy still requires the caller's lifetime rules.
// setter is written with its colon, e.g. setTag:
#define NS_EXTRA_SYNTHESIZE_ASSIGN(cls, prop, ivar, type, getter, setter)       \
    -(type) getter {                                                          \
        @synchronized(self) {                                                \
            return NS_EXTRA(cls, self)->ivar;                                 \
        }                                                                     \
    }                                                                         \
    -(void) setter(type) value {                                              \
        @synchronized(self) {                                                \
            NS_EXTRA(cls, self)->ivar = value;                                \
        }                                                                     \
    }
// a readonly property gets no setter
#define NS_EXTRA_SYNTHESIZE_READONLY_ASSIGN(cls, prop, ivar, type, getter)      \
    -(type) getter {                                                           \
        @synchronized(self) {                                                  \
            return NS_EXTRA(cls, self)->ivar;                                  \
        }                                                                      \
    }
#define _NS_EXTRA_OBJECT_GETTER(cls, ivar, type, getter)                       \
    -(type) getter {                                                          \
        type value;                                                           \
        @synchronized(self) {                                                \
            value = [NS_EXTRA(cls, self)->ivar retain];                       \
        }                                                                     \
        return [value autorelease];                                           \
    }
#define _NS_EXTRA_OBJECT_SETTER(cls, ivar, type, setter, acquire)              \
    -(void) setter(type) value {                                              \
        type owned = [value acquire];                                         \
        type old;                                                             \
        @synchronized(self) {                                                \
            old = NS_EXTRA(cls, self)->ivar;                                  \
            NS_EXTRA(cls, self)->ivar = owned;                                \
        }                                                                     \
        [old release];                                                        \
    }
#define NS_EXTRA_SYNTHESIZE_READONLY_OBJECT(cls, prop, ivar, type, getter)      \
    _NS_EXTRA_OBJECT_GETTER(cls, ivar, type, getter)
#define NS_EXTRA_SYNTHESIZE_RETAIN(cls, prop, ivar, type, getter, setter)       \
    _NS_EXTRA_OBJECT_GETTER(cls, ivar, type, getter)                            \
    _NS_EXTRA_OBJECT_SETTER(cls, ivar, type, setter, retain)
#define NS_EXTRA_SYNTHESIZE_COPY(cls, prop, ivar, type, getter, setter)         \
    _NS_EXTRA_OBJECT_GETTER(cls, ivar, type, getter)                            \
    _NS_EXTRA_OBJECT_SETTER(cls, ivar, type, setter, copy)

#else // non-fragile ABI: plain ivars

#define NS_EXTRA(cls, obj) ((cls *) (obj))
#define NS_EXTRA_FREE(cls, obj) do { } while (0)
#define NS_EXTRA_COPY(cls, dst, src) do { } while (0)
#define NS_EXTRA_DEALLOC(cls)
#define NS_EXTRA_ALLOCATED(cls, obj) 1
#define NS_EXTRA_SYNTHESIZE_ASSIGN(cls, prop, ivar, type, getter, setter)      \
    @synthesize prop = ivar;
#define NS_EXTRA_SYNTHESIZE_RETAIN(cls, prop, ivar, type, getter, setter)      \
    @synthesize prop = ivar;
#define NS_EXTRA_SYNTHESIZE_COPY(cls, prop, ivar, type, getter, setter)        \
    @synthesize prop = ivar;
#define NS_EXTRA_SYNTHESIZE_READONLY_ASSIGN(cls, prop, ivar, type, getter)     \
    @synthesize prop = ivar;
#define NS_EXTRA_SYNTHESIZE_READONLY_OBJECT(cls, prop, ivar, type, getter)     \
    @synthesize prop = ivar;

#endif

#endif
