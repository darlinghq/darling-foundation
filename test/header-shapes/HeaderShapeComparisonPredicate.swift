// swiftc -typecheck against the built Darling SDK; must pass after the header change.
import Foundation
import ObjectiveC

func comparisonShapes(_ l: NSExpression, _ r: NSExpression) {
    // nested Modifier, Operator and Options with Apple's case names
    let direct: NSComparisonPredicate.Modifier = .direct
    let ops: [NSComparisonPredicate.Operator] = [
        .lessThan, .lessThanOrEqualTo, .greaterThan, .greaterThanOrEqualTo, .equalTo, .notEqualTo,
        .matches, .like, .beginsWith, .endsWith, .in, .customSelector, .contains, .between,
    ]
    let options: NSComparisonPredicate.Options = [.caseInsensitive, .diacriticInsensitive, .normalized, .localeSensitive]

    // the designated initializer is non-failable and options defaults to []
    let defaulted = NSComparisonPredicate(leftExpression: l, rightExpression: r, modifier: direct, type: .equalTo)
    let full = NSComparisonPredicate(leftExpression: l, rightExpression: r, modifier: .any, type: .like, options: options)
    let selector = NSComparisonPredicate(leftExpression: l, rightExpression: r, customSelector: #selector(NSString.isEqual(_:)))
    // A failable (init? / init!) initializer does not convert to this non-optional function type.
    let make: (NSExpression, NSExpression, NSComparisonPredicate.Modifier, NSComparisonPredicate.Operator, NSComparisonPredicate.Options) -> NSComparisonPredicate = NSComparisonPredicate.init(leftExpression:rightExpression:modifier:type:options:)

    // properties
    let type: NSComparisonPredicate.Operator = full.predicateOperatorType
    let modifier: NSComparisonPredicate.Modifier = full.comparisonPredicateModifier
    let opts: NSComparisonPredicate.Options = full.options
    let left: NSExpression = full.leftExpression
    let right: NSExpression = full.rightExpression
    let sel: Selector? = selector.customSelector
    _ = (ops, defaulted, make, type, modifier, opts, left, right, sel)
}
