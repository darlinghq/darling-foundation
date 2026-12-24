# nsdata-growth-oob-and-bugs

Guest regression test for `src/NSData.m`:

1. `NSMutableData -setLength:` zeroes newly exposed bytes after `initWithCapacity:`, `appendBytes:`, and shrink-then-grow.
2. Self-aliasing `appendData:`, `appendBytes:`, and `replaceBytesInRange:withBytes:length:` produce exact results without UAF or tail clobbering.
3. `NSData -rangeOfData:options:range:` bounds forward search to `searchRange`, finds backwards matches at index `0`, and raises `NSRangeException` on overflowing `searchRange`.
4. `isEqualToData:nil` returns `NO` for empty and non-empty data; `+dataWithData:nil` returns empty data; `-description` formats empty and multi-byte data.
5. Base64 encode/decode round-trips across line-wrap boundary lengths without overrunning or emitting trailing newlines, and `initWithBase64Encoded{Data,String}:nil` returns `nil`.
6. `NSPurgeableData` copies only `length` bytes on `initWithBytes:` and preserves/zeroes bytes across `setLength:` growth, cross-page growth, and shrink-then-grow.

Expected output: `PASS` and exit status `0`.
