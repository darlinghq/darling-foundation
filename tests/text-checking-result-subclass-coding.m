/* Copyright (C) 2026 Lubos Dolezel
 *
 * A program's own subclass of NSTextCheckingResult archives through a keyed
 * archiver and calls super.  The expectations hold on macOS 26.7.3. */
#import <Foundation/Foundation.h>
#include <stdio.h>

#define CHECK(c) do { if (!(c)) { fprintf(stderr, "FAIL line %d: %s\n", __LINE__, #c); return 1; } } while (0)

@interface Result : NSTextCheckingResult
{
	NSUInteger _location;	// i386 does not synthesize ivars by itself
}
@property (nonatomic) NSUInteger location;
@end

@implementation Result
@synthesize location = _location;
- (NSRange)range { return NSMakeRange(_location, 2); }
- (NSTextCheckingType)resultType { return 1ULL << 32; }
- (instancetype)initWithCoder:(NSCoder *)coder
{
	if ((self = [super initWithCoder:coder]))
		_location = [coder decodeIntegerForKey:@"location"];
	return self;
}
- (void)encodeWithCoder:(NSCoder *)coder { [coder encodeInteger:_location forKey:@"location"]; }
@end

int main(void)
{
	@autoreleasepool {
		Result *result = [[Result alloc] init];
		result.location = 7;
		NSData *data = [NSKeyedArchiver archivedDataWithRootObject:result requiringSecureCoding:NO error:NULL];
		CHECK(data != nil);
		NSKeyedUnarchiver *unarchiver = [[NSKeyedUnarchiver alloc] initForReadingFromData:data error:NULL];
		unarchiver.requiresSecureCoding = NO;
		Result *read = [unarchiver decodeObjectForKey:NSKeyedArchiveRootObjectKey];
		CHECK([read isKindOfClass:[Result class]]);
		CHECK(read.range.location == 7);
	}
	puts("PASS");
	return 0;
}
