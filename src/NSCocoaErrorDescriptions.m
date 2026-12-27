/*
 Copyright (C) 2026 Lubos Dolezel

 Licensed under the MIT license, the same as the rest of this project.
*/
// Localized description, failure reason and recovery suggestion of the NSCocoaErrorDomain codes.
//
// An NSError (or CFError) that does not carry NSLocalizedDescriptionKey, NSLocalizedFailureReasonErrorKey or
// NSLocalizedRecoverySuggestionErrorKey asks the callback registered for its domain (CFErrorSetCallBackForDomain).
// Foundation registers one for NSCocoaErrorDomain. It answers for the codes of the file, validation, formatting,
// coding, XPC, handoff and ubiquity ranges of NSCocoaErrorDomain (FoundationErrors.h); a code that is not in the
// table gets no answer, and the caller falls back to its generic text.
//
// The texts are our own. They are written from the names of the codes. Which forms a code has (with the name of the
// file, its folder, its volume, the URL scheme or the text encoding) is as observed on macOS. Text that names one of
// these holds {NAME}, {FOLDER}, {VOLUME}, {SCHEME} and {ENC} placeholders.
#import <Foundation/Foundation.h>
#include <CoreFoundation/CoreFoundation.h>
#include <CoreFoundation/CFError_Private.h>
#include <stdlib.h>
#include "darling-ustring.h"

typedef struct {
    NSInteger code;
    const char *desc, *reason, *suggestion;          // no information about the file
    const char *descName, *reasonName;               // with the name of the file
    const char *descFolder, *reasonFolder;           // with its name and the folder it is in
    const char *descVolume, *reasonVolume;           // with its name and the volume of an existing folder
    const char *descScheme, *reasonScheme;           // with its name and the URL scheme
    const char *descEncoding, *reasonEncoding;       // with a text encoding
} CocoaErrorEntry;

