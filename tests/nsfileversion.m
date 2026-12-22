// Copyright (C) 2026 Darling Team
//
// Guest test: NSFileVersion adding by copy, listing and removing on Darling's per-user version
// store, and the refused moving and replacing. It works on files in a temporary directory of its
// own and removes the store entries it made.
#import <Foundation/Foundation.h>
#include <fcntl.h>
#include <sys/stat.h>
#include <sys/time.h>
#include <unistd.h>

static int failures;

static void report(const char *name, BOOL ok)
{
    printf("%s: %s\n", ok ? "PASS" : "FAIL", name);
    if (!ok)
        failures++;
}

static void writeText(NSString *path, NSString *text)
{
    [[text dataUsingEncoding:NSUTF8StringEncoding] writeToFile:path atomically:YES];
}

static BOOL holds(NSString *path, NSString *text)
{
    return [[NSData dataWithContentsOfFile:path] isEqual:[text dataUsingEncoding:NSUTF8StringEncoding]];
}

static BOOL raisesOn(NSFileVersion *version, BOOL resolved, BOOL discardable)
{
    @try {
        if (!resolved)
            [version setResolved:NO];
        else
            [version setDiscardable:discardable];
    } @catch (NSException *exception) {
        return YES;
    }
    return NO;
}

static NSURL *fileURL(NSString *path)
{
    return [NSURL fileURLWithPath:path];
}

static NSFileVersion *add(NSString *item, NSString *source, NSError **error)
{
    return [NSFileVersion addVersionOfItemAtURL:fileURL(item) withContentsOfURL:fileURL(source) options:0 error:error];
}

static NSArray *others(NSString *item)
{
    return [NSFileVersion otherVersionsOfItemAtURL:fileURL(item)];
}

// <store>/<item>/<version>/contents/<name>
static NSString *storeOf(NSFileVersion *version)
{
    return [[[[[version URL] path] stringByDeletingLastPathComponent] stringByDeletingLastPathComponent]
        stringByDeletingLastPathComponent];
}

static NSUInteger entries(NSString *directory)
{
    return [[[NSFileManager defaultManager] contentsOfDirectoryAtPath:directory error:NULL] count];
}

static void setModified(NSString *path, int microseconds)
{
    struct timeval times[2] = { { 1000000000, microseconds }, { 1000000000, microseconds } };
    utimes([path fileSystemRepresentation], times);
}

// A file created as another program would, with the given bytes as its name, then listed, added to
// and removed through both spellings. Returns the item's store directory, or nil.
static NSString *checkSpellings(NSString *dir)
{
    NSString *composed = [dir stringByAppendingPathComponent:[NSString stringWithUTF8String:"caf\xc3\xa9.txt"]];
    NSString *decomposed = [dir stringByAppendingPathComponent:[NSString stringWithUTF8String:"cafe\xcc\x81.txt"]];
    int fd = open([composed UTF8String], O_WRONLY | O_CREAT | O_EXCL, 0600);
    BOOL made = fd >= 0 && write(fd, "one", 3) == 3;
    close(fd);
    NSFileVersion *current = [NSFileVersion currentVersionOfItemAtURL:fileURL(composed)];
    report("a precomposed name is found", made && current != nil && [current modificationDate] != nil
        && [[NSFileVersion currentVersionOfItemAtURL:fileURL(decomposed)] isEqual:current]);
    NSFileVersion *version = add(composed, composed, NULL);
    report("add under a precomposed name", version != nil && holds([[version URL] path], @"one"));
    if (version == nil)
        return nil;
    NSString *store = storeOf(version);
    NSArray *expected = [NSArray arrayWithObject:version];
    report("both spellings list the same versions", [others(composed) isEqual:expected] && [others(decomposed) isEqual:expected]);
    report("remove under a precomposed name", [version removeAndReturnError:NULL] && [others(decomposed) count] == 0);
    // Leave an empty store directory under the decomposed spelling, then versions under the
    // precomposed one.
    unlink([composed UTF8String]);
    fd = open([decomposed UTF8String], O_WRONLY | O_CREAT | O_EXCL, 0600);
    close(fd);
    NSFileVersion *other = add(decomposed, decomposed, NULL);
    NSString *emptied = other ? storeOf(other) : nil;
    report("an empty store under the other spelling", [other removeAndReturnError:NULL] && ![emptied isEqual:store]);
    unlink([decomposed UTF8String]);
    fd = open([composed UTF8String], O_WRONLY | O_CREAT | O_EXCL, 0600);
    close(fd);
    report("versions under the precomposed spelling", add(composed, composed, NULL) != nil && entries(store) == 2);
    unlink([composed UTF8String]);
    report("removing others of a deleted precomposed item", [NSFileVersion removeOtherVersionsOfItemAtURL:fileURL(decomposed) error:NULL]
        && entries(store) == 1);
    if (emptied != nil)
        [[NSFileManager defaultManager] removeItemAtPath:emptied error:NULL];
    return store;
}

