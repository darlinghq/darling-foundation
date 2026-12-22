// Declarations shared by the script suite classes; not installed.
#include <MacTypes.h>

// The four Mac OS Roman bytes of a string as a code, first byte most significant; 0 means no code.
__attribute__((visibility("hidden")))
FourCharCode _NSScriptFourCharCode(id string);
