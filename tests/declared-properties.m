/* Copyright (C) 2026 Lubos Dolezel */

/* Properties of Foundation classes which the public headers declare are declared properties at run time, with the
 * declared attributes. */
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#include <stdio.h>
#include <string.h>

static const struct {
    const char *className, *name, *flags, *getter;
} properties[] = {
    {"NSArray", "count", "R", ""},
    {"NSBundle", "loaded", "R", "isLoaded"},
    {"NSBundle", "resourceURL", "RC", ""},
    {"NSBundle", "executableURL", "RC", ""},
    {"NSBundle", "privateFrameworksURL", "RC", ""},
    {"NSBundle", "sharedFrameworksURL", "RC", ""},
    {"NSBundle", "sharedSupportURL", "RC", ""},
    {"NSBundle", "builtInPlugInsURL", "RC", ""},
    {"NSBundle", "appStoreReceiptURL", "RC", ""},
    {"NSBundle", "resourcePath", "RC", ""},
    {"NSBundle", "executablePath", "RC", ""},
    {"NSBundle", "privateFrameworksPath", "RC", ""},
    {"NSBundle", "sharedFrameworksPath", "RC", ""},
    {"NSBundle", "sharedSupportPath", "RC", ""},
    {"NSBundle", "builtInPlugInsPath", "RC", ""},
    {"NSBundle", "principalClass", "R", ""},
    {"NSBundle", "localizations", "RC", ""},
    {"NSBundle", "developmentLocalization", "RC", ""},
    {"NSBundle", "executableArchitectures", "RC", ""},
    {"NSCache", "name", "C", ""},
    {"NSCache", "delegate", "", ""},
    {"NSCache", "totalCostLimit", "", ""},
    {"NSCache", "countLimit", "", ""},
    {"NSCache", "evictsObjectsWithDiscardedContent", "", ""},
    {"NSCalendar", "calendarIdentifier", "RC", ""},
    {"NSCalendar", "locale", "C", ""},
    {"NSCalendar", "timeZone", "C", ""},
    {"NSCalendar", "firstWeekday", "", ""},
    {"NSCalendar", "minimumDaysInFirstWeek", "", ""},
    {"NSCalendar", "eraSymbols", "RC", ""},
    {"NSCalendar", "longEraSymbols", "RC", ""},
    {"NSCalendar", "monthSymbols", "RC", ""},
    {"NSCalendar", "shortMonthSymbols", "RC", ""},
    {"NSCalendar", "veryShortMonthSymbols", "RC", ""},
    {"NSCalendar", "standaloneMonthSymbols", "RC", ""},
    {"NSCalendar", "shortStandaloneMonthSymbols", "RC", ""},
    {"NSCalendar", "veryShortStandaloneMonthSymbols", "RC", ""},
    {"NSCalendar", "weekdaySymbols", "RC", ""},
    {"NSCalendar", "shortWeekdaySymbols", "RC", ""},
    {"NSCalendar", "veryShortWeekdaySymbols", "RC", ""},
    {"NSCalendar", "standaloneWeekdaySymbols", "RC", ""},
    {"NSCalendar", "shortStandaloneWeekdaySymbols", "RC", ""},
    {"NSCalendar", "veryShortStandaloneWeekdaySymbols", "RC", ""},
    {"NSCalendar", "quarterSymbols", "RC", ""},
    {"NSCalendar", "shortQuarterSymbols", "RC", ""},
    {"NSCalendar", "standaloneQuarterSymbols", "RC", ""},
    {"NSCalendar", "shortStandaloneQuarterSymbols", "RC", ""},
    {"NSCalendar", "AMSymbol", "RC", ""},
    {"NSCalendar", "PMSymbol", "RC", ""},
    {"NSDateComponents", "calendar", "C", ""},
    {"NSDateComponents", "timeZone", "C", ""},
    {"NSDateComponents", "era", "", ""},
    {"NSDateComponents", "year", "", ""},
    {"NSDateComponents", "month", "", ""},
    {"NSDateComponents", "day", "", ""},
    {"NSDateComponents", "hour", "", ""},
    {"NSDateComponents", "minute", "", ""},
    {"NSDateComponents", "second", "", ""},
    {"NSDateComponents", "nanosecond", "", ""},
    {"NSDateComponents", "weekday", "", ""},
    {"NSDateComponents", "weekdayOrdinal", "", ""},
    {"NSDateComponents", "quarter", "", ""},
    {"NSDateComponents", "weekOfMonth", "", ""},
    {"NSDateComponents", "weekOfYear", "", ""},
    {"NSDateComponents", "yearForWeekOfYear", "", ""},
    {"NSDateComponents", "leapMonth", "", "isLeapMonth"},
    {"NSDateComponents", "date", "RC", ""},
    {"NSData", "length", "R", ""},
    {"NSMutableData", "length", "", ""},
    {"NSDateFormatter", "eraSymbols", "C", ""},
    {"NSDateFormatter", "monthSymbols", "C", ""},
    {"NSDateFormatter", "shortMonthSymbols", "C", ""},
    {"NSDateFormatter", "weekdaySymbols", "C", ""},
    {"NSDateFormatter", "shortWeekdaySymbols", "C", ""},
    {"NSDateFormatter", "AMSymbol", "C", ""},
    {"NSDateFormatter", "PMSymbol", "C", ""},
    {"NSDateFormatter", "longEraSymbols", "C", ""},
    {"NSDateFormatter", "veryShortMonthSymbols", "C", ""},
    {"NSDateFormatter", "standaloneMonthSymbols", "C", ""},
    {"NSDateFormatter", "shortStandaloneMonthSymbols", "C", ""},
    {"NSDateFormatter", "veryShortStandaloneMonthSymbols", "C", ""},
    {"NSDateFormatter", "veryShortWeekdaySymbols", "C", ""},
    {"NSDateFormatter", "standaloneWeekdaySymbols", "C", ""},
    {"NSDateFormatter", "shortStandaloneWeekdaySymbols", "C", ""},
    {"NSDateFormatter", "veryShortStandaloneWeekdaySymbols", "C", ""},
    {"NSDateFormatter", "quarterSymbols", "C", ""},
    {"NSDateFormatter", "shortQuarterSymbols", "C", ""},
    {"NSDateFormatter", "standaloneQuarterSymbols", "C", ""},
    {"NSDateFormatter", "shortStandaloneQuarterSymbols", "C", ""},
    {"NSDecimalNumber", "doubleValue", "R", ""},
    {"NSDictionary", "count", "R", ""},
    {"NSDictionary", "description", "RC", ""},
    {"NSException", "name", "RC", ""},
    {"NSException", "reason", "RC", ""},
    {"NSException", "userInfo", "RC", ""},
    {"NSException", "callStackReturnAddresses", "RC", ""},
    {"NSException", "callStackSymbols", "RC", ""},
    {"NSFileHandle", "availableData", "RC", ""},
    {"NSFileHandle", "offsetInFile", "R", ""},
    {"NSFileManager", "currentDirectoryPath", "RC", ""},
    {"NSFileManager", "ubiquityIdentityToken", "RC", ""},
    {"NSDirectoryEnumerator", "fileAttributes", "RC", ""},
    {"NSDirectoryEnumerator", "directoryAttributes", "RC", ""},
    {"NSDirectoryEnumerator", "level", "R", ""},
    {"NSHTTPCookieStorage", "cookies", "RC", ""},
    {"NSHTTPCookieStorage", "cookieAcceptPolicy", "", ""},
    {"NSHost", "localizedName", "RC", ""},
    {"NSHost", "name", "RC", ""},
    {"NSHost", "names", "RC", ""},
    {"NSHost", "address", "RC", ""},
    {"NSHost", "addresses", "RC", ""},
    {"NSIndexPath", "length", "R", ""},
    {"NSIndexSet", "count", "R", ""},
    {"NSIndexSet", "firstIndex", "R", ""},
    {"NSIndexSet", "lastIndex", "R", ""},
    {"NSKeyedArchiver", "delegate", "", ""},
    {"NSKeyedArchiver", "outputFormat", "", ""},
    {"NSKeyedUnarchiver", "delegate", "", ""},
    {"NSLock", "name", "C", ""},
    {"NSRecursiveLock", "name", "C", ""},
    {"NSCondition", "name", "C", ""},
    {"NSMetadataQuery", "delegate", "", ""},
    {"NSMetadataQuery", "predicate", "C", ""},
    {"NSMetadataQuery", "sortDescriptors", "C", ""},
    {"NSMetadataQuery", "valueListAttributes", "C", ""},
    {"NSMetadataQuery", "groupingAttributes", "C", ""},
    {"NSMetadataQuery", "notificationBatchingInterval", "", ""},
    {"NSMetadataQuery", "searchScopes", "C", ""},
    {"NSMetadataQuery", "started", "R", "isStarted"},
    {"NSMetadataQuery", "gathering", "R", "isGathering"},
    {"NSMetadataQuery", "stopped", "R", "isStopped"},
    {"NSMetadataQuery", "resultCount", "R", ""},
    {"NSMetadataQuery", "results", "RC", ""},
    {"NSMetadataQuery", "valueLists", "RC", ""},
    {"NSMetadataQuery", "groupedResults", "RC", ""},
    {"NSNotification", "name", "RC", ""},
    {"NSNotification", "object", "R&", ""},
    {"NSNotification", "userInfo", "RC", ""},
    {"NSOperation", "cancelled", "R", "isCancelled"},
    {"NSOperation", "executing", "R", "isExecuting"},
    {"NSOperation", "finished", "R", "isFinished"},
    {"NSOperation", "concurrent", "R", "isConcurrent"},
    {"NSOperation", "dependencies", "RC", ""},
    {"NSOperation", "queuePriority", "", ""},
    {"NSOperation", "threadPriority", "", ""},
    {"NSOrderedSet", "count", "R", ""},
    {"NSPort", "valid", "R", "isValid"},
    {"NSPort", "reservedSpaceLength", "R", ""},
    {"NSProcessInfo", "arguments", "RC", ""},
    {"NSProcessInfo", "hostName", "RC", ""},
    {"NSProcessInfo", "processIdentifier", "R", ""},
    {"NSProcessInfo", "globallyUniqueString", "RC", ""},
    {"NSProcessInfo", "operatingSystemVersionString", "RC", ""},
    {"NSProcessInfo", "processorCount", "R", ""},
    {"NSProcessInfo", "activeProcessorCount", "R", ""},
    {"NSProcessInfo", "physicalMemory", "R", ""},
    {"NSProcessInfo", "systemUptime", "R", ""},
    {"NSProcessInfo", "operatingSystemVersion", "R", ""},
    {"NSSet", "count", "R", ""},
    {"NSStream", "delegate", "", ""},
    {"NSStream", "streamStatus", "R", ""},
    {"NSStream", "streamError", "RC", ""},
    {"NSInputStream", "hasBytesAvailable", "R", ""},
    {"NSOutputStream", "hasSpaceAvailable", "R", ""},
    {"NSString", "length", "R", ""},
    {"NSThread", "threadPriority", "", ""},
    {"NSThread", "name", "C", ""},
    {"NSThread", "stackSize", "", ""},
    {"NSThread", "executing", "R", "isExecuting"},
    {"NSThread", "finished", "R", "isFinished"},
    {"NSThread", "cancelled", "R", "isCancelled"},
    {"NSTimeZone", "name", "RC", ""},
    {"NSTimeZone", "data", "RC", ""},
    {"NSURL", "relativeString", "RC", ""},
    {"NSURL", "baseURL", "RC", ""},
    {"NSURL", "absoluteURL", "RC", ""},
    {"NSURL", "scheme", "RC", ""},
    {"NSURL", "resourceSpecifier", "RC", ""},
    {"NSURL", "host", "RC", ""},
    {"NSURL", "port", "RC", ""},
    {"NSURL", "user", "RC", ""},
    {"NSURL", "password", "RC", ""},
    {"NSURL", "path", "RC", ""},
    {"NSURL", "fragment", "RC", ""},
    {"NSURL", "parameterString", "RC", ""},
    {"NSURL", "query", "RC", ""},
    {"NSURL", "relativePath", "RC", ""},
    {"NSURL", "standardizedURL", "RC", ""},
    {"NSURL", "filePathURL", "RC", ""},
    {"NSURLCache", "memoryCapacity", "", ""},
    {"NSURLCache", "diskCapacity", "", ""},
    {"NSURLCache", "currentMemoryUsage", "R", ""},
    {"NSURLCache", "currentDiskUsage", "R", ""},
    {"NSURLRequest", "URL", "RC", ""},
    {"NSURLRequest", "cachePolicy", "R", ""},
    {"NSURLRequest", "timeoutInterval", "R", ""},
    {"NSURLRequest", "mainDocumentURL", "RC", ""},
    {"NSURLRequest", "networkServiceType", "R", ""},
    {"NSMutableURLRequest", "URL", "C", ""},
    {"NSMutableURLRequest", "cachePolicy", "", ""},
    {"NSMutableURLRequest", "timeoutInterval", "", ""},
    {"NSMutableURLRequest", "mainDocumentURL", "C", ""},
    {"NSMutableURLRequest", "networkServiceType", "", ""},
    {"NSUUID", "UUIDString", "RC", ""},
    {"NSUndoManager", "runLoopModes", "C", ""},
    {"NSUndoManager", "levelsOfUndo", "", ""},
    {"NSUndoManager", "groupsByEvent", "", ""},
    {"NSUndoManager", "undoRegistrationEnabled", "R", "isUndoRegistrationEnabled"},
    {"NSUndoManager", "groupingLevel", "R", ""},
    {"NSUndoManager", "canUndo", "R", ""},
    {"NSUndoManager", "undoing", "R", "isUndoing"},
    {"NSUndoManager", "canRedo", "R", ""},
    {"NSUndoManager", "redoing", "R", "isRedoing"},
    {"NSUndoManager", "undoActionName", "RC", ""},
    {"NSUndoManager", "undoMenuItemTitle", "RC", ""},
    {"NSUndoManager", "redoActionName", "RC", ""},
    {"NSUndoManager", "redoMenuItemTitle", "RC", ""},
};

