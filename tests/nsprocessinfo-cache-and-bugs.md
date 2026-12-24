# NSProcessInfo caching and bug fixes

Guest test: `tests/nsprocessinfo-cache-and-bugs.m`
Host test: `tests/nsprocessinfo-host/run.sh`

Covers:
- `-environment` guarding `NULL` `_NSGetEnviron()`, avoiding per-entry `strndup`/`free`, skipping invalid UTF-8 entries instead of crashing, and returning an immutable `NSDictionary`.
- `-arguments` thread-safe `CF_ONCE` caching into an immutable `NSArray` with Latin-1 fallback for non-UTF-8 argv entries and zero copies on repeated calls.
- `-hostName` thread-safe `CF_ONCE` caching with explicit NUL termination of `hname[MAXHOSTNAMELEN - 1]`.
- `-processName` / `-setProcessName:` protected by a private `pthread_mutex_t`, eliminating leaks and double `[self arguments]` calls, preserving caller-set names (immutable copy), and recomputing default on `setProcessName:nil`.
- `-globallyUniqueString` guarding `CFUUIDCreate` / `CFUUIDCreateString` `NULL` returns.
- `-operatingSystem` replacing GNU statement-expression `HAS_PREFIX` with case-insensitive `strncasecmp` (fixing `"Darwin"` -> `NSMACHOperatingSystem`) and caching once.
- `-processorCount` (cached) and `-activeProcessorCount` (live) guarding `<= 0` sysctl returns.
- `-systemUptime` caching `mach_timebase_info` once.
