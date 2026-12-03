#import <Foundation/NSString.h>
#import <Foundation/NSSet.h>
#import <dispatch/dispatch.h>

// Shared by the morphology classes.

// The language subtag of a locale or language identifier, lowercased ("en-US" and "en_us" give "en").
static inline NSString *baseLanguage(NSString *language)
{
    NSString *l = [[language lowercaseString] stringByReplacingOccurrencesOfString:@"_" withString:@"-"];
    NSRange r = [l rangeOfString:@"-"];
    return r.location == NSNotFound ? l : [l substringToIndex:r.location];
}

// Languages with grammatical agreement support (documented for inflection: English, French, German,
// Italian, Portuguese, Spanish, Hindi). Evidence tier: inference from Apple documentation.
static inline BOOL languageSupportsInflection(NSString *language)
{
    static NSSet *langs;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ langs = [[NSSet alloc] initWithObjects:@"en", @"fr", @"de", @"it", @"pt", @"es", @"hi", nil]; });
    return language && [langs containsObject:baseLanguage(language)];
}