int main(void)
{
    int failures = 0;

    for (unsigned i = 0; i < sizeof(properties) / sizeof(properties[0]); i++) {
        Class cls = objc_getClass(properties[i].className);
        objc_property_t property = cls ? class_getProperty(cls, properties[i].name) : NULL;
        if (!property) {
            printf("FAIL -[%s %s]: not a property\n", properties[i].className, properties[i].name);
            failures++;
            continue;
        }

        const char *flags = "RC&N";
        for (const char *flag = flags; *flag; flag++) {
            char name[2] = {*flag, 0};
            char *value = property_copyAttributeValue(property, name);
            if (!value != !strchr(properties[i].flags, *flag)) {
                printf("FAIL -[%s %s]: attributes %s\n", properties[i].className, properties[i].name,
                       property_getAttributes(property));
                failures++;
            }
            free(value);
        }

        char *getter = property_copyAttributeValue(property, "G");
        if (strcmp(getter ? getter : "", properties[i].getter) != 0) {
            printf("FAIL -[%s %s]: getter %s\n", properties[i].className, properties[i].name, getter ? getter : "(none)");
            failures++;
        }
        free(getter);

        char *setter = property_copyAttributeValue(property, "S");
        if (setter) {
            printf("FAIL -[%s %s]: setter %s\n", properties[i].className, properties[i].name, setter);
            failures++;
        }
        free(setter);
    }

    printf("%zu properties, %d failures\n", sizeof(properties) / sizeof(properties[0]), failures);
    return failures != 0;
}