static const CocoaErrorEntry cocoaErrorTable[] = {
    { 4, "No such file was found.", "Nothing was found at this place.", NULL, "No file called {NAME} was found.",
      "Nothing was found at this place." },
    { 255, "Getting a lock on the file failed.", "Another program may be using the file.",
      "Close the file in other programs and repeat the action.", "Getting a lock on {NAME} failed.",
      "Another program may be using the file." },
    { 256, "Reading the file failed.", NULL, NULL, "Reading {NAME} failed." },
    { 257, "You may not read this file.", "Your account has no read permission for it.",
      "Change the permissions of the file, or ask its owner to do so.", "You may not read {NAME}.",
      "Your account has no read permission for it." },
    { 258, "Reading failed because of the file name.", "A file name like this is not allowed.", NULL,
      "Reading failed because of the file name {NAME}.", "A file name like this is not allowed." },
    { 259, "The file is damaged or has another format.", "Its contents are not what they should be.",
      "Open the file with another program, or use a backup of it.", "{NAME} is damaged or has another format.",
      "Its contents are not what they should be." },
    { 260, "There is no file to read.", "Nothing was found at this place.", NULL, "There is no file {NAME} to read.",
      "Nothing was found at this place." },
    { 261, "The text of the file cannot be read in this encoding.",
      "Some bytes are not valid in the chosen text encoding.", "Choose another text encoding.", NULL, NULL, NULL,
      NULL, NULL, NULL, NULL, NULL, "The text of the file cannot be read as {ENC}.",
      "Some bytes are not valid in {ENC}." },
    { 262, "Nothing can be read from this kind of address.", "The scheme of the URL is not supported.", NULL, NULL,
      NULL, NULL, NULL, NULL, NULL, "{NAME} cannot be read from a {SCHEME} address.",
      "The scheme of the URL is not supported." },
    { 263, "The file is too big to read.", "Its size is above the limit for reading.", NULL,
      "{NAME} is too big to read.", "Its size is above the limit for reading." },
    { 264, "It is not known how the text of this file is encoded.", "No known encoding fits the file.",
      "Choose the text encoding yourself.", "It is not known how the text of {NAME} is encoded.",
      "No known encoding fits the file." },
    { 512, "Writing the file failed.", NULL, NULL, "Writing {NAME} failed.", NULL,
      "Writing {NAME} to the folder {FOLDER} failed." },
    { 513, "You may not write this file.", "Writing here is not allowed.",
      "Change the permissions, or ask the owner to do so.", "You may not write {NAME}.",
      "Writing here is not allowed.", "Writing {NAME} is not allowed in the folder {FOLDER}.",
      "Writing here is not allowed." },
    { 514, "Writing failed because of the file name.", "A file name like this is not allowed.", NULL,
      "Writing failed because of the file name {NAME}.", "A file name like this is not allowed." },
    { 516, "This file name is taken.", "The existing file would have to be replaced.",
      "Use another name, or move the existing file away first.", "{NAME} is already in use as a file name.",
      "The existing {NAME} would have to be replaced.", "{NAME} is already in use as a file name in {FOLDER}.",
      "The existing {NAME} would have to be replaced." },
    { 517, "The text cannot be written in this encoding.",
      "Some characters do not exist in the chosen text encoding.", "Choose another encoding, such as UTF-8.", NULL,
      NULL, NULL, NULL, NULL, NULL, NULL, NULL, "The text cannot be written as {ENC}.",
      "Some characters do not exist in {ENC}." },
    { 518, "Nothing can be written to this kind of address.", "The scheme of the URL is not supported.", NULL, NULL,
      NULL, NULL, NULL, NULL, NULL, "{NAME} cannot be written to a {SCHEME} address.",
      "The scheme of the URL is not supported." },
    { 640, "The disk is full.", "There is not enough free space for the file.",
      "Delete files to make space, or choose another disk.", "The disk has no room for {NAME}.",
      "There is not enough free space for the file.", NULL, NULL, "The disk {VOLUME} has no room for {NAME}.",
      "There is not enough free space on {VOLUME}." },
    { 642, "Nothing can be written to this disk.", "This disk can only be read.", "Choose another disk.",
      "{NAME} cannot be written to this disk.", "This disk can only be read.", NULL, NULL,
      "{NAME} cannot be written to the disk {VOLUME}.", "{VOLUME} can only be read." },
    { 768, "Ejecting the disk failed.", NULL, NULL, NULL, NULL, NULL, NULL, "Ejecting the disk {VOLUME} failed." },
    { 769, "The disk is in use and was not ejected.", NULL, NULL, NULL, NULL, NULL, NULL,
      "The disk {VOLUME} is in use and was not ejected." },
    { 1024, "This value is not allowed.", "It breaks a rule for this entry.", "Enter another value." },
    { 1550, "%{PROPERTY}@ has a value that is not allowed." },
    { 1551, "Values that have to be unique are used more than once." },
    { 1560, "There is more than one problem with the values." },
    { 1570, "Nothing is entered for %{PROPERTY}@." },
    { 1580, "%{PROPERTY}@ has fewer items than it needs." },
    { 1590, "%{PROPERTY}@ has more items than it may have." },
    { 1600, "This cannot be deleted while %{PROPERTY}@ still has items." },
    { 1610, "The number in %{PROPERTY}@ is above the limit." },
    { 1620, "The number in %{PROPERTY}@ is below the limit." },
    { 1630, "The date in %{PROPERTY}@ is after the last one allowed." },
    { 1640, "The date in %{PROPERTY}@ is before the first one allowed." },
    { 1650, "%{PROPERTY}@ does not hold a date that exists." },
    { 1660, "The text in %{PROPERTY}@ has more characters than allowed." },
    { 1670, "The text in %{PROPERTY}@ has fewer characters than needed." },
    { 1680, "The text in %{PROPERTY}@ does not have the required form." },
    { 2048, "The value does not fit the format.", "The formatter does not understand it.",
      "Write the value in another way." },
    { 3072, "Stopped on request.", "You or the program cancelled the action." },
    { 3328, "This is not supported here.", "The system or the disk lacks this feature." },
    { 3840, "This is not a readable property list.", "The data is damaged or has another format." },
    { 3841, "The property list has an unknown version.", "Its version is not one that can be read." },
    { 3842, "Reading the property list failed.", "The stream with the data reported an error." },
    { 3851, "Writing the property list failed.", "The stream for the data reported an error." },
    { 3852, "These values do not fit into a property list.", "One of them has a type that property lists lack." },
    { 4097, "The connection to a helper program broke off.", NULL,
      "Repeat the action. If that does not help, restart the program." },
    { 4099, "There is no connection to a helper program.", NULL,
      "Repeat the action. If that does not help, restart the program." },
    { 4101, "A helper program sent an answer that makes no sense.", NULL,
      "Repeat the action. If that does not help, restart the program." },
    { 4353, "iCloud does not have this file at the moment.", "Another device may not have uploaded it yet.",
      "Wait until the other device has uploaded the file.", "iCloud does not have {NAME} at the moment.",
      "Another device may not have uploaded it yet." },
    { 4354, "The file is not uploaded to iCloud.", "Your iCloud storage is full.",
      "Delete files from iCloud, or get more storage.", "{NAME} is not uploaded to iCloud.",
      "Your iCloud storage is full." },
    { 4355, "iCloud does not answer.", "Its servers cannot be reached.",
      "Check the network connection and repeat the action later." },
    { 4608, "Handing over the activity failed." },
    { 4609, "There is no connection to the other device.", NULL,
      "Check that both devices are on and near each other." },
    { 4610, "The program on the other device took too long to answer." },
    { 4611, "The activity has too much data to hand over." },
    { 4864, "The saved data cannot be read.", "It is damaged or has another format." },
    { 4865, "The saved data is incomplete.", "A value is missing from it." },
    { 4866, "The data cannot be saved.", "One of its values is not valid." },
    { 4992, "There is no room for additional content.", "The disk is nearly full.",
      "Delete files to make space and repeat the action." },
    { 4993, "The program asked for too much additional content at once." },
    { 4994, "The program asked for additional content that does not exist." },
    { 5120, "Sharing failed because of the network.", NULL,
      "Check the network connection and repeat the action later." },
    { 5121, "Sharing failed because the iCloud storage is full.", NULL,
      "Delete files from iCloud, or get more storage." },
    { 5122, "Too many people take part.", NULL, "Remove somebody before you add others." },
    { 5123, "Somebody else changed the shared item at the same time.", NULL,
      "Open the item again and repeat your change." },
    { 5124, "You may not change who takes part.", NULL, "Ask the owner of the shared item." },
    { 5375, "Sharing failed." },
};

