#import <Foundation/NSException.h>

static inline BOOL NSRangeCheckOverflow(NSRange range)
{
    if (NSMaxRange(range) < range.length)
    {
        [NSException raise:NSRangeException format:@"range {%lu,%lu} causes overflow", (unsigned long)range.location, (unsigned long)range.length];
        return NO;
    }
    return YES;
}

static inline BOOL NSRangeCheckException(NSRange range, NSUInteger length)
{
    if (!NSRangeCheckOverflow(range))
    {
        return NO;
    }
    if (range.location > length || NSMaxRange(range) > length)
    {
        [NSException raise:NSRangeException format:@"range {%lu,%lu} exceeds length %lu", (unsigned long)range.location, (unsigned long)range.length, (unsigned long)length];
        return NO;
    }
    return YES;
}

static inline BOOL NSRangeLengthCheckException(NSRange range, NSUInteger length)
{
    if (!NSRangeCheckOverflow(range))
    {
        return NO;
    }
    if (range.location > length)
    {
        [NSException raise:NSRangeException format:@"range {%lu,%lu} exceeds length %lu", (unsigned long)range.location, (unsigned long)range.length, (unsigned long)length];
        return NO;
    }
    return YES;
}
