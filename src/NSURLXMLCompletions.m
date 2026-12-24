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

// NSXMLParser stream initialiser and external entity policy, and the encodingInvalidCharacters initialisers of NSURL and
// NSURLComponents, from the public headers and documentation.

#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import <string.h>
#import <unicode/uidna.h>
#include "darling-ustring.h"

static char DarlingXMLPolicyKey, DarlingXMLAllowedKey;

@implementation NSXMLParser (DarlingPublicCompletions)

// The stream is read until it is exhausted or fails, then the bytes read so far are parsed as data.
// Observed on macOS 26.7.3: a read error ends the reading silently and -parse proceeds on what was read.
- (instancetype)initWithStream:(NSInputStream *)stream
{
    if (!stream)
    {
        [self release];
        return nil;
    }
    NSMutableData *data = [NSMutableData data];
    [stream open];
    uint8_t buffer[4096];
    NSInteger n;
    while ((n = [stream read:buffer maxLength:sizeof(buffer)]) > 0)
        [data appendBytes:buffer length:(NSUInteger)n];
    [stream close];
    return [self initWithData:data];
}

// The policy and the allowed URL set are stored for callers that read them back; this parser never resolves external
// entities. The policy is independent of shouldResolveExternalEntities (observed on macOS 26.7.3).
- (NSXMLParserExternalEntityResolvingPolicy)externalEntityResolvingPolicy
{
    return (NSXMLParserExternalEntityResolvingPolicy)[objc_getAssociatedObject(self, &DarlingXMLPolicyKey) unsignedIntegerValue];
}

