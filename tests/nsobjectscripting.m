// Copyright (C) 2026 Darling Team
//
// Guest test: the scripting methods of NSObject. Build without ARC. Cases that the public documentation does not
// define expect the implementation's own conservative choice.
#import <Foundation/Foundation.h>
#include <stdio.h>

static int failures;

static void report(const char *name, BOOL ok)
{
    printf("%s: %s\n", ok ? "PASS" : "FAIL", name);
    if (!ok)
        failures++;
}

@interface OSShape : NSObject
{
@public
    NSString *name;
    NSNumber *sides;
}
@end
@implementation OSShape
- (NSString *)name { return name; }
- (void)setName:(NSString *)value { [name autorelease]; name = [value copy]; }
- (NSNumber *)sides { return sides; }
- (void)setSides:(NSNumber *)value { [sides autorelease]; sides = [value retain]; }
- (void)dealloc { [name release]; [sides release]; [super dealloc]; }
@end

// A subclass without a description of its own.
@interface OSSquare : OSShape
@end
@implementation OSSquare
@end

// Coerces its names itself.
@interface OSLoud : OSShape
@end
@implementation OSLoud
- (id)coerceValueForName:(id)value { return [[value description] uppercaseString]; }
@end

static NSDictionary *property(NSString *type, NSString *code, NSString *readOnly)
{
    return [NSDictionary dictionaryWithObjectsAndKeys:type, @"Type", code, @"AppleEventCode", readOnly, @"ReadOnly",
        nil];
}

static void declareClasses(void)
{
    NSDictionary *attributes = [NSDictionary dictionaryWithObjectsAndKeys:property(@"NSString", @"pnam", nil),
        @"name", property(@"NSNumber", @"sdes", nil), @"sides", nil];
    [[[NSScriptClassDescription alloc] initWithSuiteName:@"OSSuite" className:@"OSShape" dictionary:
        [NSDictionary dictionaryWithObjectsAndKeys:@"ossh", @"AppleEventCode", attributes, @"Attributes", nil]]
        autorelease];
}

static OSShape *shape(NSString *name)
{
    OSShape *result = [[[OSShape alloc] init] autorelease];
    [result setName:name];
    return result;
}

static void testCoercion(void)
{
    OSShape *a = shape(@"a");
    report("class code", [a classCode] == 'ossh');
    report("the class code of a subclass", [[[[OSSquare alloc] init] autorelease] classCode] == 'ossh');
    report("no class code", [[[[NSObject alloc] init] autorelease] classCode] == 0);
    report("coerced to the declared class",
        [[a coerceValue:[NSNumber numberWithInt:5] forKey:@"name"] isEqual:@"5"]);
    report("a value of the declared class", [a coerceValue:@"b" forKey:@"name"] != nil
        && [[a coerceValue:@"b" forKey:@"name"] isEqual:@"b"]);
    report("no conversion", [a coerceValue:[NSData data] forKey:@"name"] == nil);
    NSData *data = [NSData data];
    report("a key without a type", [a coerceValue:data forKey:@"other"] == data);
    OSLoud *loud = [[[OSLoud alloc] init] autorelease];
    report("coerceValueFor<Key>:", [[loud coerceValue:@"q" forKey:@"name"] isEqual:@"Q"]);
}

int main(void)
{
    @autoreleasepool {
        @try {
            declareClasses();
            testCoercion();
        } @catch (id exception) {
            failures++;
            printf("FAIL raised: %s\n", [[exception description] UTF8String]);
        }
    }
    printf("%s failures=%d\n", failures ? "FAILED" : "PASSED", failures);
    return failures != 0;
}
