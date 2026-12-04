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

// Small public methods of NSScanner, NSIndexPath, NSMutableData, NSOrthography, NSRunLoop, NSProxy, NSFileManager, NSCoder and
// NSStream that the headers declare and that were missing.

#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#include <ctype.h>
#include <stdlib.h>
#include <xlocale.h>

#pragma mark - NSScanner, NSIndexPath, NSMutableData, NSOrthography

@implementation NSScanner (DarlingHexFloatCompletions)

// Scans a hexadecimal floating-point number requiring the 0x or 0X prefix (with optional sign) followed by a hex digit,
// after the characters to be skipped. Observed on macOS 26.7.3: "1.8p1", "0x" and "0x.8" are rejected, "0x1.8p1" is accepted.
- (BOOL)_darlingScanHexDouble:(double *)result
{
    NSString *s = [self string];
    NSUInteger len = [s length];
    NSUInteger loc = [self scanLocation];
    NSCharacterSet *skip = [self charactersToBeSkipped];
    while (loc < len && [skip characterIsMember:[s characterAtIndex:loc]])
        loc++;
    NSUInteger endLoc = loc;
    while (endLoc < len)
    {
        unichar ch = [s characterAtIndex:endLoc];
        if (!((ch >= '0' && ch <= '9') || (ch >= 'a' && ch <= 'f') || (ch >= 'A' && ch <= 'F') ||
              ch == 'x' || ch == 'X' || ch == 'p' || ch == 'P' || ch == '+' || ch == '-' || ch == '.'))
            break;
        endLoc++;
    }
    NSUInteger span = endLoc - loc;
    if (span < 3)
        return NO;
    char stackBuf[256];
    char *buf = (span < sizeof(stackBuf)) ? stackBuf : malloc(span + 1);
    if (!buf)
        return NO;
    for (NSUInteger i = 0; i < span; i++)
        buf[i] = (char)[s characterAtIndex:loc + i];
    buf[span] = '\0';
    size_t signLength = (buf[0] == '+' || buf[0] == '-') ? 1 : 0;
    BOOL ok = (span >= signLength + 3 && buf[signLength] == '0' && (buf[signLength + 1] == 'x' || buf[signLength + 1] == 'X'));
    if (ok)
    {
        size_t digitsStart = signLength + 2;
        if (!isxdigit((unsigned char)buf[digitsStart]))
            ok = NO;
    }
    double v = 0;
    size_t used = 0;
    if (ok)
    {
        char *end = NULL;
        v = strtod_l(buf, &end, (locale_t)NULL);
        used = (size_t)(end - buf);
        if (end == buf || used <= signLength + 2)
            ok = NO;
    }
    if (buf != stackBuf)
        free(buf);
    if (!ok)
        return NO;
    if (result)
        *result = v;
    [self setScanLocation:loc + used];
    return YES;
}

- (BOOL)scanHexDouble:(double *)result
{
    return [self _darlingScanHexDouble:result];
}

- (BOOL)scanHexFloat:(float *)result
{
    double d;
    if (![self _darlingScanHexDouble:&d])
        return NO;
    if (result)
        *result = (float)d;
    return YES;
}

@end

@implementation NSIndexPath (DarlingPublicCompletions)

- (void)getIndexes:(NSUInteger *)indexes range:(NSRange)positionRange
{
    NSUInteger selfLen = [self length];
    if (positionRange.location > selfLen || positionRange.length > selfLen - positionRange.location)
        [NSException raise:NSRangeException format:@"Range %@ out of bounds for index path of length %lu", NSStringFromRange(positionRange), (unsigned long)selfLen];
    for (NSUInteger i = 0; i < positionRange.length; i++)
        indexes[i] = [self indexAtPosition:positionRange.location + i];
}

@end

@implementation NSMutableData (DarlingPublicCompletions)

- (BOOL)compressUsingAlgorithm:(NSDataCompressionAlgorithm)algorithm error:(NSError **)error
{
    NSData *result = [self compressedDataUsingAlgorithm:algorithm error:error];
    if (!result)
        return NO;
    [self setData:result];
    return YES;
}

- (BOOL)decompressUsingAlgorithm:(NSDataCompressionAlgorithm)algorithm error:(NSError **)error
{
    NSData *result = [self decompressedDataUsingAlgorithm:algorithm error:error];
    if (!result)
        return NO;
    [self setData:result];
    return YES;
}

@end

@implementation NSOrthography (DarlingPublicCompletions)

static BOOL DarlingIsAlphaScriptSubtag(NSString *subtag)
{
    if ([subtag length] != 4)
        return NO;
    for (NSUInteger i = 0; i < 4; i++)
    {
        unichar ch = [subtag characterAtIndex:i];
        if (!((ch >= 'a' && ch <= 'z') || (ch >= 'A' && ch <= 'Z')))
            return NO;
    }
    return YES;
}

