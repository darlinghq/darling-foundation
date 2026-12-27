import Foundation

// localizedDescription, failure reason and recovery suggestion of Cocoa errors seen from Swift (CocoaError, an NSError
// bridged to Error, POSIXError). The texts are Darling's own, so this checks that Swift gets the ones NSError has, and
// what they are about. Build it on a Mac with
//   swiftc -target x86_64-apple-macosx10.15 -o cocoaerror-descriptions-swift cocoaerror-descriptions-swift.swift
// and run it in the guest with DYLD_FORCE_FLAT_NAMESPACE=1 (the guest's libswiftFoundation looks up
// NSCocoaErrorDomain in CoreFoundation, where it is private).
var failures = 0
func check(_ ok: Bool, _ what: String) {
    if !ok { print("FAIL \(what)"); failures += 1 }
}
func plain(_ code: Int, _ userInfo: [String: Any]? = nil) -> NSError {
    return NSError(domain: NSCocoaErrorDomain, code: code, userInfo: userInfo)
}

let unknown = CocoaError(.fileReadUnknown)
check(!unknown.localizedDescription.isEmpty && !unknown.localizedDescription.contains("256"), "256 has a description")
check(unknown.localizedDescription == plain(256).localizedDescription, "256 is described like the NSError")
check((unknown as NSError).localizedFailureReason == nil, "256 has no failure reason")

let path = "/tmp/no such folder/example.txt"
let noFile = CocoaError(.fileReadNoSuchFile, userInfo: [NSFilePathErrorKey: path])
check(noFile.localizedDescription.contains("example.txt"), "260 names the file")
check(noFile.localizedDescription == plain(260, [NSFilePathErrorKey: path]).localizedDescription, "260 is described like the NSError")
check((noFile as NSError).localizedFailureReason?.isEmpty == false, "260 has a failure reason")
check((CocoaError(.fileWriteNoPermission) as NSError).localizedRecoverySuggestion?.isEmpty == false, "513 has a recovery suggestion")

let bridged: Error = plain(256)
check(bridged.localizedDescription == unknown.localizedDescription, "a bridged NSError")

let posix = POSIXError(.ENOENT)
check(posix.localizedDescription == NSError(domain: NSPOSIXErrorDomain, code: 2, userInfo: nil).localizedDescription, "POSIXError")
check(plain(265).localizedDescription.contains("265"), "a code without a text shows its number")

print(failures == 0 ? "PASS" : "FAIL (\(failures))")
exit(failures == 0 ? 0 : 1)