static const CocoaErrorEntry *entryForCode(NSInteger code) {
    size_t lo = 0, hi = sizeof cocoaErrorTable / sizeof cocoaErrorTable[0];
    while (lo < hi) {
        size_t mid = (lo + hi) / 2;
        if (cocoaErrorTable[mid].code == code)
            return &cocoaErrorTable[mid];
        if (cocoaErrorTable[mid].code < code)
            lo = mid + 1;
        else
            hi = mid;
    }
    return NULL;
}

// The name of the volume that holds an existing directory, or nil.
static NSString *volumeNameOfDirectory(NSString *directory) {
    if ([directory length] == 0 || ![directory isAbsolutePath])
        return nil;
    BOOL isDirectory = NO;
    if (![[NSFileManager defaultManager] fileExistsAtPath: directory isDirectory: &isDirectory] || !isDirectory)
        return nil;
    id name = nil;
    if (![[NSURL fileURLWithPath: directory isDirectory: YES] getResourceValue: &name
                                                                        forKey: NSURLVolumeNameKey
                                                                         error: NULL] ||
        ![name isKindOfClass: [NSString class]])
        return nil;
    return name;
}

static NSString *quoted(NSString *s) {
    return [NSString stringWithFormat: DARLING_USTR("“%@”"), s];
}

static NSString *fill(const char *text, NSDictionary<NSString *, NSString *> *values) {
    if (text == NULL)
        return nil;
    NSMutableString *result = [NSMutableString stringWithUTF8String: text];
    for (NSString *key in values)
        [result replaceOccurrencesOfString: key
                                withString: [values objectForKey:key]
                                   options: 0
                                     range: NSMakeRange(0, [result length])];
    return result;
}

// The wording a variant in the userInfo's NSUserStringVariant (a string, or an array of strings) gives some codes. desc
// is the description without a file name (NULL: unchanged), descName the one with it (NULL: unchanged), reason the
// failure reason (NULL: unchanged).
typedef struct {
    NSInteger code;
    const char *variant;
    const char *desc, *descName, *reason;
} CocoaErrorVariant;

static const CocoaErrorVariant cocoaErrorVariants[] = {
    { 4, "Folder", "There is no such folder.", "There is no folder called {NAME}.", "Nothing was found at this place." },
    { 260, "Folder", NULL, "There is no folder {NAME} to read.", "Nothing was found at this place." },
    { 4, "Remove", NULL, "There is no {NAME} to remove.", NULL },
    { 512, "Remove", NULL, "Removing {NAME} failed.", NULL },
    { 513, "Remove", NULL, "You may not remove {NAME}.", NULL },
    { 514, "Remove", NULL, "Removing failed because of the file name {NAME}.", NULL },
};

static BOOL hasVariant(NSDictionary *userInfo, const char *variant) {
    id value = [userInfo objectForKey:@"NSUserStringVariant"];
    NSString *wanted = [NSString stringWithUTF8String: variant];
    if ([value isKindOfClass: [NSString class]])
        return [value isEqualToString: wanted];
    if ([value isKindOfClass: [NSArray class]])
        return [value containsObject: wanted];
    return NO;
}

