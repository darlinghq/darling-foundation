// CFLAGS: -framework Foundation
// Test for -[NSUserDefaults objectForKey:inDomain:].
// Covers standard, custom volatile/persistent, precedence, fallback,
// suite isolation, nil, and empty-domain cases.
#import <CoreFoundation/CFPreferences.h>
#import <Foundation/Foundation.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>

@interface NSUserDefaults (InDomainTest)
- (id)objectForKey:(NSString *)key inDomain:(NSString *)domainName;
@end

static int gFailures = 0;

static void assertCheck(int cond, const char *msg)
{
    if (!cond)
    {
        fprintf(stderr, "FAIL: %s\n", msg);
        gFailures++;
    }
}

static void assertValue(const char *label, NSUserDefaults *ud, NSString *key, NSString *domain, id expected)
{
    id got = nil;
    @try
    {
        got = [ud objectForKey:key inDomain:domain];
    }
    @catch (NSException *ex)
    {
        fprintf(stderr, "FAIL: %s raised %s: %s\n",
                label, [[ex name] UTF8String] ?: "", [[ex reason] UTF8String] ?: "");
        gFailures++;
        return;
    }

    BOOL ok = (expected == nil) ? (got == nil) : [got isEqual:expected];
    if (!ok)
    {
        fprintf(stderr, "FAIL: %s expected=%s got=%s\n",
                label,
                expected ? [[expected description] UTF8String] : "<nil>",
                got ? [[got description] UTF8String] : "<nil>");
        gFailures++;
    }
}

static void assertRaisesInvalidArgument(const char *label, NSUserDefaults *ud, NSString *key, NSString *domain)
{
    @try
    {
        (void)[ud objectForKey:key inDomain:domain];
    }
    @catch (NSException *ex)
    {
        assertCheck([[ex name] isEqualToString:NSInvalidArgumentException], label);
        return;
    }
    fprintf(stderr, "FAIL: %s did not raise NSInvalidArgumentException\n", label);
    gFailures++;
}

