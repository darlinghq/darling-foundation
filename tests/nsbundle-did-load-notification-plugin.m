// The plug-in of nsbundle-did-load-notification.m. Its +load uses its own
// bundle while that bundle is being loaded.
#import <Foundation/Foundation.h>

static NSBundle *bundleInLoad;
static BOOL loadedInLoad;

@interface DarlingDidLoadPrincipal : NSObject
@end

@implementation DarlingDidLoadPrincipal

+ (void)load
{
    @autoreleasepool {
        bundleInLoad = [[NSBundle bundleForClass:self] retain];
        loadedInLoad = [bundleInLoad load];
    }
}

+ (NSBundle *)bundleInLoad
{
    return bundleInLoad;
}

+ (BOOL)loadedInLoad
{
    return loadedInLoad;
}

@end

@interface DarlingDidLoadOther : NSObject
@end

@implementation DarlingDidLoadOther
@end
