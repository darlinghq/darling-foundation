//  Copyright (C) 2026 Lubos Dolezel

#import <Foundation/NSArray.h>
#import <Foundation/NSObject.h>
#import <Foundation/NSString.h>
#include <string.h>
#include <strings.h>

// The MIME types of file name extensions, for the parts of the system that work with files by URL (WebKit asks for the
// type of every file given to a file input). Not public; WebKit declares the methods it uses in its open source.
@interface NSURLFileTypeMappings : NSObject
+ (NSURLFileTypeMappings *)sharedMappings;
- (NSString *)MIMETypeForExtension:(NSString *)extension;
- (NSString *)preferredExtensionForMIMEType:(NSString *)type;
- (NSArray *)extensionsForMIMEType:(NSString *)type;
@end

// Types as registered with IANA, or the usual ones where there is no registration.
//
// QUIRK: some types are not the registered ones: text/xml, application/x-javascript, audio/x-wav and image/x-icon for
// the extensions xml, js, wav and ico. Black-box observation on macOS 10.14.4 and 26.7.3 (tier 2), as are the nil for
// what is unknown and the order of the extensions. Test: tests/url-file-type-mappings.m
//
// The first entry of a type has its preferred extension. An extension with several types has the first.
static const struct {
    const char *type;
    const char *extensions;     // separated by spaces, the preferred one first
} fileTypes[] = {
    { "text/html", "html htm shtml jhtml" },
    { "text/plain", "txt asc text" },
    { "text/css", "css" },
    { "text/csv", "csv" },
    { "text/calendar", "ics" },
    { "text/markdown", "md markdown" },
    { "text/richtext", "rtx" },
    { "text/rtf", "rtf" },
    { "text/tab-separated-values", "tsv" },
    { "text/vcard", "vcf" },
    { "text/vtt", "vtt" },
    { "text/xml", "xml xsl" },
    { "application/x-javascript", "js mjs" },
    { "text/javascript", "js" },
    { "application/javascript", "js" },
    { "application/json", "json" },
    { "application/xml", "xml" },
    { "application/xhtml+xml", "xhtml xht" },
    { "application/rss+xml", "rss" },
    { "application/atom+xml", "atom" },
    { "application/pdf", "pdf" },
    { "application/postscript", "ps eps ai" },
    { "application/msword", "doc dot" },
    { "application/vnd.ms-excel", "xls" },
    { "application/vnd.ms-powerpoint", "ppt" },
    { "application/vnd.openxmlformats-officedocument.wordprocessingml.document", "docx" },
    { "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet", "xlsx" },
    { "application/vnd.openxmlformats-officedocument.presentationml.presentation", "pptx" },
    { "application/zip", "zip" },
    { "application/x-gzip", "gz" },
    { "application/gzip", "gz" },
    { "application/x-bzip2", "bz2" },
    { "application/x-tar", "tar" },
    { "application/java-archive", "jar" },
    { "application/x-shockwave-flash", "swf" },
    { "application/octet-stream", "bin class dmg exe" },
    { "image/png", "png" },
    { "image/jpeg", "jpg jpeg jpe" },
    { "image/gif", "gif" },
    { "image/bmp", "bmp" },
    { "image/tiff", "tiff tif" },
    { "image/svg+xml", "svg svgz" },
    { "image/x-icon", "ico" },
    { "image/vnd.microsoft.icon", "ico" },
    { "image/webp", "webp" },
    { "image/avif", "avif" },
    { "image/heic", "heic" },
    { "audio/mpeg", "mp3 mpga mp2" },
    { "audio/x-m4a", "m4a" },
    { "audio/mp4", "m4a" },
    { "audio/aac", "aac" },
    { "audio/aiff", "aiff aif" },
    { "audio/x-aiff", "aiff aif" },
    { "audio/x-wav", "wav" },
    { "audio/wav", "wav" },
    { "audio/basic", "au snd" },
    { "audio/midi", "midi mid" },
    { "audio/flac", "flac" },
    { "audio/ogg", "ogg oga" },
    { "video/mp4", "mp4" },
    { "video/x-m4v", "m4v" },
    { "video/mpeg", "mpg mpeg mpe" },
    { "video/quicktime", "qt mov" },
    { "video/x-msvideo", "avi" },
    { "video/ogg", "ogv" },
    { "video/webm", "webm" },
    { "font/ttf", "ttf" },
    { "font/otf", "otf" },
    { "font/woff", "woff" },
    { "font/woff2", "woff2" },
};

#define FILE_TYPE_COUNT (sizeof(fileTypes) / sizeof(fileTypes[0]))

static BOOL listContains(const char *list, const char *word) {
    size_t length = strlen(word);
    while (length != 0 && *list != 0) {
        size_t end = strcspn(list, " ");
        if (end == length && strncasecmp(list, word, length) == 0) {
            return YES;
        }
        list += end;
        list += strspn(list, " ");
    }
    return NO;
}

@implementation NSURLFileTypeMappings

+ (NSURLFileTypeMappings *)sharedMappings {
    static NSURLFileTypeMappings *mappings;
    @synchronized(self) {
        if (mappings == nil) {
            mappings = [[NSURLFileTypeMappings alloc] init];
        }
    }
    return mappings;
}

- (NSString *)MIMETypeForExtension:(NSString *)extension {
    const char *name = [extension UTF8String];
    size_t i;
    for (i = 0; name != NULL && i < FILE_TYPE_COUNT; i++) {
        if (listContains(fileTypes[i].extensions, name)) {
            return [NSString stringWithUTF8String:fileTypes[i].type];
        }
    }
    return nil;
}

- (NSArray *)extensionsForMIMEType:(NSString *)type {
    const char *name = [type UTF8String];
    size_t i;
    for (i = 0; name != NULL && i < FILE_TYPE_COUNT; i++) {
        if (strcasecmp(fileTypes[i].type, name) == 0) {
            return [[NSString stringWithUTF8String:fileTypes[i].extensions] componentsSeparatedByString:@" "];
        }
    }
    return nil;
}

- (NSString *)preferredExtensionForMIMEType:(NSString *)type {
    NSArray *extensions = [self extensionsForMIMEType:type];
    return extensions != nil ? [extensions objectAtIndex:0] : nil;
}

@end
