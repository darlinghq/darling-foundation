# NSURL placeholder allocation and bug fixes

Guest test: `tests/nsurl-placeholder-and-bugs.m`
Host test: `tests/nsurl-host/run.sh`

Covers:
- `_NSPlaceholderURL` singleton returned by `+[NSURL allocWithZone:]` so `NSURL` factories avoid throwing away a `CFURLCreateWithString(CFSTR(""))` on every allocation.
- Removing duplicate shadowing `URLByAppendingPathComponent:` methods in `NSURL (NSURL)` and using `[self _cfurl]` with `NULL` guards in `NSURL (NSURLPathUtilities)`.
- Single-pass O(N) stack normalization in `-standardizedURL` with a zero-alloc fast path when no `.` or `..` segments exist (fixing `/a/./../b`, `/../a`, relative `../a`, `a/../../b`, and OOM cleanup).
- Non-keyed `-encodeWithCoder:` always encoding `relativeString` even when `baseURL != nil`.
- `-isEqual:` rejecting non-`NSURL` objects and guarding `NULL` `_cfurl`, plus `NULL`/`nil` guards across `hash`, `path`, `absoluteString`, `_freeClients`, `_clientsCreatingIfNecessary:`, `initFileURLWithFileSystemRepresentation:`, `initWithString:relativeToURL:`, `initWithScheme:host:path:`, `fileSystemRepresentation`, `URLByStandardizingPath`, and `URLByResolvingSymlinksInPath`.
