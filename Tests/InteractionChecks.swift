import AppKit
import ClipboardCore
@testable import ClipboardPlatform

@main
enum InteractionChecks {
    static func main() throws {
        _ = NSApplication.shared
        let match = PickerShortcut.opensHistoryManager
        precondition(match(49, [.command, .shift], true))
        precondition(match(49, [.command, .shift, .capsLock], true))
        precondition(!match(49, [.command, .shift], false))
        for modifiers: NSEvent.ModifierFlags in [[], [.command], [.shift], [.control], [.command, .shift, .option], [.command, .shift, .control]] {
            precondition(!match(49, modifiers, true))
        }
        for key: UInt16 in [36, 76, 53, 35, 45, 125, 126, 9] {
            precondition(!match(key, [.command, .shift], true))
        }

        // Paste permission guidance names the pane each macOS release uses and
        // falls back to Privacy & Security when the deep link cannot open.
        func version(_ major: Int, _ minor: Int) -> OperatingSystemVersion {
            OperatingSystemVersion(majorVersion: major, minorVersion: minor, patchVersion: 0)
        }
        precondition(PastePermission.paneName(for: version(26, 4)) == "Accessibility")
        precondition(PastePermission.paneName(for: version(27, 0)) == "Device Control and Data Access")
        precondition(PastePermission.paneName(for: version(27, 2)) == "Device Control and Data Access")
        precondition(PastePermission.paneName(for: version(27, 3)) == "Accessibility")
        precondition(PastePermission.settingsLocation(for: version(27, 2)) == "System Settings › Privacy & Security › Device Control and Data Access")
        var opened: [URL] = []
        precondition(PastePermission.openSettings { opened.append($0); return true })
        precondition(opened == [PastePermission.settingsURL])
        opened = []
        precondition(PastePermission.openSettings { opened.append($0); return $0 == PastePermission.fallbackSettingsURL })
        precondition(opened == [PastePermission.settingsURL, PastePermission.fallbackSettingsURL])
        precondition(!PastePermission.openSettings { _ in false })

        let root = FileManager.default.temporaryDirectory.appendingPathComponent("TheClipboard-interaction-tests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let history = ClipboardLibrary(store: try FileEntryStore(root: root))
        let entry = ClipboardEntry(pasteboardItems: [.init(ordinal: 0, representations: [
            .init(typeIdentifier: "public.utf8-plain-text", data: Data("Disposable favorite fixture".utf8))
        ])], plainText: "Disposable favorite fixture")
        try history.capture(entry)
        let board = NSPasteboard(name: .init("com.iomz.TheClipboard.Test.Interaction.\(UUID().uuidString)"))
        defer { board.clearContents() }
        let capture = PasteboardCapture(history: history, pasteboard: board)
        var handoffs = 0
        let picker = PickerWindowController(history: history, capture: capture, onOpenHistoryManager: {
            handoffs += 1
        }, onFeedback: { _ in preconditionFailure("Shortcut must not paste") })
        let shortcutChangeCount = board.changeCount
        picker.openHistoryManagerFromPicker()
        precondition(handoffs == 1 && board.changeCount == shortcutChangeCount)
        precondition(history.allEntries().count == 1 && history.allEntries()[0].id == entry.id)
        let manager = HistoryManagerWindowController(history: history, capture: capture, onFeedback: { _ in
            preconditionFailure("Unexpected fixture feedback")
        }, onWindowVisibilityChanged: { _ in })

        func descendants(_ view: NSView) -> [NSView] {
            [view] + view.subviews.flatMap(descendants)
        }
        let views = descendants(manager.window!.contentView!)
        let button = views.compactMap { $0 as? NSButton }.first { $0.title == "Favorite" }!
        let table = views.compactMap { $0 as? NSTableView }.first!
        func currentRow() -> HistoryManagerRowCell {
            manager.tableView(table, viewFor: table.tableColumns[0], row: 0) as! HistoryManagerRowCell
        }
        precondition(button.image != nil && button.accessibilityLabel() == "Add to favorites")
        precondition(currentRow().favoriteIndicator.state == .off && !currentRow().favoriteIndicator.isHidden)
        precondition(currentRow().favoriteIndicator.accessibilityLabel() == "Add to favorites")
        let before = board.changeCount
        button.performClick(nil)
        precondition(history.allEntries()[0].isFavorite)
        let favoriteReload = try FileEntryStore(root: root).loadAll()[0]
        precondition(favoriteReload.isFavorite)
        precondition(button.title == "Unfavorite" && button.accessibilityLabel() == "Remove from favorites")
        let cell = currentRow()
        precondition(cell.favoriteIndicator.state == .on && cell.favoriteIndicator.image != nil)
        precondition(cell.favoriteIndicator.accessibilityLabel() == "Remove from favorites")
        cell.backgroundStyle = .emphasized
        precondition(cell.favoriteIndicator.contentTintColor == .alternateSelectedControlTextColor)
        cell.backgroundStyle = .normal
        precondition(cell.favoriteIndicator.contentTintColor == .secondaryLabelColor)
        button.performClick(nil)
        precondition(!history.allEntries()[0].isFavorite)
        let unfavoriteReload = try FileEntryStore(root: root).loadAll()[0]
        precondition(!unfavoriteReload.isFavorite)
        precondition(currentRow().favoriteIndicator.state == .off)

        // Row star toggles its own entry without the detail-pane button.
        let star = (table.view(atColumn: 0, row: 0, makeIfNecessary: true) as! HistoryManagerRowCell).favoriteIndicator
        star.performClick(nil)
        let starReload = try FileEntryStore(root: root).loadAll()[0]
        precondition(history.allEntries()[0].isFavorite && starReload.isFavorite)
        precondition(currentRow().favoriteIndicator.state == .on && button.title == "Unfavorite")
        (table.view(atColumn: 0, row: 0, makeIfNecessary: true) as! HistoryManagerRowCell).favoriteIndicator.performClick(nil)
        precondition(!history.allEntries()[0].isFavorite)

        // Storage summary reflects whole-library count and payload bytes.
        let storage = views.compactMap { $0 as? NSTextField }.first { $0.accessibilityLabel() == "History storage usage" }!
        precondition(history.storageUsage().entryCount == 1 && history.storageUsage().byteCount == entry.payloadByteCount)
        precondition(storage.stringValue.hasPrefix("1 item · "), storage.stringValue)
        precondition(board.changeCount == before, "Favorite action changed fixture clipboard")

        // Delete key removes the selected entry; modified Delete does not.
        let second = ClipboardEntry(pasteboardItems: [.init(ordinal: 0, representations: [
            .init(typeIdentifier: "public.utf8-plain-text", data: Data("Second disposable fixture".utf8))
        ])], plainText: "Second disposable fixture")
        try history.capture(second)
        precondition(storage.stringValue.hasPrefix("2 items · "), storage.stringValue)
        func key(_ code: UInt16, _ flags: NSEvent.ModifierFlags = []) -> NSEvent {
            NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: 0,
                             context: nil, characters: "\u{7f}", charactersIgnoringModifiers: "\u{7f}", isARepeat: false, keyCode: code)!
        }
        table.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
        table.keyDown(with: key(51, .command))
        precondition(history.allEntries().count == 2, "Modified Delete must not remove entries")
        table.keyDown(with: key(51))
        let deleteReload = try FileEntryStore(root: root).loadAll()
        precondition(history.allEntries().map(\.id) == [entry.id] && deleteReload.count == 1)
        precondition(table.selectedRow == 0 && storage.stringValue.hasPrefix("1 item · "))
        table.keyDown(with: key(117))
        precondition(history.allEntries().isEmpty && table.selectedRow == -1 && storage.stringValue.hasPrefix("0 items · "))
        precondition(!manager.window!.isVisible, "Tests must not activate a Manager window")


        // Launch preferences: absent key keeps today's behavior; background never opens the Manager.
        let suite = "com.iomz.TheClipboard.Test.Launch.\(UUID().uuidString)"
        let launchDefaults = UserDefaults(suiteName: suite)!
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        launchDefaults.removePersistentDomain(forName: suite)
        let launchPreferences = LaunchPreferences(defaults: launchDefaults)
        precondition(launchPreferences.showsManagerAtLaunch)
        precondition(launchPreferences.showsManager(for: .interactive) && !launchPreferences.showsManager(for: .background))
        precondition(launchDefaults.object(forKey: LaunchPreferences.showManagerAtLaunchKey) == nil, "Reading must not write the default")
        launchPreferences.showsManagerAtLaunch = false
        precondition(!launchPreferences.showsManager(for: .interactive) && !launchPreferences.showsManager(for: .background))
        precondition(!LaunchPreferences(defaults: UserDefaults(suiteName: suite)!).showsManagerAtLaunch)
        precondition(LaunchKind(arguments: ["x", "--background"]) == .background && LaunchKind(arguments: ["x"]) == .interactive)

        // Settings window with a fake login item; the real SMAppService is never called.
        var loginState = LoginItemState.off
        var loginFailure: Error?
        var systemSettingsOpened = 0
        let fakeLogin = LoginItem(state: { loginState }, setEnabled: { enabled in
            if let loginFailure { throw loginFailure }
            loginState = enabled ? .on : .off
        }, openSystemSettings: { systemSettingsOpened += 1 })
        var settingsVisibility: [Bool] = []
        let settings = SettingsWindowController(preferences: launchPreferences, loginItem: fakeLogin, onWindowVisibilityChanged: { settingsVisibility.append($0) })
        let settingsViews = descendants(settings.window!.contentView!)
        let startupBox = settingsViews.compactMap { $0 as? NSButton }.first { $0.title == "Open History Manager when The Clipboard starts" }!
        let loginBox = settingsViews.compactMap { $0 as? NSButton }.first { $0.title == "Launch The Clipboard at login" }!
        let loginItemsButton = settingsViews.compactMap { $0 as? NSButton }.first { $0.title == "Open Login Items…" }!
        let approvalLabel = settingsViews.compactMap { $0 as? NSTextField }.first { $0.stringValue.hasPrefix("Allow The Clipboard in System Settings") }!
        let errorLabel = settingsViews.compactMap { $0 as? NSTextField }.first { $0.stringValue.isEmpty || $0.stringValue.contains("fixture login failure") }!
        precondition(settingsViews.compactMap { $0 as? NSTextField }.contains { $0.stringValue == "To hide the menu bar icon, use System Settings › Menu Bar." })
        precondition(startupBox.state == .off && loginBox.state == .off && approvalLabel.isHidden && loginItemsButton.isHidden && errorLabel.isHidden)
        startupBox.performClick(nil)
        precondition(launchPreferences.showsManagerAtLaunch && startupBox.state == .on)
        loginBox.performClick(nil)
        precondition(loginState == .on && loginBox.state == .on && errorLabel.isHidden)
        struct FixtureFailure: LocalizedError { var errorDescription: String? { "fixture login failure" } }
        loginFailure = FixtureFailure()
        loginBox.performClick(nil)
        precondition(loginState == .on && loginBox.state == .on, "Failed unregister must leave checkbox matching state")
        precondition(!errorLabel.isHidden && errorLabel.stringValue == "fixture login failure")
        loginFailure = nil
        loginState = .needsApproval
        settings.showSettings()
        precondition(settingsVisibility == [true] && settings.window!.isVisible)
        precondition(settings.window!.collectionBehavior.contains(.moveToActiveSpace), "Settings must open on the current Space")
        precondition(!approvalLabel.isHidden && !loginItemsButton.isHidden && errorLabel.isHidden)
        let approvalHeight = settings.window!.contentView!.frame.height
        loginItemsButton.performClick(nil)
        precondition(systemSettingsOpened == 1)
        loginState = .off
        settings.showSettings()
        precondition(loginBox.state == .off && approvalLabel.isHidden && loginItemsButton.isHidden)
        precondition(settings.window!.contentView!.frame.height < approvalHeight, "Settings window did not shrink when the approval label hid")
        precondition(abs(settings.window!.contentView!.frame.height - settings.window!.contentView!.fittingSize.height) < 0.5, "Settings window leaves empty space")
        settings.window!.close()
        precondition(settingsVisibility.last == false && !settings.window!.isVisible)

        // Exercise the same entry point used by the global favorite hotkey.
        try history.capture(entry)
        try history.capture(second)
        try history.setFavorite(true, for: entry.id)
        let pickerViews = descendants(picker.panel.contentView!)
        let pickerTable = pickerViews.compactMap { $0 as? NSTableView }.first!
        let pickerSearch = pickerViews.compactMap { $0 as? NSSearchField }.first!
        func pickerText(_ row: Int) -> String {
            let cell = picker.tableView(pickerTable, viewFor: pickerTable.tableColumns[0], row: row)!
            return descendants(cell).compactMap { $0 as? NSTextField }.map(\.stringValue).joined(separator: " ")
        }
        let pickerChangeCount = board.changeCount
        picker.handleFavoriteShortcut()
        precondition(picker.panel.isVisible && picker.mode == .favorite)
        precondition(pickerTable.numberOfRows == 1 && pickerText(0).contains(entry.preview))
        precondition(pickerSearch.stringValue.isEmpty && pickerSearch.placeholderString == "Search favorite clips")
        picker.destinationApplication = NSRunningApplication.current
        pickerSearch.stringValue = "Disposable"
        picker.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification))
        picker.handleFavoriteShortcut()
        precondition(picker.mode == .normal && pickerTable.numberOfRows == 2)
        precondition(pickerText(pickerTable.selectedRow).contains(entry.preview), "Keep selected favorite across mode switch")
        precondition(picker.destinationApplication?.processIdentifier == NSRunningApplication.current.processIdentifier && pickerSearch.stringValue == "Disposable")
        picker.handleFavoriteShortcut()
        precondition(picker.mode == .favorite && pickerTable.numberOfRows == 1)
        pickerSearch.stringValue = "Second"
        picker.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification))
        precondition(pickerTable.numberOfRows == 0 && pickerTable.selectedRow == -1)
        picker.handleFavoriteShortcut()
        precondition(picker.mode == .normal && pickerTable.numberOfRows == 1 && pickerText(0).contains(second.preview))
        picker.handleFavoriteShortcut()
        precondition(picker.mode == .favorite && pickerTable.numberOfRows == 0)
        try history.setFavorite(true, for: second.id)
        precondition(pickerTable.numberOfRows == 1 && pickerText(0).contains(second.preview), "Live favorite changes respect search")
        try history.setFavorite(false, for: second.id)
        precondition(pickerTable.numberOfRows == 0 && pickerTable.selectedRow == -1)
        picker.show()
        precondition(picker.mode == .normal && pickerSearch.stringValue == "Second")
        picker.openHistoryManagerFromPicker()
        picker.show()
        precondition(picker.mode == .normal && pickerSearch.stringValue.isEmpty && pickerTable.numberOfRows == 2)
        picker.openHistoryManagerFromPicker()
        picker.handleFavoriteShortcut()
        precondition(picker.mode == .favorite && pickerSearch.stringValue.isEmpty && pickerTable.numberOfRows == 1)
        picker.openHistoryManagerFromPicker()
        precondition(!picker.panel.isVisible && board.changeCount == pickerChangeCount)
        print("Interaction checks passed: paste permission pane names and Settings fallback; picker favorite opening/toggle, search/selection/destination preservation, live filtering and fresh openings without clipboard writes; picker-only Manager shortcut/handoff; favorite button and row star, persistence, SF Symbol, accessibility and selection tint; storage summary; Delete key removal; launch preferences, launch kind and Settings window controls.")
    }
}
