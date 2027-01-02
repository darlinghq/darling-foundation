project(foundation)

remove_sdk_framework(Foundation)

add_subdirectory(services/filecoordinationd)

if(ENABLE_TESTS)
	add_subdirectory(test)
endif()

set(CMAKE_C_FLAGS "${CMAKE_C_FLAGS} -nostdinc -mmacosx-version-min=10.10 \
	-include ${CMAKE_SOURCE_DIR}/src/external/corefoundation/CoreFoundation_Prefix.h \
	-include ${CMAKE_SOURCE_DIR}/src/external/corefoundation/macros.h")

include(darling_framework)

include_directories(
	${CMAKE_SOURCE_DIR}/src/external/darlingserver/include # for the launch requirement spawn policy
	${CMAKE_SOURCE_DIR}/src/external/corefoundation # for `ForFoundationOnly.h`
	${CMAKE_CURRENT_SOURCE_DIR}/include/Foundation
	${CMAKE_CURRENT_SOURCE_DIR}/src
)

add_definitions(
	-DNSBUILDINGFOUNDATION=1
	-DINCLUDE_OBJC
	-DDEPLOYMENT_TARGET_MACOSX=1
	-D__CONSTANT_CFSTRINGS__=1
	-D__CONSTANT_STRINGS__=1
	-DOBJC_OLD_DISPATCH_PROTOTYPES=1
)

