// NSExtensionPointUIServices, which Mail imports from Foundation, has the value measured on macOS 26.7.3.
// Build: clang extension-point-ui-services.m -framework Foundation
#import <Foundation/Foundation.h>
#include <dlfcn.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    NSString **found = dlsym(RTLD_DEFAULT, "NSExtensionPointUIServices");
    Dl_info info = {0};
    const char *file = found && dladdr(found, &info) && strrchr(info.dli_fname, '/') ? strrchr(info.dli_fname, '/') + 1 : "";
    if (found == NULL || strcmp([*found UTF8String], "com.apple.ui-services") != 0 || strcmp(file, "Foundation") != 0) {
        printf("FAIL it is %s in %s\n", found ? [*found UTF8String] : "missing", file);
        return 1;
    }
    printf("PASS\n");
    return 0;
}
