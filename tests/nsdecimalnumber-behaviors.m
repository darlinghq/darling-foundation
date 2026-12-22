#import <Foundation/Foundation.h>

// The NSDecimalNumberBehaviors contract and the default handler as Apple documents them
// (VibeDarling/darling#848).

static int failures = 0;

static void expect(BOOL condition, NSString *message)
{
    if (!condition)
    {
        NSLog(@"FAIL: %@", message);
        failures++;
    }
}

static NSDecimalNumber *number(NSString *string)
{
    return [NSDecimalNumber decimalNumberWithString:string];
}

static NSDecimalNumberHandler *handler(BOOL exact, BOOL others)
{
    return [NSDecimalNumberHandler decimalNumberHandlerWithRoundingMode:NSRoundPlain scale:NSDecimalNoScale
        raiseOnExactness:exact raiseOnOverflow:others raiseOnUnderflow:others raiseOnDivideByZero:others];
}

// Rounds to two places and answers every error with its own number.
@interface Substitute : NSObject <NSDecimalNumberBehaviors>
@end

@implementation Substitute
- (NSRoundingMode)roundingMode
{
    return NSRoundPlain;
}

- (short)scale
{
    return 2;
}

- (NSDecimalNumber *)exceptionDuringOperation:(SEL)operation error:(NSCalculationError)error
                                  leftOperand:(NSDecimalNumber *)leftOperand rightOperand:(NSDecimalNumber *)rightOperand
{
    return number(@"1.2345");
}
@end

static NSString *raised(void (^block)(void))
{
    @try
    {
        block();
    }
    @catch (NSException *e)
    {
        return [e name];
    }
    return nil;
}

int main(void)
{
    @autoreleasepool
    {
        NSDecimalNumber *one = [NSDecimalNumber one], *zero = [NSDecimalNumber zero];
        NSDecimalNumber *tiny = number(@"1e-39"), *small = number(@"1e-100");
        NSDecimalNumber *nan = [NSDecimalNumber notANumber];

        NSDecimalNumber *sum = [one decimalNumberByAdding:tiny];
        expect([sum isEqual:one], @"loss of precision gives the rounded value");
        expect([raised(^{ [one decimalNumberByAdding:tiny withBehavior:handler(YES, NO)]; })
            isEqualToString:NSDecimalNumberExactnessException], @"raiseOnExactness raises");

        expect([raised(^{ [one decimalNumberByDividingBy:zero]; })
            isEqualToString:NSDecimalNumberDivideByZeroException], @"default handler raises on divide by zero");
        expect([raised(^{ [small decimalNumberByMultiplyingBy:small]; })
            isEqualToString:NSDecimalNumberUnderflowException], @"default handler raises on underflow");
        expect([raised(^{ [[NSDecimalNumber maximumDecimalNumber] decimalNumberByMultiplyingByPowerOf10:127]; })
            isEqualToString:NSDecimalNumberOverflowException], @"default handler raises on overflow");

        NSDecimalNumberHandler *quiet = handler(NO, NO);
        expect([[one decimalNumberByDividingBy:zero withBehavior:quiet] isEqual:nan], @"quiet divide by zero is NaN");
        expect([[small decimalNumberByMultiplyingBy:small withBehavior:quiet] isEqual:nan], @"quiet underflow is NaN");
        expect([[[NSDecimalNumber maximumDecimalNumber] decimalNumberByMultiplyingByPowerOf10:127 withBehavior:quiet] isEqual:nan],
            @"quiet overflow is NaN");

        expect([[NSDecimalNumber defaultBehavior] scale] == NSDecimalNoScale, @"default behavior has no scale limit");

        NSDecimalNumberHandler *cents = [NSDecimalNumberHandler decimalNumberHandlerWithRoundingMode:NSRoundPlain scale:2
            raiseOnExactness:NO raiseOnOverflow:NO raiseOnUnderflow:NO raiseOnDivideByZero:NO];
        expect([[[one decimalNumberByDividingBy:number(@"3") withBehavior:cents] description] isEqualToString:@"0.33"],
            @"the scale limits the result");
        expect([[one decimalNumberByDividingBy:zero withBehavior:cents] isEqual:nan], @"a scale leaves NaN alone");

        NSDecimalNumber *three = number(@"3");
        expect([[one decimalNumberByDividingBy:three withBehavior:nil] isEqual:[one decimalNumberByDividingBy:three]],
            @"a nil behavior does not round 1/3");
        expect([[number(@"1.5") decimalNumberByMultiplyingBy:one withBehavior:nil] isEqual:number(@"1.5")],
            @"a nil behavior keeps 1.5 x 1");
        expect([[number(@"1.5") decimalNumberByRoundingAccordingToBehavior:nil] isEqual:number(@"1.5")],
            @"rounding with a nil behavior keeps 1.5");
        expect([raised(^{ [one decimalNumberByDividingBy:zero withBehavior:nil]; })
            isEqualToString:NSDecimalNumberDivideByZeroException], @"a nil behavior raises like the default one");

        NSDecimalNumberHandler *up = [NSDecimalNumberHandler decimalNumberHandlerWithRoundingMode:NSRoundUp scale:2
            raiseOnExactness:NO raiseOnOverflow:NO raiseOnUnderflow:NO raiseOnDivideByZero:NO];
        expect([[[one decimalNumberByDividingBy:three withBehavior:up] description] isEqualToString:@"0.34"],
            @"the scale uses the rounding mode");
        expect([[one decimalNumberByDividingBy:zero withBehavior:[[[Substitute alloc] init] autorelease]]
            isEqual:number(@"1.2345")], @"a value from the behavior is not rounded");

        NSString *third = [[one decimalNumberByDividingBy:number(@"3")] description];
        expect([third isEqualToString:@"0.33333333333333333333333333333333333333"], @"description keeps 38 digits");
        NSDictionary *german = @{NSLocaleDecimalSeparator: @","};
        expect([[number(@"1.5") descriptionWithLocale:german] isEqualToString:@"1,5"], @"description uses the locale");
        expect([[nan description] isEqualToString:@"NaN"], @"NaN description");

        if (failures != 0)
        {
            NSLog(@"FAIL: %d NSDecimalNumber checks failed", failures);
            return 1;
        }
        NSLog(@"PASS: NSDecimalNumber behaviors");
    }
    return 0;
}
