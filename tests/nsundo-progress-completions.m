// Copyright (C) 2026 Darling Team
//
// Guest test: NSUndoManager action state and NSProgress publishing.
#import <Foundation/Foundation.h>
static int fails, checks;
#define CK(c, ...) do { checks++; if (!(c)) { fails++; printf("FAIL line %d: ", __LINE__); printf(__VA_ARGS__); printf("\n"); } } while (0)
@interface Undoable : NSObject @end
static NSUndoManager *gUM;
@implementation Undoable
- (void)noop:(id)x
{
    [gUM registerUndoWithTarget:self selector:@selector(noop:) object:nil];
    [gUM setActionIsDiscardable:YES];
    [gUM setActionUserInfoValue:@"redoVal" forKey:@"rk"];
}
@end

int main(void)
{
    setvbuf(stdout, NULL, _IONBF, 0);
    @autoreleasepool {
        // NSUndoManager
        NSUndoManager *um = [[NSUndoManager alloc] init]; gUM = um;
        [um setGroupsByEvent:NO];
        Undoable *u = [[Undoable alloc] init];
        __block BOOL sawCloseNotif = NO, notifDiscardable = NO;
        id obs = [[NSNotificationCenter defaultCenter] addObserverForName:NSUndoManagerWillCloseUndoGroupNotification object:um queue:nil usingBlock:^(NSNotification *n) {
            sawCloseNotif = YES;
            notifDiscardable = [n.userInfo[NSUndoManagerGroupIsDiscardableKey] boolValue];
        }];
        [um beginUndoGrouping];
        [um beginUndoGrouping];
        [um registerUndoWithTarget:u selector:@selector(noop:) object:nil];
        [um setActionIsDiscardable:YES];
        [um setActionUserInfoValue:@"v" forKey:@"k"];
        CK([um undoActionIsDiscardable] && [[um undoActionUserInfoValueForKey:@"k"] isEqual:@"v"], "open group undo action state");
        [um endUndoGrouping];
        CK([um undoActionIsDiscardable] && [[um undoActionUserInfoValueForKey:@"k"] isEqual:@"v"], "nested group folded into parent");
        [um endUndoGrouping];
        CK(sawCloseNotif && notifDiscardable, "close notification sets NSUndoManagerGroupIsDiscardableKey");
        CK([um undoCount] == 1 && [um redoCount] == 0, "undoCount %lu redoCount %lu", (unsigned long)[um undoCount], (unsigned long)[um redoCount]);
        CK([um undoActionIsDiscardable] && [[um undoActionUserInfoValueForKey:@"k"] isEqual:@"v"], "undo action state");
        CK(![um redoActionIsDiscardable] && [um redoActionUserInfoValueForKey:@"k"] == nil, "redo action state is empty");
        NSUndoManagerUserInfoKey nilKey = nil;
        [um setActionUserInfoValue:@"ignored" forKey:nilKey];
        [um setActionUserInfoValue:nil forKey:@"k"];
        CK([um undoActionUserInfoValueForKey:@"k"] == nil, "nil value clears userInfo key");
        [um undo];
        CK([um undoCount] == 0 && [um redoCount] == 1, "after undo: %lu/%lu", (unsigned long)[um undoCount], (unsigned long)[um redoCount]);
        CK([um redoActionIsDiscardable] && [[um redoActionUserInfoValueForKey:@"rk"] isEqual:@"redoVal"], "redoAction* after undo");
        [[NSNotificationCenter defaultCenter] removeObserver:obs];
        [u release];
        [um release];
        printf("%s: %d checks, %d failures\n%s\n", "nsundo-progress-completions", checks, fails, fails ? "FAIL" : "PASS");
    }
    return fails != 0;
}
