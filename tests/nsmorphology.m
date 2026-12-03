// NSMorphology: properties, copy, secure coding, unspecified, user morphology.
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


static void test_morphology(void)
{
    NSMorphology *m = [[NSMorphology alloc] init];
    CK(m.isUnspecified, "fresh morphology is unspecified");
    m.grammaticalGender = NSGrammaticalGenderFeminine;
    m.number = NSGrammaticalNumberPluralFew;
    m.grammaticalCase = NSGrammaticalCaseLocative;
    m.partOfSpeech = NSGrammaticalPartOfSpeechNoun;
    m.determination = NSGrammaticalDeterminationDependent;
    m.grammaticalPerson = NSGrammaticalPersonThird;
    m.pronounType = NSGrammaticalPronounTypeReflexive;
    m.definiteness = NSGrammaticalDefinitenessDefinite;
    CK(!m.isUnspecified, "set morphology is specified");
    NSMorphology *c = [m copy];
    CK([c isEqual:m] && [c hash] == [m hash] && c != m, "copy equals original");
    c.number = NSGrammaticalNumberSingular;
    CK(![c isEqual:m] && m.number == NSGrammaticalNumberPluralFew, "copy is independent");
    NSMorphology *r = roundTrip(m, @[[NSMorphology class]]);
    CK(r && [r isEqual:m], "secure coding round trip");
    CK(r.grammaticalCase == NSGrammaticalCaseLocative && r.definiteness == NSGrammaticalDefinitenessDefinite, "decoded fields");
}

static void test_user_morphology_unspecified(void)
{
    CK([NSMorphology userMorphology].isUnspecified, "user morphology unspecified");
}

static void test_each_property_specifies(void)
{
    NSMorphology *m;
#define P(prop, val) m = [[NSMorphology alloc] init]; m.prop = val; CK(!m.isUnspecified, "%s alone makes the morphology specified", #prop);
    P(grammaticalGender, NSGrammaticalGenderNeuter) P(partOfSpeech, NSGrammaticalPartOfSpeechVerb) P(number, NSGrammaticalNumberPlural)
    P(grammaticalCase, NSGrammaticalCaseDative) P(determination, NSGrammaticalDeterminationDependent) P(grammaticalPerson, NSGrammaticalPersonFirst)
    P(pronounType, NSGrammaticalPronounTypePossessive) P(definiteness, NSGrammaticalDefinitenessIndefinite)
#undef P
}

int main(void)
{
    setvbuf(stdout, NULL, _IONBF, 0);
    @autoreleasepool {
        test_morphology();
        test_user_morphology_unspecified();
        test_each_property_specifies();
    }
    printf("%s: %d checks, %d failures\n", fails ? "FAIL" : "PASS", checks, fails);
    return fails != 0;
}
