# nsindexpath-oob-and-bugs

Guest test for `src/NSIndexPath.m` fixes:

- `indexAtPosition:` returns `NSNotFound` for `position >= _length` (empty and boundary).
- `initWithIndexes:length:` rejects `NULL` with `length > 0` and overflowing lengths.
- `getIndexes:NULL` is a safe no-op.
- `indexPathByAddingIndex:` and `indexPathByRemovingLastIndex` preserve subclasses.
- `compare:`, `isEqual:`, and `hash` work on exact and subclass `NSIndexPath` instances.
- Keyed coding round-trips multi-byte varints including `NSUIntegerMax`.
