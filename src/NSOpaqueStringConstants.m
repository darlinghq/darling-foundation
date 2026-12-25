/*
 This file is part of Darling.

 Copyright (C) 2026 Darling Team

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

#import <Foundation/Foundation.h>

// QUIRK: string constants that programs compiled for macOS bind from Foundation and read at run time, which Foundation
// did not define (NSAssertionHandlerKey was only declared, in NSException.h). A program that reads an undefined one
// faults on the address the loader keeps for a missing data export. Each constant is an NSString; its value is the
// constant's own name unless the table below says otherwise (the name differs from the value for a handful of them).
// Evidence (tier 2, black-box observation): the symbol is exported, and its value read through dlsym(), on macOS 26.7.3
// for every name in this file but the last group, and on Mac OS X 10.14.4 for the 46 of the earlier names that exist there (NSItemProviderPreferredImageSizeKey was added later and was observed on 26.7.3 only), with the same values (on 10.14.4
// NSDetailedErrorsKey lives in CoreData and reads "NSDetailedErrors"; macOS 26.7.3 exports it from Foundation with the
// value "NSDetailedErrorsKey". Where the two systems differ the older value is followed, so it reads "NSDetailedErrors"
// here, the same as in the CoreData stand-ins of this tree). The meaning of the private ones (a leading underscore) is not
// known and none carries any behavior here; the public ones are defined by value only. The constants that macOS
// exports from CoreFoundation (NSLocaleCalendarIdentifier, NSDateFormatterPattern*Key,
// NSURLUbiquitousSharedItemOwnerNameKey) are defined in darling-corefoundation, not here.
// Test: tests/nsopaque-string-constants.m
#define DARLING_OPAQUE_STRING_VALUE(name, value) \
	__attribute__((visibility("default"))) NSString* const name = value;
#define DARLING_OPAQUE_STRING(name) DARLING_OPAQUE_STRING_VALUE(name, @#name)

DARLING_OPAQUE_STRING_VALUE(NSAssertionHandlerKey, @"NSAssertionHandler")
DARLING_OPAQUE_STRING_VALUE(NSDetailedErrorsKey, @"NSDetailedErrors")
DARLING_OPAQUE_STRING(NSExtensionErrorDomain)
DARLING_OPAQUE_STRING(NSExtensionHostDidBecomeActiveNotification)
DARLING_OPAQUE_STRING(NSExtensionHostDidEnterBackgroundNotification)
DARLING_OPAQUE_STRING(NSExtensionHostWillEnterForegroundNotification)
DARLING_OPAQUE_STRING(NSExtensionHostWillResignActiveNotification)
DARLING_OPAQUE_STRING(NSExtensionSubsystemOptionsUIHostContextUIKitKey)
DARLING_OPAQUE_STRING_VALUE(NSInflectionConceptsKey, @"NSContextInflectionConcepts")
DARLING_OPAQUE_STRING_VALUE(NSItemProviderOptionsDispatchModeKey, @"NSItemProviderOptionsDispatchMode")
DARLING_OPAQUE_STRING_VALUE(NSItemProviderPreferredImageSizeKey, @"NSItemProviderPreferredImageSize")
DARLING_OPAQUE_STRING_VALUE(NSListItemDelimiterAttributeName, @"NSListItemDelimiter")
DARLING_OPAQUE_STRING(NSMetadataItemContainerIdentifierKey)
DARLING_OPAQUE_STRING(NSMetadataUbiquitousItemContainerDisplayNameKey)
DARLING_OPAQUE_STRING(NSMetadataUbiquitousItemDownloadRequestedKey)
DARLING_OPAQUE_STRING(NSMetadataUbiquitousItemDownloadingErrorKey)
DARLING_OPAQUE_STRING(NSMetadataUbiquitousItemIsExternalDocumentKey)
DARLING_OPAQUE_STRING(NSMetadataUbiquitousItemIsSharedKey)
DARLING_OPAQUE_STRING(NSMetadataUbiquitousItemURLInLocalContainerKey)
DARLING_OPAQUE_STRING(NSMetadataUbiquitousItemUploadingErrorKey)
DARLING_OPAQUE_STRING(NSMetadataUbiquitousSharedItemCurrentUserPermissionsKey)
DARLING_OPAQUE_STRING(NSMetadataUbiquitousSharedItemCurrentUserRoleKey)
DARLING_OPAQUE_STRING(NSMetadataUbiquitousSharedItemMostRecentEditorNameComponentsKey)
DARLING_OPAQUE_STRING(NSMetadataUbiquitousSharedItemOwnerNameComponentsKey)
DARLING_OPAQUE_STRING(NSMetadataUbiquitousSharedItemOwnerNameKey)
DARLING_OPAQUE_STRING(NSMetadataUbiquitousSharedItemPermissionsKey)
DARLING_OPAQUE_STRING(NSMetadataUbiquitousSharedItemRoleKey)
DARLING_OPAQUE_STRING(NSProgressByteTotalCountKey)
DARLING_OPAQUE_STRING(NSProgressCategoryKey)
DARLING_OPAQUE_STRING_VALUE(NSProgressEstimatedTimeKey, @"NSProgressEstimatedTimeRemainingKey")
DARLING_OPAQUE_STRING(NSProgressFileDisplayNameKey)
DARLING_OPAQUE_STRING_VALUE(NSProgressFileDownloadingSourceURLKey, @"NSProgressFileDownloadingSourceURL")
DARLING_OPAQUE_STRING_VALUE(NSProgressFileIconOriginalRectKey, @"NSProgressFileAnimationImageOriginalRectKey")
DARLING_OPAQUE_STRING_VALUE(NSProgressFileLocationCanChangeKey, @"NSProgressFileLocationCanChange")
DARLING_OPAQUE_STRING(NSProgressLocalizedDescriptionFileSizeFormatterOptionsKey)
DARLING_OPAQUE_STRING(NSProgressLocalizedDescriptionTimeRemainingFormatterKey)
DARLING_OPAQUE_STRING(NSProgressSuppressUnitCountInAdditionalDescriptionKey)
DARLING_OPAQUE_STRING(NSProgressUseItemDescriptionKey)
DARLING_OPAQUE_STRING(NSURLErrorBackgroundTaskCancelledReasonKey)
DARLING_OPAQUE_STRING(NSURLErrorNetworkUnavailableReasonKey)
DARLING_OPAQUE_STRING(_NSBundleResourceRequestAssetPackNotificationAssetPackIDKey)
DARLING_OPAQUE_STRING(_NSBundleResourceRequestAssetPackUnpinnedNotification)
DARLING_OPAQUE_STRING(_NSDoNotDisturbDisabledNotification)
DARLING_OPAQUE_STRING(_NSDoNotDisturbEnabledNotification)
DARLING_OPAQUE_STRING(_NSProgressRemoteLocalizedAdditionalDescriptionKey)
DARLING_OPAQUE_STRING(_NSProgressRemoteLocalizedDescriptionKey)
DARLING_OPAQUE_STRING(_NSXPCConnectionInvocationReplyToSelectorKey)
DARLING_OPAQUE_STRING(_NSXPCConnectionInvocationReplyUserInfoKey)

// These were observed on macOS 26.1, not 26.7.3.
DARLING_OPAQUE_STRING(NSFileExtendedAttributes)
DARLING_OPAQUE_STRING(NSFileProtectionCompleteUntilUserAuthentication)
DARLING_OPAQUE_STRING(NSFileProtectionWriteOnly)
DARLING_OPAQUE_STRING(NSItemProviderOptionsDispatchModeAsynchronous)
DARLING_OPAQUE_STRING(NSMetadataQueryAccessibleUbiquitousExternalDocumentsScope)
DARLING_OPAQUE_STRING(NSMetadataQueryExternalDocumentsScope)
DARLING_OPAQUE_STRING(NSMetadataUbiquitousSharedItemPermissionsReadOnly)
DARLING_OPAQUE_STRING(NSMetadataUbiquitousSharedItemPermissionsReadWrite)
DARLING_OPAQUE_STRING(NSMetadataUbiquitousSharedItemRoleOwner)
DARLING_OPAQUE_STRING(NSMetadataUbiquitousSharedItemRoleParticipant)
DARLING_OPAQUE_STRING(NSProgressFileOperationKindArchiving)
DARLING_OPAQUE_STRING(NSProgressFileOperationKindDuplicating)
DARLING_OPAQUE_STRING(NSProgressFileOperationKindUnarchiving)
DARLING_OPAQUE_STRING(NSProgressFileOperationKindUploading)
DARLING_OPAQUE_STRING(NSUserActivityContentUserActionPlay)
DARLING_OPAQUE_STRING_VALUE(NSExtensionAdditionalServiceName, @"apple-extension-service")
DARLING_OPAQUE_STRING_VALUE(NSExtensionContainingAppName, @"NSExtensionContainingApp")
DARLING_OPAQUE_STRING_VALUE(NSExtensionIdentifierName, @"NSExtensionIdentifier")
DARLING_OPAQUE_STRING_VALUE(NSMetadataQueryPerAppExternalDocumentsScope, @"NSMetadataQueryExternalDocumentsScope")
DARLING_OPAQUE_STRING_VALUE(NSProgressFileOperationKindAirDropping, @"NSProgressFileOperationKindReceiving")
DARLING_OPAQUE_STRING_VALUE(NSTypeIdentifierAddressText, @"com.apple.structured-text.address")
DARLING_OPAQUE_STRING_VALUE(NSTypeIdentifierDateText, @"com.apple.structured-text.date")
DARLING_OPAQUE_STRING_VALUE(NSTypeIdentifierPhoneNumberText, @"com.apple.structured-text.telephone-number")
DARLING_OPAQUE_STRING_VALUE(NSTypeIdentifierTransitInformationText, @"com.apple.structured-text.transit-information")
DARLING_OPAQUE_STRING_VALUE(_NSPersonNameComponentPhoneticFamilyNameKeyPath, @"phoneticRepresentation.familyName")
DARLING_OPAQUE_STRING_VALUE(_NSPersonNameComponentPhoneticGivenNameKeyPath, @"phoneticRepresentation.givenName")
DARLING_OPAQUE_STRING_VALUE(_NSPersonNameComponentPhoneticMiddleNameKeyPath, @"phoneticRepresentation.middleName")
