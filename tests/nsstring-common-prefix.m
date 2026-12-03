// Copyright (C) 2026 Darling Team
//
// Guest test: -[NSString commonPrefixWithString:options:]. It used to return the empty string for every input.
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
        report("ascii prefix", [[@"alpha" commonPrefixWithString:@"alpine" options:0] isEqualToString:@"alp"]);
        report("no common prefix", [[@"x" commonPrefixWithString:@"y" options:0] length] == 0);
        report("whole shorter string", [[@"ab" commonPrefixWithString:@"abc" options:0] isEqualToString:@"ab"]);
        report("empty argument", [[@"ab" commonPrefixWithString:@"" options:0] length] == 0);
        report("case sensitive by default", [[@"ABc" commonPrefixWithString:@"abd" options:0] length] == 0);
        report("case insensitive keeps the receiver's spelling", [[@"ABc" commonPrefixWithString:@"abd" options:NSCaseInsensitiveSearch] isEqualToString:@"AB"]);
        // U+1F600 and U+1F601 share their high surrogate: the prefix must not end in a lone surrogate.
        NSString *a = @"a\U0001F600", *b = @"a\U0001F601";
        report("surrogate pairs are not split", [[a commonPrefixWithString:b options:0] isEqualToString:@"a"]);
        report("equal surrogate pairs are kept", [[a commonPrefixWithString:[a stringByAppendingString:@"x"] options:0] isEqualToString:a]);
        // Precomposed e-acute against e plus combining acute: equivalent unless NSLiteralSearch is given.
        NSString *composed = @"été", *decomposed = @"été";
        report("canonical equivalence by default", [[composed commonPrefixWithString:decomposed options:0] isEqualToString:composed]);
        report("literal search compares code units", [[composed commonPrefixWithString:decomposed options:NSLiteralSearch] length] == 0);
        report("combining mark stays with its base", [[@"éx" commonPrefixWithString:@"êx" options:0] length] == 0);
        report("diacritic insensitive", [[@"éa" commonPrefixWithString:@"eb" options:NSDiacriticInsensitiveSearch] isEqualToString:@"é"]);
        report("case insensitive non-ASCII", [[@"Äb" commonPrefixWithString:@"äc" options:NSCaseInsensitiveSearch] isEqualToString:@"Ä"]);
    }
    printf("%s\n", failures ? "FAIL" : "PASS");
    return failures != 0;
}
