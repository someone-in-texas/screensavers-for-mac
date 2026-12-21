import AppKit

/// Capture a value at decision time. A URL alone misses changes to the
/// scaling, fill color, clipping and a replacement file at the same path.
struct WallpaperDesktopImage: Equatable {
    typealias Options = [NSWorkspace.DesktopImageOptionKey: Any]
    let url: URL
    let options: Options
    private let modified: Date?
    private let fileNumber: UInt64?
    private let bytes: Int?

    init(url: URL, options: Options) {
        self.url = url; self.options = options
        let attributes = url.isFileURL ? try? FileManager.default.attributesOfItem(atPath: url.path) : nil
        modified = attributes?[.modificationDate] as? Date
        fileNumber = (attributes?[.systemFileNumber] as? NSNumber)?.uint64Value
        bytes = (attributes?[.size] as? NSNumber)?.intValue
    }

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.url == rhs.url && lhs.modified == rhs.modified && lhs.fileNumber == rhs.fileNumber && lhs.bytes == rhs.bytes
            && NSDictionary(dictionary: lhs.options).isEqual(NSDictionary(dictionary: rhs.options))
    }

    var fileIsUnchanged: Bool { self == Self(url: url, options: options) }
}

protocol WallpaperDesktopAccess {
    func current(display: UInt32) -> WallpaperDesktopImage?
    func set(_ image: WallpaperDesktopImage, display: UInt32) throws
}

struct SystemWallpaperDesktop: WallpaperDesktopAccess {
    static func screen(_ display: UInt32) -> NSScreen? {
        NSScreen.screens.first { WallpaperTransport.displayID($0) == display }
    }
    func current(display: UInt32) -> WallpaperDesktopImage? {
        guard let screen = Self.screen(display), let url = NSWorkspace.shared.desktopImageURL(for: screen), url.isFileURL,
              let file = try? url.resourceValues(forKeys: [.isRegularFileKey, .isReadableKey]),
              file.isRegularFile == true, file.isReadable == true else { return nil }
        return WallpaperDesktopImage(url: url, options: NSWorkspace.shared.desktopImageOptions(for: screen) ?? [:])
    }
    func set(_ image: WallpaperDesktopImage, display: UInt32) throws {
        guard ProcessInfo.processInfo.environment["SCREENSAVERS_DISABLE_WALLPAPER"] != "1" else { throw WallpaperError.desktopUnavailable }
        guard let screen = Self.screen(display) else { throw WallpaperError.displayMissing }
        try NSWorkspace.shared.setDesktopImageURL(image.url, for: screen, options: image.options)
    }
}

enum WallpaperError: LocalizedError {
    case displayMissing, imageFailed, desktopChanged, desktopUnavailable, storageFull, unconfirmed
    var errorDescription: String? {
        switch self {
        case .storageFull: return "Wallpaper storage is full. Use Show Files to remove old images no longer used by any Space."
        case .unconfirmed: return "macOS hasn’t confirmed the new wallpaper. Pairing is off. Check the desktop before retrying."
        case .desktopUnavailable: return "Can’t identify the current wallpaper for restoration. Your desktop is unchanged."
        case .displayMissing: return "The display is no longer connected."
        case .imageFailed: return "The wallpaper image could not be saved."
        case .desktopChanged: return "The wallpaper or Space changed. Pairing has paused to preserve your selection."
        }
    }
}

struct WallpaperRestoreResult {
    var restored = 0
    var preserved = 0
    var unavailable = 0
    var failed = 0
    var summary: String {
        func displays(_ count: Int) -> String { count == 1 ? "one display" : "\(count) displays" }
        var parts: [String] = []
        if restored > 0 { parts.append("Restored wallpaper on \(displays(restored)).") }
        if preserved > 0 { parts.append("Kept the current wallpaper on \(displays(preserved)). Return to the original Space to retry.") }
        if unavailable > 0 { parts.append("Reconnect \(displays(unavailable)) and retry.") }
        if failed > 0 { parts.append("Couldn’t restore \(displays(failed)). Try again.") }
        if parts.isEmpty { return "No previous wallpaper to restore." }
        return parts.joined(separator: " ")
    }
}