// The dominant script by language: an explicit script subtag wins, otherwise the script is looked up by the language
// code (Latin when it has no entry). A region does not change the script.
// QUIRK: the table follows the observed results, which differ from what the languages' own conventions would suggest:
// Chinese is Hans for every region (zh-TW included), and sr, mn, ky, tg, ti and yi are Latin while pa is Arabic.
// Evidence: black-box observation on macOS 26.7.3 (tier 2). Test: tests/nsmisc-small-completions.m (quirk: orthography scripts)
+ (instancetype)defaultOrthographyForLanguage:(NSString *)language
{
    if (language == nil)
        return nil;
    NSArray *parts = [language componentsSeparatedByCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"-_"]];
    NSString *code = [[parts firstObject] lowercaseString];
    NSString *script = nil;
    for (NSUInteger i = 1; i < [parts count]; i++)
    {
        NSString *part = [parts objectAtIndex:i];
        if (DarlingIsAlphaScriptSubtag(part))
        {
            script = [NSString stringWithFormat:@"%@%@", [[part substringToIndex:1] uppercaseString], [[part substringFromIndex:1] lowercaseString]];
            break;
        }
    }
    if (script == nil)
    {
        NSDictionary *scripts = [NSDictionary dictionaryWithObjects:(id[]){ @"Cyrl", @"Cyrl", @"Cyrl", @"Cyrl", @"Cyrl", @"Cyrl", @"Arab", @"Arab", @"Arab", @"Arab", @"Arab", @"Arab", @"Hebr", @"Hebr", @"Grek", @"Hans", @"Jpan", @"Kore", @"Deva", @"Deva", @"Deva", @"Thai", @"Beng", @"Taml", @"Telu", @"Knda", @"Mlym", @"Gujr", @"Orya", @"Sinh", @"Mymr", @"Khmr", @"Laoo", @"Geor", @"Armn", @"Ethi", @"Tibt" } forKeys:(id[]){ @"ru", @"uk", @"bg", @"mk", @"be", @"kk", @"ar", @"fa", @"ur", @"ps", @"pa", @"sd", @"he", @"iw", @"el", @"zh", @"ja", @"ko", @"hi", @"mr", @"ne", @"th", @"bn", @"ta", @"te", @"kn", @"ml", @"gu", @"or", @"si", @"my", @"km", @"lo", @"ka", @"hy", @"am", @"bo" } count:37];
        script = [scripts objectForKey:code] ?: @"Latn";
    }
    return [self orthographyWithDominantScript:script languageMap:[NSDictionary dictionaryWithObjects:(id[]){ [NSArray arrayWithObjects:(id[]){ language } count:1] } forKeys:(id[]){ script } count:1]];
}

@end


#pragma mark - NSRunLoop, NSProxy

@implementation NSRunLoop (DarlingPublicCompletions)

// Documented as having no effect on the receiver's behavior in current systems.
- (void)configureAsServer
{
}

@end

@implementation NSProxy (DarlingPublicCompletions)

// Garbage collection no longer exists; the method is declared for source compatibility and does nothing.
- (void)finalize
{
}

@end

@implementation NSFileManager (DarlingPublicCompletions)

// QUIRK: iCloud, file providers and volume unmounting have no counterpart behind this Foundation: the completion handler
// gets an NSFeatureUnsupportedError (the choice of error is an inference). Test: tests/nsmisc-small-completions.m
static NSError *DarlingUnsupportedFileManagerFeature(NSString *what)
{
    return [NSError errorWithDomain:NSCocoaErrorDomain code:NSFeatureUnsupportedError userInfo:[NSDictionary dictionaryWithObjects:(id[]){ [NSString stringWithFormat:@"%@ is not supported.", what] } forKeys:(id[]){ NSLocalizedDescriptionKey } count:1]];
}

#if __BLOCKS__
- (void)fetchLatestRemoteVersionOfItemAtURL:(NSURL *)url completionHandler:(void (^)(NSFileVersion *, NSError *))completionHandler
{
    if (completionHandler)
        completionHandler(nil, DarlingUnsupportedFileManagerFeature(@"Fetching remote file versions"));
}
#endif /* __BLOCKS__ */

#if __BLOCKS__
- (void)getFileProviderServicesForItemAtURL:(NSURL *)url completionHandler:(void (^)(NSDictionary *, NSError *))completionHandler
{
    if (completionHandler)
        completionHandler(nil, DarlingUnsupportedFileManagerFeature(@"File provider services"));
}
#endif /* __BLOCKS__ */

#if __BLOCKS__
- (void)pauseSyncForUbiquitousItemAtURL:(NSURL *)url completionHandler:(void (^)(NSError *))completionHandler
{
    if (completionHandler)
        completionHandler(DarlingUnsupportedFileManagerFeature(@"Ubiquitous item sync"));
}
#endif /* __BLOCKS__ */

