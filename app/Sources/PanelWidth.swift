import Foundation

/// How wide James pulled the panel. One number, saved in the app's own folder on the Mac, beside his favourites.
enum PanelWidth {
    private static let key = "width"

    /// nil: he never pulled it, or put it back with a double click. `Layout` keeps it within its limits.
    static func saved() -> CGFloat? {
        guard let width = UserDefaults.standard.object(forKey: key) as? Double, width.isFinite else { return nil }
        return width
    }

    static func save(_ width: CGFloat?) {
        UserDefaults.standard.set(width.map { Double($0) }, forKey: key)
    }
}
