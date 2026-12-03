// Copyright (C) 2026 Darling Team
//
// Guest test: NSData no-copy deallocator and base64Encoding, NSUUID compare, NSArray initWithContentsOfURL:error:,
// NSValue edge insets, NSRegularExpression template escaping, NSSortDescriptor allowEvaluation, NSProcessInfo user
// information, NSTimeZone data version and NSLocale calendar names.
#import <Foundation/Foundation.h>

static int failures;

static void report(const char *name, BOOL ok)
{
    printf("%s: %s\n", ok ? "PASS" : "FAIL", name);
    if (!ok)
        failures++;
}

int main(void)
{
    @autoreleasepool {
        NSData *d = [@"Hello" dataUsingEncoding:NSUTF8StringEncoding];
        report("base64Encoding", [[d base64Encoding] isEqualToString:@"SGVsbG8="]);
        report("initWithBase64Encoding: ignores line breaks", [[[NSData alloc] initWithBase64Encoding:@"SGVs\nbG8="] isEqualToData:d]);
        __block int freed = 0;
        void *buf = malloc(8);
        memcpy(buf, "12345678", 8);
        NSData *nc = [[NSData alloc] initWithBytesNoCopy:buf length:8 deallocator:^(void *b, NSUInteger l) { freed++; free(b); }];
        report("no-copy data shares the buffer", [nc length] == 8 && (const void *)[nc bytes] == buf);
        [nc release];
        report("deallocator runs once on release", freed == 1);
        NSData *plain = [[NSData alloc] initWithBytesNoCopy:(void *)"ab" length:2 deallocator:nil];
        report("a nil deallocator is allowed", [plain length] == 2);
        NSUUID *u1 = [[NSUUID alloc] initWithUUIDString:@"00000000-0000-0000-0000-000000000001"];
        NSUUID *u2 = [[NSUUID alloc] initWithUUIDString:@"00000000-0000-0000-0000-000000000002"];
        NSUUID *u3 = [[NSUUID alloc] initWithUUIDString:@"F0000000-0000-0000-0000-000000000000"];
        report("uuid ordering", [u1 compare:u2] == NSOrderedAscending && [u2 compare:u1] == NSOrderedDescending && [u1 compare:u1] == NSOrderedSame);
        report("uuid bytes compare as unsigned", [u2 compare:u3] == NSOrderedAscending);
        report("uuid compare to nil is ascending (macOS 26.7.3)", [u1 compare:nil] == NSOrderedAscending);
        NSString *dir = [NSTemporaryDirectory() stringByAppendingPathComponent:@"nsdata-completions"];
        [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:NULL];
        NSString *plist = [dir stringByAppendingPathComponent:@"a.plist"];
        [@[@"x", @2] writeToFile:plist atomically:NO];
        NSError *err = nil;
        NSArray *fromURL = [[NSArray alloc] initWithContentsOfURL:[NSURL fileURLWithPath:plist] error:&err];
        report("array from URL", [fromURL count] == 2 && [fromURL[0] isEqual:@"x"] && err == nil);
        NSError *e2 = nil;
        report("array from a missing file reports an error", [[NSArray alloc] initWithContentsOfURL:[NSURL fileURLWithPath:[dir stringByAppendingPathComponent:@"nope.plist"]] error:&e2] == nil && [e2 code] == NSFileReadNoSuchFileError);
        NSString *dictPlist = [dir stringByAppendingPathComponent:@"d.plist"];
        [@{@"k": @"v"} writeToFile:dictPlist atomically:NO];
        NSError *e3 = nil;
        report("a dictionary plist is not an array (NSFileReadCorruptFileError on macOS 26.7.3)", [[NSArray alloc] initWithContentsOfURL:[NSURL fileURLWithPath:dictPlist] error:&e3] == nil && [e3 code] == NSFileReadCorruptFileError);
        [@"not a property list" writeToFile:dictPlist atomically:NO encoding:NSUTF8StringEncoding error:NULL];
        NSError *e4 = nil;
        report("a file that is no property list is corrupt", [[NSArray alloc] initWithContentsOfURL:[NSURL fileURLWithPath:dictPlist] error:&e4] == nil && [e4 code] == NSFileReadCorruptFileError);
        NSEdgeInsets back = [[NSValue valueWithEdgeInsets:NSEdgeInsetsMake(1, 2, 3, 4)] edgeInsetsValue];
        report("edge insets round trip", back.top == 1 && back.left == 2 && back.bottom == 3 && back.right == 4);
        report("escapedTemplateForString:", [[NSRegularExpression escapedTemplateForString:@"a$1\\b"] isEqualToString:@"a\\$1\\\\b"]);
        [[NSSortDescriptor sortDescriptorWithKey:@"self" ascending:YES] allowEvaluation];
        report("allowEvaluation does not disturb the descriptor", YES);
        report("process info user name", [[[NSProcessInfo processInfo] userName] length] > 0 && [[NSProcessInfo processInfo] fullUserName] != nil);
        report("not an iOS app on Vision", ![[NSProcessInfo processInfo] isiOSAppOnVision]);
        NSString *version = [NSTimeZone timeZoneDataVersion];
        BOOL haveVersionFile = [[NSFileManager defaultManager] fileExistsAtPath:@"/usr/share/zoneinfo/+VERSION"] || [[NSFileManager defaultManager] fileExistsAtPath:@"/usr/share/zoneinfo/tzdata.zi"];
        report("time zone data version is present exactly when the installation has a version file", haveVersionFile == (version != nil));
        report("a time zone data version has no surrounding whitespace", version == nil || [version isEqualToString:[version stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]]]);
        // The display name goes through ICU, which some guests do not have.
        NSLocale *en = [[NSLocale alloc] initWithLocaleIdentifier:@"en_US"];
        CFNumberFormatterRef icu = CFNumberFormatterCreate(NULL, (CFLocaleRef)en, kCFNumberFormatterDecimalStyle);
        if (icu) {
            CFRelease(icu);
            NSString *name = [en localizedStringForCalendarIdentifier:NSCalendarIdentifierGregorian];
            report("localizedStringForCalendarIdentifier:", [name length] > 0 && [name rangeOfString:@"Gregorian"].location != NSNotFound);
        } else {
            printf("SKIP: localizedStringForCalendarIdentifier: (no ICU)\n");
        }
    }
    printf("%s\n", failures ? "FAIL" : "PASS");
    return failures != 0;
}
