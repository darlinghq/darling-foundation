// CFLAGS: -fno-objc-arc -framework Foundation -framework AppKit
//
// The content image, the response placeholder, the time zone and the repeat interval of NSUserNotification,
// which notifications are equal, and secure coding. Passes on macOS 26.
#import <AppKit/AppKit.h>
#import <Foundation/Foundation.h>
#include <stdio.h>

static int failures;
#define CHECK(cond) do { if (!(cond)) { failures++; printf("FAIL line %d: %s\n", __LINE__, #cond); } } while (0)

static NSUserNotification *notification(NSString *identifier, NSString *title) {
    NSUserNotification *n = [[[NSUserNotification alloc] init] autorelease];
    n.identifier = identifier;
    n.title = title;
    return n;
}

static NSImage *image(void) {
    NSBitmapImageRep *bitmap = [[[NSBitmapImageRep alloc] initWithBitmapDataPlanes: NULL pixelsWide: 4 pixelsHigh: 6
            bitsPerSample: 8 samplesPerPixel: 4 hasAlpha: YES isPlanar: NO colorSpaceName: NSCalibratedRGBColorSpace
            bytesPerRow: 16 bitsPerPixel: 32] autorelease];
    memset([bitmap bitmapData], 0xff, 16 * 6);
    NSImage *image = [[[NSImage alloc] initWithSize: NSMakeSize(4, 6)] autorelease];
    [image addRepresentation: bitmap];
    return image;
}

static NSDateComponents *interval(NSInteger hours, NSInteger minutes, NSInteger seconds) {
    NSDateComponents *components = [[[NSDateComponents alloc] init] autorelease];
    components.hour = hours;
    components.minute = minutes;
    components.second = seconds;
    return components;
}

static BOOL raisesFor(NSDateComponents *components) {
    @try {
        [notification(nil, nil) setDeliveryRepeatInterval: components];
    } @catch (NSException *exception) {
        return [exception.name isEqualToString: NSInvalidArgumentException];
    }
    return NO;
}

static void testProperties(void) {
    NSUserNotification *n = notification(nil, nil);

    CHECK(n.contentImage == nil && n.responsePlaceholder == nil && n.response == nil);
    CHECK(n.deliveryTimeZone == nil && n.deliveryRepeatInterval == nil);

    NSImage *picture = image();
    n.contentImage = picture;
    CHECK(n.contentImage != nil && n.contentImage != picture);
    CHECK(NSEqualSizes(n.contentImage.size, NSMakeSize(4, 6)));
    BOOL raised = NO;
    @try {
        n.contentImage = (NSImage *) @"not an image";
    } @catch (NSException *exception) {
        raised = [exception.name isEqualToString: NSInvalidArgumentException];
    }
    CHECK(raised); // macOS also drops the old image, which nothing should depend on
    n.contentImage = nil;
    CHECK(n.contentImage == nil);

    NSMutableString *placeholder = [NSMutableString stringWithString: @"abc"];
    n.responsePlaceholder = placeholder;
    [placeholder appendString: @"d"];
    CHECK([n.responsePlaceholder isEqualToString: @"abc"]);
    n.deliveryTimeZone = [NSTimeZone timeZoneWithName: @"UTC"];
    CHECK([n.deliveryTimeZone isEqual: [NSTimeZone timeZoneWithName: @"UTC"]]);

    NSDateComponents *repeat = interval(0, 5, 0);
    n.deliveryRepeatInterval = repeat;
    repeat.minute = 7;
    CHECK(n.deliveryRepeatInterval.minute == 5);
    n.deliveryRepeatInterval = nil;
    CHECK(n.deliveryRepeatInterval == nil);
}

