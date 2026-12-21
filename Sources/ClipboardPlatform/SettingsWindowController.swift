import AppKit
import ServiceManagement

public enum LaunchKind: Equatable {
    case interactive, background

    public init(arguments: [String]) {
        self = arguments.contains("--background") ? .background : .interactive
    }
}

public struct LaunchPreferences {
    public static let showManagerAtLaunchKey = "ShowHistoryManagerAtLaunch"
    let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// An absent key means on, so existing installs keep today's behavior.
    public var showsManagerAtLaunch: Bool {
        get { defaults.object(forKey: Self.showManagerAtLaunchKey) as? Bool ?? true }
        nonmutating set { defaults.set(newValue, forKey: Self.showManagerAtLaunchKey) }
    }

    public func showsManager(for launch: LaunchKind) -> Bool {
        launch == .interactive && showsManagerAtLaunch
    }
}

public enum LoginItemState: Equatable {
    case off, on, needsApproval
}

/// The system owns login-item state; nothing here mirrors it.
public struct LoginItem {
    public var state: () -> LoginItemState
    public var setEnabled: (Bool) throws -> Void
    public var openSystemSettings: () -> Void

    public init(state: @escaping () -> LoginItemState, setEnabled: @escaping (Bool) throws -> Void, openSystemSettings: @escaping () -> Void) {
        self.state = state
        self.setEnabled = setEnabled
        self.openSystemSettings = openSystemSettings
    }

    public static let mainApp = LoginItem(
        state: {
            switch SMAppService.mainApp.status {
            case .enabled: return .on
            case .requiresApproval: return .needsApproval
            default: return .off
            }
        },
        setEnabled: { enabled in
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        },
        openSystemSettings: { SMAppService.openSystemSettingsLoginItems() }
    )
}

public final class SettingsWindowController: NSWindowController, NSWindowDelegate {
    static let startupTitle = "Open History Manager when The Clipboard starts"
    static let loginTitle = "Launch The Clipboard at login"
    static let approvalText = "Allow The Clipboard in System Settings › General › Login Items."
    static let openLoginItemsTitle = "Open Login Items…"
    static let menuBarNote = "To hide the menu bar icon, use System Settings › Menu Bar."

    let startupCheckbox = NSButton(checkboxWithTitle: SettingsWindowController.startupTitle, target: nil, action: nil)
    let loginCheckbox = NSButton(checkboxWithTitle: SettingsWindowController.loginTitle, target: nil, action: nil)
    let approvalLabel = SettingsWindowController.secondaryLabel(SettingsWindowController.approvalText)
    let errorLabel = SettingsWindowController.secondaryLabel("")
    let openLoginItemsButton = NSButton(title: SettingsWindowController.openLoginItemsTitle, target: nil, action: nil)
    private let preferences: LaunchPreferences
    private let loginItem: LoginItem
    private let onWindowVisibilityChanged: (Bool) -> Void
    private var hasBeenShown = false

    public init(preferences: LaunchPreferences, loginItem: LoginItem, onWindowVisibilityChanged: @escaping (Bool) -> Void) {
        self.preferences = preferences
        self.loginItem = loginItem
        self.onWindowVisibilityChanged = onWindowVisibilityChanged
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 420, height: 200),
                              styleMask: [.titled, .closable], backing: .buffered, defer: true)
        window.title = "Settings"
        window.isReleasedWhenClosed = false
        // Reopening must follow the user to the current Space, not jump back
        // to the Space where Settings was first shown.
        window.collectionBehavior.insert(.moveToActiveSpace)
        super.init(window: window)
        window.delegate = self

        startupCheckbox.target = self
        startupCheckbox.action = #selector(startupChanged)
        startupCheckbox.setAccessibilityIdentifier("settings.showManagerAtLaunch")
        loginCheckbox.target = self
        loginCheckbox.action = #selector(loginChanged)
        loginCheckbox.setAccessibilityIdentifier("settings.launchAtLogin")
        openLoginItemsButton.target = self
        openLoginItemsButton.action = #selector(openLoginItems)
        openLoginItemsButton.setAccessibilityIdentifier("settings.openLoginItems")
        let footnote = Self.secondaryLabel(Self.menuBarNote)

        let stack = NSStackView(views: [startupCheckbox, loginCheckbox, approvalLabel, openLoginItemsButton, errorLabel, footnote])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 10
        stack.edgeInsets = NSEdgeInsets(top: 20, left: 20, bottom: 20, right: 20)
        stack.translatesAutoresizingMaskIntoConstraints = false
        let content = NSView()
        content.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            stack.topAnchor.constraint(equalTo: content.topAnchor),
            stack.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            content.widthAnchor.constraint(equalToConstant: 460)
        ])
        window.contentView = content
        refresh()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    private static func secondaryLabel(_ text: String) -> NSTextField {
        let label = NSTextField(wrappingLabelWithString: text)
        label.textColor = .secondaryLabelColor
        label.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        label.preferredMaxLayoutWidth = 420
        return label
    }

    private func refresh() {
        startupCheckbox.state = preferences.showsManagerAtLaunch ? .on : .off
        let state = loginItem.state()
        loginCheckbox.state = state == .off ? .off : .on
        approvalLabel.isHidden = state != .needsApproval
        openLoginItemsButton.isHidden = state != .needsApproval
        errorLabel.stringValue = ""
        errorLabel.isHidden = true
        fitWindowToContent()
    }

    /// Labels show and hide with login state, so the window follows its content.
    private func fitWindowToContent() {
        guard let window, let content = window.contentView else { return }
        content.layoutSubtreeIfNeeded()
        window.setContentSize(content.fittingSize)
    }

    @objc private func startupChanged() {
        preferences.showsManagerAtLaunch = startupCheckbox.state == .on
    }

    @objc private func loginChanged() {
        let wanted = loginCheckbox.state == .on
        var failure: Error?
        do { try loginItem.setEnabled(wanted) } catch { failure = error }
        refresh()
        if let failure {
            errorLabel.stringValue = failure.localizedDescription.isEmpty ? "Could not change the login setting." : failure.localizedDescription
            errorLabel.isHidden = false
            fitWindowToContent()
        }
    }

    @objc private func openLoginItems() { loginItem.openSystemSettings() }

    public func showSettings() {
        refresh()
        onWindowVisibilityChanged(true)
        if !hasBeenShown {
            window?.center()
            hasBeenShown = true
        }
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    public func windowWillClose(_ notification: Notification) {
        onWindowVisibilityChanged(false)
    }
}
