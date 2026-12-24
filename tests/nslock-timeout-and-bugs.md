# nslock-timeout-and-bugs

Guest test for `src/NSLock.m` fixes:

- `NSLock` uncontended `lockBeforeDate:` fast path and contended backoff timeout.
- `NSRecursiveLock` unbalanced `unlock` does not underflow `_locks`.
- `NSCondition` `waitUntilDate:` returns `NO` for `nil`, past, and `NaN` deadlines; uninitialized `NSCondition` release does not destroy uninitialized pthread objects. (`distantFuture` clamping and re-entrant `NSConditionLock -description` from `unlockCheck` are verified by `tests/nslock-host`.)
- `NSConditionLock` condition transitions and `description` state.
