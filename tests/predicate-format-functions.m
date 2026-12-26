/*
 Copyright (C) 2026 Lubos Dolezel

 Licensed under the MIT license, the same as the rest of this project.
*/
// Formats with FUNCTION, TERNARY, CAST, FIRST, LAST and SIZE, numbers and unknown characters: what they are
// written back as, or that they raise, as measured on macOS 26.7.3. The test also passes on macOS.
#import <Foundation/Foundation.h>
#include <stdio.h>
#include <string.h>

static int failures;

// The expected format is NULL where macOS raises.
static const struct { const char *text, *format; } formats[] = {
    {"name IN {first, second}", "name IN {FIRST, second}"},
    {"name IN {FIRST, 1}", "name IN {FIRST, 1}"},
    {"name IN {last, size}", "name IN {LAST, SIZE}"},
    {"first == 1", "FIRST == 1"},
    {"a == first", "a == FIRST"},
    {"a == last", "a == LAST"},
    {"a == size", "a == SIZE"},
    {"a == SIZE", "a == SIZE"},
    {"a.first == 1", "a.FIRST == 1"},
    {"first.a == 1", "FIRST.a == 1"},
    {"a[first] == 1", "a[FIRST] == 1"},
    {"a[FIRST] == 1", "a[FIRST] == 1"},
    {"a[size] == 1", "a[SIZE] == 1"},
    {"a[first.b] == 1", "a[FIRST.b] == 1"},
    {"a[first + 1] == 1", "a[FIRST + 1] == 1"},
    {"first + 1 == 2", "FIRST + 1 == 2"},
    {"sum(first) == 1", "sum:(FIRST) == 1"},
    {"#first == 1", "#first == 1"},
    {"self.size == 1", "SELF.SIZE == 1"},
    {"SELF.last == 1", "SELF.LAST == 1"},
    {"{first} == {1}", "{FIRST} == {1}"},
    {"FUNCTION(name, 'length') == 3", "FUNCTION(name, \"length\") == 3"},
    {"function(name, 'length') == 3", "FUNCTION(name, \"length\") == 3"},
    {"FUNCTION(name, \"length\") == 3", "FUNCTION(name, \"length\") == 3"},
    {"FUNCTION(a, 'compare:', b) == 0", "FUNCTION(a, \"compare:\" , b) == 0"},
    {"FUNCTION(a, 'x:y:', b, c) == 0", "FUNCTION(a, \"x:y:\" , b, c) == 0"},
    {"FUNCTION(a, 'length', b) == 0", "FUNCTION(a, \"length\" , b) == 0"},
    {"FUNCTION(a, 'x:') == 0", "FUNCTION(a, \"x:\") == 0"},
    {"FUNCTION(a) == 0", NULL},
    {"FUNCTION() == 0", NULL},
    {"FUNCTION(a, b) == 0", NULL},
    {"FUNCTION('abc', 'length') == 3", "FUNCTION(\"abc\", \"length\") == 3"},
    {"FUNCTION(a.b, 'length') + 1 == 3", "FUNCTION(a.b, \"length\") + 1 == 3"},
    {"FUNCTION($v, 'length') == 3", "FUNCTION($v, \"length\") == 3"},
    {"FUNCTION(a, 'x', 1).b == 3", "FUNCTION(a, \"x\" , 1).b == 3"},
    {"a == #b", "a == b"},
    {"a == #1b", NULL},
    {"a == #?b", NULL},
    {"a == ##b", NULL},
    {"a == 1;", NULL},
    {"a == 1 ?", NULL},
    {"$cast == 1", NULL},
    {"$function == 1", NULL},
    {"$ternary == 1", NULL},
    {"#cast == 1", "#cast == 1"},
    {"function == 1", NULL},
    {"a.function == 1", NULL},
    {"TERNARY(flag == 1, one, two) == 3", "TERNARY(flag == 1, one, two) == 3"},
    {"ternary(flag == 1, one, two) == 3", "TERNARY(flag == 1, one, two) == 3"},
    {"TERNARY(flag == 1 AND b == 2, one, two) == 3", "TERNARY(flag == 1 AND b == 2, one, two) == 3"},
    {"TERNARY(TRUEPREDICATE, 1, 2) == 1", "TERNARY(TRUEPREDICATE, 1, 2) == 1"},
    {"TERNARY(flag, one, two) == 3", NULL},
    {"TERNARY(flag == 1, one) == 3", NULL},
    {"TERNARY(NOT flag == 1, 1 + 2, 'x') == 3", "TERNARY(NOT flag == 1, 1 + 2, \"x\") == 3"},
    {"TERNARY(a == 1, TERNARY(b == 1, 1, 2), 3) == 3", "TERNARY(a == 1, TERNARY(b == 1, 1, 2), 3) == 3"},
    {"TERNARY(a == 1, b, c).d == 3", "TERNARY(a == 1, b, c).d == 3"},
    {"ternary == 1", NULL},
    {"a.ternary == 1", NULL},
    {"1 + TERNARY(a == 1, b, c) == 3", "1 + TERNARY(a == 1, b, c) == 3"},
    {"CAST(a, 'NSDate') == 1", "CAST(a, \"NSDate\") == 1"},
    {"cast(1, 'NSDate') == 1", "CAST(1.000000, \"NSDate\") == 1"},
    {"CAST(a, \"NSNumber\") == 1", "CAST(a, \"NSNumber\") == 1"},
    {"CAST(a) == 1", NULL},
    {"cast == 1", NULL},
    {"~a.b == 1", "~a.b == 1"},
    {"~a[0] == 1", "~a[0] == 1"},
    {"-a.b == 1", "0 - a.b == 1"},
    {"-a[0] == 1", "(0 - a)[0] == 1"},
    {"~a.b.c == 1", "~a.b.c == 1"},
    {"~a + b == 1", "~a + b == 1"},
    {"~a * b == 1", "~a * b == 1"},
    {"~sum(a) == 1", "~sum:(a) == 1"},
    {"~(a).b == 1", "~a.b == 1"},
    {"~$v == 1", "~$v == 1"},
    {"~ ~a == 1", "~~a == 1"},
    {"-a << 1 == 1", "(0 - a) << 1 == 1"},
    {"a << -1 == 1", "a << -1 == 1"},
    {"a <<1 == 1", "a << 1 == 1"},
    {"a<b == 1", NULL},
    {"a <<< 1 == 1", NULL},
    {"a << 1 < 2", "a << 1 < 2"},
    {"a >> 1 > 2", "a >> 1 > 2"},
    {"a >>= 1", NULL},
    {"a < <b", NULL},
    {"NOT ~a == 1", "NOT ~a == 1"},
    {"!~a == 1", "NOT ~a == 1"},
    {"a ~ b", NULL},
    {"a == b ~", NULL},
    {"a ! == b", NULL},
    {"a == 1 ; b", NULL},
    {"a ? b", NULL},
    {"a `b` == 1", NULL},
    {"a \\ b == 1", NULL},
    {"a == 1.", NULL},
    {"a == 1.e3", "a == 1.e3"},
    {"a == 1e", NULL},
    {"a == 1e+", NULL},
    {"a == 1e+3", "a == 1000"},
    {"a == 1E3", "a == 1000"},
    {"a == 1.5.2", NULL},
    {"a == 0x", NULL},
    {"a == 0xg", NULL},
    {"a == 0X1f", "a == 31"},
    {"a == 12abc", NULL},
    {"a == 1 000", NULL},
    {"a == -.5", "a == -0.5"},
    {"a == .5.a", "a == 0.5.a"},
    {"a == 00", "a == 0"},
    {"a == 08", "a == 8"},
    {"a.1 == 1", NULL},
    {"a[.5] == 1", "a[0.5] == 1"},
    {"a == 0x1.8", NULL},
    {"a == 0x1p3", NULL},
    {"a == 0b", NULL},
    {"a == 0b2", NULL},
    {"a == 0o8", NULL},
    {"a == 0B11", "a == 0"},
    {"a == 0O17", "a == 0"},
    {"a == 1e400", "a == inf"},
    {"a == 1e-400", "a == 0"},
    {"a == inf", "a == inf"},
    {"a == nan", "a == nan"},
    {"a == 0b11 AND b == 1", "a == 0 AND b == 1"},
    {"a == 0b11 + 1", "a == 0 + 1"},
    {"a == - 1", "a == -1"},
    {"a == --1", "a == 1"},
    {"a == -(1)", "a == -1"},
    {"a == -TRUE", "a == -1"},
    {"a == -1 ** 2", "a == -1 ** 2"},
    {"a == 2 - -1", "a == 2 - -1"},
    {"a == -'x'", "a == 0 - \"x\""},
    {"a == -$v", "a == 0 - $v"},
    {"a == ~-1", "a == ~-1"},
    {"a == -0.0", "a == 0"},
    {"a == -9223372036854775808", "a == -9223372036854775808"},
    {"a == -9223372036854775809", "a == 9223372036854775807"},
};

