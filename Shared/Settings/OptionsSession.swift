import Foundation

/// Pure session rules. Controllers explicitly persist and publish each result.
struct OptionsSession {
    private(set) var opening: SaverSettings
    var current: SaverSettings
    init(_ value: SaverSettings) { opening = value; current = value }
    var isDirty: Bool { current != opening }
    mutating func reset() { current = SaverSettings() }
    mutating func revert() { current = opening }
    mutating func commit() { opening = current }
}

enum ConfigurationSeed {
    static let invalidMessage = "Invalid seed. Enter a whole number from 0 to 18446744073709551615."
    static func parse(_ value: String) -> UInt64? {
        let text = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, text.utf8.allSatisfy({ (48...57).contains($0) }) else { return nil }
        return UInt64(text)
    }
}
