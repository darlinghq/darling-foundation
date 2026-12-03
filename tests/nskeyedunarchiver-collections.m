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

// Expected values are what macOS 26.7.3 answers for the same calls (black-box probe, the only OS that has the array and
// dictionary methods): the allowed classes are the container plus the element classes together, and nothing else is checked.
int main(void)
{
    @autoreleasepool {
        NSError *err = nil;
        NSData *arr = [NSKeyedArchiver archivedDataWithRootObject:@[@"a", @"b"] requiringSecureCoding:YES error:NULL];
        NSArray *ua = [NSKeyedUnarchiver unarchivedArrayOfObjectsOfClass:[NSString class] fromData:arr error:&err];
        report("array of strings", [ua count] == 2 && [ua[1] isEqual:@"b"] && err == nil);
        NSData *mixed = [NSKeyedArchiver archivedDataWithRootObject:@[@"a", @1] requiringSecureCoding:YES error:NULL];
        err = nil;
        ua = [NSKeyedUnarchiver unarchivedArrayOfObjectsOfClass:[NSString class] fromData:mixed error:&err];
        report("a number among the strings is not refused", [ua count] == 2 && err == nil);
        report("several element classes", [[NSKeyedUnarchiver unarchivedArrayOfObjectsOfClasses:[NSSet setWithObjects:[NSString class], [NSNumber class], nil] fromData:mixed error:&err] count] == 2);
        NSData *dict = [NSKeyedArchiver archivedDataWithRootObject:@{@"k": @"v"} requiringSecureCoding:YES error:NULL];
        NSDictionary *ud = [NSKeyedUnarchiver unarchivedDictionaryWithKeysOfClass:[NSString class] objectsOfClass:[NSString class] fromData:dict error:&err];
        report("dictionary of strings", [ud[@"k"] isEqual:@"v"]);
        NSData *numberValues = [NSKeyedArchiver archivedDataWithRootObject:@{@"k": @1} requiringSecureCoding:YES error:NULL];
        NSData *numberKeys = [NSKeyedArchiver archivedDataWithRootObject:@{@1: @"v"} requiringSecureCoding:YES error:NULL];
        err = nil;
        report("a dictionary with a number value is not refused for strings", [NSKeyedUnarchiver unarchivedDictionaryWithKeysOfClass:[NSString class] objectsOfClass:[NSString class] fromData:numberValues error:&err] != nil && err == nil);
        report("a dictionary with a number key is not refused for strings", [NSKeyedUnarchiver unarchivedDictionaryWithKeysOfClass:[NSString class] objectsOfClass:[NSString class] fromData:numberKeys error:&err] != nil);
        report("key and value classes are not told apart", [NSKeyedUnarchiver unarchivedDictionaryWithKeysOfClass:[NSNumber class] objectsOfClass:[NSString class] fromData:dict error:&err] != nil
               && [NSKeyedUnarchiver unarchivedDictionaryWithKeysOfClass:[NSString class] objectsOfClass:[NSNumber class] fromData:dict error:&err] != nil);
        NSData *mutableValue = [NSKeyedArchiver archivedDataWithRootObject:@{@"k": [NSMutableString stringWithString:@"v"]} requiringSecureCoding:YES error:NULL];
        report("a mutable string value is accepted for strings", [NSKeyedUnarchiver unarchivedDictionaryWithKeysOfClass:[NSString class] objectsOfClass:[NSString class] fromData:mutableValue error:&err] != nil);
        err = nil;
        report("a dictionary archive is not an array", [NSKeyedUnarchiver unarchivedArrayOfObjectsOfClass:[NSString class] fromData:dict error:&err] == nil && [err code] == NSCoderReadCorruptError);
        err = nil;
        report("an array archive is not a dictionary", [NSKeyedUnarchiver unarchivedDictionaryWithKeysOfClass:[NSString class] objectsOfClass:[NSString class] fromData:arr error:&err] == nil && [err code] == NSCoderReadCorruptError);
        err = nil;
        report("nil data is an error", [NSKeyedUnarchiver unarchivedArrayOfObjectsOfClass:[NSString class] fromData:nil error:&err] == nil && [err code] == NSCoderReadCorruptError);
        NSData *plainRoot = [NSKeyedArchiver archivedDataWithRootObject:@"plain" requiringSecureCoding:NO error:NULL];
        report("a string root is accepted by the array method, as its class is allowed", [[NSKeyedUnarchiver unarchivedArrayOfObjectsOfClass:[NSString class] fromData:plainRoot error:&err] isEqual:@"plain"]);
        // The decoded object has to be alive after the unarchiver is gone.
        id top = nil;
        @autoreleasepool { top = [[NSKeyedUnarchiver unarchiveTopLevelObjectWithData:arr error:&err] retain]; }
        report("top-level object survives the unarchiver", [top isKindOfClass:[NSArray class]] && [top count] == 2 && [top[0] isEqual:@"a"]);
        report("top-level decode without secure coding", [NSKeyedUnarchiver unarchiveTopLevelObjectWithData:plainRoot error:&err] != nil);
        err = [NSError errorWithDomain:@"t" code:1 userInfo:nil];
        report("top-level nil data answers nil without an error", [NSKeyedUnarchiver unarchiveTopLevelObjectWithData:nil error:&err] == nil && err == nil);
        err = [NSError errorWithDomain:@"t" code:1 userInfo:nil];
        report("top-level unreadable data answers nil without an error", [NSKeyedUnarchiver unarchiveTopLevelObjectWithData:[NSData dataWithBytes:"junk" length:4] error:&err] == nil && err == nil);
    }
    printf("%s\n", failures ? "FAIL" : "PASS");
    return failures != 0;
}
