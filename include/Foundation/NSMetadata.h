#import <Foundation/NSObject.h>
#import <Foundation/NSDate.h>

@class NSString, NSArray, NSDictionary, NSPredicate, NSMetadataQuery;
@class NSMetadataItem, NSMetadataQueryAttributeValueTuple, NSMetadataQueryResultGroup, NSOperationQueue, NSURL;

FOUNDATION_EXPORT NSString * const NSMetadataQueryDidStartGatheringNotification;
FOUNDATION_EXPORT NSString * const NSMetadataQueryGatheringProgressNotification;
FOUNDATION_EXPORT NSString * const NSMetadataQueryDidFinishGatheringNotification;
FOUNDATION_EXPORT NSString * const NSMetadataQueryDidUpdateNotification;
FOUNDATION_EXPORT NSString * const NSMetadataQueryResultContentRelevanceAttribute;
FOUNDATION_EXPORT NSString * const NSMetadataQueryUbiquitousDocumentsScope;
FOUNDATION_EXPORT NSString * const NSMetadataQueryUbiquitousDataScope;
FOUNDATION_EXPORT NSString * const NSMetadataItemFSNameKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemDisplayNameKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemURLKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemContentTypeKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemPathKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemFSSizeKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemFSCreationDateKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemFSContentChangeDateKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemIsUbiquitousKey;
FOUNDATION_EXPORT NSString * const NSMetadataUbiquitousItemHasUnresolvedConflictsKey;
FOUNDATION_EXPORT NSString * const NSMetadataUbiquitousItemIsDownloadedKey;
FOUNDATION_EXPORT NSString * const NSMetadataUbiquitousItemIsDownloadingKey;
FOUNDATION_EXPORT NSString * const NSMetadataUbiquitousItemIsUploadedKey;
FOUNDATION_EXPORT NSString * const NSMetadataUbiquitousItemIsUploadingKey;
FOUNDATION_EXPORT NSString * const NSMetadataUbiquitousItemPercentDownloadedKey;
FOUNDATION_EXPORT NSString * const NSMetadataUbiquitousItemPercentUploadedKey;
FOUNDATION_EXPORT NSString * const NSMetadataUbiquitousItemDownloadingStatusKey;
FOUNDATION_EXPORT NSString * const NSMetadataUbiquitousItemDownloadingStatusNotDownloaded;
FOUNDATION_EXPORT NSString * const NSMetadataUbiquitousItemDownloadingStatusDownloaded;
FOUNDATION_EXPORT NSString * const NSMetadataUbiquitousItemDownloadingStatusCurrent;
FOUNDATION_EXPORT NSString * const NSMetadataQueryLocalComputerScope;
FOUNDATION_EXPORT NSString * const NSMetadataQueryUserHomeScope;
FOUNDATION_EXPORT NSString * const NSMetadataQueryNetworkScope;
FOUNDATION_EXPORT NSString * const NSMetadataQueryIndexedLocalComputerScope;
FOUNDATION_EXPORT NSString * const NSMetadataQueryIndexedNetworkScope;