set(foundation_sources
	src/_DebugUtils.m
	src/NSAppleScript.m
	src/NSStringCompletions.m
	src/NSDataCompletions.m
	src/NSKeyValueCodingValidation.m
	src/NSObjectScriptKeyValueCoding.m
	src/NSObjectScripting.m
	src/NSNumberFormatterSettings.m
	src/NSBundleLocalizationCompletions.m
	src/NSUndoProgressCompletions.m
	src/NSURLXMLCompletions.m
	src/NSDateStringCompletions.m
	src/NSXPCActivationCompletions.m
	src/NSObjectLegacyCompletions.m
	src/NSAppleEventDescriptorValues.m
	src/NSMiscSmallCompletions.m
	src/NSAddressCheckingResult.m
	src/NSAffineTransform.m
	src/NSAggregateExpression.m
	src/NSAnyKeyExpression.m
	src/NSArchiver.m
	src/NSArray.m
	src/NSAttributedString.m
	src/NSAttributedStringMarkdown.m
	src/NSAutoreleasePool.m
	src/NSBackgroundActivityScheduler.m
	src/NSBetweenPredicateOperator.m
	src/NSBlockExpression.m
	src/NSBlockPredicate.m
	src/NSBOMEncoding.m
	src/NSBundle.m
	src/NSBundleResourceRequest.m
	src/NSByteCountFormatter.m
	src/NSCalendar.m
	src/NSCalendarDate.m
	src/NSCheapMutableString.m
	src/NSClassDescription.m
	src/NSCoder.m
	src/NSCocoaErrorDescriptions.m
	src/NSComparisonPredicate.m
	src/NSComparisonPredicateOperator.m
	src/NSCompoundPredicate.m
	src/NSCompoundPredicateOperator.m
	src/NSConstantValueExpression.m
	src/NSCustomPredicateOperator.m
	src/NSDataDetector.m
	src/NSData.m
	src/NSDateFormatter.m
	src/NSDateCheckingResult.m
	src/NSDate.m
	src/NSDebug.m
	src/NSDecimal.m
	src/NSDecimalNumber.m
	src/NSDictionary.m
	src/NSDirectoryEnumerator.m
	src/NSDistributedLock.m
	src/NSDistributedNotificationCenter.m
	src/NSEnergyFormatter.m
	src/NSEqualityPredicateOperator.m
	src/NSErrorConstants.m
	src/NSErrorUnderlyingErrors.m
	src/NSException.m
	src/NSExpression.m
	src/NSExternals.m
	src/NSFalsePredicate.m
	src/NSFileAttributes.m
	src/NSFileCoordinator.m
	src/NSFileHandle.m
	src/_NSFileIO.m
	src/_NSFileErrors.m
	src/NSFileManager.m
	src/NSFilesystemItemRemoveOperation.m
	src/NSFormatter.m
	src/NSFunctionExpression.m
	src/NSGeometry.m
	src/NSGrammarCheckingResult.m
	src/NSHashTable.m
	src/NSHost.m
	src/NSIndexPath.m
	src/NSIndexSet.m
	src/NSInPredicateOperator.m
	src/NSItemProvider.m
	src/NSItemProvider+FoundationClasses.m
	src/NSJSONSerialization.m
	src/NSKeyedArchiver.m
	src/_NSKeyedCoderOldStyleArray.m
	src/NSKeyedUnarchiver.m
	src/NSKeyPathExpression.m
	src/NSKeyPathSpecifierExpression.m
	src/NSKeyValueAccessor.m
	src/NSKeyValueCodingInternal.m
	src/NSKeyValueCoding.m
	src/NSKeyValueCollectionProxies.m
	src/NSKeyValueComputedProperty.m
	src/NSKeyValueContainerClass.m
	src/NSKeyValueChangeDictionary.m
	src/NSKeyValueNestedProperty.m
	src/NSKeyValueObservance.m
	src/NSKeyValueObservationInfo.m
	src/NSKeyValueObserving.m
	src/NSKeyValueSharedObservers.m
	src/NSKeyValueProperty.m
	src/NSKeyValueUnnestedProperty.m
	src/NSLengthFormatter.m
	src/NSLikePredicateOperator.m
	src/NSLinguisticTagger.m
	src/NSLinkCheckingResult.m
	src/NSLocale.m
	src/NSLocalizableString.m
	src/NSLock.m
	src/NSLocalizedFormatString.m
	src/NSLog.m
	src/NSMapTable.m
	src/NSMassFormatter.m
	src/NSMatchingPredicateOperator.m
	src/NSMutableStringProxy.m
	#src/NSMutableStringProxyForMutableAttributedString.m # duplicate?!
	src/NSNestedDictionary.m
	src/NSNetServices.m
	src/NSNotificationCenter.m
	src/NSNotification.m
	src/NSNotificationQueue.m
	src/NSNumberFormatter.m
	src/NSConstantNumbers.m
	src/NSNumber.m
	src/NSObjCRuntime.m
	src/NSObjectInternal.m
	src/NSObject+NSComparisonMethods.m
	src/NSObject+NSScriptClassDescription.m
	src/NSOperation.m
	src/NSOpaqueStringConstants.m
	src/NSOrthographyCheckingResult.m
	src/NSOrthography.m
	src/NSPathStore.m
	src/NSPathUtilities.m
	src/NSPhoneNumberCheckingResult.m

	src/NSPlatform_Apportable.m  # unrelated
	src/NSPlatform.m
	src/NSPlatform_posix.m
	src/NSPlatform_darwin.m

	src/NSPort.m
	src/NSSocketPort.m
	src/NSSocketPortNameServer.m
	src/NSPortCoder.m
	src/NSPortMessage.m
	src/NSConcretePortCoder.m
	src/NSUnkeyedPortCoder.m
	src/NSKeyedPortCoder.m
	src/NSConnection.m
	src/NSDistantObject.m
	src/NSDistantObjectRequest.m
	src/NSConcreteDistantObjectRequest.m
	src/NSProtocolChecker.m
	src/NSConcreteProtocolChecker.m
	src/NSPortNameServer.m
	src/NSMachBootstrapServer.m

	src/NSPointerArray.m
	src/NSPointerFunctions.m
	src/NSPredicateLexer.m
	src/NSPredicate.m
	src/NSPredicateOperator.m
	src/NSPresentationIntent.m
	src/NSPredicateParser.tab.c
	src/_NSPredicateOperatorUtilities.m
	src/_NSPredicateUtilities.m
	src/NSProcessInfo.m
	src/NSProgress.m
	src/NSProxy.m
	src/NSRange.m
	src/NSRangeEntries.m
	src/NSRaise.m
	src/NSRegularExpressionCheckingResult.m
	src/NSRegularExpression.m
	src/NSRunLoop.m
	src/NSScanner.m
	src/NSSelfExpression.m
	src/NSSetExpression.m
	src/NSSet.m
	src/NSSortDescriptor.m
	src/NSSpellCheckingResult.m
	src/NSString.m
	src/NSStringPredicateOperator.m
	src/NSSubqueryExpression.m
	src/NSReplacementCheckingResult.m
	src/NSSubstringPredicateOperator.m
	src/NSSymbolicExpression.m
	src/NSTask.m
	src/NSTernaryExpression.m
	src/NSTextCheckingResult.m
	src/NSThread.m
	src/NSTimer.m
	src/NSTimeZone.m
	src/NSTokenMatchingPredicateOperator.m
	src/NSTransitInformationCheckingResult.m
	src/NSTruePredicate.m
	src/NSUbiquitousKeyValueStore.m
	src/NSUndoGroup.m
	src/NSUndoManager.m
	src/NSUserActivity.m
	src/NSUserDefaults.m
	src/NSURLComponents.m
	src/NSURLError.m
	src/NSURLHandle.m
	src/NSStreamConstants.m
	src/NSURL.m
	src/NSURLFileTypeMappings.m
	src/NSUUID.m
	src/NSValue.m
	src/NSValueTransformer.m
	src/NSVariableAssignmentExpression.m
	src/NSVariableExpression.m
	src/NSWebKitSupport.m
	src/NSXMLDocument.m
	src/NSXMLDTD.m
	src/NSXMLDTDNode.m
	src/NSXMLElement.m
	src/NSXMLNode.m
	src/NSXMLParser.m

	src/NSXPCInterface.m
	src/NSXPCConnection.m
	src/NSXPCCoder.m
	src/_NSXPCDistantObject.m
	src/NSXPCDecoder.m
	src/NSXPCEncoder.m
	src/NSXPCSerialization.c
	src/NSXPCSerializationObjC.m

	src/NSZone.m
	src/NSSecurityScopedURLWrapper.m

	src/NSConcreteHashTable.m
	src/NSConcreteMapTable.m
	src/NSCallBacks.m

	src/NSSpellServer.m
	src/NSSpellEngine.m
	src/NSFileWrapper.m
	src/NSFileWrapperSerialization.m
	src/NSAppleEventDescriptor.m
	src/NSAEDescriptorTranslator.m

	src/NSXPCConnection.m
	src/NSAppleEventManager.m
	src/NSAppleEventManagerHandlers.m
	src/NSDateComponentsFormatter.m
	src/NSMeasurementFormatter.m
	src/NSAppleScript.m
	src/NSMetadata.m
	src/NSExtensionContext.m
	src/NSFileVersion.m
	src/NSExtensionItem.m
	src/NSISO8601DateFormatter.m
	src/NSScriptObjectSpecifiers.m
	src/NSScriptCoercionHandler.m
	src/NSScriptCommand.m
	src/NSScriptCommandDescription.m
	src/NSScriptClassDescription.m
	src/NSScriptExecutionContext.m
	src/NSScriptStandardSuiteCommands.m
	src/NSScriptSuiteRegistry.m
	src/NSScriptWhoseTests.m
	src/NSUserNotification.m
	src/NSUserScriptTask.m
	src/NSDateInterval.m
	src/NSDateIntervalFormatter.m
	src/NSPersonNameComponents.m
	src/NSGarbageCollector.m
	src/NSUnarchiver.m
	src/NSDeserializer.m
	src/NSPortNameServer.m
	src/NSHFSFileTypes.m
	src/NSMeasurement.m
	src/NSUnit.m
	src/NSDimension.m
	src/NSUnitConverter.m
	src/NSUnitConverterLinear.m
	src/NSUnitDimensions.m
	src/NSDeprecatedKeyValueCoding.m
	src/NSCFType.m
	src/NSOrderedCollectionChange.m
	src/NSOrderedCollectionDifference.m
	src/NSOrderedCollectionDiffing.m
	src/NSMorphology.m
	src/NSMorphologyPronoun.m
	src/NSInflectionRule.m
	src/NSTermOfAddress.m
	src/NSListFormatter.m
	src/NSRelativeDateTimeFormatter.m
	src/NSPersonNameComponentsFormatter.m
)

