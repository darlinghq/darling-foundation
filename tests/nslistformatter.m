// NSListFormatter.
#import <Foundation/Foundation.h>
static int fails, checks;
#define CK(c, ...) do { checks++; if (!(c)) { fails++; printf("FAIL line %d: ", __LINE__); printf(__VA_ARGS__); printf("\n"); } } while (0)
@interface NilDescItem : NSObject @end
@implementation NilDescItem
- (NSString *)description { return nil; }
@end
@interface LocDescItem : NSObject @end
@implementation LocDescItem
- (NSString *)localizedDescription { return @"loc"; }
- (NSString *)description { return @"plain"; }
@end

int main(void)
{
    setvbuf(stdout, NULL, _IONBF, 0);
    @autoreleasepool {
        NSListFormatter *f = [[NSListFormatter alloc] init];
        f.locale = [NSLocale localeWithLocaleIdentifier:@"en_US"];
        NSString *s;
        s = [f stringFromItems:@[@"a", @"b", @"c"]];
        CK([s isEqual:@"a, b, and c"], "three items: %s", [s UTF8String]);
        s = [f stringFromItems:@[@"a", @"b"]];
        CK([s isEqual:@"a and b"], "two items: %s", [s UTF8String]);
        CK([[f stringFromItems:@[@"solo"]] isEqual:@"solo"], "one item");
        CK([[f stringFromItems:@[]] isEqual:@""], "no items");
        CK([f stringFromItems:nil] == nil, "nil items");
        CK(([f stringFromItems:@[@"a", [NSDate dateWithTimeIntervalSince1970:0]]] != nil), "date item falls back to descriptionWithLocale");
        CK(([[f stringFromItems:@[@"a", [[[LocDescItem alloc] init] autorelease]]] isEqual:@"a and loc"]), "localizedDescription fallback");
        CK(([f stringFromItems:@[@"a", [[[NilDescItem alloc] init] autorelease]]] == nil), "unformattable item gives nil");
        s = [f stringFromItems:@[@1, @2000]];
        CK([s isEqual:@"1 and 2,000"], "numbers: %s", [s UTF8String]);
        NSNumberFormatter *nf = [[NSNumberFormatter alloc] init];
        nf.numberStyle = NSNumberFormatterSpellOutStyle; nf.locale = f.locale;
        f.itemFormatter = nf;
        s = [f stringFromItems:@[@1, @2]];
        CK([s isEqual:@"one and two"], "item formatter: %s", [s UTF8String]);
        f.itemFormatter = nil;
        f.locale = [NSLocale localeWithLocaleIdentifier:@"de_DE"];
        s = [f stringFromItems:@[@"x", @"y", @"z"]];
        CK([s isEqual:@"x, y und z"], "german: %s", [s UTF8String]);
        CK(([f stringForObjectValue:@[@"x", @"y"]] != nil && [f stringForObjectValue:@"no"] == nil), "stringForObjectValue");
        CK([[NSListFormatter localizedStringByJoiningStrings:@[@"p"]] isEqual:@"p"], "class method");
        NSListFormatter *c = [f copy];
        CK([[c locale] isEqual:[f locale]], "copy keeps locale");
        NSData *d = [NSKeyedArchiver archivedDataWithRootObject:f];
        NSListFormatter *r = [NSKeyedUnarchiver unarchiveObjectWithData:d];
        CK((r && [[r stringFromItems:@[@"x", @"y", @"z"]] isEqual:@"x, y und z"]), "archive round trip");
    }
    printf("%s: %d checks, %d failures\n", fails ? "FAIL" : "PASS", checks, fails);
    return fails != 0;
}
