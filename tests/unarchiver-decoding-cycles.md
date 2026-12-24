# unarchiver-decoding-cycles

Regression test for `-[NSKeyedUnarchiver _allowDecodingCyclesInSecureMode]`.

Verifies both binary (`NSPropertyListBinaryFormat_v1_0`) and XML
(`NSPropertyListXMLFormat_v1_0`) archives:

1. A 2-node cyclic graph (`a -> b -> a`) decoded with `initForReadingFromData:error:`
   (secure coding on) without calling `_allowDecodingCyclesInSecureMode` fails
   with `nil`, `NSCocoaErrorDomain` / `NSCoderReadCorruptError` (4864), and the
   cycle-rejection `NSDebugDescriptionErrorKey`.
2. The same cyclic graph succeeds when `_allowDecodingCyclesInSecureMode` is
   called before decoding, preserving object identity (`decodedA.peer.peer == decodedA`).
3. A self-cycle (`a.peer = a`) is rejected without opt-in and preserved with opt-in.
4. `NSDecodingFailurePolicyRaiseException` (`initForReadingWithData:` +
   `setRequiresSecureCoding:YES`) throws `NSInvalidUnarchiveOperationException`
   with the cycle-rejection reason.
5. `_allowDecodingCyclesInSecureMode` still rejects disallowed classes.
6. Non-secure decoding (`requiresSecureCoding = NO`) continues to allow cycles
   without calling the selector.
7. A non-cyclic shared DAG (`[left, right]` sharing `leaf`) continues to decode
   successfully in secure mode without calling the selector.
