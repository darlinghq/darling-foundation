/*
 * Copyright (C) 2026 Lubos Dolezel
 *
 * nil among the arguments of a predicate format stands for itself; the
 * arguments after it keep their values.  An argument array that is too short
 * raises.  Passes on macOS 26.7.3.
 */
#import <Foundation/Foundation.h>
#include <stdio.h>

static int failures;

static NSPredicate *predicate(NSString *format, ...)
{
	va_list arguments;
	va_start(arguments, format);
	NSPredicate *result = [NSPredicate predicateWithFormat:format arguments:arguments];
	va_end(arguments);
	return result;
}

static void check(BOOL ok, const char *what)
{
	if (!ok) {
		failures++;
		printf("FAIL: %s\n", what);
	}
}

int main(void)
{
	NSAutoreleasePool *pool = [NSAutoreleasePool new];
	NSNumber *two = [NSNumber numberWithInt:2], *three = [NSNumber numberWithInt:3];
	NSDictionary *match = [NSDictionary dictionaryWithObjectsAndKeys:@"s", @"k", three, @"c", nil];
	NSDictionary *other = [NSDictionary dictionaryWithObjectsAndKeys:@"s", @"k", two, @"c", nil];

	NSPredicate *p = [NSPredicate predicateWithFormat:@"a = %@ AND c = %@", nil, three];
	check([p evaluateWithObject:match] && ![p evaluateWithObject:other], "nil first");
	p = predicate(@"%K = %@ AND b = %@ AND c >= %@", @"k", @"s", nil, three);
	check([p evaluateWithObject:match] && ![p evaluateWithObject:other], "nil in the middle");
	p = predicate(@"a = %@ AND b = %@ AND c = %d", nil, nil, 3);
	check([p evaluateWithObject:match] && ![p evaluateWithObject:other], "a number after two nils");
	p = predicate(@"c = %@ AND a = %@", three, nil);
	check([p evaluateWithObject:match] && ![p evaluateWithObject:other], "nil last");

	NSArray *values = [[NSExpression expressionWithFormat:@"{%@, %@}", nil, two] collection];
	check([values count] == 2 && [[values objectAtIndex:0] constantValue] == nil
	    && [[[values objectAtIndex:1] constantValue] isEqual:two], "an expression format");

	NSString *raised = nil;
	@try {
		[NSPredicate predicateWithFormat:@"a = %@ AND c = %@" argumentArray:[NSArray arrayWithObject:three]];
	} @catch (NSException *exception) {
		raised = [exception name];
	}
	check([raised isEqual:NSInternalInconsistencyException], "an argument array that is too short raises");

	printf("%d failures\n", failures);
	[pool release];
	return failures != 0;
}
