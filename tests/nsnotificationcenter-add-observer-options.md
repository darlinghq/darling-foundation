# NSNotificationCenter _addObserver:selector:name:object:options:

Build nsnotificationcenter-add-observer-options.m against Foundation (manual retain/release) and run it under Darling. Covers:

- `NSNotificationCenter` responds to `_addObserver:selector:name:object:options:`.
- Registration with `options:0` delivers matching name/object notifications and filters mismatched name or object.
- Removal via `removeObserver:` stops further deliveries.
- Wildcard registration (`name:nil`, `object:nil`, `options:0`) delivers all notifications until removed.
- Passing `observer:nil` is a safe no-op.
- Non-zero `options` does not raise and removes cleanly (non-zero option bit semantics are unprobed on macOS).
- The observer is not retained by the notification center, deallocates cleanly, and subsequent posts do not crash.

Expected pass marker: `PASS_NOTIF_ADD_OBSERVER_OPTIONS`.
