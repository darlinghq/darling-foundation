/*
 * Copyright (C) 2026 Darling Developers
 *
 * A subset of plutil(1):
 *   plutil -lint file...
 *   plutil -convert xml1|binary1|json [-o path] file
 *   plutil -extract keypath xml1|binary1|json|raw [-expect type] [-n] [-o path] file
 *   plutil -type keypath [-expect type] file
 * Key paths separate components with "." ("\." is a literal dot); array
 * components are indexes. "-o -" writes to standard output; without -o,
 * -convert and -extract replace the input file, except "-extract ... raw",
 * which prints to standard output. -p, -insert, -replace,
 * -remove and the swift/objc formats are not implemented. Errors are reported
 * with the fixed messages below and exit status 1; a usage error exits with
 * 64. The message text is not the text macOS prints.
 */

#import <Foundation/NSArray.h>
#import <Foundation/NSData.h>
#import <Foundation/NSDate.h>
#import <Foundation/NSDictionary.h>
#import <Foundation/NSError.h>
#import <Foundation/NSISO8601DateFormatter.h>
#import <Foundation/NSJSONSerialization.h>
#import <Foundation/NSPropertyList.h>
#import <Foundation/NSString.h>
#import <Foundation/NSValue.h>
#include <CoreFoundation/CoreFoundation.h>

#include <stdbool.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

#define USAGE "usage: plutil -lint file... | -convert xml1|binary1|json [-o path] file\n" \
	"       | -extract keypath xml1|binary1|json|raw [-expect type] [-n] [-o path] file\n" \
	"       | -type keypath [-expect type] file\n"

static int fail(const char* message, int status)
{
	write(STDERR_FILENO, message, strlen(message));
	return status;
}

static NSString* string_argument(const char* value)
{
	return [NSString stringWithUTF8String:value];
}

static NSData* read_file(const char* path)
{
	return [NSData dataWithContentsOfFile:string_argument(path) options:0 error:NULL];
}

static id parse_plist(NSData* data)
{
	return [NSPropertyListSerialization propertyListWithData:data
		options:NSPropertyListImmutable format:NULL error:NULL];
}

static bool write_data(NSData* data, const char* path)
{
	if (strcmp(path, "-") != 0)
		return [data writeToFile:string_argument(path) options:NSDataWritingAtomic error:NULL];

	const char* bytes = [data bytes];
	size_t left = [data length];
	while (left > 0) {
		ssize_t written = write(STDOUT_FILENO, bytes, left);
		if (written <= 0)
			return false;
		bytes += written;
		left -= written;
	}
	return true;
}

static const char* type_name(id value)
{
	if ([value isKindOfClass:[NSString class]])
		return "string";
	if ([value isKindOfClass:[NSDictionary class]])
		return "dictionary";
	if ([value isKindOfClass:[NSArray class]])
		return "array";
	if ([value isKindOfClass:[NSData class]])
		return "data";
	if ([value isKindOfClass:[NSDate class]])
		return "date";
	if ([value isKindOfClass:[NSNumber class]]) {
		if (CFGetTypeID((CFTypeRef) value) == CFBooleanGetTypeID())
			return "bool";
		return CFNumberIsFloatType((CFNumberRef) value) ? "float" : "integer";
	}
	return NULL;
}

static id child(id value, NSString* component)
{
	if ([value isKindOfClass:[NSDictionary class]])
		return [value objectForKey:component];
	if (![value isKindOfClass:[NSArray class]] || [component length] == 0)
		return nil;

	const char* text = [component UTF8String];
	char* end;
	unsigned long index = strtoul(text, &end, 10);
	if (*end != '\0' || text[0] == '-' || index >= [value count])
		return nil;
	return [value objectAtIndex:index];
}

/* The value at KEYPATH, or nil when a component is missing. */
static id lookup(id root, const char* keypath)
{
	size_t length = strlen(keypath);
	char* component = malloc(length + 1);
	size_t used = 0;
	id value = root;
	for (size_t i = 0; value; i++) {
		if (keypath[i] == '\\' && keypath[i + 1] != '\0') {
			component[used++] = keypath[++i];
			continue;
		}
		if (keypath[i] != '.' && keypath[i] != '\0') {
			component[used++] = keypath[i];
			continue;
		}

		component[used] = '\0';
		NSString* name = string_argument(component);
		value = name ? child(value, name) : nil;
		used = 0;
		if (keypath[i] == '\0')
			break;
	}
	free(component);
	return value;
}

