// swiftc -typecheck against the built Darling SDK with the Foundation overlay.
// Fails while the accessors are methods; type(of:) pins which are optional.
import Foundation

func check(_ error: NSError) {
    let _: String.Type = type(of: error.domain)
    let _: Int.Type = type(of: error.code)
    let _: [String: Any].Type = type(of: error.userInfo)
    let _: String.Type = type(of: error.localizedDescription)
    let _: String?.Type = type(of: error.localizedFailureReason)
    let _: String?.Type = type(of: error.localizedRecoverySuggestion)
    let _: [String]?.Type = type(of: error.localizedRecoveryOptions)
    let _: Any?.Type = type(of: error.recoveryAttempter)
    let _: String?.Type = type(of: error.helpAnchor)
}
