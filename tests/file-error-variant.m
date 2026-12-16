/* Copyright (C) 2026 Lubos Dolezel. */
#import <Foundation/NSArray.h>
#import <Foundation/NSDictionary.h>
#import <Foundation/NSError.h>
#import <Foundation/FoundationErrors.h>
#import <Foundation/NSString.h>
#import <Foundation/NSURL.h>
#include <dlfcn.h>
#include <errno.h>
#include <stdint.h>
#include <stdio.h>

#define CHECK(condition) do { \
	if (!(condition)) { \
		fprintf(stderr, "%s:%d: %s\n", __FILE__, __LINE__, #condition); \
		return 1; \
	} \
} while (0)

typedef NSError *(*FileErrorProvider)(NSInteger, id, BOOL, NSString *);

int main(void)
{
	@autoreleasepool {
		FileErrorProvider createError = (FileErrorProvider)dlsym(RTLD_DEFAULT, "_NSErrorWithFilePathErrnoAndVariant");
		if (!createError) {
			puts("Foundation file error variant export unavailable");
			return 77;
		}
		NSString *path = @"/private/tmp/darling-file-error-variant";
		NSURL *url = [NSURL fileURLWithPath:path];
		NSError *error = createError(ENOENT, path, YES, @"Move");
		CHECK([error.domain isEqual:NSCocoaErrorDomain] && error.code == NSFileReadNoSuchFileError);
		CHECK([[error.userInfo objectForKey:NSFilePathErrorKey] isEqual:path] && [error.userInfo objectForKey:NSURLErrorKey] == nil);
		CHECK([[error.userInfo objectForKey:@"NSUserStringVariant"] isEqual:@[ @"Move" ]]);
		NSError *underlying = [error.userInfo objectForKey:NSUnderlyingErrorKey];
		CHECK([underlying.domain isEqual:NSPOSIXErrorDomain] && underlying.code == ENOENT);
		error = createError(EACCES, url, NO, nil);
		CHECK([error.domain isEqual:NSCocoaErrorDomain] && error.code == NSFileWriteNoPermissionError);
		CHECK([[error.userInfo objectForKey:NSURLErrorKey] isEqual:url] && [error.userInfo objectForKey:NSFilePathErrorKey] == nil);
		CHECK([error.userInfo objectForKey:@"NSUserStringVariant"] == nil);
		error = createError(EEXIST, nil, YES, nil);
		CHECK(error.code == NSFileReadUnknownError && error.userInfo.count == 1);
		CHECK(createError(EFBIG, nil, YES, nil).code == NSFileReadTooLargeError);
		CHECK(createError(ENAMETOOLONG, nil, YES, nil).code == NSFileReadInvalidFileNameError);
		CHECK(createError(EDQUOT, nil, NO, nil).code == NSFileWriteOutOfSpaceError);
#if __LP64__
		const NSInteger wideError = (NSInteger)UINT64_C(0x400000002);
		error = createError(wideError, nil, NO, nil);
		CHECK(error.code == NSFileWriteUnknownError);
		CHECK([[error.userInfo objectForKey:NSUnderlyingErrorKey] code] == wideError);
#endif
		puts("PASS Foundation file error variants, operation codes and underlying errno");
		return 0;
	}
}
