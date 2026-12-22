// swiftc -typecheck against the built Darling SDK; must pass after the header changes.
// Exercises the Swift shapes of NSExpression, NSComparisonPredicate and NSCompoundPredicate that
// the Foundation overlay's NSPredicate conversion code uses.
import Foundation

func shapes(_ e: NSExpression, _ other: NSExpression, _ p: NSPredicate) {
    // NSExpression: factories are non-failable initializers
    let constant = NSExpression(forConstantValue: 1)
    let constantNil = NSExpression(forConstantValue: nil)
    let evaluated = NSExpression.expressionForEvaluatedObject()
    let variable = NSExpression(forVariable: "x")
    let keyPath = NSExpression(forKeyPath: "a.b")
    let function = NSExpression(forFunction: "sum:", arguments: [e])
    let target = NSExpression(forFunction: e, selectorName: "valueForKeyPath:", arguments: [other])
    let aggregate = NSExpression(forAggregate: [e, other])
    let conditional = NSExpression(forConditional: p, trueExpression: e, falseExpression: other)
    let subquery = NSExpression(forSubquery: e, usingIteratorVariable: "v", predicate: p)
    let union = NSExpression(forUnionSet: e, with: other)
    _ = [constant, constantNil, evaluated, variable, keyPath, function, target, aggregate, conditional, subquery, union]

    // NSExpression: properties and the nested ExpressionType
    if e.expressionType == .evaluatedObject { _ = 0 }
    let kind: NSExpression.ExpressionType = .keyPath
    switch e.expressionType {
    case .constantValue, .evaluatedObject, .variable, .keyPath, .function, .unionSet, .intersectSet,
         .minusSet, .subquery, .aggregate, .block, .conditional:
        break
    @unknown default:
        break
    }
    let cv: Any? = e.constantValue
    let kp: String = e.keyPath
    let fn: String = e.function
    let vr: String = e.variable
    let op: NSExpression = e.operand
    let args: [NSExpression]? = e.arguments
    let coll: Any = e.collection
    let pr: NSPredicate = e.predicate
    let te: NSExpression = e.`true`
    let fe: NSExpression = e.`false`
    let le: NSExpression = e.left
    let re: NSExpression = e.right
    let value: Any? = e.expressionValue(with: nil, context: nil)
    _ = (kind, cv, kp, fn, vr, op, args, coll, pr, te, fe, le, re, value)

    // NSComparisonPredicate: nested Modifier, Operator and Options; non-failable initializers
    let modifier: NSComparisonPredicate.Modifier = .direct
    let all: [NSComparisonPredicate.Operator] = [
        .lessThan, .lessThanOrEqualTo, .greaterThan, .greaterThanOrEqualTo, .equalTo, .notEqualTo,
        .matches, .like, .beginsWith, .endsWith, .in, .customSelector, .contains, .between,
    ]
    let options: NSComparisonPredicate.Options = [.caseInsensitive, .diacriticInsensitive, .normalized]
    let _ = UInt(NSLocaleSensitivePredicateOption)   // swift-foundation: Options(rawValue: UInt(NSLocaleSensitivePredicateOption))
    for type in all {
        let cmp = NSComparisonPredicate(leftExpression: e, rightExpression: other, modifier: modifier, type: type)
        let cmpOptions = NSComparisonPredicate(leftExpression: e, rightExpression: other, modifier: modifier, type: type, options: options)
        let predicate: NSPredicate = cmp
        _ = (predicate, cmpOptions)
    }
    let cmp = NSComparisonPredicate(leftExpression: e, rightExpression: other, modifier: .all, type: .equalTo)
    let _: NSComparisonPredicate.Operator = cmp.predicateOperatorType
    let _: NSComparisonPredicate.Modifier = cmp.comparisonPredicateModifier
    let _: NSComparisonPredicate.Options = cmp.options
    let _: NSExpression = cmp.leftExpression
    let _: NSExpression = cmp.rightExpression

    // NSCompoundPredicate: the three Apple convenience initializers and the nested LogicalType
    let and: NSPredicate = NSCompoundPredicate(andPredicateWithSubpredicates: [p, p])
    let or: NSPredicate = NSCompoundPredicate(orPredicateWithSubpredicates: [p])
    let not: NSPredicate = NSCompoundPredicate(notPredicateWithSubpredicate: p)
    let typed = NSCompoundPredicate(type: .and, subpredicates: [p])
    let _: NSCompoundPredicate.LogicalType = typed.compoundPredicateType
    _ = (and, or, not, NSCompoundPredicate.LogicalType.or, NSCompoundPredicate.LogicalType.not)
}
