// swiftc -typecheck against the built Darling SDK; must pass after the header change.
import Foundation

let sd: NSSortDescriptor = NSSortDescriptor(key: "name", ascending: true)
let k: String? = sd.key
let s: Selector? = sd.selector
let a: Bool = sd.ascending
let r: ComparisonResult = sd.comparator("a", "b")
