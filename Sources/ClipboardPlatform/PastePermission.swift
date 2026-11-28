import AppKit
import CoreGraphics
import Foundation

/// User-visible outcome of a copy or paste action. Failures must not be
/// presented with success affordances.
public struct UserFeedback: Equatable {
    public enum Kind: Equatable {
        case success
        case failure
    }

    public let kind: Kind
    public let message: String

    public static func success(_ message: String) -> UserFeedback { UserFeedback(kind: .success, message: message) }
    public static func failure(_ message: String) -> UserFeedback { UserFeedback(kind: .failure, message: message) }
}

/// Where the event-posting (paste) permission lives and how to open it.
/// Checking or opening Settings never changes TCC state.
public enum PastePermission {
    /// Long-standing Accessibility anchor; on macOS 27.2 it opens Device
    /// Control and Data Access, which holds the event-posting list.
    public static let settingsURL = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!
    public static let fallbackSettingsURL = URL(string: "x-apple.systempreferences:com.apple.preference.security")!

    public static var isGranted: Bool { CGPreflightPostEventAccess() }

    /// macOS 27.0 through 27.2 list the permission as "Device Control and Data
    /// Access"; 27.3 splits that setting and restores "Accessibility".
    public static func paneName(for version: OperatingSystemVersion = ProcessInfo.processInfo.operatingSystemVersion) -> String {
        if version.majorVersion == 27 && version.minorVersion < 3 { return "Device Control and Data Access" }
        return "Accessibility"
    }

    public static func settingsLocation(for version: OperatingSystemVersion = ProcessInfo.processInfo.operatingSystemVersion) -> String {
        "System Settings › Privacy & Security › \(paneName(for: version))"
    }

    /// Opens the permission pane, falling back to Privacy & Security.
    @discardableResult
    public static func openSettings(using open: (URL) -> Bool = { NSWorkspace.shared.open($0) }) -> Bool {
        open(settingsURL) || open(fallbackSettingsURL)
    }
}
