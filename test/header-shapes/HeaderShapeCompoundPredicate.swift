// swiftc -typecheck against the built Darling SDK; must pass after the header change.
import Foundation

func compoundShapes(_ p: NSPredicate, _ q: NSPredicate) {
    // Apple's convenience initializers, non-failable
    let and: NSCompoundPredicate = NSCompoundPredicate(andPredicateWithSubpredicates: [p, q])
    let or: NSCompoundPredicate = NSCompoundPredicate(orPredicateWithSubpredicates: [p, q])
    let not: NSCompoundPredicate = NSCompoundPredicate(notPredicateWithSubpredicate: p)
    // nested LogicalType, derived initializer and properties
    let typed = NSCompoundPredicate(type: .or, subpredicates: [p])
    let type: NSCompoundPredicate.LogicalType = typed.compoundPredicateType
    let subs: [NSPredicate] = typed.subpredicates
    _ = (and, or, not, NSCompoundPredicate.LogicalType.and, NSCompoundPredicate.LogicalType.not, type, subs)
}
