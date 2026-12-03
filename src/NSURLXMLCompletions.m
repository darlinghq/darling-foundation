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

static char DarlingXMLPolicyKey, DarlingXMLAllowedKey;

@implementation NSXMLParser (DarlingPublicCompletions)

// The stream is read to its end when the parser is created, then parsed as data.
// A stream read error (n < 0) discards partial data and records parserError so -parse fails cleanly.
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
    NSError *err = (n < 0) ? ([stream streamError] ?: [NSError errorWithDomain:NSXMLParserErrorDomain code:NSXMLParserInternalError userInfo:nil]) : nil;
    [stream close];
    if (n < 0)
    {
        self = [self initWithData:[NSData data]];
        if (self)
            _parserError = [err retain];
        return self;
    }
    return [self initWithData:data];
}

// QUIRK: externalEntityResolvingPolicy updates shouldResolveExternalEntities (NO for Never, YES otherwise),
// though this parser never resolves external DTD entities; the policy and allowed URL set are kept for callers
// that read them back. Evidence tier: inference. Test: tests/nsurl-xml-completions.m
- (NSXMLParserExternalEntityResolvingPolicy)externalEntityResolvingPolicy
{
    return (NSXMLParserExternalEntityResolvingPolicy)[objc_getAssociatedObject(self, &DarlingXMLPolicyKey) unsignedIntegerValue];
}

- (void)setExternalEntityResolvingPolicy:(NSXMLParserExternalEntityResolvingPolicy)policy
{
    objc_setAssociatedObject(self, &DarlingXMLPolicyKey, @(policy), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    _shouldResolveExternalEntities = (policy != NSXMLParserResolveExternalEntitiesNever);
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

static BOOL DarlingIsHexDigit(uint8_t c)
{
    return (c >= '0' && c <= '9') || (c >= 'a' && c <= 'f') || (c >= 'A' && c <= 'F');
}

static BOOL DarlingIsSchemeChar(uint8_t c)
{
    return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9') || c == '+' || c == '-' || c == '.';
}

// Percent-encodes what is not valid in a URL string: every byte outside the unreserved, reserved (excluding '[' and ']'
// outside an IPv6 host literal) and valid %XX escapes. QUIRK: the documentation says invalid characters are percent-encoded
// without saying per component; one character set is applied to the whole string, and internationalized host names are
// percent-encoded rather than converted to Punycode. Evidence tier: inference. Test: tests/nsurl-xml-completions.m
static NSString *DarlingEncodeInvalidURLCharacters(NSString *string)
{
    if (!string)
        return nil;
    NSData *utf8 = [string dataUsingEncoding:NSUTF8StringEncoding];
    if (!utf8 && [string length] > 0)
        return nil;

    const char *allowed = "-._~:/?#@!$&'()*+,;=";
    const uint8_t *b = [utf8 bytes];
    NSUInteger n = [utf8 length];

    // Locate an IPv6 literal host's '[' and ']' delimiters inside an authority (scheme://[userinfo@]host[:port]).
    NSUInteger ipv6Open = NSNotFound, ipv6Close = NSNotFound;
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
    if (authStart != NSNotFound)
    {
        NSUInteger authEnd = authStart;
        while (authEnd < n && b[authEnd] != '/' && b[authEnd] != '?' && b[authEnd] != '#')
            authEnd++;
        NSUInteger hostStart = authStart;
        for (NSUInteger i = authStart; i < authEnd; i++)
            if (b[i] == '@')
                hostStart = i + 1;
        if (hostStart < authEnd && b[hostStart] == '[')
        {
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
    }

    NSMutableString *out = [NSMutableString stringWithCapacity:n];
    for (NSUInteger i = 0; i < n; i++)
    {
        uint8_t c = b[i];
        BOOL keep = (c >= '0' && c <= '9') || (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z')
            || (c < 128 && c != 0 && strchr(allowed, c))
            || i == ipv6Open || i == ipv6Close;
        if (c == '%' && i + 2 < n && DarlingIsHexDigit(b[i + 1]) && DarlingIsHexDigit(b[i + 2]))
            keep = YES;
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
        return nil;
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
    if (!URLString)
        return nil;
    return [[[self alloc] initWithString:URLString encodingInvalidCharacters:encodingInvalidCharacters] autorelease];
}

- (instancetype)initWithString:(NSString *)URLString encodingInvalidCharacters:(BOOL)encodingInvalidCharacters
{
    if (!URLString)
    {
        [self release];
        return nil;
    }
    NSString *target = encodingInvalidCharacters ? DarlingEncodeInvalidURLCharacters(URLString) : URLString;
    if (!target)
    {
        [self release];
        return nil;
    }
    return [self initWithString:target];
}

// QUIRK: internationalized host names are not converted to/from Punycode here, so encodedHost delegates directly
// to percentEncodedHost. Evidence tier: inference. Test: tests/nsurl-xml-completions.m
- (NSString *)encodedHost
{
    return [self percentEncodedHost];
}

- (void)setEncodedHost:(NSString *)host
{
    [self setPercentEncodedHost:host];
}

@end
