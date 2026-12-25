// Copyright (C) 2026 Lubos Dolezel
//
// NSURLFileTypeMappings, which WebKit asks for the MIME type of a chosen file. The class has no public header; the
// expected values were observed on macOS 10.14.4 and 26.7.3, where this program passes too.
//
//   clang -w -o url-file-type-mappings url-file-type-mappings.m -framework Foundation
#import <Foundation/Foundation.h>
#include <stdio.h>
#include <string.h>

@interface NSObject (FileTypeMappings)
+ (id)sharedMappings;
- (NSString *)MIMETypeForExtension:(NSString *)extension;
- (NSString *)preferredExtensionForMIMEType:(NSString *)type;
- (NSArray *)extensionsForMIMEType:(NSString *)type;
@end

static int failures;

static void expect(const char *what, const char *input, NSString *result, const char *expected) {
    const char *got = result != nil ? [result UTF8String] : "nil";
    if (strcmp(got, expected) != 0) {
        printf("FAIL: %s of \"%s\": %s, expected %s\n", what, input, got, expected);
        failures++;
    }
}

int main(void) {
    static const char *const types[][2] = {
        { "html", "text/html" }, { "HTML", "text/html" }, { "txt", "text/plain" }, { "png", "image/png" },
        { "jpg", "image/jpeg" }, { "pdf", "application/pdf" }, { "tiff", "image/tiff" }, { "mp3", "audio/mpeg" },
        { "js", "application/x-javascript" }, { "css", "text/css" }, { "zip", "application/zip" },
        { "doc", "application/msword" }, { "svg", "image/svg+xml" }, { "ico", "image/x-icon" }, { "wav", "audio/x-wav" },
        { "xml", "text/xml" }, { "xhtml", "application/xhtml+xml" }, { "swf", "application/x-shockwave-flash" },
        { "class", "application/octet-stream" }, { "xyzzy", "nil" }, { "", "nil" },
    };
    static const char *const extensions[][2] = {
        { "text/html", "html,htm,shtml,jhtml" }, { "TEXT/HTML", "html,htm,shtml,jhtml" }, { "text/plain", "txt,asc,text" },
        { "image/png", "png" }, { "image/jpeg", "jpg,jpeg,jpe" }, { "image/tiff", "tiff,tif" },
        { "audio/mpeg", "mp3,mpga,mp2" }, { "text/javascript", "js" }, { "image/svg+xml", "svg,svgz" },
        { "video/quicktime", "qt,mov" }, { "audio/x-m4a", "m4a" }, { "x/unknown", "nil" }, { "image/*", "nil" }, { "", "nil" },
    };
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    id mappings = [NSClassFromString(@"NSURLFileTypeMappings") sharedMappings];
    size_t i;

    if (mappings == nil || mappings != [NSClassFromString(@"NSURLFileTypeMappings") sharedMappings]) {
        printf("FAIL: no shared object\n");
        failures++;
    }
    for (i = 0; i < sizeof(types) / sizeof(types[0]); i++) {
        expect("type", types[i][0], [mappings MIMETypeForExtension:[NSString stringWithUTF8String:types[i][0]]], types[i][1]);
    }
    for (i = 0; i < sizeof(extensions) / sizeof(extensions[0]); i++) {
        NSString *type = [NSString stringWithUTF8String:extensions[i][0]];
        NSArray *list = [mappings extensionsForMIMEType:type];
        expect("extensions", extensions[i][0], [list componentsJoinedByString:@","], extensions[i][1]);
        expect("preferred extension", extensions[i][0], [mappings preferredExtensionForMIMEType:type],
               list != nil ? [[list objectAtIndex:0] UTF8String] : "nil");
    }
    if ([mappings MIMETypeForExtension:nil] != nil) {
        printf("FAIL: a type for nil\n");
        failures++;
    }
    printf("%s, %d failures\n", failures != 0 ? "FAIL" : "PASS", failures);
    [pool release];
    return failures != 0;
}
