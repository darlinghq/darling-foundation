# KVO observes the members of a collection crossed by a key path

Build kvo-nested-collection-members.m against Foundation and run it under Darling. An owner holds an NSArray and an NSSet of members, and the test observes `items.name` and `tags.name`, changes a member's `name`, then removes the observer.

Baseline: `addObserver:forKeyPath:` raises from `-[NSArray addObserver:forKeyPath:options:context:]` (or the NSSet equivalent) and the test prints FAIL lines; candidate: PASS.

Not run here: the test needs a Darling prefix, and this change was checked with `clang -fsyntax-only` only. Members added to the collection after the observer was registered are not observed, and removing the observer after the collection lost a member that was observed raises for that member; the collection is not tracked after registration.
