// The number methods of NSString do not ask for a character past the end of the string.
//
// characterAtIndex: raises an exception if the index lies beyond the end of the string:
// https://developer.apple.com/documentation/foundation/nsstring/characteratindex:
// A subclass that does so must give the same numbers as any other string.
//
// clang nsstring-number-value-bounds.m -framework Foundation -o nsstring-number-value-bounds && ./nsstring-number-value-bounds
#import <Foundation/Foundation.h>

@interface StrictString : NSString
{
    NSString *_contents;
}
@end

@implementation StrictString

- (id)initWithContents:(NSString *)contents
{
    if ((self = [super init]))
    {
        _contents = [contents copy];
    }
    return self;
}

- (void)dealloc
{
    [_contents release];
    [super dealloc];
}

- (NSUInteger)length
{
    return [_contents length];
}

- (unichar)characterAtIndex:(NSUInteger)index
{
    if (index >= [_contents length])
    {
        [NSException raise:NSRangeException format:@"character %lu of %lu", (unsigned long)index, (unsigned long)[_contents length]];
    }
    return [_contents characterAtIndex:index];
}

@end

int main(void)
{
    static const struct
    {
        NSString *string;
        int i;
        long long ll;
        double d;
    } cases[] = {
        {@"200", 200, 200, 200},
        {@"-12", -12, -12, -12},
        {@"+7", 7, 7, 7},
        {@" 42", 42, 42, 42},
        {@"12x", 12, 12, 12},
        {@"12 34", 12, 12, 12},
        {@"1.5", 1, 1, 1.5},
        {@"1e3", 1, 1, 1000},
        {@"-", 0, 0, 0},
        {@"x", 0, 0, 0},
        {@" ", 0, 0, 0},
        {@"", 0, 0, 0},
    };
    int failures = 0;

    @autoreleasepool
    {
        for (size_t i = 0; i < sizeof(cases) / sizeof(*cases); i++)
        {
            NSString *string = [[[StrictString alloc] initWithContents:cases[i].string] autorelease];
            @try
            {
                if ([string intValue] != cases[i].i || [string integerValue] != cases[i].i || [string longLongValue] != cases[i].ll || [string doubleValue] != cases[i].d || [string floatValue] != (float)cases[i].d)
                {
                    printf("FAIL '%s': %d %ld %lld %g %g\n", [cases[i].string UTF8String], [string intValue], (long)[string integerValue], [string longLongValue], [string doubleValue], [string floatValue]);
                    failures++;
                }
            }
            @catch (NSException *exception)
            {
                printf("FAIL '%s': %s\n", [cases[i].string UTF8String], [[exception reason] UTF8String]);
                failures++;
            }
        }
    }
    printf("%d of %zu strings failed\n", failures, sizeof(cases) / sizeof(*cases));
    return failures != 0;
}
