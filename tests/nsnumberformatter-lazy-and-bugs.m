// Copyright (C) 2026 Darling Team
//
// Guest test: NSNumberFormatter lazy regeneration, subclass copy, nil/RBNF guards,
// and copy-declared property semantics.
#import <Foundation/Foundation.h>
#include <stdio.h>

static int failures;

static void report(const char *name, BOOL ok)
{
    printf("%s: %s\n", ok ? "PASS" : "FAIL", name);
    if (!ok)
        failures++;
}

@interface TestNumberFormatterSubclass : NSNumberFormatter
@end

@implementation TestNumberFormatterSubclass
@end

int main(void)
{
    @autoreleasepool {
        report("localizedStringFromNumber:nil returns nil",
               [NSNumberFormatter localizedStringFromNumber:nil numberStyle:NSNumberFormatterDecimalStyle] == nil);

        TestNumberFormatterSubclass *sub = [[TestNumberFormatterSubclass alloc] init];
        [sub setNumberStyle:NSNumberFormatterDecimalStyle];
        [sub setLocale:[NSLocale localeWithLocaleIdentifier:@"en_US"]];
        [sub setDecimalSeparator:@","];
        TestNumberFormatterSubclass *copy = [sub copy];
        report("copy preserves subclass", [copy isKindOfClass:[TestNumberFormatterSubclass class]]);
        report("copy keeps decimalSeparator", [[copy decimalSeparator] isEqualToString:@","]);
        [copy setDecimalSeparator:@"_"];
        report("copy mutation does not affect original", [[sub decimalSeparator] isEqualToString:@","]);
        [copy release];
        [sub release];

        NSNumberFormatter *nf = [[NSNumberFormatter alloc] init];
        [nf setNumberStyle:NSNumberFormatterDecimalStyle];
        [nf setLocale:[NSLocale localeWithLocaleIdentifier:@"en_US"]];
        [nf setFormat:@"0.0;'zero';-0.0"];
        [nf setNumberStyle:NSNumberFormatterDecimalStyle];
        report("setNumberStyle same style keeps the zero symbol", [[nf stringFromNumber:@0] isEqualToString:@"'zero'"]);

        NSMutableString *ms = [NSMutableString stringWithString:@"SEP"];
        [nf setDecimalSeparator:ms];
        [ms setString:@"MUT"];
        report("setDecimalSeparator copies mutable input", [[nf decimalSeparator] isEqualToString:@"SEP"]);

        [nf setDecimalSeparator:nil];
        report("setDecimalSeparator:nil restores locale default", [[nf decimalSeparator] isEqualToString:@"."]);

        NSMutableString *sym = [NSMutableString stringWithString:@"EMPTY"];
        [nf setNilSymbol:sym];
        [sym setString:@"OTHER"];
        report("setNilSymbol copies mutable input", [[nf nilSymbol] isEqualToString:@"EMPTY"]);

        NSMutableDictionary *attrs = [NSMutableDictionary dictionaryWithObject:@1 forKey:@"k"];
        [nf setTextAttributesForZero:attrs];
        [attrs setObject:@2 forKey:@"k"];
        report("setTextAttributesForZero copies mutable dict", [[[nf textAttributesForZero] objectForKey:@"k"] isEqual:@1]);
        [nf setTextAttributesForZero:nil];
        report("setTextAttributesForZero:nil clears dict", [nf textAttributesForZero] == nil);

        [nf setNumberStyle:NSNumberFormatterSpellOutStyle];
        report("SpellOutStyle positiveFormat does not crash", [nf positiveFormat] == nil);
        [nf setDecimalSeparator:@","];
        report("SpellOutStyle decimalSeparator returns nil", [nf decimalSeparator] == nil);
        [nf setLenient:YES];
        report("SpellOutStyle isLenient preserved", [nf isLenient] == YES);
        [nf release];
    }
    printf("%s\n", failures ? "FAIL" : "PASS");
    return failures != 0;
}
