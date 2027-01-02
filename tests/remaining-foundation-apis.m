/*
 * Copyright (C) 2027 Lubos Dolezel
 *
 * Darling is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 */
#import <Foundation/Foundation.h>
#include <assert.h>

#pragma clang diagnostic ignored "-Wunguarded-availability"

static void checkText(void)
{
    NSMutableArray *alternatives = [NSMutableArray arrayWithObject:@"color"];
    NSTextCheckingResult *result = [NSTextCheckingResult correctionCheckingResultWithRange:NSMakeRange(4, 6)
        replacementString:@"colour" alternativeStrings:alternatives];
    [alternatives addObject:@"colours"];
    NSTextCheckingResult *adjusted = [result resultByAdjustingRangesWithOffset:-4];
    assert(NSEqualRanges([adjusted range], NSMakeRange(0, 6)));
    assert([[adjusted alternativeStrings] isEqual:[NSArray arrayWithObject:@"color"]]);
    assert([[adjusted replacementString] isEqualToString:@"colour"]);
    assert([[NSTextCheckingResult spellCheckingResultWithRange:NSMakeRange(0, 0)] alternativeStrings] == nil);
    NSData *archive = [NSKeyedArchiver archivedDataWithRootObject:result requiringSecureCoding:YES error:NULL];
    NSTextCheckingResult *decoded = [NSKeyedUnarchiver unarchivedObjectOfClass:[NSTextCheckingResult class] fromData:archive error:NULL];
    assert([[decoded alternativeStrings] isEqual:[result alternativeStrings]]);
}

static void checkFiles(void)
{
    NSFileManager *manager = [NSFileManager defaultManager];
    NSString *dir = [NSTemporaryDirectory() stringByAppendingPathComponent:[[NSUUID UUID] UUIDString]];
    assert([manager createDirectoryAtPath:dir withIntermediateDirectories:NO attributes:nil error:NULL]);
    @try {
        NSString *path = [dir stringByAppendingPathComponent:@"entry"];
        NSData *bytes = [@"file contents" dataUsingEncoding:NSUTF8StringEncoding];
        assert([bytes writeToFile:path atomically:YES]);
        NSURL *url = [NSURL fileURLWithPath:path];
        NSFileVersion *version = [NSFileVersion currentVersionOfItemAtURL:url];
        assert([version hasLocalContents]);

        NSMetadataItem *item = [[[NSMetadataItem alloc] initWithURL:url] autorelease];
        assert([[item valueForAttribute:NSMetadataItemFSNameKey] isEqual:@"entry"]);
        NSMetadataQuery *query = [[[NSMetadataQuery alloc] init] autorelease];
        NSArray *items = [NSArray arrayWithObject:url];
        [query setSearchItems:items];
        assert([[query searchItems] isEqual:items]);
        [query setOperationQueue:[NSOperationQueue mainQueue]];
        assert([query operationQueue] == [NSOperationQueue mainQueue]);

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
        NSFileWrapper *wrapper = [[[NSFileWrapper alloc] initDirectoryWithFileWrappers:nil] autorelease];
        NSString *entry = [wrapper addFileWithPath:path];
        assert(entry != nil);
        assert([wrapper addFileWithPath:[dir stringByAppendingPathComponent:@"missing"]] == nil);
        NSString *link = [wrapper addSymbolicLinkWithDestination:@"entry" preferredFilename:@"link"];
        assert([[[wrapper fileWrappers] objectForKey:link] isSymbolicLink]);
        assert([[url resourceDataUsingCache:NO] isEqual:bytes]);
#pragma clang diagnostic pop

        NSData *archive = [NSKeyedArchiver archivedDataWithRootObject:wrapper requiringSecureCoding:NO error:NULL];
        NSFileWrapper *decoded = [NSKeyedUnarchiver unarchiveTopLevelObjectWithData:archive error:NULL];
        assert([[[[decoded fileWrappers] objectForKey:entry] regularFileContents] isEqual:bytes]);
        // quirk: an archived wrapper comes back with its preferred name only
        NSFileWrapper *file = [[[NSFileWrapper alloc] initWithURL:url options:0 error:NULL] autorelease];
        [file setPreferredFilename:@"preferred"];
        archive = [NSKeyedArchiver archivedDataWithRootObject:file requiringSecureCoding:NO error:NULL];
        decoded = [NSKeyedUnarchiver unarchiveTopLevelObjectWithData:archive error:NULL];
        assert([file filename] != nil && [decoded filename] == nil && [[decoded preferredFilename] isEqual:@"preferred"]);

        NSFileWrapper *root = [[[NSFileWrapper alloc] initWithSerializedRepresentation:[file serializedRepresentation]] autorelease];
        assert([root filename] == nil && [[root preferredFilename] isEqual:@"preferred"]);

        // quirk: the path counts and not the scheme; nil for a file that does not exist
        assert([[[NSMetadataItem alloc] initWithURL:[NSURL URLWithString:@"http://127.0.0.1/"]] autorelease] != nil);
        assert([[[NSMetadataItem alloc] initWithURL:[NSURL URLWithString:@"http://127.0.0.1/missing"]] autorelease] == nil);
        assert([[[NSMetadataItem alloc] initWithURL:[NSURL fileURLWithPath:[dir stringByAppendingPathComponent:@"missing"]]] autorelease] == nil);
    }
    @finally {
        assert([manager removeItemAtPath:dir error:NULL]);
    }
}

