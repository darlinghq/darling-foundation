/*
 * Copyright (C) 2026 Cristian Magherusan-Stanciu
 * SPDX-License-Identifier: GPL-3.0-or-later
 */
// Host test harness for lazy NSFileAttributes extracted from src/NSFileAttributes.m.
#include "nsfileattributes-lazy-host-mock.h"
#include "fileattrs-cut.inc"

struct race_ctx {
    NSFileAttributes *attrs;
    NSUInteger count;
};

static void *race_worker(void *arg)
{
    struct race_ctx *ctx = (struct race_ctx *)arg;
    ctx->count = [ctx->attrs count];
    return NULL;
}

static void init_keys(void)
{
    NSFileType = [NSString stringWithUTF8String:"NSFileType"];
    NSFileTypeRegular = [NSString stringWithUTF8String:"NSFileTypeRegular"];
    NSFileTypeDirectory = [NSString stringWithUTF8String:"NSFileTypeDirectory"];
    NSFileTypeSymbolicLink = [NSString stringWithUTF8String:"NSFileTypeSymbolicLink"];
    NSFileTypeSocket = [NSString stringWithUTF8String:"NSFileTypeSocket"];
    NSFileTypeBlockSpecial = [NSString stringWithUTF8String:"NSFileTypeBlockSpecial"];
    NSFileTypeCharacterSpecial = [NSString stringWithUTF8String:"NSFileTypeCharacterSpecial"];
    NSFileTypeUnknown = [NSString stringWithUTF8String:"NSFileTypeUnknown"];
    NSFileSize = [NSString stringWithUTF8String:"NSFileSize"];
    NSFileCreationDate = [NSString stringWithUTF8String:"NSFileCreationDate"];
    NSFileModificationDate = [NSString stringWithUTF8String:"NSFileModificationDate"];
    NSFileDeviceIdentifier = [NSString stringWithUTF8String:"NSFileDeviceIdentifier"];
    NSFileSystemNumber = [NSString stringWithUTF8String:"NSFileSystemNumber"];
    NSFileSystemFileNumber = [NSString stringWithUTF8String:"NSFileSystemFileNumber"];
    NSFileOwnerAccountID = [NSString stringWithUTF8String:"NSFileOwnerAccountID"];
    NSFileOwnerAccountName = [NSString stringWithUTF8String:"NSFileOwnerAccountName"];
    NSFileGroupOwnerAccountID = [NSString stringWithUTF8String:"NSFileGroupOwnerAccountID"];
    NSFileGroupOwnerAccountName = [NSString stringWithUTF8String:"NSFileGroupOwnerAccountName"];
    NSFilePosixPermissions = [NSString stringWithUTF8String:"NSFilePosixPermissions"];
}

