#import <Foundation/Foundation.h>

// Keyed archives of number formatters (VibeDarling/darling#876).

static int failures = 0;

static void expect(BOOL condition, NSString *message)
{
    if (!condition)
    {
        NSLog(@"FAIL: %@", message);
        failures++;
    }
}

static NSNumberFormatter *roundTrip(NSNumberFormatter *formatter)
{
    return [NSKeyedUnarchiver unarchiveObjectWithData:[NSKeyedArchiver archivedDataWithRootObject:formatter]];
}

// Writes the keys that the number formatter in cocotron's NSColorPanel.nib has.
@interface NibFormatter : NSObject <NSCoding>
@end

@implementation NibFormatter
- (id)initWithCoder:(NSCoder *)coder
{
    return [super init];
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    [coder encodeObject:@{@"allowsFloats": @NO, @"formatterBehavior": @1040,
        @"locale": [[[NSLocale alloc] initWithLocaleIdentifier:@"de_DE"] autorelease],
        @"maximumFractionDigits": @0, @"numberStyle": @(NSNumberFormatterDecimalStyle), @"nilSymbol": @"none"}
                 forKey:@"NS.attributes"];
}
@end

// Writes the zero part of a format and localizesFormat the way macOS 26.7.3 does for the 10.0 behavior.
@interface MacFormatter : NibFormatter
@end

@implementation MacFormatter
- (void)encodeWithCoder:(NSCoder *)coder
{
    [coder encodeObject:@{@"positiveFormat": @"#,##0.00", @"negativeFormat": @"(#,##0.00)",
        @"attributedStringForZero": [[[NSAttributedString alloc] initWithString:@"don't #1" attributes:@{@"Mark": @"x"}] autorelease]}
                 forKey:@"NS.attributes"];
    [coder encodeBool:YES forKey:@"NS.localized"];
}
@end

// The attributes and the NS.localized flag of an archived formatter, nil for a key that is missing.
@interface KeyReader : NSObject <NSCoding>
{
@public
    NSDictionary *attributes;
    NSNumber *localized;
}
@end

@implementation KeyReader
- (id)initWithCoder:(NSCoder *)coder
{
    self = [super init];
    attributes = [[coder decodeObjectForKey:@"NS.attributes"] retain];
    if ([coder containsValueForKey:@"NS.localized"])
        localized = [@([coder decodeBoolForKey:@"NS.localized"]) retain];
    return self;
}

- (void)encodeWithCoder:(NSCoder *)coder
{
}

- (void)dealloc
{
    [attributes release];
    [localized release];
    [super dealloc];
}
@end

static KeyReader *readKeys(NSNumberFormatter *formatter)
{
    NSKeyedUnarchiver *unarchiver = [[[NSKeyedUnarchiver alloc] initForReadingWithData:
        [NSKeyedArchiver archivedDataWithRootObject:formatter]] autorelease];
    [unarchiver setClass:[KeyReader class] forClassName:@"NSNumberFormatter"];
    return [unarchiver decodeObjectForKey:@"root"];
}

int main(void)
{
    @autoreleasepool
    {
        NSNumberFormatter *f = [[[NSNumberFormatter alloc] init] autorelease];
        [f setLocale:[[[NSLocale alloc] initWithLocaleIdentifier:@"de_DE"] autorelease]];
        [f setNumberStyle:NSNumberFormatterDecimalStyle];
        [f setMinimumFractionDigits:2];
        [f setPositivePrefix:@"about "];
        [f setMaximum:@10000];
        [f setFormattingContext:NSFormattingContextStandalone];
        [f setMinimumGroupingDigits:2];
        [f setPartialStringValidationEnabled:YES];
        NSNumberFormatter *g = roundTrip(f);
        expect([[g stringFromNumber:@1234.5] isEqualToString:[f stringFromNumber:@1234.5]], @"output survives");
        expect([g numberStyle] == NSNumberFormatterDecimalStyle, @"style survives");
        expect([[[g locale] localeIdentifier] isEqualToString:@"de_DE"], @"locale survives");
        expect([g minimumFractionDigits] == 2, @"fraction digits survive");
        expect([[g maximum] isEqual:@10000], @"maximum survives");
        expect([g formattingContext] == NSFormattingContextStandalone && [g minimumGroupingDigits] == 2 &&
            [g isPartialStringValidationEnabled], @"stored settings survive");

        NSNumberFormatter *plain = roundTrip([[[NSNumberFormatter alloc] init] autorelease]);
        expect([[plain nilSymbol] isEqualToString:@""] && [plain allowsFloats], @"a fresh formatter keeps its defaults");

        [NSKeyedArchiver setClassName:@"NSNumberFormatter" forClass:[NibFormatter class]];
        NSData *nib = [NSKeyedArchiver archivedDataWithRootObject:[[[NibFormatter alloc] init] autorelease]];
        NSNumberFormatter *n = [NSKeyedUnarchiver unarchiveObjectWithData:nib];
        expect([n isKindOfClass:[NSNumberFormatter class]], @"nib layout decodes");
        expect([[n stringFromNumber:@1234] isEqualToString:@"1.234"], @"nib style and locale apply");
        expect(![n allowsFloats] && [[n nilSymbol] isEqualToString:@"none"], @"nib flags and symbols apply");

        // the names and places macOS uses
        NSNumberFormatter *three = [[[NSNumberFormatter alloc] init] autorelease];
        [three setFormat:@"#,##0.00;zero;(#,##0.00)"];
        [three setLocalizesFormat:YES];
        KeyReader *keys = readKeys(three);
        expect([[keys->attributes objectForKey:@"zeroSymbol"] isEqual:@"zero"], @"the zero part is the zero symbol");
        expect([keys->attributes objectForKey:@"zeroFormat"] == nil && [keys->attributes objectForKey:@"localizesFormat"] == nil,
            @"no names of our own");
        expect([keys->localized isEqual:@YES], @"localizesFormat is beside the attributes");
        [three setLocalizesFormat:NO];
        expect([readKeys(three)->localized isEqual:@NO], @"localizesFormat off is written");
        NSNumberFormatter *again = roundTrip(three);
        expect([[again format] isEqualToString:@"#,##0.00;zero;(#,##0.00)"] && ![again localizesFormat], @"a three part format survives");

        [NSKeyedArchiver setClassName:@"NSNumberFormatter" forClass:[MacFormatter class]];
        NSNumberFormatter *mac = roundTrip((id)[[[MacFormatter alloc] init] autorelease]);
        expect([[mac format] isEqualToString:@"#,##0.00;don't #1;(#,##0.00)"] && [mac localizesFormat], @"the macOS layout decodes");
        expect([[mac stringFromNumber:@0] isEqualToString:@"don't #1"], @"the decoded zero part applies");
        expect([[mac textAttributesForZero] isEqual:@{@"Mark": @"x"}], @"the zero part keeps its attributes");

        if (failures != 0)
        {
            NSLog(@"FAIL: %d NSNumberFormatter coding checks failed", failures);
            return 1;
        }
        NSLog(@"PASS: NSNumberFormatter keyed coding");
    }
    return 0;
}
