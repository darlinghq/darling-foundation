#import <Foundation/Foundation.h>

// The typed getters of NSValue must not copy a value longer than what they return.

typedef struct { double v[8]; } Big;

@interface NSValue (Geometry)
- (CGPoint)CGPointValue;
- (CGRect)CGRectValue;
- (CGSize)CGSizeValue;
- (CGAffineTransform)CGAffineTransformValue;
@end

static int failures = 0;

static void expectRaise(void (^block)(void), NSString *name)
{
    @try
    {
        block();
        NSLog(@"FAIL: -%@ took a longer value", name);
        failures++;
    }
    @catch (NSException *e)
    {
        if (![[e name] isEqualToString:NSInvalidArgumentException])
        {
            NSLog(@"FAIL: -%@ raised %@", name, e);
            failures++;
        }
    }
}

int main(void)
{
    @autoreleasepool
    {
        Big big = {{1, 2, 3, 4, 5, 6, 7, 8}};
        NSValue *longer = [NSValue valueWithBytes:&big objCType:@encode(Big)];

        expectRaise(^{ [longer rangeValue]; }, @"rangeValue");
        expectRaise(^{ [longer rectValue]; }, @"rectValue");
        expectRaise(^{ [longer sizeValue]; }, @"sizeValue");
        expectRaise(^{ [longer pointValue]; }, @"pointValue");
        expectRaise(^{ [longer CGPointValue]; }, @"CGPointValue");
        expectRaise(^{ [longer CGRectValue]; }, @"CGRectValue");
        expectRaise(^{ [longer CGSizeValue]; }, @"CGSizeValue");
        expectRaise(^{ [longer CGAffineTransformValue]; }, @"CGAffineTransformValue");
        expectRaise(^{ [longer edgeInsetsValue]; }, @"edgeInsetsValue");
        expectRaise(^{ [longer pointerValue]; }, @"pointerValue");
        expectRaise(^{ [longer nonretainedObjectValue]; }, @"nonretainedObjectValue");

        NSRange range = [[NSValue valueWithRange:NSMakeRange(8, 9)] rangeValue];
        NSRect rect = [[NSValue valueWithRect:NSMakeRect(1, 2, 3, 4)] rectValue];
        int small = 7;
        NSRange filled = [[NSValue valueWithBytes:&small objCType:@encode(int)] rangeValue];
        NSValue *shortValue = [NSValue valueWithBytes:&small objCType:@encode(int)];
        NSEdgeInsets insets = [shortValue edgeInsetsValue];
        CGAffineTransform transform = [shortValue CGAffineTransformValue];
        if ([shortValue pointerValue] != (void *)7 || insets.bottom != 0 || transform.d != 1 || transform.ty != 0
            || [[NSValue valueWithPointer:&small] pointerValue] != &small)
        {
            NSLog(@"FAIL: a shorter value or a pointer was not returned as before");
            failures++;
        }
        if (range.location != 8 || range.length != 9 || rect.origin.x != 1 || rect.size.height != 4
            || filled.location != 7 || filled.length != 0)
        {
            NSLog(@"FAIL: a value that fits was not returned");
            failures++;
        }
    }
    NSLog(@"%d failures", failures);
    return failures != 0;
}
