// -compare: without NSLiteralSearch treats canonically equivalent strings as equal; with it the UTF-16 units count.
// The expected numbers were measured on macOS 26.
// CFLAGS: -framework Foundation
#import <Foundation/Foundation.h>

#define U(...) ({ const unichar u_[] = {__VA_ARGS__}; [NSString stringWithCharacters:u_ length:sizeof u_ / sizeof *u_]; })
#define CHECK(expr, want) do { long got_ = (long)(expr); if (got_ == (long)(want)) printf("PASS line %d\n", __LINE__); \
    else { printf("FAIL line %d: got %ld, want %ld\n", __LINE__, got_, (long)(want)); failures++; } } while (0)

int main(void)
{
    int failures = 0;
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    NSString *pre = U(0xe9), *dec = U('e', 0x301);
    NSString *word = U(0xe9, 'c', 'l', 'a', 'i', 'r'), *decWord = U('e', 0x301, 'c', 'l', 'a', 'i', 'r');

    CHECK([pre compare:dec], NSOrderedSame);
    CHECK([dec compare:pre], NSOrderedSame);
    CHECK([[NSMutableString stringWithString:pre] compare:dec], NSOrderedSame);
    CHECK([@"\u00e9" compare:@"e\u0301"], NSOrderedSame);
    CHECK([word compare:decWord options:0], NSOrderedSame);
    CHECK([word compare:decWord options:NSNumericSearch], NSOrderedSame);
    CHECK([word caseInsensitiveCompare:decWord], NSOrderedSame);
    CHECK([U(0xc9) caseInsensitiveCompare:dec], NSOrderedSame);
    CHECK([word localizedCompare:decWord], NSOrderedSame);
    CHECK([pre compare:dec options:NSLiteralSearch], NSOrderedDescending);
    CHECK([pre compare:dec options:NSForcedOrderingSearch], NSOrderedDescending);
    CHECK([dec compare:pre options:NSForcedOrderingSearch], NSOrderedAscending);
    CHECK([pre isEqualToString:dec], NO);

    CHECK([word compare:@"zeta"], NSOrderedAscending);
    CHECK([word caseInsensitiveCompare:@"zeta"], NSOrderedAscending);
    CHECK([word compare:@"f"], NSOrderedAscending);
    CHECK([word compare:@"Eclair"], NSOrderedDescending);
    CHECK([word compare:@"eclair"], NSOrderedDescending);
    CHECK([word compare:@"ecz"], NSOrderedDescending);
    CHECK([word localizedCompare:@"ecz"], NSOrderedAscending);
    CHECK([word compare:@"zeta" options:NSLiteralSearch], NSOrderedDescending);

    CHECK([U('a', 0x301, 0x323) compare:U('a', 0x323, 0x301)], NSOrderedSame);
    CHECK([U(0xe1, 0x323) compare:U('a', 0x323, 0x301)], NSOrderedSame);
    CHECK([U(0xac00) compare:U(0x1100, 0x1161)], NSOrderedSame);
    CHECK([U(0x1100, 0x1161, 0x11a8) compare:U(0xac01)], NSOrderedSame);
    CHECK([U(0x212b) compare:U(0xc5)], NSOrderedSame);
    CHECK([U(0xd83d, 0xde00) compare:U(0xff21)], NSOrderedDescending);
    CHECK([U(0xd83d, 0xde00) compare:U(0xff21) options:NSLiteralSearch], NSOrderedAscending);

    NSString *cut = U('e', 0x301, 'x');
    CHECK([cut compare:@"e" options:0 range:NSMakeRange(0, 1)], NSOrderedSame);
    CHECK([cut compare:pre options:0 range:NSMakeRange(0, 1)], NSOrderedAscending);
    CHECK([cut compare:pre options:0 range:NSMakeRange(0, 2)], NSOrderedSame);
    CHECK([cut compare:U(0x301) options:0 range:NSMakeRange(1, 1)], NSOrderedSame);

    CHECK([@"" compare:@""], NSOrderedSame);
    CHECK([@"" compare:@"a"], NSOrderedAscending);
    CHECK([@"abc" compare:@"abd"], NSOrderedAscending);
    CHECK([@"ABC" compare:@"abc"], NSOrderedAscending);
    CHECK([@"a10" compare:@"a9" options:NSNumericSearch], NSOrderedDescending);

    printf(failures ? "FAILED %d\n" : "PASSED\n", failures);
    [pool drain];
    return failures != 0;
}
