import AppKit

@main
struct AboutChecks {
    static func main() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("TheClipboard-about-tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        // Different bundles prove metadata isn't hard-coded or fetched from a
        // different installed copy. Neither fixture is a release artifact.
        for (index, version, build) in [(1, "9.8.7", "987"), (2, "1.2.3", "456")] {
            let app = root.appendingPathComponent("Fixture\(index).app")
            let contents = app.appendingPathComponent("Contents")
            try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
            let values = ["CFBundleName": "Fixture \(index)", "CFBundleIdentifier": "test.about.\(index)",
                          "CFBundleShortVersionString": version, "CFBundleVersion": build]
            let data = try PropertyListSerialization.data(fromPropertyList: values, format: .xml, options: 0)
            try data.write(to: contents.appendingPathComponent("Info.plist"))
            let bundle = Bundle(url: app)!
            let information = AboutInformation(bundle: bundle)
            precondition(information.panelOptions[.applicationName] as? String == "Fixture \(index)")
            precondition(information.panelOptions[.applicationVersion] as? String == version)
            precondition(information.panelOptions[.version] as? String == build)
        }

        // Credits link the repository and its license; nothing else is linked.
        let credits = AboutInformation(bundle: Bundle(url: root.appendingPathComponent("Fixture1.app"))!).panelOptions[.credits] as! NSAttributedString
        var links: [String: URL] = [:]
        credits.enumerateAttribute(.link, in: NSRange(location: 0, length: credits.length)) { value, range, _ in
            if let url = value as? URL { links[(credits.string as NSString).substring(with: range)] = url }
        }
        precondition(links == ["GitHub": URL(string: "https://github.com/iomz/TheClipboard")!,
                               "MIT License": URL(string: "https://github.com/iomz/TheClipboard/blob/main/LICENSE")!], "Unexpected About links: \(links)")
        print("About checks passed: application name, version and build follow supplied bundle metadata; credits link the GitHub repository and MIT License.")
    }
}
