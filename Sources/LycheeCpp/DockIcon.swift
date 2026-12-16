import AppKit

enum DockIcon: String, Identifiable, CaseIterable {
    case original = "AppIcon"
    case ocean = "Ocean"
    case solar = "Solar"
    case aurora = "Aurora"

    var id: Self { self }
    var title: String {
        switch self {
        case .original: "经典"
        case .ocean: "海蓝"
        case .solar: "日落"
        case .aurora: "极光"
        }
    }

    var image: NSImage? {
        let url = Bundle.main.url(forResource: rawValue, withExtension: self == .original ? "icns" : "png")
        return url.flatMap(NSImage.init(contentsOf:))
    }

    func apply() {
        NSApp.applicationIconImage = self == .original ? nil : image
    }
}
