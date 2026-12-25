# NSOperation performance and bug fixes

Guest test: `tests/nsoperation-perf-and-bugs.m`
Host test: `tests/nsoperation-host/run.sh`

Covers:
- Removing the 6 ms artificial delay (`dispatch_after` / `usleep(6000)`) on finished operation cleanup and skipping background dispatches for standalone operations without queues or inverse dependents (host).
- Lazy-allocating `_dependencies`, `_inverse_dependencies`, and removing eager `_dependencyLock`, while destroying `_waitlock`, `_waitcondition`, and `_completionBlock` in `_NSOperationInternal -dealloc` (host).
- Balancing `willChangeValueForKey:@"isReady"`/`didChangeValueForKey:@"isReady"` in `-cancel` (host + guest), fixing the `@"depedencies"` KVO typo to `@"dependencies"` (host + guest), guarding `nil`/`self` in `addDependency:` and `nil` plus sole-ref lifetime in `removeDependency:` (host; guest checks `addDependency:` `nil`/`self`), serializing dependency mutations under `_NSOperationLock`, restoring `isReady` synchronously on finish and in `removeDependency:` (host), and exception-safe `@try/@finally` transition/release in `-start` (host).
- Thread-safe `CF_ONCE` `+[NSOperationQueue mainQueue]` singleton (host + guest), updating `_maxConcurrentOperationCount` before scheduling (host), O(N) sorted fast path and `-fno-blocks` fix in `_sortPendingOperations` (host), signed priority multiplication fix (host + guest), `Block_release` outside `_NSOperationLock` (code-verified; host tests replace/clear leak balance), `#if !DARLING_NO_LIBDISPATCH` ivar guards (host `-fno-blocks -DDARLING_NO_LIBDISPATCH=1`), and stack/heap-buffered exception-safe `NSBlockOperation -main` (host).

Validation status:
- Verified on host in standard (`-O2 -fblocks`), UBSan (`-O1 -g -fsanitize=undefined -fno-sanitize-recover=all -fblocks`), and `-fno-blocks` modes, plus baseline check against `a3a4c390f`.
- Guest test `tests/nsoperation-perf-and-bugs.m` has not yet been run inside a Darling guest.