# Includes ObjC headers -> must be compiled as ObjC
set_source_files_properties(src/NSPredicateParser.tab.c PROPERTIES COMPILE_FLAGS "-x objective-c -fblocks")
# the decoder raises Objective-C exceptions from blocks that this C file calls; they must unwind through its frames
set_source_files_properties(src/NSXPCSerialization.c PROPERTIES COMPILE_FLAGS "-fexceptions")

set(DYLIB_COMPAT_VERSION "300.0.0")
set(DYLIB_CURRENT_VERSION "1349.0.0")

set(FRAMEWORK_VERSION "C")

generate_sdk_framework(Foundation
    VERSION ${FRAMEWORK_VERSION}
    HEADER "include/Foundation"
)

add_separated_framework(Foundation
    FAT
	CURRENT_VERSION
	SOURCES
		${foundation_sources}
	RESOURCES
		Info.plist Info.plist
	VERSION ${FRAMEWORK_VERSION}
	DEPENDENCIES
		objc
		system
		CoreFoundation
		CFNetwork_firstpass
		# Foundation re-exports the Auto Layout classes of CoreAutoLayout (reexport_*.exp); CoreAutoLayout links
		# the finished Foundation upward, so Foundation links its first pass
		CoreAutoLayout_firstpass
		# the attribute constants of NSMetadata are Metadata's, which Foundation re-exports (reexport_metadata.exp)
		Metadata
		xml2
		compression
	LINK_FLAGS " -Wl,-reexport_library,${CMAKE_BINARY_DIR}/src/external/corefoundation/CoreFoundation \
				-Wl,-reexport_library,${CMAKE_BINARY_DIR}/src/external/objc4/runtime/libobjc.A.dylib"
)

