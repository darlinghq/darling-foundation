# runloop-race-and-bugs

Guest test for `NSRunLoop` fixes in `src/NSRunLoop.m`:

- `acceptInputForMode:beforeDate:` passes a relative timeout instead of `timeIntervalSinceReferenceDate`.
- `limitDateForMode:` returns `[NSDate distantFuture]` when a mode has sources but no timers.
- `addTimer:nil` is a no-op rather than dereferencing `NULL`.
- `performSelector:withObject:afterDelay:inModes:` with `nil` or empty `modes` does not leak target/argument.
- `NSRunLoop -performSelector:target:argument:order:modes:` targets `self` rather than `[NSRunLoop currentRunLoop]`.
- Duplicate `addPort:forMode:` schedules once; `removePort:forMode:` calls `removeFromRunLoop:`; port invalidation cleans up without calling `removeFromRunLoop:`.
- `performInModes:block:` ignores `nil` blocks and empty `modes`.
