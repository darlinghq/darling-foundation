// NSInflectionRule and NSInflectionRuleExplicit.
#import <Foundation/Foundation.h>
static int fails, checks;
#define CK(c, ...) do { checks++; if (!(c)) { fails++; printf("FAIL line %d: ", __LINE__); printf(__VA_ARGS__); printf("\n"); } } while (0)
static id roundTrip(id obj, NSArray *classes)
{
    NSError *e = nil;
    NSData *d = [NSKeyedArchiver archivedDataWithRootObject:obj requiringSecureCoding:YES error:&e];
    if (!d) return nil;
    return [NSKeyedUnarchiver unarchivedObjectOfClasses:[NSSet setWithArray:classes] fromData:d error:&e];
}


static void test_inflection_rule(void)
{
    CK([NSInflectionRule automaticRule] == [NSInflectionRule automaticRule], "automatic rule is shared");
    CK([NSInflectionRule canInflectLanguage:@"en"] && [NSInflectionRule canInflectLanguage:@"de-DE"] && ![NSInflectionRule canInflectLanguage:@"zz"], "canInflectLanguage");
    NSMorphology *m = [[NSMorphology alloc] init]; m.number = NSGrammaticalNumberPlural;
    NSInflectionRuleExplicit *e = [[NSInflectionRuleExplicit alloc] initWithMorphology:m];
    m.number = NSGrammaticalNumberSingular;
    CK(e.morphology.number == NSGrammaticalNumberPlural, "explicit rule copies its morphology");
    CK([e isKindOfClass:[NSInflectionRule class]] && ![e isEqual:[NSInflectionRule automaticRule]], "explicit is a rule");
    NSInflectionRuleExplicit *r = roundTrip(e, @[[NSInflectionRuleExplicit class], [NSMorphology class]]);
    CK([r isEqual:e], "explicit rule round trip");
    CK([roundTrip([NSInflectionRule automaticRule], @[[NSInflectionRule class]]) isKindOfClass:[NSInflectionRule class]], "automatic rule round trip");
    (void)[NSInflectionRule canInflectPreferredLocalization];
}

int main(void)
{
    setvbuf(stdout, NULL, _IONBF, 0);
    @autoreleasepool {
        test_inflection_rule();
    }
    printf("%s: %d checks, %d failures\n", fails ? "FAIL" : "PASS", checks, fails);
    return fails != 0;
}
