/*
 This file is part of Darling.

 Copyright (C) 2026 Lubos Dolezel

 Darling is free software: you can redistribute it and/or modify
 it under the terms of the GNU General Public License as published by
 the Free Software Foundation, either version 3 of the License, or
 (at your option) any later version.

 Darling is distributed in the hope that it will be useful,
 but WITHOUT ANY WARRANTY; without even the implied warranty of
 MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 GNU General Public License for more details.

 You should have received a copy of the GNU General Public License
 along with Darling.  If not, see <http://www.gnu.org/licenses/>.
*/

// -[NSHashTable addObject:] takes a nullable object and ignores nil.
#import <Foundation/Foundation.h>
#include <stdio.h>

static int failures;

static void expect(BOOL condition, const char *kind, const char *what) {
    printf("%s: %s %s\n", condition ? "PASS" : "FAIL", kind, what);
    if (!condition)
        failures++;
}

static void run(NSHashTable *table, const char *kind) {
    NSObject *object = [[[NSObject alloc] init] autorelease];

    [table addObject: object];
    @try {
        [table addObject: nil];
        expect(YES, kind, "adding nil does not raise");
    } @catch (NSException *exception) {
        expect(NO, kind, "adding nil does not raise");
    }
    expect([table count] == 1, kind, "count is unchanged");
    [table removeObject: nil];
    expect([table count] == 1, kind, "removing nil changes nothing");
    expect([table member: nil] == nil, kind, "nil is not a member");
    expect(![table containsObject: nil], kind, "nil is not contained");
}

int main(void) {
    @autoreleasepool {
        run([NSHashTable weakObjectsHashTable], "weak");
        run([NSHashTable hashTableWithOptions: NSPointerFunctionsStrongMemory], "strong");
    }
    return failures != 0;
}
