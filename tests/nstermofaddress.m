// NSTermOfAddress: kinds, localized term, secure coding, unavailable initializers.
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


static void test_term_of_address(void)
{
    NSTermOfAddress *n = [NSTermOfAddress neutral], *f = [NSTermOfAddress feminine], *ma = [NSTermOfAddress masculine];
    CK([n isEqual:[NSTermOfAddress neutral]] && ![n isEqual:f] && ![f isEqual:ma], "kinds differ");
    CK(n.languageIdentifier == nil && n.pronouns == nil, "plain terms have no language");
    NSMorphology *a = [[NSMorphology alloc] init]; a.grammaticalGender = NSGrammaticalGenderMasculine;
    NSMorphologyPronoun *p = [[NSMorphologyPronoun alloc] initWithPronoun:@"il" morphology:a dependentMorphology:nil];
    NSTermOfAddress *t = [NSTermOfAddress localizedForLanguageIdentifier:@"fr" withPronouns:@[p]];
    CK([t.languageIdentifier isEqual:@"fr"] && [t.pronouns count] == 1, "localized term");
    NSTermOfAddress *r = roundTrip(t, @[[NSTermOfAddress class], [NSMorphologyPronoun class], [NSMorphology class]]);
    CK([r isEqual:t], "term round trip");
    CK([roundTrip(f, @[[NSTermOfAddress class]]) isEqual:f], "feminine round trip");
    CK([[NSTermOfAddress currentUser] isEqual:[NSTermOfAddress currentUser]] && ![[NSTermOfAddress currentUser] isEqual:n] && ![[NSTermOfAddress currentUser] isEqual:f] && ![[NSTermOfAddress currentUser] isEqual:ma], "currentUser only equals currentUser");
    BOOL raised = NO;
    @try { (void)[[NSTermOfAddress alloc] performSelector:@selector(init)]; } @catch (NSException *e) { raised = YES; }
    CK(raised, "init unavailable");
}

int main(void)
{
    setvbuf(stdout, NULL, _IONBF, 0);
    @autoreleasepool {
        test_term_of_address();
    }
    printf("%s: %d checks, %d failures\n", fails ? "FAIL" : "PASS", checks, fails);
    return fails != 0;
}
