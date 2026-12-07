/*
 Copyright (C) 2026 Darling Team

 Licensed under the MIT license, the same as the rest of this project.
*/
// Foundation exports the string constants that programs compiled for macOS bind and read (src/NSOpaqueStringConstants.m):
// each name is found in the process by its exported symbol, the symbol comes from the Foundation image, and it holds an
// NSString that equals the name (NSLocaleCalendarIdentifier: the CoreFoundation locale key "calendar"). A program that
// read a missing one faulted on the address the loader keeps for a missing export.
#import <Foundation/Foundation.h>
#include <dlfcn.h>
#include <stdio.h>
#include <string.h>

static const char* const names[] = {
    "NSAssertionHandlerKey",
    "NSBundleResourceRequestLowDiskSpaceNotification",
    "NSDateFormatterPatternCharacterKey",
    "NSDateFormatterPatternLiteralKey",
    "NSDateFormatterPatternRangeKey",
    "NSDateFormatterPatternStringKey",
    "NSDetailedErrorsKey",
    "NSExtensionErrorDomain",
    "NSExtensionHostDidBecomeActiveNotification",
    "NSExtensionHostDidEnterBackgroundNotification",
    "NSExtensionHostWillEnterForegroundNotification",
    "NSExtensionHostWillResignActiveNotification",
    "NSExtensionSubsystemOptionsUIHostContextUIKitKey",
    "NSInflectionConceptsKey",
    "NSItemProviderOptionsDispatchModeKey",
    "NSListItemDelimiterAttributeName",
    "NSLocaleCalendarIdentifier",
    "NSMetadataItemContainerIdentifierKey",
    "NSMetadataUbiquitousItemContainerDisplayNameKey",
    "NSMetadataUbiquitousItemDownloadRequestedKey",
    "NSMetadataUbiquitousItemDownloadingErrorKey",
    "NSMetadataUbiquitousItemIsExternalDocumentKey",
    "NSMetadataUbiquitousItemIsSharedKey",
    "NSMetadataUbiquitousItemURLInLocalContainerKey",
    "NSMetadataUbiquitousItemUploadingErrorKey",
    "NSMetadataUbiquitousSharedItemCurrentUserPermissionsKey",
    "NSMetadataUbiquitousSharedItemCurrentUserRoleKey",
    "NSMetadataUbiquitousSharedItemMostRecentEditorNameComponentsKey",
    "NSMetadataUbiquitousSharedItemOwnerNameComponentsKey",
    "NSMetadataUbiquitousSharedItemOwnerNameKey",
    "NSMetadataUbiquitousSharedItemPermissionsKey",
    "NSMetadataUbiquitousSharedItemRoleKey",
    "NSProgressByteTotalCountKey",
    "NSProgressCategoryKey",
    "NSProgressEstimatedTimeKey",
    "NSProgressFileDisplayNameKey",
    "NSProgressFileDownloadingSourceURLKey",
    "NSProgressFileIconOriginalRectKey",
    "NSProgressFileLocationCanChangeKey",
    "NSProgressLocalizedDescriptionFileSizeFormatterOptionsKey",
    "NSProgressLocalizedDescriptionTimeRemainingFormatterKey",
    "NSProgressSuppressUnitCountInAdditionalDescriptionKey",
    "NSProgressUseItemDescriptionKey",
    "NSURLErrorBackgroundTaskCancelledReasonKey",
    "NSURLErrorNetworkUnavailableReasonKey",
    "NSURLUbiquitousSharedItemOwnerNameKey",
    "_NSBundleResourceRequestAssetPackNotificationAssetPackIDKey",
    "_NSBundleResourceRequestAssetPackUnpinnedNotification",
    "_NSDoNotDisturbDisabledNotification",
    "_NSDoNotDisturbEnabledNotification",
    "_NSProgressRemoteLocalizedAdditionalDescriptionKey",
    "_NSProgressRemoteLocalizedDescriptionKey",
    "_NSXPCConnectionInvocationReplyToSelectorKey",
    "_NSXPCConnectionInvocationReplyUserInfoKey"
};

int main(void)
{
    NSAutoreleasePool* pool = [[NSAutoreleasePool alloc] init];
    int failures = 0;
    for (size_t i = 0; i < sizeof(names) / sizeof(names[0]); i++) {
        NSString* const* slot = (NSString* const*)dlsym(RTLD_DEFAULT, names[i]);
        NSString* value = slot ? *slot : nil;
        NSString* expected = strcmp(names[i], "NSLocaleCalendarIdentifier") == 0 ? @"calendar" : [NSString stringWithUTF8String:names[i]];
        Dl_info info;
        BOOL inFoundation = slot && dladdr(slot, &info) && info.dli_fname && strstr(info.dli_fname, "/Foundation.framework/");
        BOOL ok = inFoundation && [value isKindOfClass:[NSString class]] && [value isEqualToString:expected];
        if (!ok) { printf("FAIL %s (%s)\n", names[i], !slot ? "no symbol" : !inFoundation ? "not from Foundation" : "wrong value"); failures++; }
    }
    printf("%s: %zu constants, %d failures\n", failures ? "FAIL" : "PASS", sizeof(names) / sizeof(names[0]), failures);
    [pool drain];
    return failures ? 1 : 0;
}