static NSData* raw_data(id value, bool newline)
{
	NSString* text = nil;
	if ([value isKindOfClass:[NSString class]]) {
		text = value;
	} else if ([value isKindOfClass:[NSData class]]) {
		text = [value base64EncodedStringWithOptions:0];
	} else if ([value isKindOfClass:[NSDate class]]) {
		text = [[[[NSISO8601DateFormatter alloc] init] autorelease] stringFromDate:value];
	} else if ([value isKindOfClass:[NSNumber class]]) {
		if (CFGetTypeID((CFTypeRef) value) == CFBooleanGetTypeID())
			text = [value boolValue] ? @"true" : @"false";
		else if (CFNumberIsFloatType((CFNumberRef) value))
			text = [NSString stringWithFormat:@"%f", [value doubleValue]];
		else
			text = [value stringValue];
	} else if ([value isKindOfClass:[NSArray class]]) {
		/* raw output of an array is its number of elements, of a dictionary its keys one per line (as on macOS) */
		text = [NSString stringWithFormat:@"%lu", (unsigned long) [value count]];
	} else if ([value isKindOfClass:[NSDictionary class]]) {
		text = [[value allKeys] componentsJoinedByString:@"\n"];
	}
	if (!text)
		return nil;

	if (newline)
		text = [text stringByAppendingString:@"\n"];
	return [text dataUsingEncoding:NSUTF8StringEncoding];
}

/* Encodes VALUE as FORMAT; *KNOWN is false for an unsupported format name. */
static NSData* encode(id value, const char* format, bool newline, bool* known)
{
	*known = true;
	if (strcmp(format, "xml1") == 0)
		return [NSPropertyListSerialization dataWithPropertyList:value
			format:NSPropertyListXMLFormat_v1_0 options:0 error:NULL];
	if (strcmp(format, "binary1") == 0)
		return [NSPropertyListSerialization dataWithPropertyList:value
			format:NSPropertyListBinaryFormat_v1_0 options:0 error:NULL];
	if (strcmp(format, "json") == 0) {
		if (![NSJSONSerialization isValidJSONObject:value])
			return nil;
		return [NSJSONSerialization dataWithJSONObject:value options:0 error:NULL];
	}
	if (strcmp(format, "raw") == 0)
		return raw_data(value, newline);

	*known = false;
	return nil;
}

static int lint(int argc, const char* argv[])
{
	int status = 0;
	for (int i = 2; i < argc; i++) {
		NSData* data = read_file(argv[i]);
		if (!data) {
			fail("plutil: could not read input file\n", 0);
			status = 1;
			continue;
		}
		if (!parse_plist(data)) {
			fail("plutil: invalid property list\n", 0);
			status = 1;
			continue;
		}
		write(STDOUT_FILENO, argv[i], strlen(argv[i]));
		write(STDOUT_FILENO, ": OK\n", 5);
	}
	return status;
}

int main(int argc, const char* argv[])
{
	@autoreleasepool {
		if (argc >= 3 && strcmp(argv[1], "-lint") == 0)
			return lint(argc, argv);

		const char* command = argc > 1 ? argv[1] : "";
		bool convert = strcmp(command, "-convert") == 0;
		bool extract = strcmp(command, "-extract") == 0;
		bool type = strcmp(command, "-type") == 0;
		if (!convert && !extract && !type)
			return fail(USAGE, 64);

		const char* keypath = NULL;
		const char* format = NULL;
		int next = 2;
		if ((extract || type) && next < argc)
			keypath = argv[next++];
		if ((convert || extract) && next < argc)
			format = argv[next++];

		const char* output = NULL;
		const char* expect = NULL;
		const char* input = NULL;
		bool newline = true;
		for (; next < argc; next++) {
			if (strcmp(argv[next], "-o") == 0 && next + 1 < argc && !type)
				output = argv[++next];
			else if (strcmp(argv[next], "-expect") == 0 && next + 1 < argc && !convert)
				expect = argv[++next];
			else if (strcmp(argv[next], "-n") == 0 && extract)
				newline = false;
			else if (!input && argv[next][0] != '-')
				input = argv[next];
			else
				return fail(USAGE, 64);
		}
		if (!input || ((extract || type) && !keypath) || ((convert || extract) && !format))
			return fail(USAGE, 64);

		NSData* contents = read_file(input);
		if (!contents)
			return fail("plutil: could not read input file\n", 1);
		id plist = parse_plist(contents);
		if (!plist)
			return fail("plutil: input is not a property list\n", 1);
		id value = convert ? plist : lookup(plist, keypath);
		if (!value)
			return fail("plutil: no value at that key path\n", 1);
		const char* name = type_name(value);
		if (expect && (!name || strcmp(expect, name) != 0))
			return fail("plutil: the value has another type than expected\n", 1);

		if (type) {
			if (!name)
				return fail("plutil: the value has no property list type\n", 1);
			write(STDOUT_FILENO, name, strlen(name));
			write(STDOUT_FILENO, "\n", 1);
			return 0;
		}

		/* "-extract ... raw" without -o prints to standard output; the other formats replace the input.
		 * The newline after raw output is for the terminal, so it is left off in a file. */
		bool raw = format && strcmp(format, "raw") == 0;
		bool to_stdout = (output && strcmp(output, "-") == 0) || (!output && raw);
		const char* destination = output ?: (raw ? "-" : input);
		bool known;
		NSData* data = encode(value, format, newline && to_stdout, &known);
		if (!known)
			return fail("plutil: unsupported format\n", 64);
		if (!data)
			return fail("plutil: the value cannot be written in that format\n", 1);
		if (!write_data(data, destination))
			return fail("plutil: could not write the output\n", 1);
		return 0;
	}
}
