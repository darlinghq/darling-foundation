/* KVC: a char-typed property is read and written as a signed char, through its accessor methods and
   through its instance variable, and an unsigned char one as an unsigned char. */
#import <Foundation/Foundation.h>

static int failures;
#define CHECK(c, ...) do { if (!(c)) { printf("FAIL: line %d: ", __LINE__); printf(__VA_ARGS__); printf("\n"); failures++; } } while (0)

@interface ViaMethods : NSObject { char _c; unsigned char _u; }
- (char)c;
- (void)setC:(char)v;
- (unsigned char)u;
- (void)setU:(unsigned char)v;
@end
@implementation ViaMethods
- (char)c { return _c; }
- (void)setC:(char)v { _c = v; }
- (unsigned char)u { return _u; }
- (void)setU:(unsigned char)v { _u = v; }
@end

@interface ViaIvars : NSObject { @public char c; unsigned char u; }
@end
@implementation ViaIvars
+ (BOOL)accessInstanceVariablesDirectly { return YES; }
@end

static void checkAccessors(id obj, const char *what)
{
    [obj setValue:@(-5) forKey:@"c"];
    NSNumber *c = [obj valueForKey:@"c"];
    CHECK([c intValue] == -5, "%s: char read back as %d, want -5", what, [c intValue]);
    CHECK(strcmp([c objCType], @encode(char)) == 0, "%s: char value has type %s, want %s", what, [c objCType], @encode(char));
    [obj setValue:@(200) forKey:@"u"];
    NSNumber *u = [obj valueForKey:@"u"];
    CHECK([u intValue] == 200, "%s: unsigned char read back as %d, want 200", what, [u intValue]);
}

int main(void) {
    @autoreleasepool {
        checkAccessors([ViaMethods new], "methods");
        checkAccessors([ViaIvars new], "ivars");
    }
    if (failures) return 1;
    printf("PASS: kvc_char_accessors\n");
    return 0;
}
