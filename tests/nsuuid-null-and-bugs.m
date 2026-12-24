// SPDX-License-Identifier: GPL-3.0-or-later
// Guest test for NSUUID fixes: strict RFC 4122 initWithUUIDString: validation,
// NULL guards in initWithUUIDBytes:/getUUIDBytes:, base/concrete hash and
// equality consistency, and subclass preservation in copyWithZone:.
#import <Foundation/Foundation.h>
#include <stdio.h>
#include <string.h>

static int failures = 0;

static void check(const char *name, BOOL ok)
{
    printf("%s: %s\n", ok ? "PASS" : "FAIL", name);
    if (!ok)
        failures++;
}

@interface SubUUID : NSUUID {
    uuid_t _bytes;
}
@end

@implementation SubUUID
- (instancetype)initWithUUIDBytes:(const uuid_t)bytes
{
    if ((self = [super init]) != nil) {
        if (bytes != NULL)
            memcpy(_bytes, bytes, sizeof(uuid_t));
        else
            memset(_bytes, 0, sizeof(uuid_t));
    }
    return self;
}
- (void)getUUIDBytes:(uuid_t)uuid
{
    if (uuid != NULL)
        memcpy(uuid, _bytes, sizeof(uuid_t));
}
@end

int main(void)
{
    @autoreleasepool {
        // 1. Invalid UUID strings return nil instead of corrupting/crashing.
        check("initWithUUIDString:nil", [[NSUUID alloc] initWithUUIDString:nil] == nil);
        check("initWithUUIDString:empty", [[NSUUID alloc] initWithUUIDString:@""] == nil);
        check("initWithUUIDString:garbage", [[NSUUID alloc] initWithUUIDString:@"not-a-uuid"] == nil);
        check("initWithUUIDString:short35", [[NSUUID alloc] initWithUUIDString:@"12345678-1234-1234-1234-1234567890A"] == nil);
        check("initWithUUIDString:long37", [[NSUUID alloc] initWithUUIDString:@"12345678-1234-1234-1234-1234567890ABC"] == nil);
        check("initWithUUIDString:badDash", [[NSUUID alloc] initWithUUIDString:@"12345678_1234-1234-1234-1234567890AB"] == nil);
        check("initWithUUIDString:nonHex", [[NSUUID alloc] initWithUUIDString:@"12345678-1234-1234-1234-1234567890AG"] == nil);

        // 2. Valid upper/lower/mixed-case strings parse to identical bytes.
        NSUUID *uUp = [[[NSUUID alloc] initWithUUIDString:@"00112233-4455-6677-8899-AABBCCDDEEFF"] autorelease];
        NSUUID *uLo = [[[NSUUID alloc] initWithUUIDString:@"00112233-4455-6677-8899-aabbccddeeff"] autorelease];
        NSUUID *uMx = [[[NSUUID alloc] initWithUUIDString:@"00112233-4455-6677-8899-AaBbCcDdEeFf"] autorelease];
        check("valid UUID strings equal", uUp != nil && [uUp isEqual:uLo] && [uLo isEqual:uMx]);
        check("UUIDString round-trip uppercase", [[uLo UUIDString] isEqualToString:@"00112233-4455-6677-8899-AABBCCDDEEFF"]);

        // 3. NULL guards.
        check("initWithUUIDBytes:NULL returns nil", [[NSUUID alloc] initWithUUIDBytes:NULL] == nil);
        [uUp getUUIDBytes:NULL];
        check("getUUIDBytes:NULL safe", YES);

        // 4. Cross-class equality, hash consistency, and copyWithZone:.
        uuid_t raw;
        [uUp getUUIDBytes:raw];
        SubUUID *sub = [[[SubUUID alloc] initWithUUIDBytes:raw] autorelease];
        check("concrete isEqual: subclass", [uUp isEqual:sub]);
        check("subclass isEqual: concrete", [sub isEqual:uUp]);
        check("subclass hash matches concrete hash", [sub hash] == [uUp hash]);
        check("isEqual:nil and non-UUID return NO", ![uUp isEqual:nil] && ![uUp isEqual:@"x"] && ![sub isEqual:nil] && ![sub isEqual:@"x"]);
        check("isEqual:[u class] returns NO without crashing", ![uUp isEqual:[uUp class]]);
        id subCopy = [[sub copy] autorelease];
        check("copyWithZone preserves subclass", [subCopy isKindOfClass:[SubUUID class]] && [subCopy isEqual:sub]);

        // 5. Keyed coding round-trip.
        NSData *arch = [NSKeyedArchiver archivedDataWithRootObject:uUp];
        NSUUID *dec = [NSKeyedUnarchiver unarchiveObjectWithData:arch];
        check("keyed round-trip", [uUp isEqual:dec]);

        printf("%s\n", failures ? "FAILED" : "ALL-PASS");
        return failures != 0;
    }
}