static void checkXML(void)
{
    NSXMLNode *element = [NSXMLNode elementWithName:@"item"];
    [element setURI:@"urn:items"];
    assert([[element URI] isEqualToString:@"urn:items"]);
    [element setURI:nil];
    assert([element URI] == nil);

    // quirk: the name keeps its prefix, and no namespace is declared in the text
    NSXMLDocument *document = [[[NSXMLDocument alloc] initWithXMLString:@"<a:root xmlns:a=\"urn:a\"><a:leaf/></a:root>" options:0 error:NULL] autorelease];
    NSString *before = [document XMLString];
    NSXMLNode *leaf = [[document rootElement] childAtIndex:0];
    assert([[leaf URI] isEqual:@"urn:a"]);
    [leaf setURI:@"urn:b"];
    assert([[leaf URI] isEqual:@"urn:b"] && [[leaf name] isEqual:@"a:leaf"] && [[document XMLString] isEqual:before]);
    assert([[[[leaf copy] autorelease] URI] isEqual:@"urn:b"]);
    assert([[[document rootElement] URI] isEqual:@"urn:a"]);
}

static void checkConnection(void)
{
    NSConnection *connection = [[[NSConnection alloc] init] autorelease];
    assert([NSConnection currentConversation] == nil);
    assert([[connection localObjects] count] == 0);
    assert([[connection remoteObjects] count] == 0);
    // quirk: the names of the counters
    NSDictionary *statistics = [connection statistics];
    NSString *names[] = { @"NSConnectionRequestsSent", @"NSConnectionRepliesReceived", @"NSConnectionRequestsReceived", @"NSConnectionRepliesSent" };
    for (int i = 0; i < 4; i++)
        assert([[statistics objectForKey:names[i]] integerValue] == 0 && [statistics objectForKey:names[i]] != nil);
    [connection invalidate];
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    // quirk: not documented
    assert([[NSSocketPortNameServer sharedInstance] defaultNameServerPortNumber] == 2454);
#pragma clang diagnostic pop
}

#ifdef DARLING
// Kept and not enforced, so the program runs; macOS 26 kills one that does not meet the requirement.
static void checkLaunchRequirement(void)
{
    NSTask *task = [[[NSTask alloc] init] autorelease];
    NSData *requirement = [NSData dataWithBytes:"abc" length:3];
    [task setLaunchRequirementData:requirement];
    assert([[task launchRequirementData] isEqual:requirement]);
    [task setExecutableURL:[NSURL fileURLWithPath:@"/usr/bin/true"]];
    assert([task launchAndReturnError:NULL]);
    [task waitUntilExit];
    assert([task terminationStatus] == 0);
}
#endif

int main(void)
{
    @autoreleasepool {
        checkText();
        checkFiles();
        checkXML();
        checkConnection();
#ifdef DARLING
        checkLaunchRequirement();
#endif
    }
    return 0;
}
