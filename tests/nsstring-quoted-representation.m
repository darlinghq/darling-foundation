#import <Foundation/Foundation.h>
#include <stdio.h>

@interface NSString (StringsFormatTest)
- (NSString *)quotedStringRepresentation;
@end

static int failures = 0;
#define CHECK(cond) do { \
    if (!(cond)) { \
        printf("FAIL line %d: %s\n", __LINE__, #cond); \
        failures++; \
    } \
} while (0)

static NSString *utf16(unichar ch) {
    return [NSString stringWithCharacters:&ch length:1];
}

int main(void) {
    @autoreleasepool {
        CHECK([[@"hello" quotedStringRepresentation] isEqualToString:@"\"hello\""]);
        CHECK([[@"a\"b" quotedStringRepresentation] isEqualToString:@"\"a\\\"b\""]);

        NSString *rsq = [utf16(0x2019) quotedStringRepresentation];
        CHECK([rsq isEqualToString:@"\"\\U2019\""]);

        NSString *acute = [utf16(0x00e9) quotedStringRepresentation];
        CHECK([acute isEqualToString:@"\"\\U00e9\""]);

        NSString *bmp = [utf16(0x1234) quotedStringRepresentation];
        CHECK([bmp isEqualToString:@"\"\\U1234\""]);

        NSString *replacement = [utf16(0xfffd) quotedStringRepresentation];
        CHECK([replacement isEqualToString:@"\"\\Ufffd\""]);

        // Escapes: backslash, \a \b \t \n \v \f; carriage return and other control characters are copied.
        CHECK([[@"a\\b" quotedStringRepresentation] isEqualToString:@"\"a\\\\b\""]);
        CHECK([[@"x\ty\nz" quotedStringRepresentation] isEqualToString:@"\"x\\ty\\nz\""]);
        CHECK([[@"\a\b\v\f" quotedStringRepresentation] isEqualToString:@"\"\\a\\b\\v\\f\""]);
        CHECK([[@"a\rb\x01" quotedStringRepresentation] isEqualToString:@"\"a\rb\x01\""]);

        NSString *mixed = [NSString stringWithFormat:@"it%@s \"ok\"", utf16(0x2019)];
        CHECK([[mixed quotedStringRepresentation] isEqualToString:@"\"it\\U2019s \\\"ok\\\"\""]);

        NSDictionary *dict = @{ utf16(0x2019): @"val" };
        NSString *desc = [dict descriptionInStringsFileFormat];
        CHECK([desc rangeOfString:@"\\U2019"].location != NSNotFound);

        if (failures == 0) {
            printf("PASS: NSString -quotedStringRepresentation escapes quotes and 16-bit unichars\n");
        }
        return failures == 0 ? 0 : 1;
    }
}
