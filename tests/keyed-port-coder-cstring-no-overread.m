// Expected values come from reading NSKeyedPortCoder.m: a C string is coded as the bytes of the string without the
// terminating NUL, and decoding hands the caller a malloc'ed, NUL-terminated copy (the callers free() it).
/* NSKeyedPortCoder: decoding a "*" value must copy exactly the stored length and add its own terminator. The stored
   data has no NUL, so strdup() on its bytes reads past the end of the buffer. Part 1 hands the decoder data that sits
   in a malloc block of exactly the string length; under MallocScribble the bytes after it are 0xAA, so a read past the
   end shows as extra characters. Part 2 codes strings with a real coder, the empty string last (its data has no
   bytes at all). */
#import <Foundation/Foundation.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#import <objc/runtime.h>

static int failures;
#define CHECK(c, ...) do { if (!(c)) { printf("FAIL: line %d: ", __LINE__); printf(__VA_ARGS__); printf("\n"); failures++; } } while (0)

static void poisonHeap(void)
{
    for (size_t size = 1; size <= 1024; size++) {
        for (int n = 0; n < 8; n++) {
            void *p = malloc(size);
            memset(p, 0x5a, size);
            free(p);
        }
    }
}

static NSArray *encodeCString(const char *str)
{
    id coder = [[NSClassFromString(@"NSKeyedPortCoder") alloc] initWithReceivePort:nil sendPort:nil components:nil];
    [coder encodeValueOfObjCType:"*" at:&str];
    return [coder finishedComponents];
}

static NSData *plantedData;

static id plantedDecodeObject(id self, SEL _cmd, NSString *key)
{
    return plantedData;
}

@interface NSObject (KeyedPortCoderSPI)
- (NSArray *)finishedComponents;
@end

int main(int argc, char **argv) {
    setvbuf(stdout, NULL, _IONBF, 0);   /* a read past the end can crash: keep the progress lines */
    if (getenv("MallocScribble") == NULL) {
        setenv("MallocScribble", "1", 1);
        execv(argv[0], argv);
        printf("FAIL: could not re-run under MallocScribble\n");
        return 1;
    }
    @autoreleasepool {
        CHECK(NSClassFromString(@"NSKeyedPortCoder") != nil, "NSKeyedPortCoder not found");
        Class base = NSClassFromString(@"NSKeyedPortCoder");
        Class planted = objc_allocateClassPair(base, "PlantedDataPortCoder", 0);
        class_addMethod(planted, @selector(decodeObjectForKey:), (IMP)plantedDecodeObject, "@@:@");
        objc_registerClassPair(planted);

        /* part 1: the stored data is a malloc block of exactly the string length */
        for (size_t length = 1; length <= 64; length++) {
            char *block = malloc(length);
            memset(block, 'a' + (int)(length % 26), length);
            plantedData = [NSData dataWithBytesNoCopy:block length:length freeWhenDone:YES];
            id reader = [[planted alloc] initWithReceivePort:nil sendPort:nil components:nil];
            char *decoded = NULL;
            printf("decoding exact-length data of %zu bytes\n", length);
            [reader decodeValueOfObjCType:"*" at:&decoded];
            CHECK(decoded != NULL, "length %zu decoded to NULL", length);
            if (decoded != NULL) {
                CHECK(strlen(decoded) == length, "length %zu decoded to %zu characters", length, strlen(decoded));
                CHECK(strncmp(decoded, block, length) == 0, "length %zu decoded to different characters", length);
                free(decoded);
            }
            [reader release];
        }
        plantedData = nil;

        /* part 2: strings coded and decoded by a real coder, the empty string last */
        char text[80];
        for (size_t i = 1; i <= 65; i++) {
            size_t length = i % 65;
            memset(text, 'a' + (int)(length % 26), length);
            text[length] = '\0';
            NSArray *components = encodeCString(text);
            poisonHeap();
            id reader = [[base alloc] initWithReceivePort:nil sendPort:nil components:components];
            char *decoded = NULL;
            printf("round trip of %zu characters\n", length);
            [reader decodeValueOfObjCType:"*" at:&decoded];
            CHECK(decoded != NULL, "length %zu decoded to NULL", length);
            if (decoded != NULL) {
                CHECK(strlen(decoded) == length, "length %zu decoded to %zu characters", length, strlen(decoded));
                CHECK(strncmp(decoded, text, length) == 0, "length %zu decoded to different characters", length);
                free(decoded);
            }
            [reader release];
        }
    }
    printf(failures ? "FAILED fails=%d\n" : "PASSED fails=%d\n", failures);
    return failures != 0;
}
