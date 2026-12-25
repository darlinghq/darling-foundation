#include <objc/runtime.h>
#include <string.h>

// For the stub classes' methodSignatureForSelector:, after importing NSMethodSignature.h. A method the class or a
// subclass implements keeps its own signature. Any other selector gets an object for each colon and an object return,
// which forwardInvocation: leaves unset, so the caller reads nil.
static inline NSMethodSignature *_NSStubSignature(NSMethodSignature *implemented, SEL selector) {
    if (implemented != nil) {
        return implemented;
    }
    const char *name = sel_getName(selector);
    char types[strlen(name) + 4];
    char *end = stpcpy(types, "@@:");
    for (; *name; name++) {
        if (*name == ':') {
            *end++ = '@';
        }
    }
    *end = '\0';
    return [NSMethodSignature signatureWithObjCTypes: types];
}