static BOOL unsupported(NSError *error)
{
    return [[error domain] isEqual:NSCocoaErrorDomain] && [error code] == NSFeatureUnsupportedError;
}

int main(void)
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *dir = [NSTemporaryDirectory() stringByAppendingPathComponent:[[NSUUID UUID] UUIDString]];
    if (![fm createDirectoryAtPath:dir withIntermediateDirectories:NO attributes:nil error:NULL])
        return 2;
    NSString *item = [dir stringByAppendingPathComponent:@"note.txt"];
    NSString *source = [dir stringByAppendingPathComponent:@"draft.txt"];
    NSString *link = [dir stringByAppendingPathComponent:@"link.txt"];
    NSError *error = nil;

    report("no version of a missing item", [NSFileVersion currentVersionOfItemAtURL:fileURL(item)] == nil
        && others(item) == nil);
    report("removing others creates nothing", [NSFileVersion removeOtherVersionsOfItemAtURL:fileURL(item) error:&error]
        && ![fm fileExistsAtPath:item]);
    writeText(item, @"one");
    NSFileVersion *current = [NSFileVersion currentVersionOfItemAtURL:fileURL(item)];
    NSDate *modified = [[fm attributesOfItemAtPath:item error:NULL] fileModificationDate];
    report("current version", current != nil && holds([[current URL] path], @"one")
        && [[current modificationDate] isEqual:modified]);
    report("no other versions yet", [others(item) count] == 0);

    NSFileVersion *first = add(item, item, &error);
    if (first == nil) {
        report("first add", NO);
        [fm removeItemAtPath:dir error:NULL];
        return 1;
    }
    writeText(item, @"two");
    NSString *stored = [[first URL] path];
    report("add keeps the old contents", first != nil && holds(stored, @"one"));
    report("a version has its file's date", [[first modificationDate] isEqual:modified]);
    report("listed", [others(item) isEqual:[NSArray arrayWithObject:first]]);
    NSString *store = storeOf(first);
    struct stat st;
    report("only the owner can enter the store", stat([store fileSystemRepresentation], &st) == 0 && (st.st_mode & 077) == 0);
    report("found by identifier", [[NSFileVersion versionOfItemAtURL:fileURL(item) forPersistentIdentifier:[first persistentIdentifier]] isEqual:first]);
    report("an identifier cannot name a path", [NSFileVersion versionOfItemAtURL:fileURL(item) forPersistentIdentifier:@"../x"] == nil);
    symlink([item fileSystemRepresentation], [link fileSystemRepresentation]);
    report("a link shares the versions", [others(link) count] == 1);

    report("resolved cannot be cleared", raisesOn(first, NO, NO));
    report("current cannot be discardable", raisesOn(current, YES, YES));
    [first setDiscardable:YES];
    report("discardable is kept", [[NSFileVersion versionOfItemAtURL:fileURL(item) forPersistentIdentifier:[first persistentIdentifier]] isDiscardable]);
    report("discardable cannot be cleared", raisesOn(first, YES, NO));

    writeText(source, @"three");
    NSUInteger before = entries(store);
    error = nil;
    report("moving is refused", [NSFileVersion addVersionOfItemAtURL:fileURL(item) withContentsOfURL:fileURL(source)
        options:NSFileVersionAddingByMoving error:&error] == nil && unsupported(error)
        && holds(item, @"two") && holds(source, @"three") && entries(store) == before);
    error = nil;
    report("replacing is refused", [first replaceItemAtURL:fileURL(item) options:0 error:&error] == nil && unsupported(error)
        && holds(item, @"two") && holds(stored, @"one"));
    error = nil;
    report("replacing by moving is refused", [first replaceItemAtURL:fileURL(item) options:NSFileVersionReplacingByMoving
        error:&error] == nil && unsupported(error) && holds(item, @"two") && holds(stored, @"one"));

    report("current version is not removed", ![current removeAndReturnError:NULL] && [fm fileExistsAtPath:item]);
    report("remove", [first removeAndReturnError:&error] && [first URL] == nil && [first modificationDate] == nil
        && [others(item) count] == 0);
    report("remove twice fails", ![first removeAndReturnError:NULL]);

    // Three dates within one second, added out of order, then six equal ones.
    NSFileVersion *dated[3];
    int parts[3] = { 300000, 100000, 200000 };
    for (int i = 0; i < 3; i++) {
        setModified(source, parts[i]);
        dated[i] = add(item, source, &error);
    }
    report("ordered within one second", [others(item) isEqual:[NSArray arrayWithObjects:dated[1], dated[2], dated[0], nil]]);
    // The equal ones share the date of the third, and follow it in the order added.
    NSMutableArray *expected = [NSMutableArray arrayWithObjects:dated[1], dated[2], nil];
    for (int i = 0; i < 6; i++) {
        NSFileVersion *equal = add(item, source, &error);
        if (equal != nil)
            [expected addObject:equal];
    }
    if (dated[0] != nil)
        [expected addObject:dated[0]];
    report("equal dates keep the order added", [expected count] == 9 && [others(item) isEqual:expected]);
    [fm removeItemAtPath:item error:NULL];
    report("removing others of a deleted item", [NSFileVersion removeOtherVersionsOfItemAtURL:fileURL(item) error:&error]
        && ![fm fileExistsAtPath:item] && entries(store) == 1);

    NSString *spelledStore = checkSpellings(dir);

    // A directory package that holds a read-only directory.
    NSString *package = [dir stringByAppendingPathComponent:@"doc.pkg"];
    NSString *locked = [package stringByAppendingPathComponent:@"locked"];
    NSString *inner = [locked stringByAppendingPathComponent:@"body"];
    [fm createDirectoryAtPath:locked withIntermediateDirectories:YES attributes:nil error:NULL];
    writeText(inner, @"body");
    // Root ignores the mode, so these cases would show nothing.
    if (geteuid() != 0)
        chmod([locked fileSystemRepresentation], 0555);
    else
        printf("SKIP: the directory inside the package is read-only (running as root)\n");
    NSFileVersion *copy = add(package, package, &error);
    NSString *copiedInner = [[[copy URL] path] stringByAppendingPathComponent:@"locked/body"];
    report("add a package", copy != nil && holds(copiedInner, @"body") && holds(inner, @"body"));
    NSString *packageStore = storeOf(copy);
    report("remove a package", [copy removeAndReturnError:&error] && entries(packageStore) == 1);
    add(package, package, &error);
    add(package, package, &error);
    report("remove other packages", [NSFileVersion removeOtherVersionsOfItemAtURL:fileURL(package) error:&error]
        && entries(packageStore) == 1 && holds(inner, @"body"));

    // A source that cannot be read in full, unless the test can read anything.
    NSString *broken = [dir stringByAppendingPathComponent:@"broken.pkg"];
    NSString *readable = [broken stringByAppendingPathComponent:@"a"];
    NSString *secret = [broken stringByAppendingPathComponent:@"b"];
    [fm createDirectoryAtPath:broken withIntermediateDirectories:NO attributes:nil error:NULL];
    writeText(readable, @"a");
    writeText(secret, @"b");
    chmod([secret fileSystemRepresentation], 0);
    if (access([secret fileSystemRepresentation], R_OK) != 0) {
        error = nil;
        BOOL refused = add(package, broken, &error) == nil && error != nil;
        chmod([secret fileSystemRepresentation], 0600);
        report("a failed copy leaves nothing behind", refused && entries(packageStore) == 1
            && holds(readable, @"a") && holds(secret, @"b"));
    } else {
        printf("SKIP: a failed copy leaves nothing behind (mode 000 is readable)\n");
    }

    chmod([locked fileSystemRepresentation], 0755);
    [fm removeItemAtPath:store error:NULL];
    [fm removeItemAtPath:packageStore error:NULL];
    [fm removeItemAtPath:spelledStore error:NULL];
    [fm removeItemAtPath:dir error:NULL];
    [pool drain];
    printf("%s\n", failures ? "FAIL" : "PASS");
    return failures != 0;
}
