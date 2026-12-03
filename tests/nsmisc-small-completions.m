// Copyright (C) 2026 Darling Team
//
// Guest test: Small public methods of NSScanner, NSIndexPath, NSMutableData, NSCoder, NSStream and others.
#import <Foundation/Foundation.h>
#import <string.h>
static int fails, checks;
#define CK(c, ...) do { checks++; if (!(c)) { fails++; printf("FAIL line %d: ", __LINE__); printf(__VA_ARGS__); printf("\n"); } } while (0)

@interface TestPolicyCoder : NSCoder {
    NSDecodingFailurePolicy _policy;
    NSData *_bytes;
}
@property (nonatomic, assign) NSDecodingFailurePolicy policy;
@property (nonatomic, retain) NSData *bytes;
@end

@implementation TestPolicyCoder
@synthesize policy = _policy, bytes = _bytes;
- (void)dealloc { [_bytes release]; [super dealloc]; }
- (NSDecodingFailurePolicy)decodingFailurePolicy { return _policy; }
- (void *)decodeBytesWithReturnedLength:(NSUInteger *)len {
    if (len) *len = [_bytes length];
    return (void *)[_bytes bytes];
}
@end

int main(void)
{
    setvbuf(stdout, NULL, _IONBF, 0);
    @autoreleasepool {
        NSFileManager *fm = [NSFileManager defaultManager];
        // NSScanner
        NSScanner *sc = [NSScanner scannerWithString:@"  0x1.8p3 rest"];
        double hd = 0;
        CK([sc scanHexDouble:&hd] && hd == 12.0 && [sc scanLocation] == 9, "scanHexDouble %f loc %lu", hd, (unsigned long)[sc scanLocation]);
        float hf = 0; sc = [NSScanner scannerWithString:@"1p4"];
        CK(![sc scanHexFloat:&hf] && [sc scanLocation] == 0, "scanHexFloat rejects unprefixed float");
        sc = [NSScanner scannerWithString:@"-0X1.8p2"];
        CK([sc scanHexFloat:&hf] && hf == -6.0f, "scanHexFloat signed uppercase prefix %f", hf);
        NSMutableString *longHex = [NSMutableString stringWithString:@"0x1."];
        for (int i = 0; i < 150; i++)
            [longHex appendString:@"0"];
        [longHex appendString:@"p4"];
        sc = [NSScanner scannerWithString:longHex];
        CK([sc scanHexDouble:&hd] && hd == 16.0 && [sc scanLocation] == [longHex length], "scanHexDouble handles >128 chars");
        sc = [NSScanner scannerWithString:@"zz"];
        CK(![sc scanHexDouble:&hd] && [sc scanLocation] == 0, "scanHexDouble rejects non-numbers");
        sc = [NSScanner scannerWithString:@"0x.8"];
        CK(![sc scanHexDouble:&hd] && [sc scanLocation] == 0, "scanHexDouble needs a digit after the prefix");

        // NSIndexPath, NSMutableData, NSOrthography
        NSUInteger idx[] = {4, 5, 6, 7};
        NSIndexPath *ip = [NSIndexPath indexPathWithIndexes:idx length:4];
        NSUInteger got[2] = {0, 0};
        [ip getIndexes:got range:NSMakeRange(1, 2)];
        CK(got[0] == 5 && got[1] == 6, "getIndexes:range:");
        BOOL rangeRaised = NO;
        @try { [ip getIndexes:got range:NSMakeRange(3, 2)]; } @catch (NSException *e) { rangeRaised = [[e name] isEqualToString:NSRangeException]; }
        CK(rangeRaised, "getIndexes:range: out of bounds raises NSRangeException");
        BOOL overflowRaised = NO;
        @try { [ip getIndexes:got range:NSMakeRange(NSUIntegerMax, 2)]; } @catch (NSException *e) { overflowRaised = [[e name] isEqualToString:NSRangeException]; }
        CK(overflowRaised, "getIndexes:range: overflow raises NSRangeException");

        NSMutableData *md = [NSMutableData dataWithData:[@"compress me compress me compress me compress me" dataUsingEncoding:NSUTF8StringEncoding]];
        NSData *orig = [[md copy] autorelease];
        CK([md compressUsingAlgorithm:NSDataCompressionAlgorithmLZFSE error:NULL] && [md length] != [orig length], "compressUsingAlgorithm");
        CK([md decompressUsingAlgorithm:NSDataCompressionAlgorithmLZFSE error:NULL] && [md isEqualToData:orig], "decompressUsingAlgorithm round trip");

        CK([NSOrthography defaultOrthographyForLanguage:nil] == nil, "defaultOrthographyForLanguage:nil returns nil");
        NSOrthography *o = [NSOrthography defaultOrthographyForLanguage:@"ru_RU"];
        CK([[o dominantScript] isEqualToString:@"Cyrl"] && [[o languageMap][@"Cyrl"] containsObject:@"ru_RU"], "defaultOrthographyForLanguage:ru_RU");
        o = [NSOrthography defaultOrthographyForLanguage:@"zh-Hant"];
        CK([[o dominantScript] isEqualToString:@"Hant"], "defaultOrthographyForLanguage:zh-Hant");
        // quirk: orthography scripts follow the observed table, a region does not change the script
        o = [NSOrthography defaultOrthographyForLanguage:@"zh_TW"];
        CK([[o dominantScript] isEqualToString:@"Hans"], "quirk: orthography scripts: zh_TW is Hans");
        o = [NSOrthography defaultOrthographyForLanguage:@"sr"];
        CK([[o dominantScript] isEqualToString:@"Latn"], "quirk: orthography scripts: sr is Latn");
        o = [NSOrthography defaultOrthographyForLanguage:@"sr-Cyrl"];
        CK([[o dominantScript] isEqualToString:@"Cyrl"], "quirk: orthography scripts: sr-Cyrl is Cyrl");
        o = [NSOrthography defaultOrthographyForLanguage:@"pa"];
        CK([[o dominantScript] isEqualToString:@"Arab"], "quirk: orthography scripts: pa is Arab");
        o = [NSOrthography defaultOrthographyForLanguage:@"bo"];
        CK([[o dominantScript] isEqualToString:@"Tibt"], "quirk: orthography scripts: bo is Tibt");
        o = [NSOrthography defaultOrthographyForLanguage:@"zh-Hans"];
        CK([[o dominantScript] isEqualToString:@"Hans"], "defaultOrthographyForLanguage:zh-Hans");

        // NSFileManager
        __block NSInteger code = 0;
        [fm unmountVolumeAtURL:[NSURL fileURLWithPath:@"/nonexistent"] options:0 completionHandler:^(NSError *e) { code = [e code]; }];
        CK(code == NSFeatureUnsupportedError, "unmountVolumeAtURL reports unsupported (%ld)", (long)code);
        [fm unmountVolumeAtURL:[NSURL fileURLWithPath:@"/nonexistent"] options:0 completionHandler:nil];
        [fm fetchLatestRemoteVersionOfItemAtURL:[NSURL fileURLWithPath:@"/nonexistent"] completionHandler:nil];
        [fm getFileProviderServicesForItemAtURL:[NSURL fileURLWithPath:@"/nonexistent"] completionHandler:nil];
        [fm pauseSyncForUbiquitousItemAtURL:[NSURL fileURLWithPath:@"/nonexistent"] completionHandler:nil];
        [fm resumeSyncForUbiquitousItemAtURL:[NSURL fileURLWithPath:@"/nonexistent"] withBehavior:0 completionHandler:nil];
        [fm uploadLocalVersionOfUbiquitousItemAtURL:[NSURL fileURLWithPath:@"/nonexistent"] withConflictResolutionPolicy:0 completionHandler:nil];
        CK(YES, "NSFileManager nil completionHandlers do not crash");

        // NSCoder
        NSKeyedArchiver *ar = [[[NSKeyedArchiver alloc] initRequiringSecureCoding:NO] autorelease];
        CK([ar decodingFailurePolicy] == NSDecodingFailurePolicyRaiseException && [ar error] == nil, "coder defaults");
        [ar encodeBytes:(const uint8_t *)"abcd" length:4 forKey:@"b"];
        NSDictionary *plist = @{@"k": @[@"v1", @"v2", @"\u03B1\u2603"], @"d": [@"raw" dataUsingEncoding:NSUTF8StringEncoding]};
        [ar encodePropertyList:plist];
        [ar finishEncoding];
        NSKeyedUnarchiver *un = [[[NSKeyedUnarchiver alloc] initForReadingFromData:[ar encodedData] error:NULL] autorelease];
        [un setDecodingFailurePolicy:NSDecodingFailurePolicySetErrorAndReturn];
        [un setRequiresSecureCoding:NO]; // allowed only before the first decode
        CK([un decodeBytesForKey:@"b" minimumLength:4] != NULL && [un error] == nil, "decodeBytesForKey:minimumLength: long enough");
        CK([un decodeBytesForKey:@"b" minimumLength:100] == NULL && [un error] != nil, "decodeBytesForKey:minimumLength: too short sets the error");
        CK([[un decodePropertyList] isEqual:plist], "encodePropertyList/decodePropertyList round trip");

        TestPolicyCoder *raiseCoder = [[[TestPolicyCoder alloc] init] autorelease];
        [raiseCoder setPolicy:NSDecodingFailurePolicyRaiseException];
        [raiseCoder setBytes:[@"abcd" dataUsingEncoding:NSUTF8StringEncoding]];
        void *rawBytes = [raiseCoder decodeBytesWithMinimumLength:4];
        CK(rawBytes != NULL && memcmp(rawBytes, "abcd", 4) == 0, "decodeBytesWithMinimumLength: long enough");
        BOOL coderRaised = NO;
        @try { [raiseCoder decodeBytesWithMinimumLength:10]; }
        @catch (NSException *e) { coderRaised = [[e name] isEqualToString:NSInvalidUnarchiveOperationException]; }
        CK(coderRaised && [raiseCoder error] == nil, "failWithError: under RaiseException raises and keeps error nil");

        TestPolicyCoder *errCoder = [[[TestPolicyCoder alloc] init] autorelease];
        [errCoder setPolicy:NSDecodingFailurePolicySetErrorAndReturn];
        [errCoder setBytes:[@"abcd" dataUsingEncoding:NSUTF8StringEncoding]];
        CK([errCoder decodeBytesWithMinimumLength:10] == NULL && [errCoder error] != nil, "decodeBytesWithMinimumLength: under SetErrorAndReturn sets error");

        // NSStream
        NSInputStream *hostIn = nil;
        NSOutputStream *hostOut = nil;
        [NSStream getStreamsToHostWithName:@"localhost" port:80 inputStream:&hostIn outputStream:&hostOut];
        CK(hostIn != nil && hostOut != nil, "getStreamsToHostWithName returns a stream pair");
        {
            NSInputStream *in = nil; NSOutputStream *out = nil;
            [NSStream getBoundStreamsWithBufferSize:64 inputStream:&in outputStream:&out];
            CK(in != nil && out != nil, "bound streams");
            [in open]; [out open];
            NSInteger w = [out write:(const uint8_t *)"ping" maxLength:4];
            uint8_t rb[8] = {0};
            NSInteger r = [in read:rb maxLength:8];
            CK(w == 4 && r == 4 && memcmp(rb, "ping", 4) == 0, "bound streams carry data (%ld/%ld)", (long)w, (long)r);
        }
        printf("%s: %d checks, %d failures\n%s\n", "nsmisc-small-completions", checks, fails, fails ? "FAIL" : "PASS");
    }
    return fails != 0;
}
