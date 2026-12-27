// Copyright (C) 2026 Lubos Dolezel
//
// NSMutableIndexSet keeps separate ranges with a gap between them, whatever range is added or removed:
// every set of the indexes 0 to 7 with every range of them.
// Build: clang -framework Foundation nsindexset-add-remove-range.m
#import <Foundation/Foundation.h>
#include <stdio.h>

enum { INDEXES = 8 };

static NSIndexSet *setOfBits(unsigned bits)
{
    NSMutableIndexSet *set = [NSMutableIndexSet indexSet];
    for (NSUInteger i = 0; i < INDEXES; i++)
        if (bits & 1u << i)
            [set addIndex:i];
    return set;
}

static NSString *rangesOfBits(unsigned bits)
{
    NSMutableString *text = [NSMutableString string];
    for (unsigned i = 0; i < INDEXES; i++) {
        unsigned start = i;
        while (bits & 1u << i)
            i++;
        if (i > start)
            [text appendFormat:@"{%u,%u}", start, i - start];
    }
    return text;
}

static NSString *rangesOfSet(NSIndexSet *set)
{
    NSMutableString *text = [NSMutableString string];
    [set enumerateRangesUsingBlock:^(NSRange range, BOOL *stop) {
        [text appendFormat:@"{%u,%u}", (unsigned)range.location, (unsigned)range.length];
    }];
    return text;
}

static int checkSet(const char *what, unsigned before, NSRange range, NSIndexSet *set, unsigned expected)
{
    BOOL right = [rangesOfSet(set) isEqualToString:rangesOfBits(expected)] && [set count] == (NSUInteger)__builtin_popcount(expected);
    for (NSUInteger i = 0; i < INDEXES; i++)
        right = right && [set containsIndex:i] == (expected >> i & 1);
    if (!right)
        printf("FAIL %s {%u,%u}, before %s: %s, expected %s\n", what, (unsigned)range.location, (unsigned)range.length,
               [rangesOfBits(before) UTF8String], [rangesOfSet(set) UTF8String], [rangesOfBits(expected) UTF8String]);
    return !right;
}

int main(void)
{
    int failures = 0;
    for (unsigned bits = 0; bits < 1u << INDEXES; bits++)
        @autoreleasepool {
            NSIndexSet *before = setOfBits(bits);
            failures += checkSet("built", bits, NSMakeRange(0, 0), before, bits);
            for (unsigned start = 0; start < INDEXES; start++)
                for (unsigned length = 1; start + length <= INDEXES; length++) {
                    NSRange range = NSMakeRange(start, length);
                    unsigned mask = ((1u << length) - 1) << start;
                    NSMutableIndexSet *added = [[before mutableCopy] autorelease], *removed = [[before mutableCopy] autorelease];
                    [added addIndexesInRange:range];
                    failures += checkSet("add", bits, range, added, bits | mask);
                    [removed removeIndexesInRange:range];
                    failures += checkSet("remove", bits, range, removed, bits & ~mask);
                }
        }
    printf("%s, %d failures\n", failures ? "FAIL" : "PASS", failures);
    return failures != 0;
}