# The ppc slice (opt-in, see cmake/darling_ppc.cmake): the same sources, built with the GCC cross toolchain, from a copy
# without the annotations clang accepts and GCC does not (as for CoreFoundation, whose copy of the tree provides the headers)
if (DARLING_PPC)
	set(fnd_ppc_mirror "${CMAKE_CURRENT_BINARY_DIR}/ppc-mirror/foundation")
	set(cf_ppc_mirror_dir "${CMAKE_BINARY_DIR}/src/external/corefoundation/ppc-mirror")
	set(foundation_ppc_sources "")
	foreach (source IN LISTS foundation_sources)
		# NSXPC* (XPC connections between processes) did not exist on Mac OS X 10.5
		if (NOT source MATCHES "^/" AND NOT source MATCHES "\\.S$" AND NOT source MATCHES "NSXPC")
			list(APPEND foundation_ppc_sources "${fnd_ppc_mirror}/${source}")
		endif ()
	endforeach ()
	list(REMOVE_DUPLICATES foundation_ppc_sources)
	darling_ppc_mirror(foundation_ppc_mirror_target "${CMAKE_CURRENT_SOURCE_DIR}" "${fnd_ppc_mirror}" BYPRODUCTS ${foundation_ppc_sources})
	darling_ppc_library(Foundation
		SOURCES ${foundation_ppc_sources}
		COMPILE_DEPENDS "${fnd_ppc_mirror}.stamp" "${cf_ppc_mirror_dir}/corefoundation.stamp"
		DEFINITIONS -DNSBUILDINGFOUNDATION=1 -DINCLUDE_OBJC -DDEPLOYMENT_TARGET_MACOSX=1 -D__CONSTANT_CFSTRINGS__=1
			-D__CONSTANT_STRINGS__=1 -DOBJC_OLD_DISPATCH_PROTOTYPES=1
		INCLUDE_DIRECTORIES
			"${cf_ppc_mirror_dir}/corefoundation" "${cf_ppc_mirror_dir}/corefoundation/include"
			"${fnd_ppc_mirror}/include" "${fnd_ppc_mirror}/include/Foundation" "${fnd_ppc_mirror}/src"
			"${fnd_ppc_mirror}/internal_include"
		COMPILE_OPTIONS
			-x objective-c -fnext-runtime -fobjc-exceptions -fconstant-cfstrings
			-include "${cf_ppc_mirror_dir}/corefoundation/CoreFoundation_Prefix.h"
			-include "${cf_ppc_mirror_dir}/corefoundation/macros.h"
		OUTPUT_NAME Foundation
		INSTALL_NAME /System/Library/Frameworks/Foundation.framework/Versions/C/Foundation
		COMPATIBILITY_VERSION ${DYLIB_COMPAT_VERSION}
		CURRENT_VERSION ${DYLIB_CURRENT_VERSION}
		# the isa that constant strings of the fragile Objective-C runtime point at is the NSConstantString class itself
		LINK_OPTIONS -alias .objc_class_name_NSConstantString __NSConstantStringClassReference
		# what the other slices link; CFNetwork is circular with Foundation (it links the finished Foundation), so Foundation
		# links its first pass, as the other slices do (NSNetServices.m calls CFNetServiceBrowserCreate)
		LIBRARIES system xml2 icucore
		FIRSTPASS_SIBLINGS CFNetwork
		REEXPORT CoreFoundation objc
		STATIC_LIBGCC)
	add_dependencies(Foundation_ppc foundation_ppc_mirror_target cf_ppc_mirror)
	# the ppc slice goes into the framework's fat file once the other slices have been joined
	darling_ppc_merge(Foundation Foundation)
	add_dependencies(Foundation_ppc_merge Foundation_lipo)
