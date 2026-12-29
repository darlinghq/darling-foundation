# NSOperationQueue overcommitsOperations

Tests the private `NSOperationQueue` SPI selectors `-overcommitsOperations` and `-setOvercommitsOperations:`:

- Verifies both selectors are implemented with exact `BOOL` getter/setter ObjC method signatures (fails on unmodified `Foundation` where both selectors are absent).
- Verifies default `YES` (`GUESS`: unprobed on macOS), toggling `NO`/`YES`, non-zero `BOOL` normalization, per-queue isolation, execution of queued operations after setting `NO`, and concurrent reads/writes.
- Does not expose the private selectors in public `include/Foundation/NSOperation.h`.