int main(void)
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    SEL sel = @selector(objectForKey:inDomain:);
    assertCheck([ud respondsToSelector:sel], "NSUserDefaults responds to objectForKey:inDomain:");

    if ([ud respondsToSelector:sel])
    {
        int pid = (int)getpid();
        NSString *key = @"DarlingTestUDKey";
        NSString *argKey = @"DarlingTestUDArgKey";
        NSString *regKey = @"DarlingTestUDRegKey";
        NSString *globKey = @"DarlingTestUDGlobalKey";
        NSString *globCFKey = @"DarlingTestUDGlobalCFKey";
        NSString *suiteKey = @"DarlingTestUDSuiteKey";
        NSString *volDomain = [NSString stringWithFormat:@"org.darling.test.ud.%d.volatile", pid];
        NSString *persDomain = [NSString stringWithFormat:@"org.darling.test.ud.%d.persistent", pid];
        NSString *bothDomain = [NSString stringWithFormat:@"org.darling.test.ud.%d.both", pid];
        NSString *missingDomain = [NSString stringWithFormat:@"org.darling.test.ud.%d.missing", pid];
        NSString *suiteDomain = [NSString stringWithFormat:@"org.darling.test.ud.%d.suite", pid];

        NSDictionary *origGlobal = [[ud persistentDomainForName:NSGlobalDomain] retain];
        NSDictionary *origArg = [[ud volatileDomainForName:NSArgumentDomain] retain];
        NSDictionary *origReg = [[ud volatileDomainForName:NSRegistrationDomain] retain];
        CFPropertyListRef origGlobalCF = CFPreferencesCopyValue(
            (CFStringRef)globCFKey,
            kCFPreferencesAnyApplication,
            kCFPreferencesCurrentUser,
            kCFPreferencesAnyHost);
        NSUserDefaults *suiteUd = [[NSUserDefaults alloc] initWithSuiteName:suiteDomain];

        @try
        {
            [ud registerDefaults:[NSDictionary dictionaryWithObject:@"from-reg" forKey:regKey]];
            NSMutableDictionary *newArg = origArg ? [[origArg mutableCopy] autorelease] : [NSMutableDictionary dictionary];
            [newArg setObject:@"from-arg" forKey:argKey];
            [ud setVolatileDomain:newArg forName:NSArgumentDomain];

            [ud setVolatileDomain:[NSDictionary dictionaryWithObject:@"from-vol" forKey:key] forName:volDomain];
            [ud setPersistentDomain:[NSDictionary dictionaryWithObject:@"from-pers" forKey:key] forName:persDomain];

            NSMutableDictionary *newGlobal = origGlobal ? [[origGlobal mutableCopy] autorelease] : [NSMutableDictionary dictionary];
            [newGlobal setObject:@"from-glob-pers" forKey:globKey];
            [ud setPersistentDomain:newGlobal forName:NSGlobalDomain];

            CFPreferencesSetValue(
                (CFStringRef)globCFKey,
                CFSTR("from-glob-cf"),
                kCFPreferencesAnyApplication,
                kCFPreferencesCurrentUser,
                kCFPreferencesAnyHost);
            CFPreferencesSynchronize(
                kCFPreferencesAnyApplication,
                kCFPreferencesCurrentUser,
                kCFPreferencesAnyHost);

            [ud setPersistentDomain:[NSDictionary dictionaryWithObject:@"pers-wins" forKey:key] forName:bothDomain];
            [ud setVolatileDomain:[NSDictionary dictionaryWithObject:@"vol-wins" forKey:key] forName:bothDomain];
            [suiteUd setObject:@"from-suite" forKey:suiteKey];

            assertValue("NSGlobalDomain(set)", ud, globKey, NSGlobalDomain, @"from-glob-pers");
            assertValue("NSGlobalDomain(CFPreferencesAnyApplication)", ud, globCFKey, NSGlobalDomain, @"from-glob-cf");
            assertValue("NSRegistrationDomain", ud, regKey, NSRegistrationDomain, @"from-reg");
            assertValue("NSArgumentDomain", ud, argKey, NSArgumentDomain, @"from-arg");
            assertValue("custom-volatile", ud, key, volDomain, nil);
            assertValue("custom-persistent", ud, key, persDomain, @"from-pers");
            assertValue("both(vol-vs-pers)", ud, key, bothDomain, @"pers-wins");
            assertValue("missing-domain", ud, key, missingDomain, nil);
            assertValue("wrong-domain-for-reg", ud, regKey, volDomain, @"from-reg");
            assertValue("wrong-domain-for-vol", ud, key, NSRegistrationDomain, nil);

            // Suite/app-domain isolation.
            assertValue("suiteKey(missingDomain)", suiteUd, suiteKey, missingDomain, nil);
            assertValue("suiteKey(suiteDomain)", suiteUd, suiteKey, suiteDomain, @"from-suite");

            // nil and empty domainName raise NSInvalidArgumentException even when key is nil.
            assertRaisesInvalidArgument("domain-nil(regKey)", ud, regKey, nil);
            assertRaisesInvalidArgument("domain-nil(argKey)", ud, argKey, nil);
            assertRaisesInvalidArgument("domain-nil(globKey)", ud, globKey, nil);
            assertRaisesInvalidArgument("domain-nil(missingKey)", ud, @"DarlingTestUDNonexistent", nil);
            assertRaisesInvalidArgument("domain-nil(key-nil)", ud, nil, nil);
            assertRaisesInvalidArgument("domain-empty(regKey)", ud, regKey, @"");
            assertRaisesInvalidArgument("domain-empty(key-nil)", ud, nil, @"");

            // Valid domainName with nil key returns nil.
            assertValue("key-nil(NSGlobalDomain)", ud, nil, NSGlobalDomain, nil);
            assertValue("key-nil(custom-vol)", ud, nil, volDomain, nil);
        }
        @finally
        {
            [ud removeVolatileDomainForName:volDomain];
            [ud removeVolatileDomainForName:bothDomain];
            [ud removePersistentDomainForName:persDomain];
            [ud removePersistentDomainForName:bothDomain];
            [ud removePersistentDomainForName:suiteDomain];
            if (origGlobal != nil)
                [ud setPersistentDomain:origGlobal forName:NSGlobalDomain];
            else
                [ud removePersistentDomainForName:NSGlobalDomain];
            CFPreferencesSetValue(
                (CFStringRef)globCFKey,
                origGlobalCF,
                kCFPreferencesAnyApplication,
                kCFPreferencesCurrentUser,
                kCFPreferencesAnyHost);
            CFPreferencesSynchronize(
                kCFPreferencesAnyApplication,
                kCFPreferencesCurrentUser,
                kCFPreferencesAnyHost);
            if (origGlobalCF != NULL)
                CFRelease(origGlobalCF);
            [ud removeVolatileDomainForName:NSArgumentDomain];
            if (origArg != nil)
                [ud setVolatileDomain:origArg forName:NSArgumentDomain];
            [ud removeVolatileDomainForName:NSRegistrationDomain];
            if (origReg != nil)
                [ud setVolatileDomain:origReg forName:NSRegistrationDomain];
            [suiteUd release];
            [origGlobal release];
            [origArg release];
            [origReg release];
        }
    }

    [pool drain];

    if (gFailures != 0)
    {
        fprintf(stderr, "FAIL (%d failures)\n", gFailures);
        return 1;
    }
    printf("PASS_USERDEFAULTS_OBJECT_FOR_KEY_IN_DOMAIN\n");
    return 0;
}
