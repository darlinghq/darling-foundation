// CFLAGS: -framework Foundation
// Keyed archives of NSDecimalNumber, as measured on macOS 26.7.3: an object of the placeholder class with a mantissa of
// 16 bytes, never a plain number. Archives with a shorter mantissa, or a plain number, still decode.
#import <Foundation/Foundation.h>
#include <stdlib.h>

static void expect(BOOL condition, NSString *message)
{
    if (!condition)
    {
        NSLog(@"FAIL: %@", message);
        exit(1);
    }
}

static NSString *text(id number)
{
    NSDecimal decimal = [number decimalValue];
    return NSDecimalString(&decimal, nil);
}

static NSData *archive(id object)
{
    return [NSKeyedArchiver archivedDataWithRootObject:object requiringSecureCoding:YES error:NULL];
}

static void checkArchive(NSDecimalNumber *number, int length, BOOL negative, BOOL compact)
{
    NSData *data = archive(number);
    NSDictionary *plist = [NSPropertyListSerialization propertyListWithData:data options:0 format:NULL error:NULL];
    NSDictionary *fields = nil, *class = nil;
    for (id object in [plist objectForKey:@"$objects"])
    {
        if ([object isKindOfClass:[NSDictionary class]] && [object objectForKey:@"NS.mantissa"] != nil)
            fields = object;
        if ([object isKindOfClass:[NSDictionary class]] && [object objectForKey:@"$classname"] != nil)
            class = object;
    }
    NSArray *classes = @[@"NSDecimalNumberPlaceholder", @"NSDecimalNumber", @"NSNumber", @"NSValue", @"NSObject"];
    expect([[class objectForKey:@"$classname"] isEqual:@"NSDecimalNumberPlaceholder"], @"class name");
    expect([[class objectForKey:@"$classes"] isEqual:classes], @"class chain");
    expect([[fields objectForKey:@"NS.mantissa"] length] == 16, @"mantissa length");
    expect([[fields objectForKey:@"NS.mantissa.bo"] intValue] == 1, @"byte order");
    expect([[fields objectForKey:@"NS.length"] intValue] == length, @"length");
    expect([[fields objectForKey:@"NS.negative"] boolValue] == negative, @"negative");
    expect([[fields objectForKey:@"NS.compact"] boolValue] == compact, @"compact");

    for (Class allowed in @[[NSNumber class], [NSDecimalNumber class]])
    {
        id decoded = [NSKeyedUnarchiver unarchivedObjectOfClass:allowed fromData:data error:NULL];
        expect([decoded isKindOfClass:[NSDecimalNumber class]], @"decoded class");
        expect([text(decoded) isEqual:text(number)], @"decoded value");
    }
    NSError *error = nil;
    expect([NSKeyedUnarchiver unarchivedObjectOfClass:[NSArray class] fromData:data error:&error] == nil, @"as array");
    expect([error code] == 4864, @"as array: error code");
}

// An archive as an older Darling wrote it: the mantissa holds NS.length words only (2.5 here).
static void checkShortMantissa(NSString *className)
{
    NSString *xml = [NSString stringWithFormat:
        @"<?xml version=\"1.0\" encoding=\"UTF-8\"?><plist version=\"1.0\"><dict>"
        @"<key>$archiver</key><string>NSKeyedArchiver</string><key>$version</key><integer>100000</integer>"
        @"<key>$top</key><dict><key>root</key><dict><key>CF$UID</key><integer>1</integer></dict></dict>"
        @"<key>$objects</key><array><string>$null</string>"
        @"<dict><key>$class</key><dict><key>CF$UID</key><integer>2</integer></dict>"
        @"<key>NS.exponent</key><integer>-1</integer><key>NS.length</key><integer>1</integer>"
        @"<key>NS.negative</key><false/><key>NS.compact</key><true/><key>NS.mantissa.bo</key><integer>1</integer>"
        @"<key>NS.mantissa</key><data>GQA=</data></dict>"
        @"<dict><key>$classname</key><string>%@</string><key>$classes</key><array><string>%@</string>"
        @"<string>NSObject</string></array></dict></array></dict></plist>", className, className];
    id decoded = [NSKeyedUnarchiver unarchivedObjectOfClass:[NSDecimalNumber class]
                                                   fromData:[xml dataUsingEncoding:NSUTF8StringEncoding]
                                                      error:NULL];
    expect([decoded isKindOfClass:[NSDecimalNumber class]] && [text(decoded) isEqual:@"2.5"], className);
}

int main(void)
{
    @autoreleasepool
    {
        NSString *placeholder = @"NSDecimalNumberPlaceholder";
        expect([NSStringFromClass([[NSDecimalNumber one] classForCoder]) isEqual:placeholder], @"classForCoder");
        expect([NSStringFromClass([[NSDecimalNumber one] classForKeyedArchiver]) isEqual:placeholder],
               @"classForKeyedArchiver");

        checkArchive([NSDecimalNumber decimalNumberWithString:@"0.1"], 1, NO, YES);
        checkArchive([NSDecimalNumber decimalNumberWithString:@"-12345678901234567890123456789.012345678"], 8, YES, YES);
        checkArchive([NSDecimalNumber maximumDecimalNumber], 8, NO, YES);
        checkArchive([NSDecimalNumber zero], 0, NO, NO);
        checkArchive([NSDecimalNumber notANumber], 0, YES, NO);
        checkShortMantissa(@"NSDecimalNumber");
        checkShortMantissa(placeholder);

        // The same decimal twice.
        NSDecimalNumber *twice = [NSDecimalNumber decimalNumberWithString:@"0.1"];
        NSArray *pair = [NSKeyedUnarchiver
            unarchivedObjectOfClasses:[NSSet setWithObjects:[NSArray class], [NSDecimalNumber class], nil]
                             fromData:archive(@[twice, twice])
                                error:NULL];
        expect([pair count] == 2, @"pair");
        for (id element in pair)
            expect([element isKindOfClass:[NSDecimalNumber class]] && [text(element) isEqual:@"0.1"], @"pair element");

        // Other numbers stay plain property list values, which is also what older archives hold for decimals.
        NSData *data = archive(@0.25);
        NSDictionary *plist = [NSPropertyListSerialization propertyListWithData:data options:0 format:NULL error:NULL];
        expect([[[plist objectForKey:@"$objects"] objectAtIndex:1] isEqual:@0.25], @"plain number");
        id decoded = [NSKeyedUnarchiver unarchivedObjectOfClass:[NSNumber class] fromData:data error:NULL];
        expect([decoded isEqual:@0.25], @"plain number decodes");

        NSLog(@"PASS");
    }
    return 0;
}
