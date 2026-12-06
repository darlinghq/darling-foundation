# KVO of a key path that crosses a to-many relationship mutated in place

Build kvo-nested-path-in-place-removal.m (manual reference counting) against Foundation and run it under Darling. An owner keeps its members in one mutable array and has the to-many accessors; the test observes `items.name`, mutates the array through `-mutableArrayValueForKey:` (the proxy is fetched after the observer was added, for each mutation) and checks which members are still observed, then removes the observer and releases the members (a member released with an observer still registered is only logged).

Baseline: a member that left the array keeps its implicit observer (the test prints FAIL lines); candidate: PASS.
