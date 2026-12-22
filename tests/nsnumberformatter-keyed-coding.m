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

        if (failures != 0)
        {
            NSLog(@"FAIL: %d NSNumberFormatter coding checks failed", failures);
            return 1;
        }
        NSLog(@"PASS: NSNumberFormatter keyed coding");
    }
    return 0;
}