/// A display ID identifies hardware, not a Space. Keep restoration records by
/// image as well. Only rotate a spare file during uninterrupted ownership.
final class WallpaperInstallation {
    private struct Record {
        let original: WallpaperDesktopImage
        let installed: WallpaperDesktopImage
    }
    let root: URL
    private let desktop: WallpaperDesktopAccess
    private let byteLimit: Int
    private var records: [UInt32: [URL: Record]] = [:]
    private var active: [UInt32: WallpaperDesktopImage] = [:]
    private var spare: [UInt32: WallpaperDesktopImage] = [:]
    private var baseline: [UInt32: WallpaperDesktopImage] = [:]
    var canRestore: Bool { !records.isEmpty }
    var hasTargets: Bool { !baseline.isEmpty }
    init(root: URL, desktop: WallpaperDesktopAccess, byteLimit: Int = 512 * 1024 * 1024) {
        self.root = root; self.desktop = desktop; self.byteLimit = byteLimit
    }

    func arm(displays: [UInt32]) {
        baseline.removeAll()
        for display in displays {
            if let image = desktop.current(display: display), image.url.isFileURL { baseline[display] = image }
        }
    }

    func isArmed(_ display: UInt32) -> Bool { baseline[display] != nil }
    func confirmed(display: UInt32) -> Bool {
        guard let installed = active[display] else { return false }
        return desktop.current(display: display) == installed
    }

    func interrupt() {
        baseline.removeAll()
        active.removeAll()
        spare.removeAll()
    }

    func target(display: UInt32, automatic: Bool) throws -> WallpaperDesktopImage {
        guard let image = desktop.current(display: display), image.url.isFileURL else { throw WallpaperError.desktopUnavailable }
        if automatic && baseline[display] != image { throw WallpaperError.desktopChanged }
        return image
    }

    /// Never overwrite an image left by another launch or an inactive Space.
    /// Bound total use without guessing which old files macOS still needs.
    private func write(_ data: Data, display: UInt32, reusing slot: WallpaperDesktopImage?) throws -> URL {
        let files = FileManager.default
        try files.createDirectory(at: root, withIntermediateDirectories: true)
        let url = slot?.url ?? root.appendingPathComponent("display-\(display)-\(UUID()).png")
        let existing = try files.contentsOfDirectory(at: root, includingPropertiesForKeys: [.fileSizeKey])
        var remaining = byteLimit - data.count
        for file in existing where file != url && file.pathExtension == "png" {
            remaining -= try file.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
            if remaining < 0 { break }
        }
        guard remaining >= 0 else { throw WallpaperError.storageFull }
        try data.write(to: url, options: .atomic)
        return url
    }

    func apply(_ data: Data, display: UInt32, expecting expected: WallpaperDesktopImage) throws {
        guard desktop.current(display: display) == expected, expected.fileIsUnchanged else { throw WallpaperError.desktopChanged }
        let previous = records[display]?[expected.url].flatMap { $0.installed == expected ? $0 : nil }
        let continuous = previous != nil && active[display] == expected
        let slot = continuous && spare[display]?.fileIsUnchanged == true ? spare[display] : nil
        let url = try write(data, display: display, reusing: slot)
        // AppKit may return the old URL briefly after a successful set. Specify
        // the entire expected selection up front, including the user's fill.
        var options = expected.options
        options[.imageScaling] = NSImageScaling.scaleProportionallyUpOrDown.rawValue
        options[.allowClipping] = false
        let next = WallpaperDesktopImage(url: url, options: options)
        do {
            guard desktop.current(display: display) == expected, expected.fileIsUnchanged else { throw WallpaperError.desktopChanged }
            try desktop.set(next, display: display)
        } catch {
            if slot == nil && next.fileIsUnchanged { try? FileManager.default.removeItem(at: url) }
            throw error
        }
        let original = previous?.original ?? expected
        if continuous { records[display]?.removeValue(forKey: expected.url) }
        records[display, default: [:]][url] = Record(original: original, installed: next)
        spare[display] = continuous ? expected : nil
        active[display] = next
        if isArmed(display) { baseline[display] = next }
    }

    func restore() -> WallpaperRestoreResult {
        interrupt()
        var result = WallpaperRestoreResult()
        for (display, images) in records {
            guard let current = desktop.current(display: display) else { result.unavailable += 1; continue }
            guard let record = images[current.url], current == record.installed, current.fileIsUnchanged else {
                // A different URL may just be another Space. Leave the record
                // intact so the user can return to the original Space and retry.
                result.preserved += 1; continue
            }
            guard record.original.fileIsUnchanged else { result.failed += 1; continue }
            do { try desktop.set(record.original, display: display); result.restored += 1 }
            catch { result.failed += 1; continue }
            records[display]?.removeValue(forKey: current.url)
            if records[display]?.isEmpty == true { records.removeValue(forKey: display) }
        }
        return result
    }
}
