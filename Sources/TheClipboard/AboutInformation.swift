import AppKit

struct AboutInformation {
    static let repositoryURL = URL(string: "https://github.com/iomz/TheClipboard")!
    static let licenseURL = URL(string: "https://github.com/iomz/TheClipboard/blob/main/LICENSE")!

    let applicationName: String
    let version: String
    let build: String

    init(bundle: Bundle = .main) {
        applicationName = bundle.object(forInfoDictionaryKey: "CFBundleName") as? String ?? ""
        version = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        build = bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""
    }

    /// Repository and license links shown below the version in the About panel.
    var credits: NSAttributedString {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        let base: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize),
            .foregroundColor: NSColor.secondaryLabelColor,
            .paragraphStyle: paragraph,
        ]
        let text = NSMutableAttributedString()
        text.append(NSAttributedString(string: "GitHub", attributes: base.merging([.link: Self.repositoryURL]) { $1 }))
        text.append(NSAttributedString(string: "  |  ", attributes: base))
        text.append(NSAttributedString(string: "MIT License", attributes: base.merging([.link: Self.licenseURL]) { $1 }))
        return text
    }

    var panelOptions: [NSApplication.AboutPanelOptionKey: Any] {
        [.applicationName: applicationName, .applicationVersion: version, .version: build, .credits: credits]
    }
}
