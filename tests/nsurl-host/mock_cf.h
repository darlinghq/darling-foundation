// SPDX-License-Identifier: GPL-3.0-or-later
#ifndef NSURL_HOST_MOCK_CF_H
#define NSURL_HOST_MOCK_CF_H

CFAllocatorRef CFGetAllocator(CFTypeRef cf);
CFTypeRef CFRetain(CFTypeRef cf);
void CFRelease(CFTypeRef cf);
Boolean CFEqual(CFTypeRef a, CFTypeRef b);
NSUInteger CFHash(CFTypeRef cf);
CFTypeID CFURLGetTypeID(void);
CFURLRef CFURLCreateWithString(CFAllocatorRef alloc, CFStringRef str, CFURLRef baseURL);
CFURLRef CFURLCreateWithFileSystemPath(CFAllocatorRef alloc, CFStringRef path, CFIndex style, Boolean isDir);
CFURLRef CFURLCreateWithFileSystemPathRelativeToBase(CFAllocatorRef alloc, CFStringRef path, CFIndex style, Boolean isDir, CFURLRef baseURL);
CFURLRef CFURLCreateFromFileSystemRepresentationRelativeToBase(CFAllocatorRef alloc, const UInt8 *buf, CFIndex len, Boolean isDir, CFURLRef baseURL);
CFURLRef CFURLCreateWithBytes(CFAllocatorRef alloc, const UInt8 *bytes, CFIndex len, CFStringEncoding enc, CFURLRef baseURL);
CFURLRef CFURLCreateAbsoluteURLWithBytes(CFAllocatorRef alloc, const UInt8 *bytes, CFIndex len, CFStringEncoding enc, CFURLRef baseURL, Boolean useCompatibilityMode);
CFURLRef CFURLCopyAbsoluteURL(CFURLRef url);
CFStringRef CFURLCopyFileSystemPath(CFURLRef url, CFIndex style);
CFStringRef CFURLGetString(CFURLRef url);
CFURLRef CFURLGetBaseURL(CFURLRef url);
Boolean _CFURLIsFileURL(CFURLRef url);
Boolean CFURLHasDirectoryPath(CFURLRef url);
CFStringRef CFURLCopyFragment(CFURLRef url, CFStringRef charsToLeaveEscaped);
CFStringRef CFURLCopyQueryString(CFURLRef url, CFStringRef charsToLeaveEscaped);
CFStringRef CFURLCopyParameterString(CFURLRef url, CFStringRef charsToLeaveEscaped);
CFStringRef CFURLCopyPassword(CFURLRef url);
CFStringRef CFURLCopyUserName(CFURLRef url);
CFStringRef CFURLCopyHostName(CFURLRef url);
CFStringRef CFURLCopyScheme(CFURLRef url);
CFStringRef CFURLCopyPath(CFURLRef url);
CFStringRef CFURLCopyNetLocation(CFURLRef url);
CFStringRef CFURLCopyResourceSpecifier(CFURLRef url);
SInt32 CFURLGetPortNumber(CFURLRef url);
Boolean CFURLCanBeDecomposed(CFURLRef url);
CFDataRef CFURLCreateData(CFAllocatorRef alloc, CFURLRef url, CFStringEncoding enc, Boolean escapeWhitespace);
CFURLRef CFURLCreateCopyAppendingPathComponent(CFAllocatorRef alloc, CFURLRef url, CFStringRef comp, Boolean isDir);
CFURLRef CFURLCreateCopyDeletingLastPathComponent(CFAllocatorRef alloc, CFURLRef url);
CFURLRef CFURLCreateCopyAppendingPathExtension(CFAllocatorRef alloc, CFURLRef url, CFStringRef ext);
CFURLRef CFURLCreateCopyDeletingPathExtension(CFAllocatorRef alloc, CFURLRef url);
Boolean CFURLGetFileSystemRepresentation(CFURLRef url, Boolean resolveAgainstBase, UInt8 *buf, CFIndex maxLen);
CFIndex CFStringGetMaximumSizeOfFileSystemRepresentation(CFStringRef str);
Boolean _CFURLCopyComponents(CFURLRef url, int decomp, CFURLComponentsRFC1808 *comps);
CFURLRef _CFURLCreateFromComponents(CFAllocatorRef alloc, int decomp, const CFURLComponentsRFC1808 *comps);
CFArrayRef CFArrayCreateMutableCopy(CFAllocatorRef alloc, CFIndex capacity, CFArrayRef array);
CFDictionaryRef CFDictionaryCreateMutable(CFAllocatorRef alloc, CFIndex capacity, const void *kcb, const void *vcb);
void *__CFURLReservedPtr(CFURLRef url);
void __CFURLSetReservedPtr(CFURLRef url, void *ptr);
CFNumberRef CFNumberCreate(CFAllocatorRef alloc, int type, const void *valPtr);
Boolean _CFIsDeallocating(CFURLRef url);
CFTypeRef _CFTryRetain(CFURLRef url);
NSUInteger CFGetRetainCount(CFTypeRef cf);

#endif
