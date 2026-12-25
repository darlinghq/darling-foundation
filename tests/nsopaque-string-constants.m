// CFLAGS: -framework Foundation
/*
 Copyright (C) 2026 Darling Team

 Licensed under the MIT license, the same as the rest of this project.
*/
// The string constants that programs compiled for macOS bind and read (Foundation: src/NSOpaqueStringConstants.m and, for NSMetadataItemContentTypeKey, src/NSMetadata.m;
// the ones macOS exports from CoreFoundation: darling-corefoundation): each name is found in the process by its exported
// symbol, the symbol comes from the image that macOS 26.7.3 (26.1 for the last group) exports it from, and it holds an NSString with the value
// observed there (read through dlsym on that system; for most of them the value is the name itself). A program that read a
// missing one faulted on the address the loader keeps for a missing export.
#import <Foundation/Foundation.h>
#include <dlfcn.h>
#include <stdio.h>
#include <string.h>

struct constant { const char* name; const char* value; const char* image; };

static const struct constant constants[] = {
    { "NSAssertionHandlerKey", "NSAssertionHandler", "Foundation" },
    { "NSBundleResourceRequestLowDiskSpaceNotification", "NSBundleResourceRequestLowDiskSpaceNotification", "Foundation" },
    { "NSDateFormatterPatternCharacterKey", "kCFDateFormatterPatternCharacterKey", "CoreFoundation" },
    { "NSDateFormatterPatternLiteralKey", "kCFDateFormatterPatternLiteralKey", "CoreFoundation" },
    { "NSDateFormatterPatternRangeKey", "kCFDateFormatterPatternRangeKey", "CoreFoundation" },
    { "NSDateFormatterPatternStringKey", "kCFDateFormatterPatternStringKey", "CoreFoundation" },
    // Mac OS X 10.14.4 exports NSDetailedErrorsKey from CoreData with the value "NSDetailedErrors"; macOS 26.7.3 exports it from
    // Foundation with the value "NSDetailedErrorsKey". Where the versions differ Darling follows the older one, so Foundation
    // and the CoreData stand-ins all read "NSDetailedErrors".
    { "NSDetailedErrorsKey", "NSDetailedErrors", "Foundation" },
    { "NSExtensionErrorDomain", "NSExtensionErrorDomain", "Foundation" },
    { "NSExtensionHostDidBecomeActiveNotification", "NSExtensionHostDidBecomeActiveNotification", "Foundation" },
    { "NSExtensionHostDidEnterBackgroundNotification", "NSExtensionHostDidEnterBackgroundNotification", "Foundation" },
    { "NSExtensionHostWillEnterForegroundNotification", "NSExtensionHostWillEnterForegroundNotification", "Foundation" },
    { "NSExtensionHostWillResignActiveNotification", "NSExtensionHostWillResignActiveNotification", "Foundation" },
    { "NSExtensionSubsystemOptionsUIHostContextUIKitKey", "NSExtensionSubsystemOptionsUIHostContextUIKitKey", "Foundation" },
    { "NSInflectionConceptsKey", "NSContextInflectionConcepts", "Foundation" },
    { "NSItemProviderOptionsDispatchModeKey", "NSItemProviderOptionsDispatchMode", "Foundation" },
    { "NSItemProviderPreferredImageSizeKey", "NSItemProviderPreferredImageSize", "Foundation" },
    { "NSListItemDelimiterAttributeName", "NSListItemDelimiter", "Foundation" },
    { "NSLocaleCalendarIdentifier", "calendar", "CoreFoundation" },
    { "NSMetadataItemContainerIdentifierKey", "NSMetadataItemContainerIdentifierKey", "Foundation" },
    { "NSMetadataItemContentTypeKey", "kMDItemContentType", "Foundation" },
    { "NSMetadataUbiquitousItemContainerDisplayNameKey", "NSMetadataUbiquitousItemContainerDisplayNameKey", "Foundation" },
    { "NSMetadataUbiquitousItemDownloadRequestedKey", "NSMetadataUbiquitousItemDownloadRequestedKey", "Foundation" },
    { "NSMetadataUbiquitousItemDownloadingErrorKey", "NSMetadataUbiquitousItemDownloadingErrorKey", "Foundation" },
    { "NSMetadataUbiquitousItemIsExternalDocumentKey", "NSMetadataUbiquitousItemIsExternalDocumentKey", "Foundation" },
    { "NSMetadataUbiquitousItemIsSharedKey", "NSMetadataUbiquitousItemIsSharedKey", "Foundation" },
    { "NSMetadataUbiquitousItemURLInLocalContainerKey", "NSMetadataUbiquitousItemURLInLocalContainerKey", "Foundation" },
    { "NSMetadataUbiquitousItemUploadingErrorKey", "NSMetadataUbiquitousItemUploadingErrorKey", "Foundation" },
    { "NSMetadataUbiquitousSharedItemCurrentUserPermissionsKey", "NSMetadataUbiquitousSharedItemCurrentUserPermissionsKey", "Foundation" },
    { "NSMetadataUbiquitousSharedItemCurrentUserRoleKey", "NSMetadataUbiquitousSharedItemCurrentUserRoleKey", "Foundation" },
    { "NSMetadataUbiquitousSharedItemMostRecentEditorNameComponentsKey", "NSMetadataUbiquitousSharedItemMostRecentEditorNameComponentsKey", "Foundation" },
    { "NSMetadataUbiquitousSharedItemOwnerNameComponentsKey", "NSMetadataUbiquitousSharedItemOwnerNameComponentsKey", "Foundation" },
    { "NSMetadataUbiquitousSharedItemOwnerNameKey", "NSMetadataUbiquitousSharedItemOwnerNameKey", "Foundation" },
    { "NSMetadataUbiquitousSharedItemPermissionsKey", "NSMetadataUbiquitousSharedItemPermissionsKey", "Foundation" },
    { "NSMetadataUbiquitousSharedItemRoleKey", "NSMetadataUbiquitousSharedItemRoleKey", "Foundation" },
    { "NSProgressByteTotalCountKey", "NSProgressByteTotalCountKey", "Foundation" },
    { "NSProgressCategoryKey", "NSProgressCategoryKey", "Foundation" },
    { "NSProgressEstimatedTimeKey", "NSProgressEstimatedTimeRemainingKey", "Foundation" },
    { "NSProgressFileDisplayNameKey", "NSProgressFileDisplayNameKey", "Foundation" },
    { "NSProgressFileDownloadingSourceURLKey", "NSProgressFileDownloadingSourceURL", "Foundation" },
    { "NSProgressFileIconOriginalRectKey", "NSProgressFileAnimationImageOriginalRectKey", "Foundation" },
    { "NSProgressFileLocationCanChangeKey", "NSProgressFileLocationCanChange", "Foundation" },
    { "NSProgressLocalizedDescriptionFileSizeFormatterOptionsKey", "NSProgressLocalizedDescriptionFileSizeFormatterOptionsKey", "Foundation" },
    { "NSProgressLocalizedDescriptionTimeRemainingFormatterKey", "NSProgressLocalizedDescriptionTimeRemainingFormatterKey", "Foundation" },
    { "NSProgressSuppressUnitCountInAdditionalDescriptionKey", "NSProgressSuppressUnitCountInAdditionalDescriptionKey", "Foundation" },
    { "NSProgressUseItemDescriptionKey", "NSProgressUseItemDescriptionKey", "Foundation" },
    { "NSURLErrorBackgroundTaskCancelledReasonKey", "NSURLErrorBackgroundTaskCancelledReasonKey", "Foundation" },
    { "NSURLErrorNetworkUnavailableReasonKey", "NSURLErrorNetworkUnavailableReasonKey", "Foundation" },
    { "NSURLUbiquitousSharedItemOwnerNameKey", "NSURLUbiquitousSharedItemOwnerNameKey", "CoreFoundation" },
    { "_NSBundleResourceRequestAssetPackNotificationAssetPackIDKey", "_NSBundleResourceRequestAssetPackNotificationAssetPackIDKey", "Foundation" },
    { "_NSBundleResourceRequestAssetPackUnpinnedNotification", "_NSBundleResourceRequestAssetPackUnpinnedNotification", "Foundation" },
    { "_NSDoNotDisturbDisabledNotification", "_NSDoNotDisturbDisabledNotification", "Foundation" },
    { "_NSDoNotDisturbEnabledNotification", "_NSDoNotDisturbEnabledNotification", "Foundation" },
    { "_NSProgressRemoteLocalizedAdditionalDescriptionKey", "_NSProgressRemoteLocalizedAdditionalDescriptionKey", "Foundation" },
    { "_NSProgressRemoteLocalizedDescriptionKey", "_NSProgressRemoteLocalizedDescriptionKey", "Foundation" },
    { "_NSXPCConnectionInvocationReplyToSelectorKey", "_NSXPCConnectionInvocationReplyToSelectorKey", "Foundation" },
    { "_NSXPCConnectionInvocationReplyUserInfoKey", "_NSXPCConnectionInvocationReplyUserInfoKey", "Foundation" },
    // observed on macOS 26.1
    { "NSFileExtendedAttributes", "NSFileExtendedAttributes", "Foundation" },
    { "NSFileProtectionCompleteUntilUserAuthentication", "NSFileProtectionCompleteUntilUserAuthentication", "Foundation" },
    { "NSFileProtectionWriteOnly", "NSFileProtectionWriteOnly", "Foundation" },
    { "NSItemProviderOptionsDispatchModeAsynchronous", "NSItemProviderOptionsDispatchModeAsynchronous", "Foundation" },
    { "NSMetadataQueryAccessibleUbiquitousExternalDocumentsScope", "NSMetadataQueryAccessibleUbiquitousExternalDocumentsScope", "Foundation" },
    { "NSMetadataQueryExternalDocumentsScope", "NSMetadataQueryExternalDocumentsScope", "Foundation" },
    { "NSMetadataUbiquitousSharedItemPermissionsReadOnly", "NSMetadataUbiquitousSharedItemPermissionsReadOnly", "Foundation" },
    { "NSMetadataUbiquitousSharedItemPermissionsReadWrite", "NSMetadataUbiquitousSharedItemPermissionsReadWrite", "Foundation" },
    { "NSMetadataUbiquitousSharedItemRoleOwner", "NSMetadataUbiquitousSharedItemRoleOwner", "Foundation" },
    { "NSMetadataUbiquitousSharedItemRoleParticipant", "NSMetadataUbiquitousSharedItemRoleParticipant", "Foundation" },
    { "NSProgressFileOperationKindArchiving", "NSProgressFileOperationKindArchiving", "Foundation" },
    { "NSProgressFileOperationKindDuplicating", "NSProgressFileOperationKindDuplicating", "Foundation" },
    { "NSProgressFileOperationKindUnarchiving", "NSProgressFileOperationKindUnarchiving", "Foundation" },
    { "NSProgressFileOperationKindUploading", "NSProgressFileOperationKindUploading", "Foundation" },
    { "NSUserActivityContentUserActionPlay", "NSUserActivityContentUserActionPlay", "Foundation" },
    { "NSExtensionAdditionalServiceName", "apple-extension-service", "Foundation" },
    { "NSExtensionContainingAppName", "NSExtensionContainingApp", "Foundation" },
    { "NSExtensionIdentifierName", "NSExtensionIdentifier", "Foundation" },
    { "NSMetadataQueryPerAppExternalDocumentsScope", "NSMetadataQueryExternalDocumentsScope", "Foundation" },
    { "NSProgressFileOperationKindAirDropping", "NSProgressFileOperationKindReceiving", "Foundation" },
    { "NSTypeIdentifierAddressText", "com.apple.structured-text.address", "Foundation" },
    { "NSTypeIdentifierDateText", "com.apple.structured-text.date", "Foundation" },
    { "NSTypeIdentifierPhoneNumberText", "com.apple.structured-text.telephone-number", "Foundation" },
    { "NSTypeIdentifierTransitInformationText", "com.apple.structured-text.transit-information", "Foundation" },
    { "_NSPersonNameComponentPhoneticFamilyNameKeyPath", "phoneticRepresentation.familyName", "Foundation" },
    { "_NSPersonNameComponentPhoneticGivenNameKeyPath", "phoneticRepresentation.givenName", "Foundation" },
    { "_NSPersonNameComponentPhoneticMiddleNameKeyPath", "phoneticRepresentation.middleName", "Foundation" },
};

int main(void)
{
    NSAutoreleasePool* pool = [[NSAutoreleasePool alloc] init];
    int failures = 0;
    for (size_t i = 0; i < sizeof(constants) / sizeof(constants[0]); i++) {
        NSString* const* slot = (NSString* const*)dlsym(RTLD_DEFAULT, constants[i].name);
        NSString* value = slot ? *slot : nil;
        NSString* expected = [NSString stringWithUTF8String:constants[i].value];
        char framework[64];
        snprintf(framework, sizeof(framework), "/%s.framework/", constants[i].image);
        Dl_info info;
        BOOL inImage = slot && dladdr(slot, &info) && info.dli_fname && strstr(info.dli_fname, framework);
        BOOL ok = inImage && [value isKindOfClass:[NSString class]] && [value isEqualToString:expected];
        if (!ok) { printf("FAIL %s (%s)\n", constants[i].name, !slot ? "no symbol" : !inImage ? "not from the expected image" : "wrong value"); failures++; }
    }
    printf("%s: %zu constants, %d failures\n", failures ? "FAIL" : "PASS", sizeof(constants) / sizeof(constants[0]), failures);
    [pool drain];
    return failures ? 1 : 0;
}
