import Foundation

func expect(_ condition: Bool, _ message: String) {
    if !condition {
        print("FAIL: \(message)")
        exit(1)
    }
}

// The formatter classes import under the names macOS gives them: OpenSwiftUI configures all of these from the environment.
let energy = EnergyFormatter()
let length = LengthFormatter()
let mass = MassFormatter()
let interval = DateIntervalFormatter()

expect((energy as Formatter) === energy && (length as Formatter) === length && (mass as Formatter) === mass &&
       (interval as Formatter) === interval, "all four are Formatters")

// The properties OpenSwiftUI sets.
interval.locale = Locale(identifier: "en_US_POSIX")
interval.calendar = Calendar(identifier: .gregorian)
interval.timeZone = TimeZone(identifier: "UTC")
interval.dateStyle = .short
expect(interval.dateStyle == .short, "DateIntervalFormatter.Style")
length.isForPersonHeightUse = true
expect(length.isForPersonHeightUse, "LengthFormatter.isForPersonHeightUse")
print("PASS")
