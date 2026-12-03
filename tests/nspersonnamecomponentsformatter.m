// NSPersonNameComponentsFormatter.
#import <Foundation/Foundation.h>
static int fails, checks;
#define CK(c, ...) do { checks++; if (!(c)) { fails++; printf("FAIL line %d: ", __LINE__); printf(__VA_ARGS__); printf("\n"); } } while (0)
#define S(x) ([(x) UTF8String])
int main(void)
{
    setvbuf(stdout, NULL, _IONBF, 0);
    @autoreleasepool {
        NSPersonNameComponents *c = [[NSPersonNameComponents alloc] init];
        c.givenName = @"Charles"; c.middleName = @"Robert"; c.familyName = @"Darwin"; c.nameSuffix = @"FRS"; c.namePrefix = @"Dr."; c.nickname = @"Chuck";
        NSPersonNameComponentsFormatter *f = [[NSPersonNameComponentsFormatter alloc] init];
        // test_styles
        CK([[f stringFromPersonNameComponents:c] isEqual:@"Charles Darwin"], "default: %s", S([f stringFromPersonNameComponents:c]));
        f.style = NSPersonNameComponentsFormatterStyleMedium;
        CK([[f stringFromPersonNameComponents:c] isEqual:@"Charles Darwin"], "medium");
        f.style = NSPersonNameComponentsFormatterStyleShort;
        CK([[f stringFromPersonNameComponents:c] isEqual:@"Chuck"], "short uses nickname");
        c.nickname = nil;
        CK([[f stringFromPersonNameComponents:c] isEqual:@"Charles"], "short uses given name");
        f.style = NSPersonNameComponentsFormatterStyleLong;
        CK([[f stringFromPersonNameComponents:c] isEqual:@"Dr. Charles Robert Darwin FRS"], "long: %s", S([f stringFromPersonNameComponents:c]));
        f.style = NSPersonNameComponentsFormatterStyleAbbreviated;
        CK([[f stringFromPersonNameComponents:c] isEqual:@"CD"], "abbreviated has no middle initial: %s", S([f stringFromPersonNameComponents:c]));
        CK([[NSPersonNameComponentsFormatter localizedStringFromPersonNameComponents:c style:NSPersonNameComponentsFormatterStyleLong options:0] hasPrefix:@"Dr."], "class method");
        CK([[f stringFromPersonNameComponents:[[NSPersonNameComponents alloc] init]] isEqual:@""], "empty components");

        // phonetic
        NSPersonNameComponents *ph = [[NSPersonNameComponents alloc] init];
        ph.givenName = @"Chahls"; ph.familyName = @"Dahrwin";
        c.phoneticRepresentation = ph;
        f.style = NSPersonNameComponentsFormatterStyleDefault;
        f.phonetic = YES;
        CK([[f stringFromPersonNameComponents:c] isEqual:@"Chahls Dahrwin"], "phonetic");
        CK([NSPersonNameComponentsFormatter localizedStringFromPersonNameComponents:c style:0 options:NSPersonNameComponentsFormatterPhonetic] != nil, "phonetic option");
        f.phonetic = NO;

        // annotated
        NSAttributedString *a = [f annotatedStringFromPersonNameComponents:c];
        CK([[a string] isEqual:@"Charles Darwin"], "annotated string");
        NSRange er;
        id first = [a attribute:NSPersonNameComponentKey atIndex:0 effectiveRange:&er];
        CK([first isEqual:NSPersonNameComponentGivenName] && er.length == 7, "first piece is the given name");
        CK([[a attribute:NSPersonNameComponentKey atIndex:7 effectiveRange:NULL] isEqual:NSPersonNameComponentDelimiter], "delimiter piece");
        CK([[a attribute:NSPersonNameComponentKey atIndex:8 effectiveRange:NULL] isEqual:NSPersonNameComponentFamilyName], "family piece");

        // test_cjk
        NSPersonNameComponents *j = [[NSPersonNameComponents alloc] init];
        j.givenName = @"太郎"; j.familyName = @"山田";
        CK([[f stringFromPersonNameComponents:j] isEqual:@"山田太郎"], "cjk order and no delimiter");
        f.style = NSPersonNameComponentsFormatterStyleShort;
        CK([[f stringFromPersonNameComponents:j] isEqual:@"山田太郎"], "cjk short without nickname is the whole name: %s", S([f stringFromPersonNameComponents:j]));
        j.nickname = @"タロ";
        CK([[f stringFromPersonNameComponents:j] isEqual:@"タロ"], "cjk short uses the nickname");
        j.nickname = nil;

        // test_parse
        NSPersonNameComponents *p = [f personNameComponentsFromString:@"Dr. Charles Robert Darwin Jr."];
        CK(p && [p.namePrefix isEqual:@"Dr."] && [p.givenName isEqual:@"Charles"] && [p.middleName isEqual:@"Robert"] && [p.familyName isEqual:@"Darwin"] && [p.nameSuffix isEqual:@"Jr."], "parse full name");
        p = [f personNameComponentsFromString:@"Darwin, Charles"];
        CK([p.givenName isEqual:@"Charles"] && [p.familyName isEqual:@"Darwin"], "parse family-first");
        p = [f personNameComponentsFromString:@"Ada"];
        CK([p.givenName isEqual:@"Ada"] && p.familyName == nil, "parse single name");
        p = [f personNameComponentsFromString:@"Charles \"Chuck\" Darwin"];
        CK([p.nickname isEqual:@"Chuck"] && [p.familyName isEqual:@"Darwin"], "parse nickname");
        CK([f personNameComponentsFromString:@"   "] == nil, "blank string gives nil");
        id obj = nil; NSString *err = nil;
        CK([f getObjectValue:&obj forString:@"Ada Lovelace" errorDescription:&err] && [obj isKindOfClass:[NSPersonNameComponents class]], "getObjectValue");
        CK(![f getObjectValue:&obj forString:@"" errorDescription:&err] && err, "getObjectValue failure");
        CK([[f stringForObjectValue:p] length] > 0 && [f stringForObjectValue:@"x"] == nil, "stringForObjectValue");

        NSPersonNameComponentsFormatter *cp = [f copy];
        CK(cp.style == f.style, "copy");
        f.style = NSPersonNameComponentsFormatterStyleLong;
        NSData *d = [NSKeyedArchiver archivedDataWithRootObject:f];
        NSPersonNameComponentsFormatter *r = [NSKeyedUnarchiver unarchiveObjectWithData:d];
        CK(r && r.style == NSPersonNameComponentsFormatterStyleLong, "archive round trip");
    }
    printf("%s: %d checks, %d failures\n", fails ? "FAIL" : "PASS", checks, fails);
    return fails != 0;
}
