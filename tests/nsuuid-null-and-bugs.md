# nsuuid-null-and-bugs

Guest test for `src/NSUUID.m` fixes:

- Strict 36-character RFC 4122 validation in `initWithUUIDString:` (rejects `nil`, empty, wrong length, misplaced dashes, non-hex).
- Case-insensitive parsing and uppercase `UUIDString` round-trip.
- `NULL` guards in `initWithUUIDBytes:`, `getUUIDBytes:`, and `dealloc`.
- Base `NSUUID` `-isEqual:`/`-hash` consistency with `__NSConcreteUUID`.
- Subclass preservation in `-copyWithZone:`.
- Keyed coding round-trip.
