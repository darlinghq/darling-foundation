import Foundation

// Descriptions and userInfo of the errors of Foundation's file APIs, seen from Swift.
var failures = 0
func expect(_ got: String?, _ want: String?, _ what: String) {
    if got != want { print("FAIL \(what): got \(got ?? "nil"), expected \(want ?? "nil")"); failures += 1 }
}
// The text is Foundation's own: it has to name the file.
func expectName(_ got: String, _ name: String, _ what: String) {
    if !got.contains(name) { print("FAIL \(what): got \(got)"); failures += 1 }
}
let missing = "/nonexistent-swift-test/example.txt"

do { _ = try String(contentsOfFile: missing, encoding: .utf8); print("FAIL no error"); failures += 1 }
catch {
    let n = error as NSError
    expect(n.domain, NSCocoaErrorDomain, "String(contentsOfFile:) domain")
    expect(String(n.code), "260", "String(contentsOfFile:) code")
    expect(n.userInfo[NSLocalizedDescriptionKey] as? String, nil, "String(contentsOfFile:) has no NSLocalizedDescription")
    expectName(error.localizedDescription, "example.txt", "String(contentsOfFile:) description")
}
do { _ = try Data(contentsOf: URL(fileURLWithPath: missing)); print("FAIL no error"); failures += 1 }
catch {
    expect((error as NSError).userInfo[NSLocalizedDescriptionKey] as? String, nil, "Data(contentsOf:) has no NSLocalizedDescription")
    expectName(error.localizedDescription, "example.txt", "Data(contentsOf:) description")
}
do { _ = try FileManager.default.contentsOfDirectory(atPath: "/nonexistent-swift-test"); print("FAIL no error"); failures += 1 }
catch {
    expect((error as NSError).domain, NSCocoaErrorDomain, "contentsOfDirectory domain")
    expectName(error.localizedDescription, "nonexistent-swift-test", "contentsOfDirectory description")
}
print(failures == 0 ? "PASS" : "FAIL (\(failures))")
exit(failures == 0 ? 0 : 1)
