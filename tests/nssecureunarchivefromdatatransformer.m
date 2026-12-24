// CFLAGS: -framework Foundation
// Copyright (C) 2026 Darling Team
//
// Guest test: NSSecureUnarchiveFromDataTransformer converts allowed classes both ways and refuses the rest.
#import <Foundation/Foundation.h>

static int failures;

static void report(const char *name, BOOL ok)
{
    printf("%s: %s\n", ok ? "PASS" : "FAIL", name);
    if (!ok)
        failures++;
}

// The name of the exception that converting the value raises, or nil.
static NSString *refusal(NSValueTransformer *transformer, id value, BOOL reverse)
{
    @try {
        if (reverse)
            [transformer reverseTransformedValue:value];
        else
            [transformer transformedValue:value];
    } @catch (NSException *e) {
        return [e name];
    }
    return nil;
}

static BOOL unreadable(NSValueTransformer *transformer, NSData *data)
{
    return data != nil && [refusal(transformer, data, NO) isEqual:NSInvalidUnarchiveOperationException];
}

@interface Plain : NSObject
@end

@implementation Plain
@end

@interface Payload : NSObject <NSSecureCoding>
@end

@implementation Payload
+ (BOOL)supportsSecureCoding { return YES; }
- (id)initWithCoder:(NSCoder *)coder { return [super init]; }
- (void)encodeWithCoder:(NSCoder *)coder {}
@end

@interface PayloadTransformer : NSSecureUnarchiveFromDataTransformer
@end

@implementation PayloadTransformer
+ (NSArray *)allowedTopLevelClasses { return [NSArray arrayWithObject:[Payload class]]; }
@end

@interface ArrayOnlyTransformer : NSSecureUnarchiveFromDataTransformer
@end

@implementation ArrayOnlyTransformer
+ (Class)transformedValueClass { return [NSArray class]; }
@end

int main(void)
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    NSValueTransformer *plain = [NSValueTransformer valueTransformerForName:@"NSSecureUnarchiveFromDataTransformer"];
    report("found by its class name", [plain isKindOfClass:[NSSecureUnarchiveFromDataTransformer class]]);
    NSValueTransformer *named = [NSValueTransformer valueTransformerForName:NSSecureUnarchiveFromDataTransformerName];
    report("found by the constant", [NSSecureUnarchiveFromDataTransformerName isEqual:@"NSSecureUnarchiveFromData"]
        && [named isKindOfClass:[NSSecureUnarchiveFromDataTransformer class]]);
    report("reversible", [NSSecureUnarchiveFromDataTransformer allowsReverseTransformation]);
    report("ten default classes", [[NSSecureUnarchiveFromDataTransformer allowedTopLevelClasses] count] == 10);

    NSArray *array = [NSArray arrayWithObjects:@"a", [NSNumber numberWithInt:1], nil];
    NSData *data = [plain reverseTransformedValue:array];
    report("array round trip", [data isKindOfClass:[NSData class]] && [[plain transformedValue:data] isEqual:array]);
    report("nil stays nil", [plain transformedValue:nil] == nil && [plain reverseTransformedValue:nil] == nil);

    Payload *payload = [[[Payload alloc] init] autorelease];
    NSData *foreign = [NSKeyedArchiver archivedDataWithRootObject:payload requiringSecureCoding:YES error:NULL];
    report("other class is archived by the public archiver", foreign != nil);
    report("other class is not decoded", unreadable(plain, foreign));
    report("other class is not encoded", [refusal(plain, payload, YES) isEqual:NSInvalidArgumentException]);
    report("object without secure coding is not encoded",
        [refusal(plain, [NSArray arrayWithObject:[[[Plain alloc] init] autorelease]], YES) isEqual:NSInvalidArchiveOperationException]);
    report("data that is no archive", unreadable(plain, [NSData dataWithBytes:"junk" length:4]));
    report("empty data", unreadable(plain, [NSData data]));
    report("half an archive", unreadable(plain, [data subdataWithRange:NSMakeRange(0, [data length] / 2)]));
    report("value that is not data", [refusal(plain, @"text", NO) isEqual:NSInvalidArgumentException]);

    NSValueTransformer *custom = [[[PayloadTransformer alloc] init] autorelease];
    report("subclass list allows its class", [[custom transformedValue:foreign] isKindOfClass:[Payload class]]);
    report("subclass list replaces the default", unreadable(custom, data));

    NSValueTransformer *arrays = [[[ArrayOnlyTransformer alloc] init] autorelease];
    NSData *string = [NSKeyedArchiver archivedDataWithRootObject:@"root" requiringSecureCoding:YES error:NULL];
    report("transformedValueClass is the only class", [[ArrayOnlyTransformer allowedTopLevelClasses] isEqual:[NSArray arrayWithObject:[NSArray class]]]);
    report("plain string root is returned", [[arrays transformedValue:string] isEqual:@"root"]);
    NSArray *dates = [NSArray arrayWithObject:[NSDate dateWithTimeIntervalSince1970:0]];
    NSData *nested = [arrays reverseTransformedValue:dates];
    report("nested object of another class is encoded", [nested isKindOfClass:[NSData class]]);
    report("nested object of another class is not decoded", unreadable(arrays, nested));

    [pool drain];
    printf("%s\n", failures ? "FAIL" : "PASS");
    return failures != 0;
}