// The text that applies to the information the userInfo gives about the file, falling back through the forms
// from the most to the least specific one.
static NSString *textFor(NSInteger which, const CocoaErrorEntry *e, NSDictionary *userInfo) {
    // which: 0 description, 1 failure reason, 2 recovery suggestion
    const char *plain = which == 0 ? e->desc : which == 1 ? e->reason : e->suggestion;
    if (which == 2)
        return plain ? [NSString stringWithUTF8String: plain] : nil;
#define FORM(field) (which == 0 ? e->desc##field : e->reason##field)
    id pathValue = [userInfo objectForKey:NSFilePathErrorKey];
    id urlValue = [userInfo objectForKey:NSURLErrorKey];
    id encodingValue = [userInfo objectForKey:NSStringEncodingErrorKey];
    NSString *path = [pathValue isKindOfClass: [NSString class]] ? pathValue : nil;
    NSURL *url = [urlValue isKindOfClass: [NSURL class]] ? urlValue : nil;
    if (path == nil && url != nil)
        path = [url path];
    NSMutableDictionary *values = [NSMutableDictionary dictionary];
    const char *chosen = plain;

    if ([encodingValue isKindOfClass: [NSNumber class]] && FORM(Encoding) != NULL) {
        [values setObject:[NSString localizedNameOfStringEncoding: [encodingValue unsignedIntegerValue]] forKey:@"{ENC}"];
        chosen = FORM(Encoding);
    } else if (path != nil) {
        NSString *name = [path lastPathComponent];
        NSString *directory = [path stringByDeletingLastPathComponent];
        NSString *folder = nil, *volume = nil;
        if ([directory isEqualToString: @"/"])
            folder = volumeNameOfDirectory(directory);
        else if ([directory length] > 0)
            folder = [directory lastPathComponent];
        volume = volumeNameOfDirectory(directory);
        [values setObject:quoted(name) forKeyedSubscript:@"{NAME}"];
        if (FORM(Scheme) != NULL) {
            // Only a URL has a scheme; without one the text does not change.
            if (url != nil && [url scheme] != nil) {
                [values setObject:[url scheme] forKeyedSubscript:@"{SCHEME}"];
                chosen = FORM(Scheme);
            }
        } else if (volume != nil && FORM(Volume) != NULL) {
            [values setObject:quoted(volume) forKeyedSubscript:@"{VOLUME}"];
            chosen = FORM(Volume);
        } else if (folder != nil && FORM(Folder) != NULL) {
            [values setObject:quoted(folder) forKeyedSubscript:@"{FOLDER}"];
            chosen = FORM(Folder);
        } else if (FORM(Name) != NULL) {
            chosen = FORM(Name);
        }
    }
#undef FORM
    if (which != 2) {
        for (size_t i = 0; i < sizeof cocoaErrorVariants / sizeof cocoaErrorVariants[0]; i++) {
            const CocoaErrorVariant *v = &cocoaErrorVariants[i];
            if (v->code != e->code || !hasVariant(userInfo, v->variant))
                continue;
            if (which == 1 && v->reason != NULL)
                chosen = v->reason;
            else if (which == 0 && [values objectForKey:@"{NAME}"] != nil && v->descName != NULL)
                chosen = v->descName;
            else if (which == 0 && [values objectForKey:@"{NAME}"] == nil && v->desc != NULL)
                chosen = v->desc;
        }
    }
    return fill(chosen, values);
}

// The callback of NSCocoaErrorDomain; returns a retained string, or NULL.
static CFTypeRef cocoaErrorUserInfoValue(CFErrorRef error, CFStringRef key) {
    int which;
    if (CFEqual(key, CFSTR("NSLocalizedDescription")))
        which = 0;
    else if (CFEqual(key, CFSTR("NSLocalizedFailureReason")))
        which = 1;
    else if (CFEqual(key, CFSTR("NSLocalizedRecoverySuggestion")))
        which = 2;
    else
        return NULL;
    const CocoaErrorEntry *entry = entryForCode((NSInteger) CFErrorGetCode(error));
    if (entry == NULL)
        return NULL;
    CFDictionaryRef userInfo = CFErrorCopyUserInfo(error);
    NSString *text = textFor(which, entry, (NSDictionary *) userInfo);
    if (userInfo != NULL)
        CFRelease(userInfo);
    return text != nil ? CFRetain((CFTypeRef) text) : NULL;
}

__attribute__((constructor)) static void registerCocoaErrorDescriptions(void) {
    CFErrorSetCallBackForDomain(kCFErrorDomainCocoa, cocoaErrorUserInfoValue);
}