int main(void)
{
    init_keys();

    struct stat st;
    memset(&st, 0, sizeof(st));
    st.st_dev = 11;
    st.st_ino = 222;
    st.st_mode = S_IFREG | 0644;
    st.st_uid = 501;
    st.st_gid = 20;
    st.st_size = 4096;
    st.st_ctime = 1700000000;
    st.st_ctimespec.tv_nsec = 250000000;
    st.st_mtime = 1700000100;
    st.st_mtimespec.tv_nsec = 500000000;

    g_pw_calls = g_gr_calls = g_pwr_calls = g_grr_calls = 0;
    g_dict_allocs = g_mutable_dict_allocs = g_dict_deallocs = 0;

    NSFileAttributes *attrs = [[NSFileAttributes alloc] initWithStat:&st];
    check("initWithStat does not alloc dict", g_dict_allocs == 0 && g_mutable_dict_allocs == 0);
    check("initWithStat does not call getpw/getgr", g_pw_calls == 0 && g_gr_calls == 0 && g_pwr_calls == 0 && g_grr_calls == 0);

    // Direct getters and all 10 non-NSS objectForKey: lookups stay lazy
    check("fileModificationDate value", [(NSDate *)[attrs fileModificationDate] timeIntervalSince1970] == 1700000100.5);
    check("fileType value", [[attrs fileType] isEqualToString:NSFileTypeRegular]);
    check("objectForKey all 10 stat keys",
        [[attrs objectForKey:NSFileType] isEqual:NSFileTypeRegular] &&
        [(NSNumber *)[attrs objectForKey:NSFileSize] longLongValue] == 4096 &&
        [(NSDate *)[attrs objectForKey:NSFileCreationDate] timeIntervalSince1970] ==
            (NSTimeInterval)(st.st_ctime * NSEC_PER_SEC + st.st_ctimespec.tv_nsec) / (NSTimeInterval)NSEC_PER_SEC &&
        [(NSDate *)[attrs objectForKey:NSFileModificationDate] timeIntervalSince1970] == 1700000100.5 &&
        [(NSNumber *)[attrs objectForKey:NSFileDeviceIdentifier] longLongValue] == 11 &&
        [(NSNumber *)[attrs objectForKey:NSFileSystemNumber] longLongValue] == 222 &&
        [(NSNumber *)[attrs objectForKey:NSFileSystemFileNumber] longLongValue] == 222 &&
        [(NSNumber *)[attrs objectForKey:NSFileOwnerAccountID] longLongValue] == 501 &&
        [(NSNumber *)[attrs objectForKey:NSFileGroupOwnerAccountID] longLongValue] == 20 &&
        [(NSNumber *)[attrs objectForKey:NSFilePosixPermissions] longLongValue] == 0644);
    check("objectForKey copied size", [(NSNumber *)[attrs objectForKey:[NSString stringWithUTF8String:"NSFileSize"]] longLongValue] == 4096);
    check("objectForKey unknown nil", [attrs objectForKey:[NSString stringWithUTF8String:"NoSuchKey"]] == nil);
    check("objectForKey nil", [attrs objectForKey:nil] == nil);
    check("hot getters/lookups still zero dict allocs", g_dict_allocs == 0 && g_mutable_dict_allocs == 0);
    check("hot getters/lookups still zero getpw/getgr", g_pw_calls == 0 && g_gr_calls == 0 && g_pwr_calls == 0 && g_grr_calls == 0);

    // Owner/group values + EINTR + ERANGE retry
    g_pwr_eintr_once = 1;
    g_pwr_erange_injected = 1;
    g_grr_erange_injected = 1;
    check("owner name via objectForKey after EINTR+ERANGE", [[attrs objectForKey:NSFileOwnerAccountName] isEqualToString:[NSString stringWithUTF8String:"user501"]]);
    check("group name via objectForKey after ERANGE", [[attrs objectForKey:NSFileGroupOwnerAccountName] isEqualToString:[NSString stringWithUTF8String:"group20"]]);
    g_pwr_erange_injected = 0;
    g_grr_erange_injected = 0;
    check("ERANGE/EINTR triggered retries", g_pwr_calls >= 3 && g_grr_calls >= 2);

    // Error paths: ERANGE cap, EIO, pw_name == NULL
    g_pwr_calls = 0; g_pwr_always_erange = 1;
    check("ERANGE cap returns nil", [attrs fileOwnerAccountName] == nil && g_pwr_calls == 11);
    g_pwr_always_erange = 0; g_pwr_eio = 1;
    check("EIO returns nil", [attrs fileOwnerAccountName] == nil);
    g_pwr_eio = 0; g_pwr_null_name = 1;
    check("pw_name NULL returns nil", [attrs fileOwnerAccountName] == nil);
    g_pwr_null_name = 0;

    // fileTypeForMode cases
    struct { mode_t m; NSString *exp; } modes[] = {
        { S_IFREG, NSFileTypeRegular }, { S_IFDIR, NSFileTypeDirectory },
        { S_IFLNK, NSFileTypeSymbolicLink }, { S_IFSOCK, NSFileTypeSocket },
        { S_IFBLK, NSFileTypeBlockSpecial }, { S_IFIFO, NSFileTypeCharacterSpecial },
        { S_IFCHR, NSFileTypeUnknown },
    };
    int modes_ok = 1;
    for (size_t i = 0; i < sizeof(modes) / sizeof(modes[0]); i++) {
        struct stat ms = st;
        ms.st_mode = modes[i].m | 0600;
        NSFileAttributes *ma = [[NSFileAttributes alloc] initWithStat:&ms];
        if (![[ma fileType] isEqualToString:modes[i].exp]) modes_ok = 0;
        [ma release];
    }
    check("all fileTypeForMode cases match", modes_ok);

    // Materialization + post-materialization cache hit for owner/group
    g_pwr_calls = 0; g_grr_calls = 0;
    check("count is 12", [attrs count] == 12);
    check("materialized once (no mutable dict)", g_dict_allocs == 1 && g_mutable_dict_allocs == 0);
    int pwr_after = g_pwr_calls, grr_after = g_grr_calls;
    check("cached owner/group getters hit dict",
        [[attrs fileOwnerAccountName] isEqualToString:[NSString stringWithUTF8String:"user501"]] &&
        [[attrs fileGroupOwnerAccountName] isEqualToString:[NSString stringWithUTF8String:"group20"]] &&
        g_pwr_calls == pwr_after && g_grr_calls == grr_after);
    check("post-materialization objectForKey", [(NSNumber *)[attrs objectForKey:NSFileSize] longLongValue] == 4096);

    int enum_count = 0;
    id en = [attrs keyEnumerator];
    while ([en nextObject] != nil) enum_count++;
    check("keyEnumerator yields 12 keys", enum_count == 12);

    NSUInteger h = [attrs hash];
    NSMutableDictionary *plain = [[NSMutableDictionary alloc] init];
    [plain setObject:NSFileTypeRegular forKey:NSFileType];
    [plain setObject:[NSNumber numberWithLongLong:4096] forKey:NSFileSize];
    [plain setObject:[NSDate dateWithTimeIntervalSince1970:(NSTimeInterval)(st.st_ctime * NSEC_PER_SEC + st.st_ctimespec.tv_nsec) / (NSTimeInterval)NSEC_PER_SEC] forKey:NSFileCreationDate];
    [plain setObject:[NSDate dateWithTimeIntervalSince1970:(NSTimeInterval)(st.st_mtime * NSEC_PER_SEC + st.st_mtimespec.tv_nsec) / (NSTimeInterval)NSEC_PER_SEC] forKey:NSFileModificationDate];
    [plain setObject:[NSNumber numberWithUnsignedLongLong:11] forKey:NSFileDeviceIdentifier];
    [plain setObject:[NSNumber numberWithUnsignedLongLong:222] forKey:NSFileSystemNumber];
    [plain setObject:[NSNumber numberWithUnsignedLongLong:222] forKey:NSFileSystemFileNumber];
    [plain setObject:[NSNumber numberWithLong:501] forKey:NSFileOwnerAccountID];
    [plain setObject:[NSString stringWithUTF8String:"user501"] forKey:NSFileOwnerAccountName];
    [plain setObject:[NSNumber numberWithLong:20] forKey:NSFileGroupOwnerAccountID];
    [plain setObject:[NSString stringWithUTF8String:"group20"] forKey:NSFileGroupOwnerAccountName];
    [plain setObject:[NSNumber numberWithInt:0644] forKey:NSFilePosixPermissions];
    check("isEqual plain dictionary", [attrs isEqual:plain]);
    check("hash matches plain dictionary", h == [plain hash]);
    [plain setObject:[NSNumber numberWithInt:9] forKey:NSFileSize];
    check("isEqual false for unequal dict", ![attrs isEqual:plain]);

    NSFileAttributes *same = [[NSFileAttributes alloc] initWithStat:&st];
    struct stat diff_st = st; diff_st.st_size = 1;
    NSFileAttributes *diff = [[NSFileAttributes alloc] initWithStat:&diff_st];
    check("isEqual NSFileAttributes same/diff", [attrs isEqual:same] && ![attrs isEqual:diff]);

    // Non-NSString key matching NSFileSize behaves identically pre- and post-materialization
    FakeKey *fk = [[FakeKey alloc] init];
    fk->_match = NSFileSize;
    check("non-NSString key matches NSFileSize", [(NSNumber *)[same objectForKey:fk] longLongValue] == 4096);

    // Missing uid/gid -> 10 keys, nil owner/group names via getter and objectForKey
    struct stat st2 = st; st2.st_uid = 9999; st2.st_gid = 9999;
    NSFileAttributes *missing = [[NSFileAttributes alloc] initWithStat:&st2];
    check("missing uid/gid returns nil", [missing fileOwnerAccountName] == nil && [missing fileGroupOwnerAccountName] == nil && [missing objectForKey:NSFileOwnerAccountName] == nil && [missing objectForKey:NSFileGroupOwnerAccountName] == nil);
    check("missing uid/gid count is 10", [missing count] == 10);

    // Concurrent CAS contention: 2 threads materialize at once; loser must release its built dict
    g_dict_allocs = 0; g_dict_deallocs = 0;
    NSFileAttributes *raced = [[NSFileAttributes alloc] initWithStat:&st];
    pthread_barrier_init(&g_race_barrier, NULL, 2);
    g_race_barrier_enable = 1;
    struct race_ctx c1 = { raced, 0 }, c2 = { raced, 0 };
    pthread_t t1, t2;
    pthread_create(&t1, NULL, race_worker, &c1);
    pthread_create(&t2, NULL, race_worker, &c2);
    pthread_join(t1, NULL);
    pthread_join(t2, NULL);
    g_race_barrier_enable = 0;
    pthread_barrier_destroy(&g_race_barrier);
    check("concurrent CAS loser released built dict", c1.count == 12 && c2.count == 12 && g_dict_allocs == 2 && g_dict_deallocs == 1);
    [raced release];
    check("dealloc releases winning dict", g_dict_deallocs == 2);

    [attrs release];
    [same release];
    [diff release];
    [missing release];
    return g_failures ? 1 : 0;
}
