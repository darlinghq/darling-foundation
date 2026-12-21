// swiftc -typecheck against the built Darling SDK; must pass after the header change.
import Foundation

func expressionShapes(_ e: NSExpression, _ p: NSPredicate) {
    // nested ExpressionType with Apple's case names
    if e.expressionType == .evaluatedObject { _ = 0 }
    let kind: NSExpression.ExpressionType = .keyPath
    let conditional: NSExpression.ExpressionType = .conditional

    // properties, not methods
    let constantValue: Any? = e.constantValue
    let keyPath: String = e.keyPath
    let function: String = e.function
    let variable: String = e.variable
    let operand: NSExpression = e.operand
    let arguments: [NSExpression]? = e.arguments
    let collection: Any = e.collection
    let predicate: NSPredicate = e.predicate
    let trueExpression: NSExpression = e.trueExpression
    let falseExpression: NSExpression = e.falseExpression
    let leftExpression: NSExpression = e.leftExpression
    let rightExpression: NSExpression = e.rightExpression

    // factories import as non-failable initializers
    let made: NSExpression = NSExpression(forConditional: p, trueExpression: e, falseExpression: e)
    let nilConstant = NSExpression(forConstantValue: nil)
    let value: Any? = e.expressionValue(with: nil, context: nil)
    _ = (kind, conditional, constantValue, keyPath, function, variable, operand, arguments, collection,
         predicate, trueExpression, falseExpression, leftExpression, rightExpression, made, nilConstant, value)
}
