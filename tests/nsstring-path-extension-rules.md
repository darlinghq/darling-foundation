# When a path has an extension

`nsstring-path-extension-rules.m` checks `pathExtension` and `stringByDeletingPathExtension` for names with dots, spaces, slashes at
the end and signs that change the direction of text, as plain strings and as `NSPathStore2`.

A slash at the end does not count. There is no extension if the part after the last dot is empty or has a space or such a sign, or
if the part before that dot is empty, `.` or `..`. Before the change, `"a.b/"` had no extension, `"a.b c"` had one, and
`"/x/.a"` had the extension `a`.

Prints `PASS`. Passes on macOS 26.7.3.