#if __BLOCKS__
- (void)resumeSyncForUbiquitousItemAtURL:(NSURL *)url withBehavior:(NSFileManagerResumeSyncBehavior)behavior completionHandler:(void (^)(NSError *))completionHandler
{
    if (completionHandler)
        completionHandler(DarlingUnsupportedFileManagerFeature(@"Ubiquitous item sync"));
}
#endif /* __BLOCKS__ */

#if __BLOCKS__
- (void)uploadLocalVersionOfUbiquitousItemAtURL:(NSURL *)url withConflictResolutionPolicy:(NSFileManagerUploadLocalVersionConflictPolicy)policy completionHandler:(void (^)(NSFileVersion *, NSError *))completionHandler
{
    if (completionHandler)
        completionHandler(nil, DarlingUnsupportedFileManagerFeature(@"Uploading ubiquitous item versions"));
}
#endif /* __BLOCKS__ */

#if __BLOCKS__
- (void)unmountVolumeAtURL:(NSURL *)url options:(NSFileManagerUnmountOptions)mask completionHandler:(void (^)(NSError *))completionHandler
{
    if (completionHandler)
        completionHandler(DarlingUnsupportedFileManagerFeature(@"Unmounting volumes"));
}
#endif /* __BLOCKS__ */

@end

static char DarlingCoderErrorKey;

static void DarlingAppendInt32(NSMutableData *out, uint32_t value)
{
    uint32_t le = NSSwapHostIntToLittle(value);
    [out appendBytes:&le length:sizeof(le)];
}

static void DarlingAppendAlignedBytes(NSMutableData *out, const void *bytes, NSUInteger length)
{
    if (length >= 0x80000000U)
        [NSException raise:NSInvalidArgumentException format:@"Property list data exceeds maximum serializable length"];
    DarlingAppendInt32(out, (uint32_t)length);
    if (length > 0)
        [out appendBytes:bytes length:length];
    NSUInteger pad = (4 - (length & 3)) & 3;
    if (pad > 0)
    {
        uint8_t zeros[3] = {0, 0, 0};
        [out appendBytes:zeros length:pad];
    }
}

// Serializes a property list in the NeXT serializer wire format expected by -[NSCoder decodePropertyList] / NSDeserializer.
static void DarlingAppendPropertyList(id plist, NSMutableData *out)
{
    if (plist == nil)
    {
        DarlingAppendInt32(out, 8);
        return;
    }
    if ([plist isKindOfClass:[NSData class]])
    {
        DarlingAppendInt32(out, 4);
        DarlingAppendAlignedBytes(out, [plist bytes], [plist length]);
    }
    else if ([plist isKindOfClass:[NSString class]])
    {
        NSData *nextstep = [plist dataUsingEncoding:NSNEXTSTEPStringEncoding allowLossyConversion:NO];
        if (nextstep != nil)
        {
            DarlingAppendInt32(out, 5);
            DarlingAppendAlignedBytes(out, [nextstep bytes], [nextstep length]);
        }
        else
        {
            NSData *utf16 = [(NSData *)CFStringCreateExternalRepresentation(kCFAllocatorDefault, (CFStringRef)plist, kCFStringEncodingUnicode, 0) autorelease];
            DarlingAppendInt32(out, 6);
            DarlingAppendAlignedBytes(out, [utf16 bytes], [utf16 length]);
        }
    }
    else if ([plist isKindOfClass:[NSArray class]])
    {
        DarlingAppendInt32(out, 2);
        DarlingAppendInt32(out, (uint32_t)[plist count]);
        for (id item in plist)
            DarlingAppendPropertyList(item, out);
    }
    else if ([plist isKindOfClass:[NSDictionary class]])
    {
        DarlingAppendInt32(out, 7);
        NSArray *keys = [plist allKeys];
        DarlingAppendInt32(out, (uint32_t)[keys count]);
        for (id key in keys)
            DarlingAppendPropertyList(key, out);
        for (id key in keys)
            DarlingAppendPropertyList([plist objectForKey:key], out);
    }
    else
    {
        [NSException raise:NSInvalidArgumentException format:@"Property list contains unsupported class %@", [plist class]];
    }
}

@implementation NSCoder (DarlingPublicCompletions)

// Defaults for coders that do not track failures themselves (NSKeyedUnarchiver overrides all of them): the default
// policy raises NSInvalidUnarchiveOperationException without storing .error; under SetErrorAndReturn the first
// error is recorded and returned by -error.
- (NSDecodingFailurePolicy)decodingFailurePolicy
{
    return NSDecodingFailurePolicyRaiseException;
}

- (NSError *)error
{
    return objc_getAssociatedObject(self, &DarlingCoderErrorKey);
}

