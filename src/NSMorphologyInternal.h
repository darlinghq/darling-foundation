#import <Foundation/NSString.h>
#include "CFOnce.h"
#import <Foundation/NSSet.h>
#if !DARLING_NO_LIBDISPATCH
#import <dispatch/dispatch.h>
#endif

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
    static __CFOnceToken once;
    CF_ONCE_BEGIN(once) langs = [[NSSet alloc] initWithObjects:@"en", @"fr", @"de", @"it", @"pt", @"es", @"hi", nil]; CF_ONCE_END(once);
    return language && [langs containsObject:baseLanguage(language)];
}
