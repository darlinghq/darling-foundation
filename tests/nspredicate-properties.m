// CFLAGS: -framework Foundation
// Copyright (C) 2026 Lubos Dolezel
//
// -predicateFormat of NSPredicate and -expressionBlock of NSExpression are documented as read-only copied properties. Code
// that looks at the declaration (Swift, key-value coding helpers) needs the property, not only the method.
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#include <stdio.h>
#include <string.h>

static int failures;

static void checkReadOnlyCopy(Class cls, const char *name)
{
	objc_property_t property = class_getProperty(cls, name);
	const char *attributes = property ? property_getAttributes(property) : "";
	BOOL ok = strstr(attributes, ",R") != NULL && strstr(attributes, ",C") != NULL;

	printf("%s %s.%s is a read-only copied property (%s)\n", ok ? "PASS" : "FAIL", class_getName(cls), name, attributes);
	if (!ok)
		failures++;
}

int main(void)
{
	@autoreleasepool {
		checkReadOnlyCopy([NSPredicate class], "predicateFormat");
		checkReadOnlyCopy([NSExpression class], "expressionBlock");

		NSString *format = [NSPredicate predicateWithFormat: @"age > 3"].predicateFormat;
		BOOL ok = [format isEqualToString: @"age > 3"];
		printf("%s the property reads the format (%s)\n", ok ? "PASS" : "FAIL", format.UTF8String);
		if (!ok)
			failures++;
	}
	return failures != 0;
}
