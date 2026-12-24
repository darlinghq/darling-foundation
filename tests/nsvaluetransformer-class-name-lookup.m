// Copyright (C) 2026 Lubos Dolezel
//
// Guest test: +[NSValueTransformer valueTransformerForName:] with the unregistered name of a class. Same results on
// macOS 26.7.3 (x86_64):
// - the name of an NSValueTransformer subclass whose +initialize registers transformers (under its own name, or
//   under another) gives a new instance of that class, which replaces a transformer +initialize registered under
//   that name and is registered: later lookups give the same instance; the other name keeps its transformer;
// - the name of a class that is no NSValueTransformer subclass, and a name that is no class, give nil.
// A lookup that never returns (the registry was locked while +initialize registered a transformer) fails the test
// by its alarm. No ARC.
#import <Foundation/Foundation.h>
#include <signal.h>
#include <stdio.h>
#include <unistd.h>

static id registeredSelf, registeredOther;
static int selfInits;

@interface SelfRegisteringTransformer : NSValueTransformer
@end

@implementation SelfRegisteringTransformer
+ (void)initialize
{
    if (self == [SelfRegisteringTransformer class]) {
        registeredSelf = [SelfRegisteringTransformer new];
        [NSValueTransformer setValueTransformer:registeredSelf forName:@"SelfRegisteringTransformer"];
    }
}
- (id)init
{
    selfInits++;
    return [super init];
}
@end

@interface OtherRegisteringTransformer : NSValueTransformer
@end

@implementation OtherRegisteringTransformer
+ (void)initialize
{
    if (self == [OtherRegisteringTransformer class]) {
        registeredOther = [OtherRegisteringTransformer new];
        [NSValueTransformer setValueTransformer:registeredOther forName:@"OtherRegisteringTransformerAlias"];
    }
}
@end

@interface NotATransformer : NSObject
@end

@implementation NotATransformer
@end

static int failed;

static void report(const char *name, BOOL ok)
{
    printf("%s: %s\n", ok ? "PASS" : "FAIL", name);
    fflush(stdout);
    if (!ok)
        failed = 1;
}

static void timedOut(int signal)
{
    static const char message[] = "FAIL: a lookup did not return\n";
    write(1, message, sizeof(message) - 1);
    _exit(1);
}

int main(void)
{
    @autoreleasepool {
        signal(SIGALRM, timedOut);
        alarm(20);

        id own = [NSValueTransformer valueTransformerForName:@"SelfRegisteringTransformer"];
        report("a class that registers itself in +initialize gives an instance of it",
               [own isKindOfClass:[SelfRegisteringTransformer class]]);
        report("that instance is a new one, not the one +initialize registered", own != registeredSelf && selfInits == 2);
        report("it replaced the registered one",
               [NSValueTransformer valueTransformerForName:@"SelfRegisteringTransformer"] == own);

        id other = [NSValueTransformer valueTransformerForName:@"OtherRegisteringTransformer"];
        report("a class that registers another name in +initialize gives an instance of it",
               [other isKindOfClass:[OtherRegisteringTransformer class]] && other != registeredOther);
        report("the instance is registered under the class name",
               [NSValueTransformer valueTransformerForName:@"OtherRegisteringTransformer"] == other &&
                   [[NSValueTransformer valueTransformerNames] containsObject:@"OtherRegisteringTransformer"]);
        report("the other name keeps the transformer +initialize registered",
               [NSValueTransformer valueTransformerForName:@"OtherRegisteringTransformerAlias"] == registeredOther);

        report("a class that is no NSValueTransformer gives nil",
               [NSValueTransformer valueTransformerForName:@"NotATransformer"] == nil);
        report("a name that is no class gives nil",
               [NSValueTransformer valueTransformerForName:@"NoClassHasThisName"] == nil);
        alarm(0);
    }
    return failed;
}
