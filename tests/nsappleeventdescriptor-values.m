// Copyright (C) 2026 Darling Team
//
// Guest test: NSAppleEventDescriptor doubles, dates, URLs, bundle identifiers, process identifiers and
// -isRecordDescriptor, and -sendEventWithOptions:timeout:error:.
#import <Foundation/Foundation.h>
#include <unistd.h>

static int failures;

static void report(const char *name, BOOL ok)
{
    printf("%s: %s\n", ok ? "PASS" : "FAIL", name);
    if (!ok)
        failures++;
}

static NSString *code(DescType t)
{
    char c[5] = { (char)(t >> 24), (char)(t >> 16), (char)(t >> 8), (char)t, 0 };
    return [NSString stringWithUTF8String:c];
}

int main(void)
{
    @autoreleasepool {
        NSAppleEventDescriptor *d = [NSAppleEventDescriptor descriptorWithDouble:2.5];
        report("double descriptor type and value", [code([d descriptorType]) isEqualToString:@"doub"] && [d doubleValue] == 2.5);
        report("int32 coerces to double", [[NSAppleEventDescriptor descriptorWithInt32:7] doubleValue] == 7.0);
        report("boolean coerces to double", [[NSAppleEventDescriptor descriptorWithBoolean:YES] doubleValue] == 1.0);
        report("a string has no double value", [[NSAppleEventDescriptor descriptorWithString:@"x"] doubleValue] == 0);

        report("descriptorWithDate:nil returns nil", [NSAppleEventDescriptor descriptorWithDate:nil] == nil);
        report("descriptorWithFileURL:nil returns nil", [NSAppleEventDescriptor descriptorWithFileURL:nil] == nil);
        report("descriptorWithApplicationURL:nil returns nil", [NSAppleEventDescriptor descriptorWithApplicationURL:nil] == nil);
        report("descriptorWithBundleIdentifier:nil returns nil", [NSAppleEventDescriptor descriptorWithBundleIdentifier:nil] == nil);

        NSTimeZone *savedTZ = [NSTimeZone defaultTimeZone];
        [NSTimeZone setDefaultTimeZone:[NSTimeZone timeZoneWithName:@"UTC"]];
        NSDate *date = [NSDate dateWithTimeIntervalSince1970:1709127910];
        NSAppleEventDescriptor *dd = [NSAppleEventDescriptor descriptorWithDate:date];
        report("date descriptor type", [code([dd descriptorType]) isEqualToString:@"ldt "]);
        report("date round trip in UTC", [[dd dateValue] timeIntervalSince1970] == 1709127910);
        int64_t raw;
        memcpy(&raw, [[dd data] bytes], sizeof(raw));
        report("the date is seconds since 1904 in local time", raw == 1709127910LL + 2082844800LL + [[NSTimeZone localTimeZone] secondsFromGMTForDate:date]);
        report("a number has no date value", [[NSAppleEventDescriptor descriptorWithDouble:1] dateValue] == nil);

        NSTimeZone *ny = [NSTimeZone timeZoneWithName:@"America/New_York"];
        if (ny != nil)
        {
            [NSTimeZone setDefaultTimeZone:ny];
            // 2024-03-10 10:30:00 UTC = 06:30 EDT (after spring-forward)
            NSDate *springAfter = [NSDate dateWithTimeIntervalSince1970:1710066600];
            NSAppleEventDescriptor *springDesc = [NSAppleEventDescriptor descriptorWithDate:springAfter];
            report("non-UTC DST spring-forward round trip", [[springDesc dateValue] timeIntervalSince1970] == 1710066600);
            // 2024-11-03 07:30:00 UTC = 02:30 EST (after fall-back; single-step offset guess fails here)
            NSDate *fallAfter = [NSDate dateWithTimeIntervalSince1970:1730619000];
            NSAppleEventDescriptor *fallDesc = [NSAppleEventDescriptor descriptorWithDate:fallAfter];
            report("non-UTC DST fall-back round trip", [[fallDesc dateValue] timeIntervalSince1970] == 1730619000);
        }
        [NSTimeZone setDefaultTimeZone:savedTZ];

        NSURL *file = [NSURL fileURLWithPath:@"/tmp/a b.txt"];
        NSAppleEventDescriptor *fd = [NSAppleEventDescriptor descriptorWithFileURL:file];
        report("file URL descriptor", [code([fd descriptorType]) isEqualToString:@"furl"] && [[fd fileURLValue] isEqual:file]);
        NSAppleEventDescriptor *singleList = [NSAppleEventDescriptor listDescriptor];
        [singleList insertDescriptor:fd atIndex:1];
        report("single-item list coerces to fileURLValue", [[singleList fileURLValue] isEqual:file]);
        report("a non-file descriptor has no file URL", [[NSAppleEventDescriptor descriptorWithDouble:1] fileURLValue] == nil);

        NSAppleEventDescriptor *ad = [NSAppleEventDescriptor descriptorWithApplicationURL:[NSURL fileURLWithPath:@"/Applications/Thing.app"]];
        report("application URL descriptor", [code([ad descriptorType]) isEqualToString:@"aprl"]);
        NSAppleEventDescriptor *bd = [NSAppleEventDescriptor descriptorWithBundleIdentifier:@"com.example.app"];
        report("bundle identifier descriptor", [code([bd descriptorType]) isEqualToString:@"bund"] && [[bd data] isEqualToData:[@"com.example.app" dataUsingEncoding:NSUTF8StringEncoding]]);
        NSAppleEventDescriptor *pd = [NSAppleEventDescriptor descriptorWithProcessIdentifier:1234];
        pid_t pid = 0;
        memcpy(&pid, [[pd data] bytes], sizeof(pid));
        report("process identifier descriptor", [code([pd descriptorType]) isEqualToString:@"kpid"] && pid == 1234);
        NSAppleEventDescriptor *cp = [NSAppleEventDescriptor currentProcessDescriptor];
        report("current process descriptor", [code([cp descriptorType]) isEqualToString:@"psn "] && [[cp data] length] == 8);

        NSAppleEventDescriptor *coercedRec = [[NSAppleEventDescriptor recordDescriptor] coerceToDescriptorType:'obj '];
        report("record descriptor and AECheckIsRecord",
            [[NSAppleEventDescriptor recordDescriptor] isRecordDescriptor] &&
            [coercedRec isRecordDescriptor] &&
            ![[NSAppleEventDescriptor listDescriptor] isRecordDescriptor] &&
            ![d isRecordDescriptor]);

        NSError *err = nil;
        report("sending non-event fails via AESendMessage",
            [d sendEventWithOptions:NSAppleEventSendDefaultOptions timeout:1 error:&err] == nil &&
            [[err domain] isEqualToString:NSOSStatusErrorDomain] &&
            [err code] != 0);

        NSError *selfErr = nil;
        NSAppleEventDescriptor *selfTarget = [NSAppleEventDescriptor descriptorWithProcessIdentifier:getpid()];
        NSAppleEventDescriptor *ev = [NSAppleEventDescriptor appleEventWithEventClass:'misc' eventID:'test' targetDescriptor:selfTarget returnID:kAutoGenerateReturnID transactionID:kAnyTransactionID];
        report("sending unhandled event to self reports errAEEventNotHandled",
            [ev sendEventWithOptions:NSAppleEventSendDefaultOptions timeout:1 error:&selfErr] == nil &&
            [[selfErr domain] isEqualToString:NSOSStatusErrorDomain] &&
            [selfErr code] == errAEEventNotHandled);
    }
    printf("%s\n", failures ? "FAIL" : "PASS");
    return failures != 0;
}
