# NSMutableIndexSet range removal keeps ranges ascending

Build `nsindexset-remove-range-split.m` as a non-ARC Objective-C executable
linked to Foundation. Removing a range from the middle of a range (single-range
and multi-range sets) must leave the lower and higher pieces in ascending order:
`{0..9}` minus `{3..5}` enumerates `0 1 2 6 7 8 9`, and
`indexGreaterThanIndex:2` is 6.

Expected marker: `PASS: NSMutableIndexSet remove-range split keeps ascending order`.
