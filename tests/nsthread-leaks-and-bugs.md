# NSThread leaks, races, and bug fixes

Guest test: `tests/nsthread-leaks-and-bugs.m`
Host test: `tests/nsthread-host/run.sh`

Covers:
- Releasing `_performers` in `-dealloc`.
- Passing `object:thread` in `NSThreadWillExitNotification`.
- `+sleepForTimeInterval:` using a `nanosleep` loop handling `EINTR`, ignoring `<= 0` and `NaN`, and clamping overflow.
- `+callStackReturnAddresses` / `+callStackSymbols` guarding `count <= 1`, `NULL` `backtrace_symbols`, and `NULL` `CFNumberCreate`.
- `-threadPriority` guarding `min == max` (no `NaN`) and `-_setThreadPriority:` rejecting `NaN` and fixing `(int)p * range` truncation.
- `-setName:` / `-name` protected by a private `pthread_mutex_t`, safe on `nil`, copying mutable inputs, and using a 64-byte buffer.
- `-start` passing `&_attr` to `pthread_create`, restoring state and raising on failure, atomically posting `NSWillBecomeMultiThreadedNotification` once, and atomic `_state` accessors.
- `-main` executing `_target`/`_selector` even when `__BLOCKS__` is disabled.
- Caching the default common run-loop modes array via `CF_ONCE`, guarding `thr == nil`, empty `modes`, `rl == NULL`, and `source == NULL` against deadlocks.
- `_NSThreadSharedInstance` guarding `nil` / unknown class names and re-checking under lock to avoid concurrent overwrite UAF.
