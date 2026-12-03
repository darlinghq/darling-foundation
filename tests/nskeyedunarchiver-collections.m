// Copyright (C) 2026 Darling Team
//
// Guest test: +[NSKeyedUnarchiver unarchiveTopLevelObjectWithData:error:] and the array and dictionary decoding methods.
#import <Foundation/Foundation.h>

static int failures;

static void report(const char *name, BOOL ok)
{
    printf("%s: %s\n", ok ? "PASS" : "FAIL", name);
    if (!ok)
        failures++;
}

int main(void)
{
    @autoreleasepool {
        NSError *err = nil;
        NSData *arr = [NSKeyedArchiver archivedDataWithRootObject:@[@"a", @"b"] requiringSecureCoding:YES error:NULL];
        NSArray *ua = [NSKeyedUnarchiver unarchivedArrayOfObjectsOfClass:[NSString class] fromData:arr error:&err];
        report("array of strings", [ua count] == 2 && [ua[1] isEqual:@"b"] && err == nil);
        NSData *mixed = [NSKeyedArchiver archivedDataWithRootObject:@[@"a", @1] requiringSecureCoding:YES error:NULL];
        report("an element outside the classes is rejected", [NSKeyedUnarchiver unarchivedArrayOfObjectsOfClass:[NSString class] fromData:mixed error:&err] == nil && err != nil);
        report("several element classes", [[NSKeyedUnarchiver unarchivedArrayOfObjectsOfClasses:[NSSet setWithObjects:[NSString class], [NSNumber class], nil] fromData:mixed error:&err] count] == 2);
        NSData *dict = [NSKeyedArchiver archivedDataWithRootObject:@{@"k": @"v"} requiringSecureCoding:YES error:NULL];
        NSDictionary *ud = [NSKeyedUnarchiver unarchivedDictionaryWithKeysOfClass:[NSString class] objectsOfClass:[NSString class] fromData:dict error:&err];
        report("dictionary of strings", [ud[@"k"] isEqual:@"v"]);
        NSData *numberValues = [NSKeyedArchiver archivedDataWithRootObject:@{@"k": @1} requiringSecureCoding:YES error:NULL];
        err = nil;
        report("a value of the key class is not accepted as a value", [NSKeyedUnarchiver unarchivedDictionaryWithKeysOfClass:[NSString class] objectsOfClass:[NSString class] fromData:numberValues error:&err] == nil && err != nil);
        NSData *numberKeys = [NSKeyedArchiver archivedDataWithRootObject:@{@1: @"v"} requiringSecureCoding:YES error:NULL];
        report("a key outside the key classes is rejected", [NSKeyedUnarchiver unarchivedDictionaryWithKeysOfClass:[NSString class] objectsOfClass:[NSString class] fromData:numberKeys error:&err] == nil);
        // Only the per-position check can reject these: the strict decoding allows NSNumber and NSString together.
        report("swapped key and value classes are rejected by the per-position check", [NSKeyedUnarchiver unarchivedDictionaryWithKeysOfClass:[NSNumber class] objectsOfClass:[NSString class] fromData:dict error:&err] == nil && err != nil);
        report("swapped classes in a mixed dictionary are rejected too", [NSKeyedUnarchiver unarchivedDictionaryWithKeysOfClass:[NSString class] objectsOfClass:[NSNumber class] fromData:dict error:&err] == nil);
        NSData *mixedDict = [NSKeyedArchiver archivedDataWithRootObject:@{@"a": @1, @2: @"b"} requiringSecureCoding:YES error:NULL];
        report("a dictionary mixing the two pairings is rejected", [NSKeyedUnarchiver unarchivedDictionaryWithKeysOfClasses:[NSSet setWithObjects:[NSString class], [NSNumber class], nil] objectsOfClasses:[NSSet setWithObject:[NSNumber class]] fromData:mixedDict error:&err] == nil);
        NSData *mutableValue = [NSKeyedArchiver archivedDataWithRootObject:@{@"k": [NSMutableString stringWithString:@"v"]} requiringSecureCoding:YES error:NULL];
        err = nil;
        report("a subclass instance is rejected by the strict decoding (inference, see the QUIRK note)", [NSKeyedUnarchiver unarchivedDictionaryWithKeysOfClass:[NSString class] objectsOfClass:[NSString class] fromData:mutableValue error:&err] == nil);
        report("keys and values may use different classes", [NSKeyedUnarchiver unarchivedDictionaryWithKeysOfClass:[NSNumber class] objectsOfClass:[NSString class] fromData:numberKeys error:&err] != nil);
        report("a dictionary archive is not an array", [NSKeyedUnarchiver unarchivedArrayOfObjectsOfClass:[NSString class] fromData:dict error:&err] == nil && err != nil);
        report("an array archive is not a dictionary", [NSKeyedUnarchiver unarchivedDictionaryWithKeysOfClass:[NSString class] objectsOfClass:[NSString class] fromData:arr error:&err] == nil);
        report("nil data is an error", [NSKeyedUnarchiver unarchivedArrayOfObjectsOfClass:[NSString class] fromData:nil error:&err] == nil && err != nil);
        // The decoded object has to be alive after the unarchiver is gone.
        id top = nil;
        @autoreleasepool { top = [[NSKeyedUnarchiver unarchiveTopLevelObjectWithData:arr error:&err] retain]; }
        report("top-level object survives the unarchiver", [top isKindOfClass:[NSArray class]] && [top count] == 2 && [top[0] isEqual:@"a"]);
        report("top-level decode without secure coding", [NSKeyedUnarchiver unarchiveTopLevelObjectWithData:[NSKeyedArchiver archivedDataWithRootObject:@"plain" requiringSecureCoding:NO error:NULL] error:&err] != nil);
        report("top-level nil data", [NSKeyedUnarchiver unarchiveTopLevelObjectWithData:nil error:&err] == nil && err != nil);
    }
    printf("%s\n", failures ? "FAIL" : "PASS");
    return failures != 0;
}
