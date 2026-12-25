//
//  NSKeyPathExpression.m
//  Foundation
//
//  Copyright (c) 2014 Apportable. All rights reserved.
//

#import "NSExpressionInternal.h"

#import <Foundation/NSKeyValueCoding.h>

// Collection operators such as @count are only understood by valueForKeyPath:.
static BOOL isSingleKey(id keyPath)
{
    if (![keyPath isKindOfClass:[NSKeyPathSpecifierExpression class]])
    {
        return NO;
    }
    NSString *path = [keyPath keyPath];
    return [path rangeOfString:@"."].location == NSNotFound && ![path hasPrefix:@"@"];
}

@implementation NSKeyPathExpression

- (void)dealloc
{
    [super dealloc];
}

- (id)initWithKeyPath:(id)keyPath
{
    NSSelfExpression *operand = [[NSSelfExpression alloc] init];
    NSMutableArray *args = [[NSMutableArray alloc] init];
    SEL selector = @selector(valueForKeyPath:);
    if (isSingleKey(keyPath))
    {
        selector = @selector(valueForKey:);
    }
    [args addObject:keyPath];
    self = [super initWithExpressionType:NSKeyPathExpressionType operand:operand selector:selector argumentArray:args];
    [operand release];
    [args release];
    return self;
}

- (id)initWithOperand:(id)operand andKeyPath:(id)keyPath
{
    BOOL isSelf = [operand isKindOfClass:[NSSelfExpression self]];
    NSExpressionType type = isSelf ? NSKeyPathExpressionType : NSFunctionExpressionType;
    SEL selector = (isSelf && isSingleKey(keyPath)) ? @selector(valueForKey:) : @selector(valueForKeyPath:);
    NSMutableArray *args = [[NSMutableArray alloc] init];
    [args addObject:keyPath];
    self = [super initWithExpressionType:type operand:operand selector:selector argumentArray:args];
    [args release];
    return self;
}

- (NSString *)keyPath
{
    if ([[self operand] isKindOfClass:[NSSelfExpression self]])
    {
        return [[self pathExpression] keyPath];
    }
    else
    {
        return [super keyPath];
    }
}

- (NSExpression *)pathExpression
{
    return [[self arguments] objectAtIndex:0];
}

- (NSString *)predicateFormat
{
    NSExpression *pathExpression = [self pathExpression];
    NSExpression *operand = [self operand];

    if ([operand isKindOfClass:[NSSelfExpression self]] && [pathExpression isKindOfClass:[NSKeyPathSpecifierExpression self]])
    {
        return [pathExpression predicateFormat];
    }

    NSString *pathDescription = [pathExpression predicateFormat];
    NSString *operandDescription = [operand predicateFormat];
    return [NSString stringWithFormat:@"%@.%@", operandDescription, pathDescription];
}

@end