static void testRepeatIntervals(void) {
    NSDateComponents *components = [[[NSDateComponents alloc] init] autorelease];

    CHECK(raisesFor(components));
    components.second = 59;
    CHECK(raisesFor(components));
    components.second = 60;
    CHECK(!raisesFor(components));
    CHECK(raisesFor(interval(0, -1, 0)));
    CHECK(raisesFor(interval(1, -60, 0)));
    CHECK(!raisesFor(interval(1, -59, 0)));
    components = [[[NSDateComponents alloc] init] autorelease];
    components.month = 1;
    CHECK(!raisesFor(components));
    components = [[[NSDateComponents alloc] init] autorelease];
    components.weekday = 2;
    CHECK(!raisesFor(components));
    components.second = 30;
    CHECK(!raisesFor(components));
    components = interval(0, 0, 0);
    components.month = 1;
    components.day = -32;
    CHECK(raisesFor(components));
    components.day = -27;
    CHECK(!raisesFor(components));
    components = interval(0, 0, 0);
    components.weekOfYear = 1;
    components.day = -7;
    CHECK(raisesFor(components));
    components.day = -6;
    CHECK(!raisesFor(components));
}

static void testEquality(void) {
    CHECK([notification(nil, @"t") isEqual: notification(nil, @"t")]);
    CHECK([notification(nil, @"t") hash] == [notification(nil, @"t") hash]);
    CHECK(![notification(@"i", @"t") isEqual: notification(@"i", @"u")]);
    CHECK(![notification(@"i", @"t") isEqual: notification(@"j", @"t")]);
    CHECK(![notification(@"i", @"t") isEqual: notification(nil, @"t")]);
    CHECK(![notification(@"i", @"t") isEqual: @"t"]);

    // Each of these counts
    for (int field = 0; field < 12; field++) {
        NSUserNotification *n = notification(@"i", @"t");
        switch (field) {
            case 0: n.subtitle = @"x"; break;
            case 1: n.informativeText = @"x"; break;
            case 2: n.actionButtonTitle = @"x"; break;
            case 3: n.otherButtonTitle = @"x"; break;
            case 4: n.soundName = @"x"; break;
            case 5: n.deliveryDate = [NSDate date]; break;
            case 6: n.deliveryTimeZone = [NSTimeZone timeZoneWithName: @"UTC"]; break;
            case 7: n.deliveryRepeatInterval = interval(1, 0, 0); break;
            case 8: n.responsePlaceholder = @"x"; break;
            case 9: n.additionalActions = [NSArray arrayWithObject: [NSUserNotificationAction actionWithIdentifier: @"q" title: @"w"]]; break;
            case 10: n.hasActionButton = NO; break;
            case 11: n.hasReplyButton = YES; break;
        }
        if ([n isEqual: notification(@"i", @"t")]) {
            failures++;
            printf("FAIL equal in spite of field %d\n", field);
        }
    }

    NSUserNotification *a = notification(@"i", @"t");
    a.userInfo = [NSDictionary dictionaryWithObject: @"v" forKey: @"k"];
    CHECK(![a isEqual: notification(@"i", @"t")]);
    a.contentImage = image();
    a.responsePlaceholder = @"p";
    a.deliveryTimeZone = [NSTimeZone timeZoneWithName: @"UTC"];
    a.deliveryRepeatInterval = interval(0, 5, 0);
    a.additionalActions = [NSArray arrayWithObject: [NSUserNotificationAction actionWithIdentifier: @"q" title: @"w"]];
    NSUserNotification *b = [[a copy] autorelease];
    CHECK([a isEqual: b] && [a hash] == [b hash]);
    CHECK(b.contentImage != nil && [b.responsePlaceholder isEqualToString: @"p"]);
    CHECK(b.deliveryTimeZone != nil && b.deliveryRepeatInterval.minute == 5);
    b.contentImage = nil; // does not count
    CHECK([a isEqual: b]);
    b.responsePlaceholder = @"other";
    CHECK(![a isEqual: b]);

    a.deliveryDate = [NSDate dateWithTimeIntervalSinceReferenceDate: 1000];
    NSError *error = nil;
    NSData *archive = [NSKeyedArchiver archivedDataWithRootObject: a requiringSecureCoding: YES error: &error];
    NSUserNotification *c = [NSKeyedUnarchiver unarchivedObjectOfClass: [NSUserNotification class] fromData: archive error: &error];
    CHECK([a isEqual: c]);
    CHECK(c.contentImage != nil && [c.userInfo isEqual: a.userInfo]);
}

int main(void) {
    @autoreleasepool {
        testProperties();
        testRepeatIntervals();
        testEquality();
    }
    puts(failures == 0 ? "PASSED" : "FAILED");
    return failures != 0;
}