- (void)setExternalEntityResolvingPolicy:(NSXMLParserExternalEntityResolvingPolicy)policy
{
    objc_setAssociatedObject(self, &DarlingXMLPolicyKey, [NSNumber numberWithUnsignedInt:policy], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

- (NSSet<NSURL *> *)allowedExternalEntityURLs
{
    return objc_getAssociatedObject(self, &DarlingXMLAllowedKey);
}

- (void)setAllowedExternalEntityURLs:(NSSet<NSURL *> *)urls
{
    objc_setAssociatedObject(self, &DarlingXMLAllowedKey, urls, OBJC_ASSOCIATION_COPY_NONATOMIC);
}

@end

#pragma mark - NSURL, NSURLComponents

static BOOL DarlingIsSchemeChar(uint8_t c)
{
    return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9') || c == '+' || c == '-' || c == '.';
}

// Locates the authority and host of "scheme://[userinfo@]host[:port]" (or "//host") in UTF-8 bytes. Returns NO when the
// string has no authority. A bracketed IPv6 literal is reported through ipv6 so it can be left alone.
static BOOL DarlingFindHost(const uint8_t *b, NSUInteger n, NSUInteger *hostStart, NSUInteger *hostEnd, BOOL *ipv6)
{
    NSUInteger authStart = NSNotFound;
    if (n >= 2 && b[0] == '/' && b[1] == '/')
    {
        authStart = 2;
    }
    else
    {
        for (NSUInteger i = 0; i + 2 < n; i++)
        {
            if (b[i] == ':' && b[i + 1] == '/' && b[i + 2] == '/')
            {
                if (i > 0)
                    authStart = i + 3;
                break;
            }
            if (!DarlingIsSchemeChar(b[i]))
                break;
        }
    }
    if (authStart == NSNotFound)
        return NO;
    NSUInteger authEnd = authStart;
    while (authEnd < n && b[authEnd] != '/' && b[authEnd] != '?' && b[authEnd] != '#')
        authEnd++;
    NSUInteger start = authStart;
    for (NSUInteger i = authStart; i < authEnd; i++)
        if (b[i] == '@')
            start = i + 1;
    *ipv6 = (start < authEnd && b[start] == '[');
    NSUInteger end = authEnd;
    if (!*ipv6)
    {
        for (NSUInteger i = start; i < authEnd; i++)
            if (b[i] == ':')
            {
                end = i;
                break;
            }
    }
    *hostStart = start;
    *hostEnd = end;
    return YES;
}

// Converts an internationalized host name to its ASCII (Punycode) form, or returns nil when it cannot be converted.
static NSString *DarlingHostToASCII(NSString *host)
{
    NSUInteger length = [host length];
    if (length == 0 || length > 255)
        return nil;
    UChar src[256], dest[512];
    [host getCharacters:src range:NSMakeRange(0, length)];
    UErrorCode status = U_ZERO_ERROR;
    UIDNAInfo info = UIDNA_INFO_INITIALIZER;
    UIDNA *idna = uidna_openUTS46(UIDNA_DEFAULT, &status);
    if (U_FAILURE(status))
        return nil;
    int32_t outLength = uidna_nameToASCII(idna, src, (int32_t)length, dest, 512, &info, &status);
    uidna_close(idna);
    if (U_FAILURE(status) || info.errors != 0 || outLength <= 0 || outLength > 512)
        return nil;
    return [NSString stringWithCharacters:(const unichar *)dest length:(NSUInteger)outLength];
}

// Converts a host name from its ASCII (Punycode) form to Unicode, or returns the argument when it cannot be converted.
static NSString *DarlingHostToUnicode(NSString *host)
{
    NSUInteger length = [host length];
    if (length == 0 || length > 255)
        return host;
    UChar src[256], dest[512];
    [host getCharacters:src range:NSMakeRange(0, length)];
    UErrorCode status = U_ZERO_ERROR;
    UIDNAInfo info = UIDNA_INFO_INITIALIZER;
    UIDNA *idna = uidna_openUTS46(UIDNA_DEFAULT, &status);
    if (U_FAILURE(status))
        return host;
    int32_t outLength = uidna_nameToUnicode(idna, src, (int32_t)length, dest, 512, &info, &status);
    uidna_close(idna);
    if (U_FAILURE(status) || info.errors != 0 || outLength <= 0 || outLength > 512)
        return host;
    return [NSString stringWithCharacters:(const unichar *)dest length:(NSUInteger)outLength];
}

// Replaces unpaired UTF-16 surrogates with U+FFFD so the string has a UTF-8 form.
static NSString *DarlingReplaceLoneSurrogates(NSString *string)
{
    NSUInteger length = [string length];
    NSMutableString *fixed = nil;
    for (NSUInteger i = 0; i < length; i++)
    {
        unichar c = [string characterAtIndex:i];
        BOOL lone = NO;
        if (c >= 0xD800 && c <= 0xDBFF)
        {
            if (i + 1 < length && [string characterAtIndex:i + 1] >= 0xDC00 && [string characterAtIndex:i + 1] <= 0xDFFF)
            {
                i++;
                continue;
            }
            lone = YES;
        }
        else if (c >= 0xDC00 && c <= 0xDFFF)
        {
            lone = YES;
        }
        if (lone)
        {
            if (!fixed)
                fixed = [[string mutableCopy] autorelease];
            [fixed replaceCharactersInRange:NSMakeRange(i, 1) withString:DARLING_USTR("\uFFFD")];
        }
    }
    return fixed ?: string;
}

// Percent-encodes what is not valid in a URL string: every byte outside the unreserved and reserved characters
// ('[' and ']' only around an IPv6 host literal). Every '%' is encoded, because the string is taken as unencoded text,
// and an internationalized host name is converted to Punycode.
// Observed on macOS 26.7.3: '%41' becomes '%2541', an unpaired surrogate becomes U+FFFD (percent-encoded), and a
// host such as the German word for "books" with a u-umlaut becomes its xn-- form. Test: tests/nsurl-xml-completions.m
static NSString *DarlingEncodeInvalidURLCharacters(NSString *string)
{
    if (!string)
        return nil;
    NSData *utf8 = [DarlingReplaceLoneSurrogates(string) dataUsingEncoding:NSUTF8StringEncoding];
    if (!utf8)
        return nil;

    const char *allowed = "-._~:/?#@!$&'()*+,;=";
    const uint8_t *b = [utf8 bytes];
    NSUInteger n = [utf8 length];

    NSUInteger hostStart = 0, hostEnd = 0;
    BOOL ipv6 = NO;
    if (DarlingFindHost(b, n, &hostStart, &hostEnd, &ipv6) && !ipv6)
    {
        BOOL nonASCII = NO;
        for (NSUInteger i = hostStart; i < hostEnd; i++)
            if (b[i] >= 0x80)
                nonASCII = YES;
        if (nonASCII)
        {
            NSString *host = [[[NSString alloc] initWithBytes:b + hostStart length:hostEnd - hostStart encoding:NSUTF8StringEncoding] autorelease];
            NSString *ascii = host ? DarlingHostToASCII(host) : nil;
            if (ascii)
            {
                NSMutableData *rebuilt = [NSMutableData dataWithBytes:b length:hostStart];
                [rebuilt appendData:[ascii dataUsingEncoding:NSUTF8StringEncoding]];
                [rebuilt appendBytes:b + hostEnd length:n - hostEnd];
                utf8 = rebuilt;
                b = [utf8 bytes];
                n = [utf8 length];
            }
        }
    }
    // Delimiters of an IPv6 literal host stay unencoded.
    NSUInteger ipv6Open = NSNotFound, ipv6Close = NSNotFound;
    ipv6 = NO;
    if (DarlingFindHost(b, n, &hostStart, &hostEnd, &ipv6) && ipv6)
    {
        NSUInteger authEnd = hostStart;
        while (authEnd < n && b[authEnd] != '/' && b[authEnd] != '?' && b[authEnd] != '#')
            authEnd++;
        for (NSUInteger i = hostStart + 1; i < authEnd; i++)
        {
            if (b[i] == ']')
            {
                if (i + 1 == authEnd || b[i + 1] == ':')
                {
                    ipv6Open = hostStart;
                    ipv6Close = i;
                }
                break;
            }
        }
    }

    NSMutableString *out = [NSMutableString stringWithCapacity:n];
    for (NSUInteger i = 0; i < n; i++)
    {
        uint8_t c = b[i];
        BOOL keep = (c >= '0' && c <= '9') || (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z')
            || (c < 128 && c != 0 && strchr(allowed, c))
            || i == ipv6Open || i == ipv6Close;
        if (keep)
            [out appendFormat:@"%c", c];
        else
            [out appendFormat:@"%%%02X", c];
    }
    return out;
}

@implementation NSURL (DarlingPublicCompletions)

+ (instancetype)URLWithString:(NSString *)URLString encodingInvalidCharacters:(BOOL)encodingInvalidCharacters
{
    if (!URLString)
        return nil;
    return [[[self alloc] initWithString:URLString encodingInvalidCharacters:encodingInvalidCharacters] autorelease];
}

- (instancetype)initWithString:(NSString *)URLString encodingInvalidCharacters:(BOOL)encodingInvalidCharacters
{
    if (!URLString)
    {
        [self release];
        [NSException raise:NSInvalidArgumentException format:@"*** -[NSURL initWithString:encodingInvalidCharacters:]: nil URLString parameter"];
    }
    NSString *target = encodingInvalidCharacters ? DarlingEncodeInvalidURLCharacters(URLString) : URLString;
    if (!target)
    {
        [self release];
        return nil;
    }
    return [self initWithString:target];
}

@end

@implementation NSURLComponents (DarlingPublicCompletions)

+ (instancetype)componentsWithString:(NSString *)URLString encodingInvalidCharacters:(BOOL)encodingInvalidCharacters
{
    return [[[self alloc] initWithString:URLString encodingInvalidCharacters:encodingInvalidCharacters] autorelease];
}

- (instancetype)initWithString:(NSString *)URLString encodingInvalidCharacters:(BOOL)encodingInvalidCharacters
{
    if (!URLString)
    {
        [self release];
        [NSException raise:NSInvalidArgumentException format:@"*** +[NSURLComponents initWithString:encodingInvalidCharacters:]: nil URLString parameter"];
    }
    NSString *target = encodingInvalidCharacters ? DarlingEncodeInvalidURLCharacters(URLString) : URLString;
    if (!target)
    {
        [self release];
        return nil;
    }
    return [self initWithString:target];
}

// encodedHost is the host in its ASCII (Punycode) form; the setter takes that form and stores the Unicode host.
- (NSString *)encodedHost
{
    NSString *host = [self host];
    if (!host)
        return nil;
    BOOL nonASCII = NO;
    for (NSUInteger i = 0; i < [host length]; i++)
        if ([host characterAtIndex:i] >= 0x80)
            nonASCII = YES;
    return nonASCII ? (DarlingHostToASCII(host) ?: [self percentEncodedHost]) : [self percentEncodedHost];
}

- (void)setEncodedHost:(NSString *)host
{
    [self setHost:host ? DarlingHostToUnicode(host) : nil];
}

@end
