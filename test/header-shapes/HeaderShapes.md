# Foundation header shape tests

The .m files build with the other tests (ENABLE_TESTS) and print
PASS/FAIL. The .swift files are `swiftc -typecheck` snippets against the
built SDK; they are not wired into CMake.

Only the .swift files distinguish baseline from fix; the .m files
guard that the ObjC call syntax keeps compiling (and that ObjC dot
syntax on zero-arg methods already worked before).

- SecureCoding.swift: `LoadingToken: NSSecureCoding` needs
  `supportsSecureCoding` as a class property. Baseline: does not
  conform. The .m also covers `LoadingToken.supportsSecureCoding`.
- KeyedArchiver.swift, AttributedString.swift: the initializers must be
  `nonnull instancetype` so Swift imports them as non-failable. Baseline
  (`id` / unannotated): inferred type is Optional and the member
  accesses fail to typecheck.
- Expression.swift: NSExpression's accessors are readonly properties
  (`e.keyPath`, `e.left`, not `e.keyPath()`), `expressionType`
  is `NSExpression.ExpressionType` with Apple's case names, and the
  factories are non-failable initializers. Baseline: methods,
  `NSExpressionType`, `.NSEvaluatedObjectExpressionType`. The .m covers
  message and dot syntax on the properties.
- ComparisonPredicate.swift: `NSComparisonPredicate.Modifier/.Operator/.Options`
  nest the C enums with Apple's case names; the initializers are
  `instancetype` inside the header's NS_ASSUME_NONNULL region, which is
  what makes them non-failable (`options` defaults to `[]`), and
  the accessors are properties. The `make` line binds the initializer to
  a non-optional function type, which fails for `init?`/`init!`.
- CompoundPredicate.swift: the `and`/`or`/`not` factories import as
  `NSCompoundPredicate(andPredicateWithSubpredicates:)` etc. (they return
  `NSCompoundPredicate *`, with SwiftNames in the apinotes) and
  `NSCompoundPredicateType` nests as `NSCompoundPredicate.LogicalType`.
- PredicateConversion.swift: one client for every shape the NSPredicate
  conversion uses (NSExpression, NSComparisonPredicate,
  NSCompoundPredicate); empty diagnostics once all three headers are done.
- SortDescriptor.swift: `key`, `selector`, `ascending` and `comparator`
  must be readonly properties so Swift reads them without call syntax.
  Baseline (plain methods): `sd.key` etc. are method references and the
  typed bindings fail to typecheck. The SortDescriptorProperties test
  checks the properties at runtime with `class_getProperty`.

The NSNumber accessor-as-property change lives on
fix/foundation-nsnumber-accessor-properties and must land together with
a darling-swift Foundation overlay change dropping the `()` on
`doubleValue()` and siblings.