static const struct { const char *text, *type; } numbers[] = {
    {"a == 1e3", "d"},
    {"a == 1.5e3", "d"},
    {"a == 1.5E-3", "d"},
    {"a == .5", "d"},
    {"a == 0b101", "d"},
    {"a == 0o17", "d"},
    {"a == 017", "i"},
    {"a == 0x1F", "i"},
    {"a == 2147483647", "i"},
    {"a == 2147483648", "q"},
    {"a == 4294967296", "q"},
    {"a == 5000000000", "q"},
    {"a == 9223372036854775807", "q"},
    {"a == 9223372036854775808", "Q"},
    {"a == 18446744073709551615", "Q"},
    {"a == 18446744073709551616", "d"},
    {"a == 100000000000000000000000", "d"},
    {"a == 0xFFFFFFFF", "q"},
    {"a == 0x1FFFFFFFFF", "q"},
    {"a == 0xFFFFFFFFFFFFFFFF", "Q"},
    {"a == 0x1FFFFFFFFFFFFFFFF", "d"},
    {"a == -5000000000", "q"},
    {"a == 0.1", "d"},
    {"a == 1.0", "d"},
    {"a == -1", "q"},
    {"a == -0x10", "q"},
    {"a == -1.5", "d"},
    {"a == -TRUE", "q"},
    {"a == -b", "no constant"},
    {"a == 2-1", "no constant"},
};

