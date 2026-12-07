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

// QUIRK (inference tier, owner review needed: AGENTS.md section 3): string constants that programs compiled for macOS
// bind from Foundation and read at run time. Foundation does not define them (NSAssertionHandlerKey is only declared,
// in NSException.h), so a program that reads one finds no definition and faults on the address the loader keeps for a
// missing data export. Each is an opaque string whose value is its own name, the convention of Foundation's string
// constants, so that it is a distinct non-nil key or notification name; the exception is NSLocaleCalendarIdentifier,
// whose value is the one of the CoreFoundation locale key it names (CFLocaleKeys.c: "calendar"). The meaning of the
// private ones (a leading underscore) is not known and none is documented; the public ones are listed by name only
// and carry no behavior here. Searching swift-corelibs-foundation and swift-foundation (tag swift-6.3.3-RELEASE) found
// a definition only for NSURLErrorBackgroundTaskCancelledReasonKey (NSURLError.swift, value equal to its name).
//
// Evidence: the names come from the dynamic linker's diagnostic list of data imports from Foundation that no image
// satisfies; one of them (the asset pack notification) was read by a framework during its initialisation, at the address
// the loader reserved for it. No Apple binary, cache or disassembly was inspected.
#define DARLING_OPAQUE_STRING_VALUE(name, value) \
	__attribute__((visibility("default"))) NSString* const name = value;
#define DARLING_OPAQUE_STRING(name) DARLING_OPAQUE_STRING_VALUE(name, @#name)

DARLING_OPAQUE_STRING(NSAssertionHandlerKey)
DARLING_OPAQUE_STRING(NSBundleResourceRequestLowDiskSpaceNotification)
DARLING_OPAQUE_STRING(NSDateFormatterPatternCharacterKey)
DARLING_OPAQUE_STRING(NSDateFormatterPatternLiteralKey)
DARLING_OPAQUE_STRING(NSDateFormatterPatternRangeKey)
DARLING_OPAQUE_STRING(NSDateFormatterPatternStringKey)
DARLING_OPAQUE_STRING(NSDetailedErrorsKey)
DARLING_OPAQUE_STRING(NSExtensionErrorDomain)
DARLING_OPAQUE_STRING(NSExtensionHostDidBecomeActiveNotification)
DARLING_OPAQUE_STRING(NSExtensionHostDidEnterBackgroundNotification)
DARLING_OPAQUE_STRING(NSExtensionHostWillEnterForegroundNotification)
DARLING_OPAQUE_STRING(NSExtensionHostWillResignActiveNotification)
DARLING_OPAQUE_STRING(NSExtensionSubsystemOptionsUIHostContextUIKitKey)
DARLING_OPAQUE_STRING(NSInflectionConceptsKey)
DARLING_OPAQUE_STRING(NSItemProviderOptionsDispatchModeKey)
DARLING_OPAQUE_STRING(NSListItemDelimiterAttributeName)
DARLING_OPAQUE_STRING_VALUE(NSLocaleCalendarIdentifier, @"calendar")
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
DARLING_OPAQUE_STRING(NSProgressEstimatedTimeKey)
DARLING_OPAQUE_STRING(NSProgressFileDisplayNameKey)
DARLING_OPAQUE_STRING(NSProgressFileDownloadingSourceURLKey)
DARLING_OPAQUE_STRING(NSProgressFileIconOriginalRectKey)
DARLING_OPAQUE_STRING(NSProgressFileLocationCanChangeKey)
DARLING_OPAQUE_STRING(NSProgressLocalizedDescriptionFileSizeFormatterOptionsKey)
DARLING_OPAQUE_STRING(NSProgressLocalizedDescriptionTimeRemainingFormatterKey)
DARLING_OPAQUE_STRING(NSProgressSuppressUnitCountInAdditionalDescriptionKey)
DARLING_OPAQUE_STRING(NSProgressUseItemDescriptionKey)
DARLING_OPAQUE_STRING(NSURLErrorBackgroundTaskCancelledReasonKey)
DARLING_OPAQUE_STRING(NSURLErrorNetworkUnavailableReasonKey)
DARLING_OPAQUE_STRING(NSURLUbiquitousSharedItemOwnerNameKey)
DARLING_OPAQUE_STRING(_NSBundleResourceRequestAssetPackNotificationAssetPackIDKey)
DARLING_OPAQUE_STRING(_NSBundleResourceRequestAssetPackUnpinnedNotification)
DARLING_OPAQUE_STRING(_NSDoNotDisturbDisabledNotification)
DARLING_OPAQUE_STRING(_NSDoNotDisturbEnabledNotification)
DARLING_OPAQUE_STRING(_NSProgressRemoteLocalizedAdditionalDescriptionKey)
DARLING_OPAQUE_STRING(_NSProgressRemoteLocalizedDescriptionKey)
DARLING_OPAQUE_STRING(_NSXPCConnectionInvocationReplyToSelectorKey)
DARLING_OPAQUE_STRING(_NSXPCConnectionInvocationReplyUserInfoKey)