FOUNDATION_EXPORT NSString * const NSMetadataItemAcquisitionMakeKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemAcquisitionModelKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemAlbumKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemAltitudeKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemApertureKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemAppleLoopDescriptorsKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemAppleLoopsKeyFilterTypeKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemAppleLoopsLoopModeKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemAppleLoopsRootKeyKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemApplicationCategoriesKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemAttributeChangeDateKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemAudiencesKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemAudioBitRateKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemAudioChannelCountKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemAudioEncodingApplicationKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemAudioSampleRateKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemAudioTrackNumberKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemAuthorAddressesKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemAuthorEmailAddressesKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemAuthorsKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemBitsPerSampleKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemCFBundleIdentifierKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemCameraOwnerKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemCityKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemCodecsKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemColorSpaceKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemCommentKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemComposerKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemContactKeywordsKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemContentCreationDateKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemContentModificationDateKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemContentTypeTreeKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemContributorsKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemCopyrightKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemCountryKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemCoverageKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemCreatorKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemDateAddedKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemDeliveryTypeKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemDescriptionKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemDirectorKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemDownloadedDateKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemDueDateKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemDurationSecondsKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemEXIFGPSVersionKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemEXIFVersionKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemEditorsKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemEmailAddressesKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemEncodingApplicationsKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemExecutableArchitecturesKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemExecutablePlatformKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemExposureModeKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemExposureProgramKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemExposureTimeSecondsKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemExposureTimeStringKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemFNumberKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemFinderCommentKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemFlashOnOffKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemFocalLength35mmKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemFocalLengthKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemFontsKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemGPSAreaInformationKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemGPSDOPKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemGPSDateStampKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemGPSDestBearingKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemGPSDestDistanceKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemGPSDestLatitudeKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemGPSDestLongitudeKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemGPSDifferentalKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemGPSMapDatumKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemGPSMeasureModeKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemGPSProcessingMethodKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemGPSStatusKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemGPSTrackKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemGenreKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemHasAlphaChannelKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemHeadlineKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemISOSpeedKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemIdentifierKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemImageDirectionKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemInformationKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemInstantMessageAddressesKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemInstructionsKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemIsApplicationManagedKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemIsGeneralMIDISequenceKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemIsLikelyJunkKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemKeySignatureKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemKeywordsKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemKindKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemLanguagesKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemLastUsedDateKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemLatitudeKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemLayerNamesKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemLensModelKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemLongitudeKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemLyricistKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemMaxApertureKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemMediaTypesKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemMeteringModeKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemMusicalGenreKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemMusicalInstrumentCategoryKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemMusicalInstrumentNameKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemNamedLocationKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemNumberOfPagesKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemOrganizationsKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemOrientationKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemOriginalFormatKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemOriginalSourceKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemPageHeightKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemPageWidthKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemParticipantsKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemPerformersKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemPhoneNumbersKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemPixelCountKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemPixelHeightKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemPixelWidthKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemProducerKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemProfileNameKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemProjectsKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemPublishersKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemRecipientAddressesKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemRecipientEmailAddressesKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemRecipientsKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemRecordingDateKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemRecordingYearKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemRedEyeOnOffKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemResolutionHeightDPIKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemResolutionWidthDPIKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemRightsKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemSecurityMethodKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemSpeedKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemStarRatingKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemStateOrProvinceKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemStreamableKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemSubjectKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemTempoKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemTextContentKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemThemeKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemTimeSignatureKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemTimestampKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemTitleKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemTotalBitRateKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemVersionKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemVideoBitRateKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemWhereFromsKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemWhiteBalanceKey;
FOUNDATION_EXPORT NSString * const NSMetadataItemXMPCredit;
FOUNDATION_EXPORT NSString * const NSMetadataItemXMPDigitalSourceType;
FOUNDATION_EXPORT NSString * const NSMetadataQueryUpdateAddedItemsKey;
FOUNDATION_EXPORT NSString * const NSMetadataQueryUpdateChangedItemsKey;
FOUNDATION_EXPORT NSString * const NSMetadataQueryUpdateRemovedItemsKey;

@protocol NSMetadataQueryDelegate <NSObject>
@optional

- (id)metadataQuery:(NSMetadataQuery *)query replacementObjectForResultObject:(NSMetadataItem *)result;
- (id)metadataQuery:(NSMetadataQuery *)query replacementValueForAttribute:(NSString *)attrName value:(id)attrValue;

@end

@interface NSMetadataQuery : NSObject {
@private
    struct _NSMetadataQueryOptions *_queryOptions;
}

- (id)init;
@property (assign) id <NSMetadataQueryDelegate> delegate;
@property (copy) NSPredicate *predicate;
@property (copy) NSArray *sortDescriptors;
@property (copy) NSArray *valueListAttributes;
@property (copy) NSArray *groupingAttributes;
@property NSTimeInterval notificationBatchingInterval;
@property (copy) NSArray *searchScopes;
@property (nullable, retain) NSOperationQueue *operationQueue API_AVAILABLE(macos(10.9));
@property (nullable, copy) NSArray *searchItems API_AVAILABLE(macos(10.9));
#if __BLOCKS__
- (void)enumerateResultsUsingBlock:(void (^)(id result, NSUInteger index, BOOL *stop))block API_AVAILABLE(macos(10.9));
- (void)enumerateResultsWithOptions:(NSEnumerationOptions)options usingBlock:(void (^)(id result, NSUInteger index, BOOL *stop))block API_AVAILABLE(macos(10.9));
#endif
- (BOOL)startQuery;
- (void)stopQuery;
@property (readonly, getter=isStarted) BOOL started;
@property (readonly, getter=isGathering) BOOL gathering;
@property (readonly, getter=isStopped) BOOL stopped;
- (void)disableUpdates;
- (void)enableUpdates;
@property (readonly) NSUInteger resultCount;
- (id)resultAtIndex:(NSUInteger)idx;
@property (readonly, copy) NSArray *results;
- (NSUInteger)indexOfResult:(id)result;
@property (readonly, copy) NSDictionary *valueLists;
@property (readonly, copy) NSArray *groupedResults;
- (id)valueOfAttribute:(NSString *)attrName forResultAtIndex:(NSUInteger)idx;

@end

@interface NSMetadataItem : NSObject {
@private
    NSDictionary *_itemAttributes;
}

- (nullable instancetype)initWithURL:(NSURL *)url API_AVAILABLE(macos(10.9));

- (id)valueForAttribute:(NSString *)key;
- (NSDictionary *)valuesForAttributes:(NSArray *)keys;
- (NSArray *)attributes;

@end

@interface NSMetadataQueryAttributeValueTuple : NSObject

- (NSString *)attribute;
- (id)value;
- (NSUInteger)count;

@end

@interface NSMetadataQueryResultGroup : NSObject

- (NSString *)attribute;
- (id)value;
- (NSArray *)subgroups;
- (NSUInteger)resultCount;
- (id)resultAtIndex:(NSUInteger)idx;
- (NSArray *)results;

@end