- (void)failWithError:(NSError *)error
{
    if ([self decodingFailurePolicy] == NSDecodingFailurePolicyRaiseException)
    {
        NSDictionary *info = error ? [NSDictionary dictionaryWithObjects:(id[]){ error } forKeys:(id[]){ NSUnderlyingErrorKey } count:1] : nil;
        NSString *reason = [error localizedDescription] ?: @"Decoding failed.";
        @throw [NSException exceptionWithName:NSInvalidUnarchiveOperationException reason:reason userInfo:info];
    }
    if (error != nil && objc_getAssociatedObject(self, &DarlingCoderErrorKey) == nil)
        objc_setAssociatedObject(self, &DarlingCoderErrorKey, error, OBJC_ASSOCIATION_COPY);
}

- (void *)decodeBytesWithMinimumLength:(NSUInteger)length
{
    NSUInteger actual = 0;
    void *bytes = [self decodeBytesWithReturnedLength:&actual];
    if (bytes != NULL && actual < length)
    {
        [self failWithError:[NSError errorWithDomain:NSCocoaErrorDomain code:NSCoderReadCorruptError userInfo:[NSDictionary dictionaryWithObjects:(id[]){ @"The decoded bytes are shorter than the minimum length." } forKeys:(id[]){ NSLocalizedDescriptionKey } count:1]]];
        return NULL;
    }
    return bytes;
}

- (const uint8_t *)decodeBytesForKey:(NSString *)key minimumLength:(NSUInteger)length
{
    NSUInteger actual = 0;
    const uint8_t *bytes = [self decodeBytesForKey:key returnedLength:&actual];
    if (bytes != NULL && actual < length)
    {
        [self failWithError:[NSError errorWithDomain:NSCocoaErrorDomain code:NSCoderReadCorruptError userInfo:[NSDictionary dictionaryWithObjects:(id[]){ @"The decoded bytes are shorter than the minimum length." } forKeys:(id[]){ NSLocalizedDescriptionKey } count:1]]];
        return NULL;
    }
    return bytes;
}

// The NeXT archiver object calls are the plain object calls of this coder.
- (id)decodeNXObject
{
    return [self decodeObject];
}

- (void)encodeNXObject:(id)object
{
    [self encodeObject:object];
}

- (void)encodePropertyList:(id)plist
{
    NSMutableData *data = [NSMutableData data];
    DarlingAppendPropertyList(plist, data);
    [self encodeDataObject:data];
}

@end

@implementation NSStream (DarlingPublicCompletions)

// CFStreamCreateBoundPair is declared in CFStream.h on macOS; this tree's CoreFoundation headers do not declare it yet
// (it is exported from CFNetwork, which Foundation links, as NSNetServices relies on for the net service stream pair).
extern void CFStreamCreateBoundPair(CFAllocatorRef alloc, CFReadStreamRef *readStream, CFWriteStreamRef *writeStream, CFIndex transferBufferSize);

#if !defined(__ppc__) /* bound streams are Mac OS X 10.10 and later */
+ (void)getBoundStreamsWithBufferSize:(NSUInteger)bufferSize inputStream:(NSInputStream **)inputStream outputStream:(NSOutputStream **)outputStream
{
    CFIndex clamped = (bufferSize > (NSUInteger)NSIntegerMax) ? NSIntegerMax : (CFIndex)bufferSize;
    CFReadStreamRef read = NULL;
    CFWriteStreamRef write = NULL;
    CFStreamCreateBoundPair(kCFAllocatorDefault, &read, &write, clamped);
    if (inputStream) *inputStream = [(NSInputStream *)read autorelease]; else if (read) CFRelease(read);
    if (outputStream) *outputStream = [(NSOutputStream *)write autorelease]; else if (write) CFRelease(write);
}
#endif

+ (void)getStreamsToHostWithName:(NSString *)hostname port:(NSInteger)port inputStream:(NSInputStream **)inputStream outputStream:(NSOutputStream **)outputStream
{
    CFReadStreamRef read = NULL;
    CFWriteStreamRef write = NULL;
    CFStreamCreatePairWithSocketToHost(kCFAllocatorDefault, (CFStringRef)hostname, (UInt32)port, inputStream ? &read : NULL, outputStream ? &write : NULL);
    if (inputStream) *inputStream = [(NSInputStream *)read autorelease]; else if (read) CFRelease(read);
    if (outputStream) *outputStream = [(NSOutputStream *)write autorelease]; else if (write) CFRelease(write);
}

+ (void)getStreamsToHost:(NSHost *)host port:(NSInteger)port inputStream:(NSInputStream **)inputStream outputStream:(NSOutputStream **)outputStream
{
    [self getStreamsToHostWithName:([host name] ?: [host address]) port:port inputStream:inputStream outputStream:outputStream];
}

@end
