// Copyright (C) 2026 Lubos Dolezel
//
// The localized description, failure reason and recovery suggestion that Foundation gives the NSCocoaErrorDomain codes.
// The texts are Darling's own, so this checks their structure: which codes have which texts, that a text uses the
// information in the userInfo, and that keys in the userInfo win. Runs in the guest without a window server.
// CFLAGS: -framework Foundation
#import <Foundation/Foundation.h>
#include <stdio.h>

// The letters: r has a failure reason, s has a recovery suggestion; the description names N the file, F its folder,
// V its volume, U the scheme of its URL, E the text encoding, P the property (a placeholder that stays in the text).
static const struct { long code; const char *has; } codes[] = {
    { 4, "rN" }, { 255, "rsN" }, { 256, "N" }, { 257, "rsN" }, { 258, "rN" }, { 259, "rsN" }, { 260, "rN" },
    { 261, "rsE" }, { 262, "rU" }, { 263, "rN" }, { 264, "rsN" }, { 512, "NF" }, { 513, "rsNF" }, { 514, "rN" },
    { 516, "rsNF" }, { 517, "rsE" }, { 518, "rU" }, { 640, "rsNV" }, { 642, "rsNV" }, { 768, "V" },
    { 769, "V" }, { 1024, "rs" }, { 1550, "P" }, { 1551, "" }, { 1560, "" }, { 1570, "P" }, { 1580, "P" },
    { 1590, "P" }, { 1600, "P" }, { 1610, "P" }, { 1620, "P" }, { 1630, "P" }, { 1640, "P" }, { 1650, "P" },
    { 1660, "P" }, { 1670, "P" }, { 1680, "P" }, { 2048, "rs" }, { 3072, "r" }, { 3328, "r" }, { 3840, "r" },
    { 3841, "r" }, { 3842, "r" }, { 3851, "r" }, { 3852, "r" }, { 4097, "s" }, { 4099, "s" }, { 4101, "s" },
    { 4353, "rsN" }, { 4354, "rsN" }, { 4355, "rs" }, { 4608, "" }, { 4609, "s" }, { 4610, "" }, { 4611, "" },
    { 4864, "r" }, { 4865, "r" }, { 4866, "r" }, { 4992, "rs" }, { 4993, "" }, { 4994, "" }, { 5120, "s" },
    { 5121, "s" }, { 5122, "s" }, { 5123, "s" }, { 5124, "s" }, { 5375, "" },
};

static int checks, failures;

static void expect(BOOL ok, long code, const char *what, NSString *text) {
    checks++;
    if (ok)
        return;
    failures++;
    printf("code %ld: %s, got \"%s\"\n", code, what, text ? [text UTF8String] : "(nil)");
}

static NSError *make(long code, NSDictionary *userInfo) {
    return [NSError errorWithDomain:NSCocoaErrorDomain code:code userInfo:userInfo];
}

static BOOL has(NSString *text, NSString *part) {
    return part != nil && text != nil && [text rangeOfString:part].location != NSNotFound;
}

// Every placeholder but the one for the property has to be filled in.
static BOOL filled(NSString *text) {
    return text == nil || !has([text stringByReplacingOccurrencesOfString:@"%{PROPERTY}@" withString:@""], @"{");
}

