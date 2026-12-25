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

// Instance layout of framework classes (Foundation, AppKit and others) on the legacy (fragile) Objective-C ABI.
//
// On the legacy ABI (i386, ppc: !__OBJC2__) an application's subclass of a
// framework class is compiled against Apple's instance layout: its own ivars sit
// at offsets fixed at compile time, right after Apple's instance size, and
// code in the subclass may read Apple's @protected ivars at their offsets.
// So on that ABI each affected class declares exactly Apple's footprint:
//   - ivars that Apple declared and that we keep, at Apple's offsets;
//   - NS_LEGACY_IVAR_PAD() where Apple has state we don't keep;
//   - all other state in an "extra ivars" struct, reached through a single
//     pointer ivar (NS_EXTRA_IVARS_END) allocated on first use and freed in
//     -dealloc, or, for a class whose Apple footprint has no room left for a
//     pointer, kept in storage associated with the object (NS_SIDE_IVARS_END,
//     which declares no instance variable at all).
// On the non-fragile ABI (x86_64, arm64) every macro here expands to plain
// ivars and plain ivar accesses: no indirection and no extra allocation.
//
// Declaring (inside the class's ivar block, always last in it):
//     NS_EXTRA_IVARS_BEGIN(NSView)
//         NSMenu *_menu;
//     NS_EXTRA_IVARS_END(NSView)        // or NS_SIDE_IVARS_END(NSView)
// A class that ends its block with NS_SIDE_IVARS_END also has to say so to the
// accessor macros, with this line in its header before the @interface:
//     #define _NS_SIDE_NSView 0, 1,
// (NS_SIDE_IVARS_END cannot define a macro; a class missing the line fails to
// compile at its first NS_EXTRA use.) The extras of such a class are not an
// instance variable because the runtime lists every instance variable, and a
// zero-sized one sitting at the end of the class would look to the fragile
// superclass check (OBJC_DEBUG_FRAGILE_SUPERCLASSES) like an overlap with the
// first instance variable of every subclass.
// Accessing, the same in source on both ABIs:
//     NS_EXTRA(NSView, self)->_menu, NS_EXTRA(NSView, otherView)->_menu
// NS_EXTRA_ALLOCATED(NSView, self) tells whether the extras exist yet, so
// -dealloc can skip releasing fields of a never-used struct.
// Lifetime: NS_EXTRA_FREE(NSView, self) right before [super dealloc], or
// NS_EXTRA_DEALLOC(NSView) in a class without -dealloc;
// NS_EXTRA_COPY(NSView, copy, self) right after NSCopyObject() or
// [super copyWithZone:], before the copy's extras are touched.
// @synthesize of an extra: NS_EXTRA_SYNTHESIZE_ASSIGN/RETAIN/COPY.
//
// Creating the extras on first use is thread-safe (two threads touching a
// fresh object at once share one block); using the extras afterwards is as
// thread-safe as using the plain ivars was.
//
// This header only declares layout and needs nothing else, so that public
// headers can use it. The frameworks' own sources import
// <Foundation/NSLegacyIvarAccess.h> for the accessors. Applications are compiled
// against Apple's headers and never see either.
//
// Never add an ivar outside the extra struct to such a class: the class
// comment states the instance size the legacy ABI requires.

#ifndef NS_LEGACY_IVAR_LAYOUT_H
#define NS_LEGACY_IVAR_LAYOUT_H

#if !__OBJC2__

#define NS_LEGACY_IVAR_PAD(name, bytes) unsigned char name[bytes];

// BEGIN switches to @public, so the extras must close the ivar block. The ';'
// is for GCC's Objective-C++ (ppc), which rejects one visibility keyword right
// after another.
#define NS_EXTRA_IVARS_BEGIN(cls)                                              \
  ;                                                                            \
  @public                                                                      \
    struct cls##ExtraIvars {
#define NS_EXTRA_IVARS_END(cls)                                                \
    }                                                                          \
    *_##cls##Extra;
#define NS_SIDE_IVARS_END(cls)                                                 \
    };
// For a class whose Apple footprint has no room of its own for the pointer to
// the extras, but whose superclass has a spare word (Apple's NSText keeps one
// for NSTextView): the superclass declares the pointer with
// NS_EXTRA_SLOT_FOR_SUBCLASS(NSTextView), the subclass ends its (otherwise
// ordinary) extras with NS_EXTRA_IVARS_END_IN_SUPER and uses NS_EXTRA,
// NS_EXTRA_FREE and NS_EXTRA_COPY as any class with a pointer of its own.
#define NS_EXTRA_SLOT_FOR_SUBCLASS(sub)                                        \
  ;                                                                            \
  @public                                                                      \
    struct sub##ExtraIvars *_##sub##Extra;
#define NS_EXTRA_IVARS_END_IN_SUPER(cls)                                       \
    };

#else // non-fragile ABI: plain ivars

#define NS_LEGACY_IVAR_PAD(name, bytes)
#define NS_EXTRA_IVARS_BEGIN(cls)
#define NS_EXTRA_IVARS_END(cls)
#define NS_SIDE_IVARS_END(cls)
#define NS_EXTRA_SLOT_FOR_SUBCLASS(sub)
#define NS_EXTRA_IVARS_END_IN_SUPER(cls)

#endif

#endif