endif ()

# if (TARGET_i386)
# set_property(
# 	TARGET CoreFoundation_i386 APPEND_STRING PROPERTY
# 	LINK_FLAGS " -Wl,-reexported_symbols_list,${CMAKE_CURRENT_SOURCE_DIR}/reexport_i386.exp")
# endif (TARGET_i386)
if (TARGET_i386)
set_property(
	TARGET Foundation_i386 APPEND_STRING PROPERTY
	LINK_FLAGS " -Wl,-reexported_symbols_list,${CMAKE_CURRENT_SOURCE_DIR}/reexport_coreautolayout_i386.exp \
		-Wl,-alias,.objc_class_name_NSConstantString,__NSConstantStringClassReference"
)
# A change to the list relinks Foundation.
set_property(
	TARGET Foundation_i386 APPEND_STRING PROPERTY
	LINK_FLAGS " -Wl,-reexported_symbols_list,${CMAKE_CURRENT_SOURCE_DIR}/reexport_metadata.exp"
)
set_property(TARGET Foundation_i386 APPEND PROPERTY LINK_DEPENDS ${CMAKE_CURRENT_SOURCE_DIR}/reexport_metadata.exp)
set_property(TARGET Foundation_i386 APPEND PROPERTY LINK_DEPENDS ${CMAKE_CURRENT_SOURCE_DIR}/reexport_coreautolayout_i386.exp)
endif (TARGET_i386)
if (TARGET_x86_64)
set_property(
	TARGET Foundation_x86_64 APPEND_STRING PROPERTY
	LINK_FLAGS " -Wl,-reexported_symbols_list,${CMAKE_CURRENT_SOURCE_DIR}/reexport_x86_64.exp"
)
# A change to the list relinks Foundation.
set_property(
	TARGET Foundation_x86_64 APPEND_STRING PROPERTY
	LINK_FLAGS " -Wl,-reexported_symbols_list,${CMAKE_CURRENT_SOURCE_DIR}/reexport_metadata.exp"
)
set_property(TARGET Foundation_x86_64 APPEND PROPERTY LINK_DEPENDS ${CMAKE_CURRENT_SOURCE_DIR}/reexport_metadata.exp)
set_property(TARGET Foundation_x86_64 APPEND PROPERTY LINK_DEPENDS ${CMAKE_CURRENT_SOURCE_DIR}/reexport_x86_64.exp)
endif (TARGET_x86_64)
if (TARGET_ARM64)
set_property(
	TARGET Foundation_arm64 APPEND_STRING PROPERTY
	LINK_FLAGS " -Wl,-reexported_symbols_list,${CMAKE_CURRENT_SOURCE_DIR}/reexport_arm64.exp"
)
# A change to the list relinks Foundation.
set_property(
	TARGET Foundation_arm64 APPEND_STRING PROPERTY
	LINK_FLAGS " -Wl,-reexported_symbols_list,${CMAKE_CURRENT_SOURCE_DIR}/reexport_metadata.exp"
)
set_property(TARGET Foundation_arm64 APPEND PROPERTY LINK_DEPENDS ${CMAKE_CURRENT_SOURCE_DIR}/reexport_metadata.exp)
set_property(TARGET Foundation_arm64 APPEND PROPERTY LINK_DEPENDS ${CMAKE_CURRENT_SOURCE_DIR}/reexport_arm64.exp)
endif (TARGET_ARM64)

