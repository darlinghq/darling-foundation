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

// NSData, NSUUID, NSArray, NSValue, NSRegularExpression, NSSortDescriptor, NSProcessInfo, NSTimeZone and NSLocale
// methods that the public headers declare and that were missing. Behaviour follows the header documentation.

#import <Foundation/Foundation.h>
#import <string.h>
#import "NSValueInternal.h"

#if __BLOCKS__ /* NSData deallocators are Blocks (Mac OS X 10.9) */
@interface NSData (NSDataNoCopyInitialiser)
- (id)initWithBytes:(void *)bytes length:(NSUInteger)length copy:(BOOL)shouldCopy deallocator:(void (^)(void *, NSUInteger))deallocator;
@end

#endif /* __BLOCKS__ */

@implementation NSData (NSDataDeallocatorAndBase64Encoding)

// The data uses the bytes in place and calls the deallocator block, when it is non-nil, to release them.
#if __BLOCKS__
- (instancetype)initWithBytesNoCopy:(void *)bytes length:(NSUInteger)length deallocator:(void (^)(void *bytes, NSUInteger length))deallocator
{
    return [self initWithBytes:bytes length:length copy:NO deallocator:deallocator];
}
#endif /* __BLOCKS__ */

// Deprecated names for -base64EncodedStringWithOptions:0 and -initWithBase64EncodedString:options:. QUIRK: the
// deprecated initialiser is documented to read the string a base64 reader accepts; ignoring characters outside the
// alphabet (such as line breaks) is the behaviour of NSDataBase64DecodingIgnoreUnknownCharacters and is an inference
// for this method. Evidence tier: inference. Test: tests/nsdata-completions.m
- (NSString *)base64Encoding
{
    return [self base64EncodedStringWithOptions:0];
}

- (instancetype)initWithBase64Encoding:(NSString *)base64String
{
    return [self initWithBase64EncodedString:base64String options:NSDataBase64DecodingIgnoreUnknownCharacters];
}

@end

@implementation NSUUID (NSUUIDComparison)

// QUIRK: the documentation names the method but not the ordering; UUIDs are ordered by comparing their 16 bytes as
// unsigned values from the first byte (evidence tier 2: black-box probe of macOS 26.7.3, which also shows the method
// is absent from Mac OS X 10.14.4). Probed there too: a nil argument gives NSOrderedAscending.
// Test: tests/nsdata-completions.m
- (NSComparisonResult)compare:(NSUUID *)other
{
    if (other == nil)
        return NSOrderedAscending;
    uuid_t a, b;
    [self getUUIDBytes:a];
    [other getUUIDBytes:b];
    int r = memcmp(a, b, sizeof(uuid_t));
    return r < 0 ? NSOrderedAscending : r > 0 ? NSOrderedDescending : NSOrderedSame;
}

@end

@implementation NSArray (NSArrayURLInitialiser)

// The URL's contents are read as a property list that must be an array. Probed on macOS 26.7.3 (evidence tier 2): a
// file that is not a property list, or one whose root is not an array, fails with NSFileReadCorruptFileError, and a
// missing file with NSFileReadNoSuchFileError (the error of the read).
- (instancetype)initWithContentsOfURL:(NSURL *)url error:(NSError **)error
{
    // A nil URL gives nil and leaves the error alone; it does not raise as the NSData read of it does (Mac OS X
    // 10.14.4 and macOS 26.7.3, black-box observation; test: tests/dictionary-contents-of-url-error.m).
    if (url == nil)
    {
        [self release];
        return nil;
    }
    NSData *data = [NSData dataWithContentsOfURL:url options:0 error:error];
    id plist = data ? [NSPropertyListSerialization propertyListWithData:data options:NSPropertyListImmutable format:NULL error:NULL] : nil;
    if (![plist isKindOfClass:[NSArray class]])
    {
        if (data && error)
            *error = [NSError errorWithDomain:NSCocoaErrorDomain code:NSFileReadCorruptFileError userInfo:[NSDictionary dictionaryWithObjects:(id[]){ url, @"The file isn't a property list array." } forKeys:(id[]){ NSURLErrorKey, NSLocalizedDescriptionKey } count:2]];
        [self release];
        return nil;
    }
    return [self initWithArray:plist];
}

@end

@implementation NSValue (NSValueEdgeInsets)

+ (NSValue *)valueWithEdgeInsets:(NSEdgeInsets)insets
{
    return [NSValue valueWithBytes:&insets objCType:@encode(NSEdgeInsets)];
}

- (NSEdgeInsets)edgeInsetsValue
{
    NSEdgeInsets insets = {0, 0, 0, 0};
    _NSGetStructValue(self, &insets, sizeof(insets));
    return insets;
}

@end

@implementation NSRegularExpression (NSRegularExpressionTemplateEscaping)

// Documented: backslash and dollar sign, the two characters with special meaning in a template, are escaped.
+ (NSString *)escapedTemplateForString:(NSString *)string
{
    NSMutableString *out = [NSMutableString stringWithCapacity:[string length]];
    for (NSUInteger i = 0; i < [string length]; i++)
    {
        unichar c = [string characterAtIndex:i];
        if (c == '\\' || c == '$')
            [out appendString:@"\\"];
        [out appendFormat:@"%C", c];
    }
    return out;
}

@end

@implementation NSSortDescriptor (NSSortDescriptorSecureCoding)

// A descriptor decoded with secure coding has to be allowed before it evaluates. QUIRK: nothing in this Foundation
// refuses evaluation of a decoded descriptor, so there is nothing to allow and the call changes no state. Evidence
// tier: inference. Test: tests/nsdata-completions.m
- (void)allowEvaluation
{
}

@end

@implementation NSProcessInfo (NSProcessInfoUserInformation)

- (NSString *)userName { return NSUserName(); }
- (NSString *)fullUserName { return NSFullUserName(); }

// QUIRK: there is no iOS application mode here; the answer is NO. Evidence tier: inference.
- (BOOL)isiOSAppOnVision { return NO; }

@end

@implementation NSTimeZone (NSTimeZoneDataVersion)

// The version of the installed time zone database: the "+VERSION" file or the first comment line of tzdata.zi in the
// zoneinfo directory; nil when the installation carries neither.
+ (NSString *)timeZoneDataVersion
{
    NSString *dir = @"/usr/share/zoneinfo";
    NSString *version = [NSString stringWithContentsOfFile:[dir stringByAppendingPathComponent:@"+VERSION"] encoding:NSUTF8StringEncoding error:NULL];
    if (!version)
    {
        NSString *zi = [NSString stringWithContentsOfFile:[dir stringByAppendingPathComponent:@"tzdata.zi"] encoding:NSUTF8StringEncoding error:NULL];
        NSString *first = [[zi componentsSeparatedByString:@"\n"] firstObject];
        if ([first hasPrefix:@"# version "])
            version = [first substringFromIndex:[@"# version " length]];
    }
    return [version stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

@end

@implementation NSLocale (NSLocaleCalendarDisplayName)

- (NSString *)localizedStringForCalendarIdentifier:(NSString *)calendarIdentifier
{
    return [(NSString *)CFLocaleCopyDisplayNameForPropertyValue((CFLocaleRef)self, kCFLocaleCalendarIdentifier, (CFStringRef)calendarIdentifier) autorelease];
}

@end
