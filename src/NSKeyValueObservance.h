#import <Foundation/NSObject.h>
#import <Foundation/NSKeyValueObserving.h>

@class NSArray, NSKeyValueSetter, NSKeyValueProperty;
struct NSKeyValueNestedObservedNode;

CF_PRIVATE
@interface NSKeyValueObservance : NSObject
{
	NSObject* _observer;
	NSString* _keyPath;
	NSKeyValueProperty* _property;
	NSObject* _originalObservable;
	void* _context;
	NSKeyValueSetter* _setter;
	NSKeyValueObservingOptions _options;
	struct NSKeyValueNestedObservedNode* _nestedObserved;
}

@property (assign) NSObject *observer;
@property (copy) NSString *keyPath;
@property (retain) NSKeyValueProperty *property; //TODO: assign?
@property (assign) NSObject *originalObservable;
@property (assign) void *context;
@property (retain) NSKeyValueSetter *setter;
@property (assign) NSKeyValueObservingOptions options;
- (instancetype)initWithObserver:(NSObject *)observer forKeyPath:(NSString *)keyPath ofObject:(NSObject *)object withContext:(void *)context options:(NSKeyValueObservingOptions)options;
- (instancetype)initWithObserver:(NSObject *)observer forProperty:(NSKeyValueProperty *)property ofObject:(NSObject *)object context:(void *)context options:(NSKeyValueObservingOptions)options;
- (void)_addNestedObservable:(NSObject *)observable forProperty:(NSKeyValueProperty *)property;
- (NSArray *)_takeNestedObservablesForProperty:(NSKeyValueProperty *)property;
@end
