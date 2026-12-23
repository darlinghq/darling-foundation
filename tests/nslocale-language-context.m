// CFLAGS: -framework Foundation
// -[NSLocale localizedStringForLanguage:context:] is undocumented. GUESS from the name: it gives the display name of
// a language identifier. This pins Darling's behaviour: the answer of the documented
// -localizedStringForLocaleIdentifier:, for every kind of locale and whatever the context is, and the identifier
// itself where that has no name (the QUIRK in NSLocale.m).
#import <Foundation/Foundation.h>
#include <stdlib.h>

@interface NSLocale (LanguageContext)
- (NSString *)localizedStringForLanguage:(NSString *)language context:(NSInteger)context;
@end

@interface CustomLocale : NSLocale
@end

@implementation CustomLocale
- (NSString *)displayNameForKey:(id)key value:(id)value
{
    return [NSString stringWithFormat:@"custom %@ %@", [key isEqual:NSLocaleIdentifier] ? @"identifier" : key, value];
}
@end

static void expect(BOOL condition, NSString *message)
{
    if (!condition)
    {
        NSLog(@"FAIL: %@", message);
        exit(1);
    }
}

static void expectSame(NSLocale *locale, NSString *language, NSString *message)
{
    NSString *name = [locale localizedStringForLanguage:language context:0];
    NSString *base = [locale localizedStringForLocaleIdentifier:language];
    NSLog(@"%@: %@ -> %@", message, language, name);
    expect(name == base || [name isEqualToString:base], message);
}

int main(void)
{
    @autoreleasepool
    {
        NSLocale *english = [[[NSLocale alloc] initWithLocaleIdentifier:@"en_US"] autorelease];
        NSLocale *french = [[[NSLocale alloc] initWithLocaleIdentifier:@"fr_FR"] autorelease];

        expect([NSLocale instancesRespondToSelector:@selector(localizedStringForLanguage:context:)], @"method exists");
        // An implementation that used the context as an object or a pointer would crash on 1 and -1.
        for (NSInteger context = -1; context <= 1; context++)
            expect([[english localizedStringForLanguage:@"zh" context:context] isEqualToString:@"Chinese"], @"language");

        NSString *script = [english localizedStringForLanguage:@"zh-Hant" context:0];
        expect([script hasPrefix:@"Chinese"] && ![script isEqualToString:@"Chinese"], @"language with a script");
        expect([script isEqualToString:[english localizedStringForLanguage:@"zh_Hant" context:0]], @"either separator");

        NSString *inFrench = [french localizedStringForLanguage:@"zh" context:0];
        expect([inFrench length] > 0 && ![inFrench isEqualToString:@"Chinese"], @"names follow the receiver's language");
        expectSame(french, @"zh", @"French locale");

        // The locales an app has without choosing one must have a name for a common language.
        expect([[[NSLocale currentLocale] localizedStringForLanguage:@"en" context:0] length] > 0, @"current locale");
        expect([[[NSLocale autoupdatingCurrentLocale] localizedStringForLanguage:@"en" context:0] length] > 0,
               @"autoupdating locale");
        expectSame([NSLocale systemLocale], @"en", @"system locale");

        CustomLocale *custom = [[[CustomLocale alloc] init] autorelease];
        expect([[custom localizedStringForLanguage:@"de" context:0] isEqualToString:@"custom identifier de"],
               @"subclass with its own names");

        expectSame(english, nil, @"nil");
        // QUIRK: never nil for a string, unlike -localizedStringForLocaleIdentifier:.
        expect([[english localizedStringForLanguage:@"" context:0] isEqualToString:@""], @"empty");
        expect([[english localizedStringForLanguage:@"zzzzzzzz" context:0] isEqualToString:@"zzzzzzzz"], @"unknown");

        NSLog(@"PASS: nslocale-language-context");
    }
    return 0;
}