# Since macOS 14 the Swift Foundation overlay lives in Foundation.framework itself, so applications bind symbols
# such as $sSS10FoundationE19_bridgeToObjectiveCSo8NSStringCyF to Foundation. Foundation therefore re-exports
# the overlay, /usr/lib/swift/libswiftFoundation.dylib, which darling-swift builds from source (target
# swiftFoundation) when a Swift toolchain is available (cmake/swift_toolchain.cmake).
#
# The overlay links against Foundation, so Foundation cannot link against the finished overlay. It re-exports an
# empty placeholder dylib with the overlay's install name instead, which is all the re-export load command needs.
# The overlay is installed at that install name and dyld loads it from there. ld64 follows the re-export by install
# name when a client links Foundation, so the Swift dylib install-name map in cmake/swift_dylib_map.cmake
# (-dylib_file) must be applied to that link.
#
# Without a Swift toolchain there is no overlay to re-export, so Foundation is built without the re-export.
if (SWIFT_TOOLCHAIN_FOUND AND BUILD_TARGET_64BIT)
	set(DYLIB_INSTALL_NAME "/usr/lib/swift/libswiftFoundation.dylib")
	set(DARLING_LIB_64BIT_ONLY TRUE)
	add_darling_library(swiftFoundation_placeholder SHARED swift_overlay_placeholder.c)
	set(DARLING_LIB_64BIT_ONLY FALSE)
	unset(DYLIB_INSTALL_NAME)
	target_link_libraries(swiftFoundation_placeholder system)
	set_target_properties(swiftFoundation_placeholder PROPERTIES
		LINKER_LANGUAGE C
		OUTPUT_NAME "swiftFoundation_placeholder")
	# The overlay has every 64-bit slice
	foreach (arch IN LISTS DARLING_ARCHS_64BIT)
		reexport(Foundation_${arch} swiftFoundation_placeholder
			"${CMAKE_CURRENT_BINARY_DIR}/libswiftFoundation_placeholder.dylib")
	endforeach ()
elseif (NOT SWIFT_TOOLCHAIN_FOUND)
	message(STATUS "Foundation: no Swift toolchain, so no Swift overlay to re-export")
endif ()

add_darling_executable(defaults tools/defaults.c)
target_link_libraries(defaults CoreFoundation)
install(TARGETS defaults DESTINATION libexec/darling/usr/bin)
install(FILES tools/defaults.1 DESTINATION libexec/darling/usr/share/man/man1)

add_darling_executable(plutil tools/plutil.m)
target_link_libraries(plutil Foundation)
install(TARGETS plutil DESTINATION libexec/darling/usr/bin)
