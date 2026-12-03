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
        NSFileManager *fm = [NSFileManager defaultManager];
        NSString *root = [NSTemporaryDirectory() stringByAppendingPathComponent:@"selmisc-undo"];
        [fm createDirectoryAtPath:root withIntermediateDirectories:YES attributes:nil error:NULL];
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
        // NSProgress publishing
        NSURL *pubURL = [NSURL fileURLWithPath:[root stringByAppendingPathComponent:@"file.bin"]];
        NSProgress *early = [NSProgress progressWithTotalUnitCount:10];
        [early setFileURL:pubURL];
        [early publish];
        __block int heard = 0, unpublished = 0, rootHeard = 0, rootUnpublished = 0;
        __block BOOL sawOld = NO, sawNew = NO;
        id sub = [NSProgress addSubscriberForFileURL:pubURL withPublishingHandler:^NSProgressUnpublishingHandler(NSProgress *p) {
            heard++; if ([p isOld]) sawOld = YES; else sawNew = YES;
            return [[^{ unpublished++; } copy] autorelease];
        }];
        CK(heard == 1 && sawOld, "subscriber hears of an already published progress as old (heard %d)", heard);
        id rootSub = [NSProgress addSubscriberForFileURL:[NSURL fileURLWithPath:@"/"] withPublishingHandler:^NSProgressUnpublishingHandler(NSProgress *p) {
            (void)p; rootHeard++;
            return [[^{ rootUnpublished++; } copy] autorelease];
        }];
        CK(rootHeard == 1, "file:/// subscriber matches file path");
        NSProgress *late = [NSProgress progressWithTotalUnitCount:5];
        [late setFileURL:pubURL];
        __block BOOL sub2SawOld = YES;
        id sub2 = [NSProgress addSubscriberForFileURL:pubURL withPublishingHandler:^NSProgressUnpublishingHandler(NSProgress *p) {
            sub2SawOld = [p isOld];
            return nil;
        }];
        [late publish];
        CK(heard == 2 && !sub2SawOld && ![late isOld], "multi-subscriber publish sees isOld==NO");
        id sub3 = [NSProgress addSubscriberForFileURL:pubURL withPublishingHandler:^NSProgressUnpublishingHandler(NSProgress *p) {
            return [[^{} copy] autorelease];
        }];
        (void)sub3;
        [NSProgress removeSubscriber:sub2];
        [NSProgress removeSubscriber:sub3];
        [late unpublish];
        CK(unpublished == 1 && rootUnpublished == 1, "unpublish runs handlers for remaining subscribers");
        [NSProgress removeSubscriber:sub];
        CK(unpublished == 2, "removeSubscriber invokes unpublishing handler for early");
        [NSProgress removeSubscriber:rootSub];
        CK(rootUnpublished == 2, "removeSubscriber invokes unpublishing handler for rootSub");
        NSProgressPublishingHandler nilHandler = nil;
        CK([NSProgress addSubscriberForFileURL:pubURL withPublishingHandler:nilHandler] == nil, "nil handler returns nil");
        id nilURLSub = [NSProgress addSubscriberForFileURL:nil withPublishingHandler:^NSProgressUnpublishingHandler(NSProgress *p) { (void)p; return nil; }];
        id httpSub = [NSProgress addSubscriberForFileURL:[NSURL URLWithString:@"https://example.com/a"] withPublishingHandler:^NSProgressUnpublishingHandler(NSProgress *p) { (void)p; return nil; }];
        NSProgress *third = [NSProgress progressWithTotalUnitCount:1]; [third setFileURL:pubURL]; [third publish];
        CK(heard == 2, "removed subscriber hears nothing");
        [third unpublish]; [early unpublish];
        [NSProgress removeSubscriber:nilURLSub];
        [NSProgress removeSubscriber:httpSub];
        [fm removeItemAtPath:root error:NULL];
        printf("%s: %d checks, %d failures\n%s\n", "nsundo-progress-completions", checks, fails, fails ? "FAIL" : "PASS");
    }
    return fails != 0;
}
