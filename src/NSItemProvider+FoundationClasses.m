/*
 This file is part of Darling.

 Copyright (C) 2026 Lubos Dolezel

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

// NSString and NSURL as item provider objects, as the public headers declare them.

#import <Foundation/Foundation.h>

#if __OBJC2__

static NSString * const UTF8Text = @"public.utf8-plain-text";
static NSString * const PlainText = @"public.plain-text";
static NSString * const URLType = @"public.url";
static NSString * const FileURLType = @"public.file-url";

static NSError *unreadable(void) {
    return [NSError errorWithDomain:NSItemProviderErrorDomain code:NSItemProviderUnexpectedValueClassError userInfo:nil];
}

@implementation NSString (NSItemProvider)

+ (NSArray<NSString *> *)writableTypeIdentifiersForItemProvider {
    return @[UTF8Text];
}

+ (NSArray<NSString *> *)readableTypeIdentifiersForItemProvider {
    return @[UTF8Text, PlainText];
}

- (NSProgress *)loadDataWithTypeIdentifier:(NSString *)typeIdentifier
          forItemProviderCompletionHandler:(void (^)(NSData *, NSError *))completionHandler {
    completionHandler([self dataUsingEncoding:NSUTF8StringEncoding], nil);
    return nil;
}

+ (instancetype)objectWithItemProviderData:(NSData *)data typeIdentifier:(NSString *)typeIdentifier error:(NSError **)outError {
    // Plain text can be the more specific UTF-16 type. GUESS: a byte order mark or a NUL byte tells it from UTF-8.
    const unsigned char *bytes = [data bytes];
    NSUInteger length = [data length];
    BOOL marked = length >= 2 && ((bytes[0] == 0xFF && bytes[1] == 0xFE) || (bytes[0] == 0xFE && bytes[1] == 0xFF));
    BOOL wide = ![typeIdentifier isEqualToString:UTF8Text] && length % 2 == 0 && (marked || (length > 0 && memchr(bytes, 0, length) != NULL));
    NSString *string = [[[self alloc] initWithData:data encoding:wide ? NSUnicodeStringEncoding : NSUTF8StringEncoding] autorelease];
    if (string == nil && outError != NULL)
        *outError = unreadable();
    return string;
}

@end

@implementation NSURL (NSItemProvider)

+ (NSArray<NSString *> *)writableTypeIdentifiersForItemProvider {
    return @[URLType];
}

- (NSArray<NSString *> *)writableTypeIdentifiersForItemProvider {
    return [self isFileURL] ? @[FileURLType, URLType] : @[URLType];
}

+ (NSArray<NSString *> *)readableTypeIdentifiersForItemProvider {
    return @[URLType, FileURLType];
}

- (NSProgress *)loadDataWithTypeIdentifier:(NSString *)typeIdentifier
          forItemProviderCompletionHandler:(void (^)(NSData *, NSError *))completionHandler {
    completionHandler([[self absoluteString] dataUsingEncoding:NSUTF8StringEncoding], nil);
    return nil;
}

+ (instancetype)objectWithItemProviderData:(NSData *)data typeIdentifier:(NSString *)typeIdentifier error:(NSError **)outError {
    NSString *string = [[[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] autorelease];
    NSURL *url = string != nil ? [[[self alloc] initWithString:string] autorelease] : nil;
    if (url == nil && outError != NULL)
        *outError = unreadable();
    return url;
}

@end

#endif /* __OBJC2__ */