int main(void) {
    @autoreleasepool {
        NSString *path = @"/tmp/no such folder/example.txt", *quotedName = @"\u201cexample.txt\u201d";
        NSURL *url = [NSURL URLWithString:@"testscheme://example.com/dir/page.html"];
        id volume = nil;
        [[NSURL fileURLWithPath:@"/tmp" isDirectory:YES] getResourceValue:&volume forKey:NSURLVolumeNameKey error:NULL];
        NSMutableDictionary *seen = [NSMutableDictionary dictionary];

        for (size_t i = 0; i < sizeof codes / sizeof codes[0]; i++) {
            long code = codes[i].code;
            NSString *flags = [NSString stringWithUTF8String:codes[i].has];
            NSError *plain = make(code, nil);
            NSString *text = [plain localizedDescription], *number = [NSString stringWithFormat:@"%ld", code];

            // An own description: not empty, not the general one with the number, and not that of another code.
            expect([text length] > 0 && !has(text, number), code, "has a description", text);
            expect([seen objectForKey:text] == nil, code, "the description is of this code only", text);
            [seen setObject:number forKey:text];
            expect(has(text, @"%{PROPERTY}@") == has(flags, @"P"), code, "names the property", text);
            expect(([[plain localizedFailureReason] length] > 0) == has(flags, @"r"), code, "failure reason", [plain localizedFailureReason]);
            expect(([[plain localizedRecoverySuggestion] length] > 0) == has(flags, @"s"), code, "recovery suggestion",
                   [plain localizedRecoverySuggestion]);

            NSDictionary *infos[] = {
                @{}, @{ NSFilePathErrorKey : path }, @{ NSURLErrorKey : [NSURL fileURLWithPath:path] }, @{ NSURLErrorKey : url },
                @{ NSFilePathErrorKey : @"/tmp/example.txt" }, @{ NSFilePathErrorKey : @"example.txt" },
                @{ NSStringEncodingErrorKey : @(NSUTF8StringEncoding) },
            };
            for (size_t k = 0; k < sizeof infos / sizeof infos[0]; k++) {
                NSError *error = make(code, infos[k]);
                expect(filled([error localizedDescription]), code, "no placeholder is left", [error localizedDescription]);
                expect(filled([error localizedFailureReason]), code, "no placeholder is left", [error localizedFailureReason]);
            }

            NSString *withPath = [make(code, infos[1]) localizedDescription], *withURL = [make(code, infos[3]) localizedDescription];
            expect(has(withPath, quotedName) == has(flags, @"N"), code, "names the file of a path", withPath);
            expect([withPath isEqual:text] == !has(flags, @"N"), code, "is changed by a path only if it names the file", withPath);
            expect([[make(code, infos[2]) localizedDescription] isEqual:withPath] || has(flags, @"U"), code,
                   "a file URL is like a path", [make(code, infos[2]) localizedDescription]);
            NSString *reason = [make(code, infos[1]) localizedFailureReason], *plainReason = [plain localizedFailureReason];
            expect((reason == nil) == (plainReason == nil), code, "a failure reason with a path", reason);
            expect(has(withPath, @"\u201cno such folder\u201d") == has(flags, @"F"), code, "names the folder", withPath);
            expect(has(withURL, @"testscheme") == has(flags, @"U"), code, "names the scheme", withURL);
            expect(has(withURL, @"\u201cpage.html\u201d") == (has(flags, @"N") || has(flags, @"U")), code, "names the file of a URL", withURL);
            if ([volume length] > 0) {
                NSString *onVolume = [make(code, infos[4]) localizedDescription];
                NSString *volumeReason = [make(code, infos[4]) localizedFailureReason];
                expect(has(volumeReason, volume) == (has(flags, @"V") && has(flags, @"r")), code, "the reason names the volume", volumeReason);
                expect(has(onVolume, [NSString stringWithFormat:@"\u201c%@\u201d", volume]) == has(flags, @"V"), code, "names the volume", onVolume);
            }
            NSString *encoded = [make(code, infos[6]) localizedDescription];
            expect(has(encoded, [NSString localizedNameOfStringEncoding:NSUTF8StringEncoding]) == has(flags, @"E"), code, "names the encoding", encoded);
            encoded = [make(code, infos[6]) localizedFailureReason];
            expect(has(encoded, [NSString localizedNameOfStringEncoding:NSUTF8StringEncoding]) == has(flags, @"E"), code,
                  "the reason names the encoding", encoded);

            // What the userInfo says itself is used as it is.
            NSString *given = [make(code, @{ NSLocalizedDescriptionKey : @"Given description" }) localizedDescription];
            expect([given isEqual:@"Given description"], code, "a given description", given);
            given = [make(code, @{ NSLocalizedFailureReasonErrorKey : @"Given reason." }) localizedFailureReason];
            expect([given isEqual:@"Given reason."], code, "a given reason", given);
        }

        if ([volume length] == 0)
            printf("SKIP: /tmp has no volume name, the volume is not checked\n");

        // NSUserStringVariant, as a string or in an array, changes some texts.
        const struct { long code; NSString *variant; } variants[] = {
            { 4, @"Folder" }, { 260, @"Folder" }, { 4, @"Remove" }, { 512, @"Remove" }, { 513, @"Remove" }, { 514, @"Remove" },
        };
        for (size_t i = 0; i < sizeof variants / sizeof variants[0]; i++) {
            long code = variants[i].code;
            NSString *usual = [make(code, @{ NSFilePathErrorKey : path }) localizedDescription];
            NSString *one = [make(code, @{ NSFilePathErrorKey : path, @"NSUserStringVariant" : variants[i].variant }) localizedDescription];
            NSString *many = [make(code, @{ NSFilePathErrorKey : path, @"NSUserStringVariant" : @[ @"Other", variants[i].variant ] }) localizedDescription];
            NSString *other = [make(code, @{ NSFilePathErrorKey : path, @"NSUserStringVariant" : @"Other" }) localizedDescription];
            expect(![one isEqual:usual] && has(one, quotedName) && filled(one), code, "a variant", one);
            expect([many isEqual:one], code, "a variant in an array", many);
            expect([other isEqual:usual], code, "an unknown variant", other);
        }

        NSString *folder = [make(4, @{ @"NSUserStringVariant" : @"Folder" }) localizedDescription];
        expect([folder length] > 0 && ![folder isEqual:[make(4, nil) localizedDescription]], 4, "the Folder variant without a path", folder);

        // Each code has the text that is meant for it: a word of ours that others with the same forms do not have.
        const struct { long code; NSString *word; } words[] = {
            { 255, @"lock" }, { 257, @"read" }, { 259, @"damaged" }, { 263, @"big" }, { 264, @"encoded" }, { 513, @"write" }, { 516, @"taken" },
            { 640, @"full" }, { 642, @"written" }, { 1590, @"more items" }, { 1580, @"fewer items" }, { 1610, @"above" }, { 1620, @"below" },
            { 1630, @"after" }, { 1640, @"before" }, { 1660, @"more characters" }, { 1670, @"fewer characters" }, { 3841, @"version" },
            { 3842, @"Reading" }, { 3851, @"Writing" }, { 4354, @"uploaded" }, { 4865, @"incomplete" }, { 5122, @"many people" },
        };
        for (size_t i = 0; i < sizeof words / sizeof words[0]; i++) {
            NSString *text = [make(words[i].code, nil) localizedDescription];
            expect(has(text, words[i].word), words[i].code, "is about its code", text);
        }

        NSString *taken = [make(516, @{ NSFilePathErrorKey : path }) localizedFailureReason];
        expect(has(taken, quotedName), 516, "the reason names the file", taken);

        // A code without texts of its own is described by its number.
        NSError *unlisted = make(265, nil);
        expect(has([unlisted localizedDescription], @"265") && [unlisted localizedFailureReason] == nil, 265, "no own text", [unlisted localizedDescription]);
        NSError *foreign = [NSError errorWithDomain:@"UnknownDomainForTest" code:4 userInfo:nil];
        expect(has([foreign localizedDescription], @"UnknownDomainForTest"), 4, "another domain", [foreign localizedDescription]);
    }
    printf("%d checks, %d failures\n", checks, failures);
    printf(failures ? "FAIL\n" : "PASS\n");
    return failures != 0;
}
