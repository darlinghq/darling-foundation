// NSMorphologyPronoun and NSMorphologyCustomPronoun.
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


static void test_pronoun(void)
{
    NSMorphology *a = [[NSMorphology alloc] init]; a.grammaticalPerson = NSGrammaticalPersonThird; a.number = NSGrammaticalNumberSingular;
    NSMorphology *b = [[NSMorphology alloc] init]; b.grammaticalGender = NSGrammaticalGenderNeuter;
    NSMorphologyPronoun *p = [[NSMorphologyPronoun alloc] initWithPronoun:@"they" morphology:a dependentMorphology:b];
    CK([p.pronoun isEqual:@"they"] && [p.morphology isEqual:a] && [p.dependentMorphology isEqual:b], "pronoun fields");
    NSMorphology *pm = p.morphology;
    pm.number = NSGrammaticalNumberPlural;
    CK(p.morphology.number == NSGrammaticalNumberSingular, "morphology getter returns copy");
    NSMorphologyPronoun *q = [[NSMorphologyPronoun alloc] initWithPronoun:@"they" morphology:a dependentMorphology:nil];
    CK(q.dependentMorphology == nil && ![p isEqual:q], "nil dependent morphology");
    NSMorphologyPronoun *r = roundTrip(p, @[[NSMorphologyPronoun class], [NSMorphology class]]);
    CK([r isEqual:p], "pronoun round trip");
    BOOL raised = NO;
    @try { (void)[[NSMorphologyPronoun alloc] initWithPronoun:nil morphology:a dependentMorphology:nil]; } @catch (NSException *e) { raised = YES; }
    CK(raised, "nil pronoun raises");
}

static void test_custom_pronoun_required_keys(void)
{
    CK([NSMorphologyCustomPronoun isSupportedForLanguage:@"en"] && [NSMorphologyCustomPronoun isSupportedForLanguage:@"en-US"], "english supported");
    CK(![NSMorphologyCustomPronoun isSupportedForLanguage:@"ja"], "japanese unsupported");
    CK([[NSMorphologyCustomPronoun requiredKeysForLanguage:@"en"] count] > 0 && [[NSMorphologyCustomPronoun requiredKeysForLanguage:@"ja"] count] == 0, "required keys");
    NSMorphology *m = [[NSMorphology alloc] init];
    NSMorphologyCustomPronoun *cp = [[NSMorphologyCustomPronoun alloc] init];
    NSError *err = nil;
    CK(![m setCustomPronoun:cp forLanguage:@"en" error:&err] && err != nil, "incomplete pronoun rejected");
    cp.subjectForm = @"xe"; cp.objectForm = @"xem"; cp.possessiveForm = @"xyrs"; cp.possessiveAdjectiveForm = @"xyr"; cp.reflexiveForm = @"xemself";
    err = nil;
    CK([m setCustomPronoun:cp forLanguage:@"en" error:&err] && !err, "complete pronoun accepted");
    CK([[m customPronounForLanguage:@"en"] isEqual:cp] && [m customPronounForLanguage:@"fr"] == nil, "lookup by language");
    CK(!m.isUnspecified, "custom pronoun makes morphology specified");
    NSMorphology *c = [m copy];
    CK([[c customPronounForLanguage:@"en-GB"] isEqual:cp], "copy keeps custom pronouns");
    err = nil;
    CK(![m setCustomPronoun:cp forLanguage:@"ja" error:&err] && err != nil, "unsupported language rejected");
    CK([m setCustomPronoun:nil forLanguage:@"en" error:NULL] && [m customPronounForLanguage:@"en"] == nil, "nil removes");
    NSMorphologyCustomPronoun *r = roundTrip(cp, @[[NSMorphologyCustomPronoun class]]);
    CK([r isEqual:cp] && [r.reflexiveForm isEqual:@"xemself"], "custom pronoun round trip");
}

int main(void)
{
    setvbuf(stdout, NULL, _IONBF, 0);
    @autoreleasepool {
        test_pronoun();
        test_custom_pronoun_required_keys();
    }
    printf("%s: %d checks, %d failures\n", fails ? "FAIL" : "PASS", checks, fails);
    return fails != 0;
}
