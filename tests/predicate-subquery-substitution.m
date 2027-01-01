// CFLAGS: -framework Foundation
// SPDX-License-Identifier: GPL-3.0-or-later
//
// predicateWithSubstitutionVariables: on a SUBQUERY: its iterator variable is local to it and hides a value of the
// same name, so it stays, also in a nested subquery; the other variables are substituted. The same holds after an
// archive round trip; one decoded with secure coding stays disabled until -allowEvaluation.
// https://developer.apple.com/documentation/foundation/nsexpression/init(forsubquery:usingiteratorvariable:predicate:)

#import <Foundation/Foundation.h>
#include <stdio.h>

#define CHECK(condition) do { \
    if (!(condition)) { fprintf(stderr, "FAIL line %d: %s\n", __LINE__, #condition); return 1; } \
} while (0)

static BOOL matches(NSString *format, NSDictionary *variables, id object) {
    return [[[NSPredicate predicateWithFormat:format] predicateWithSubstitutionVariables:variables]
            evaluateWithObject:object];
}

static NSPredicate *unarchived(NSString *format, BOOL secure) {
    NSData *data = [NSKeyedArchiver archivedDataWithRootObject:[NSPredicate predicateWithFormat:format]];
    NSKeyedUnarchiver *unarchiver = [[[NSKeyedUnarchiver alloc] initForReadingWithData:data] autorelease];
    [unarchiver setRequiresSecureCoding:secure];
    NSPredicate *predicate = [unarchiver decodeObjectOfClass:[NSPredicate class] forKey:NSKeyedArchiveRootObjectKey];
    [unarchiver finishDecoding];
    return predicate;
}

static BOOL raises(NSPredicate *predicate, id object) {
    @try {
        [predicate evaluateWithObject:object];
    } @catch (NSException *exception) {
        return [[exception name] isEqualToString:NSInternalInconsistencyException];
    }
    return NO;
}

int main(void)
{
    @autoreleasepool {
        NSDictionary *ada = @{@"name": @"Ada"}, *grace = @{@"name": @"Grace"};
        NSDictionary *record = @{@"people": @[ada, grace],
                                 @"groups": @[@{@"name": @"a", @"items": @[@1, @2]},
                                              @{@"name": @"b", @"items": @[@2, @3]}]};
        NSString *one = @"SUBQUERY(people, $p, $p.name == $NAME).@count == $COUNT";

        CHECK(matches(one, @{@"NAME": @"Ada", @"COUNT": @1}, record));
        CHECK(!matches(one, @{@"NAME": @"Alan", @"COUNT": @1}, record));
        CHECK(matches(one, @{@"NAME": @"Ada", @"COUNT": @1, @"p": @"hidden"}, record));

        NSString *nested = @"SUBQUERY(groups, $g, SUBQUERY($g.items, $i, $i == $ITEM AND $g.name == $GROUP)"
                           @".@count > 0).@count == 1";

        CHECK(matches(nested, @{@"ITEM": @3, @"GROUP": @"b"}, record));
        CHECK(!matches(nested, @{@"ITEM": @3, @"GROUP": @"a"}, record));

        NSString *shadowed = @"SUBQUERY(groups, $i, SUBQUERY($i.items, $i, $i == $ITEM).@count > 0).@count == 1";

        CHECK(matches(shadowed, @{@"ITEM": @3}, record));
        CHECK(!matches(shadowed, @{@"ITEM": @2}, record));
        CHECK(matches(shadowed, @{@"ITEM": @3, @"i": @"hidden"}, record));

        NSDictionary *variables = @{@"NAME": @"Ada", @"COUNT": @1, @"p": @"hidden"};

        CHECK([[unarchived(one, NO) predicateWithSubstitutionVariables:variables] evaluateWithObject:record]);

        NSPredicate *allowed = unarchived(one, YES);
        [allowed allowEvaluation];
        CHECK([[allowed predicateWithSubstitutionVariables:variables] evaluateWithObject:record]);

        // Only variables around the subquery, so that no other decoded expression stays disabled after substitution.
        NSString *bare = @"SUBQUERY($LIST, $p, $p == $NAME) == $FOUND";
        NSDictionary *values = @{@"LIST": @[@"Ada", @"Grace"], @"NAME": @"Ada", @"FOUND": @[@"Ada"]};

        CHECK(raises([unarchived(bare, YES) predicateWithSubstitutionVariables:values], record));
    }
    puts("PASS: predicate subquery substitution");
    return 0;
}
