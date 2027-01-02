#import <Foundation/NSObject.h>
#include <os/lock.h>

@class NSArray, NSKeyValueObservance, NSMutableArray;

CF_PRIVATE
@interface NSKeyValueObservationInfo : NSObject
{
    NSMutableArray *_observances;
    NSArray *_snapshot; // what -observances returned since the last change, or nil
    os_unfair_lock _lock;
}
// The observances at this moment. The array does not change when observers come or go, so that a thread can go through
// it while another one adds or removes observers.
- (NSArray *)observances;
- (void)addObservance:(NSKeyValueObservance *)observance;
- (void)removeObservance:(NSKeyValueObservance *)observance;
@end
