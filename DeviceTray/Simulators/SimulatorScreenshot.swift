import AppKit

/// Builds names such as `DeviceTray 2026-12-02 at 14.05.33.png`.
enum ScreenshotFileName {
    /// Formats `date` in `timeZone`. A `number` above 1 is added before the
    /// extension, for a second screenshot taken in the same second.
    static func name(for date: Date, timeZone: TimeZone = .current, number: Int = 1) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.dateFormat = "yyyy-MM-dd 'at' HH.mm.ss"
        let suffix = number > 1 ? " \(number)" : ""
        return "DeviceTray \(formatter.string(from: date))\(suffix).png"
    }
}

/// The part of the file system the screenshot actions use. Tests replace this with a fake.
@MainActor
protocol ScreenshotFileSystem {
    /// The folder used until the user picks another one.
    var defaultFolder: URL { get }
    /// A path for a screenshot that is only needed until it is on the clipboard.
    func temporaryFileURL() -> URL
    func isDirectory(_ url: URL) -> Bool
    func fileExists(_ url: URL) -> Bool
    /// Returns nil if the file is missing or is not an image.
    func loadImage(at url: URL) -> NSImage?
    /// Does nothing if the file is already gone.
    func removeItem(at url: URL)
}

/// The clipboard. Tests replace this with a fake.
@MainActor
protocol ImagePasteboard {
    /// Replaces the clipboard contents with `image`. Returns false if the clipboard refused it.
    func copy(_ image: NSImage) -> Bool
}

struct DiskScreenshotFileSystem: ScreenshotFileSystem {
    var defaultFolder: URL {
        FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Desktop", isDirectory: true)
    }

    func temporaryFileURL() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("DeviceTray-\(UUID().uuidString).png")
    }

    func isDirectory(_ url: URL) -> Bool {
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory) && isDirectory.boolValue
    }

    func fileExists(_ url: URL) -> Bool {
        FileManager.default.fileExists(atPath: url.path)
    }

    func loadImage(at url: URL) -> NSImage? {
        NSImage(contentsOf: url)
    }

    func removeItem(at url: URL) {
        try? FileManager.default.removeItem(at: url)
    }
}

struct SystemPasteboard: ImagePasteboard {
    func copy(_ image: NSImage) -> Bool {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        return pasteboard.writeObjects([image])
    }
}