int main(void) {
    @autoreleasepool {
        for (size_t i = 0; i < sizeof(formats) / sizeof(formats[0]); i++) {
            const char *found = NULL;
            @try {
                found = [[[NSPredicate predicateWithFormat:[NSString stringWithUTF8String:formats[i].text] argumentArray:nil] predicateFormat] UTF8String];
            } @catch (NSException *exception) {
            }
            if ((found == NULL) != (formats[i].format == NULL) || (found != NULL && strcmp(found, formats[i].format) != 0)) {
                printf("FAIL %s is %s\n", formats[i].text, found ?: "an exception");
                failures++;
            }
        }
        for (size_t i = 0; i < sizeof(numbers) / sizeof(numbers[0]); i++) {
            id predicate = [NSPredicate predicateWithFormat:[NSString stringWithUTF8String:numbers[i].text] argumentArray:nil];
            NSExpression *right = [predicate rightExpression];
            const char *type = [right expressionType] == NSConstantValueExpressionType ? [[right constantValue] objCType] : "no constant";
            if (strcmp(type, numbers[i].type) != 0) {
                printf("FAIL %s has the type %s\n", numbers[i].text, type);
                failures++;
            }
        }
    }
    if (failures == 0)
        printf("PASS\n");
    return failures != 0;
}
