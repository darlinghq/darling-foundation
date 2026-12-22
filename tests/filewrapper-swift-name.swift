import Foundation

func expect(_ condition: Bool, _ message: String) {
    if !condition {
        print("FAIL: \(message)")
        exit(1)
    }
}

// NSFileWrapper and its options import under the names macOS gives them: FileDocument in OpenSwiftUI spells them so.
let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
let reading: FileWrapper.ReadingOptions = [.immediate, .withoutMapping]
let writing: FileWrapper.WritingOptions = [.atomic, .withNameUpdating]
let bytes = Data("text".utf8)

let wrapper: FileWrapper = FileWrapper(regularFileWithContents: bytes)
try wrapper.write(to: file, options: writing, originalContentsURL: nil)
let read = try FileWrapper(url: file, options: reading)
expect(read.isRegularFile && read.regularFileContents() == bytes, "the written file reads back")
try FileManager.default.removeItem(at: file)
print("PASS")
