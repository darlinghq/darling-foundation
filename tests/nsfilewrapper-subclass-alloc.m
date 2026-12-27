// CFLAGS: -framework Foundation -fno-objc-arc
// Each +alloc of NSFileWrapper or of a subclass gives its own object of that class. +alloc used to hand out one shared
// object, made by whichever class came first.
#import <Foundation/Foundation.h>
#import <objc/runtime.h>

@interface FirstWrapper : NSFileWrapper { @public int number; } @end
static int freed;
@implementation FirstWrapper
- (void)dealloc { ++freed; [super dealloc]; }
@end
@interface SecondWrapper : NSFileWrapper @end
@implementation SecondWrapper @end

static int failures;
#define CHECK(x) do { if (!(x)) { printf("FAIL line %d: %s\n", __LINE__, #x); ++failures; } } while (0)

int main(void)
{
	@autoreleasepool {
		FirstWrapper *a = [[FirstWrapper alloc] init], *b = [[FirstWrapper alloc] init];
		SecondWrapper *c = [[SecondWrapper alloc] init];
		NSFileWrapper *d = [[NSFileWrapper alloc] init];
		CHECK(a != b);
		CHECK(object_getClass(a) == [FirstWrapper class]);
		CHECK(object_getClass(b) == [FirstWrapper class]);
		CHECK(object_getClass(c) == [SecondWrapper class]);
		CHECK((id)d != (id)a && [d isKindOfClass:[NSFileWrapper class]] && ![d isKindOfClass:[FirstWrapper class]]);
		if (!failures) { // with one shared object these would free it more than once
			a->number = 1; b->number = 2;
			CHECK(a->number == 1);
			[a setPreferredFilename:@"a"]; [b setPreferredFilename:@"b"];
			CHECK([[a preferredFilename] isEqualToString:@"a"]);
			[a release];
			CHECK(b->number == 2 && [[b preferredFilename] isEqualToString:@"b"]);
			[b release]; [c release]; [d release];
			CHECK(freed == 2);

			// These return another object, and free the one that they replace.
			NSData *data = [@"text" dataUsingEncoding:NSUTF8StringEncoding];
			NSURL *folder = [NSURL fileURLWithPath:@"/usr/lib"], *missing = [NSURL fileURLWithPath:@"/nonexistent-nsfilewrapper"];
			NSData *serialized = [[[[NSFileWrapper alloc] initDirectoryWithFileWrappers:[NSDictionary dictionary]] autorelease] serializedRepresentation];
#define FREES_ONE(...) do { freed = 0; id w = [[FirstWrapper alloc] __VA_ARGS__]; CHECK(freed == 1); [w release]; CHECK(freed == 1); } while (0)
			FREES_ONE(initRegularFileWithContents:data);
			FREES_ONE(initDirectoryWithFileWrappers:[NSDictionary dictionary]);
			FREES_ONE(initSymbolicLinkWithDestinationURL:folder);
			FREES_ONE(initWithSerializedRepresentation:serialized);
			FREES_ONE(initWithSerializedRepresentation:data);
			FREES_ONE(initWithURL:[NSURL fileURLWithPath:@"/etc/passwd"] options:0 error:NULL);
			FREES_ONE(initWithURL:missing options:0 error:NULL);
			FREES_ONE(initWithURL:[NSURL URLWithString:@"http://example.com/"] options:0 error:NULL);
		}

		NSData *data = [@"text" dataUsingEncoding:NSUTF8StringEncoding];
		NSFileWrapper *file = [[NSFileWrapper alloc] initRegularFileWithContents:data];
		CHECK([file isRegularFile] && [[file regularFileContents] isEqual:data]);
		NSFileWrapper *dir = [[NSFileWrapper alloc] initDirectoryWithFileWrappers:[NSDictionary dictionaryWithObject:file forKey:@"f"]];
		CHECK([dir isDirectory] && [[dir fileWrappers] count] == 1);
		NSFileWrapper *copy = [[NSFileWrapper alloc] initWithSerializedRepresentation:[dir serializedRepresentation]];
		CHECK([copy isDirectory] && [[copy fileWrappers] count] == 1);
		CHECK([[NSFileWrapper alloc] initWithSerializedRepresentation:data] == nil);
		NSURL *missing = [NSURL fileURLWithPath:@"/nonexistent-nsfilewrapper-subclass-alloc"];
		CHECK([[NSFileWrapper alloc] initWithURL:missing options:0 error:NULL] == nil);
		CHECK([[NSFileWrapper alloc] initWithURL:missing options:0 error:NULL] == nil);
		[copy release]; [dir release]; [file release];
	}
	printf(failures ? "FAIL nsfilewrapper-subclass-alloc: %d\n" : "PASS: nsfilewrapper-subclass-alloc\n", failures);
	return failures != 0;
}
