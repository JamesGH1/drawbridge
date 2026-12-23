import Foundation

/// One of James's favourites. These are the only addresses Drawbridge can ever open. A `Favourite` can't be made outside
/// this file, and only in three ways: packed in below, read back from his saved list, or from the page he is on when he
/// presses +. `tools/check-rules.sh` holds that.
struct Favourite: Equatable {
    let name: String
    let address: String

    private init(_ name: String, _ address: String) {
        self.name = name
        self.address = address
    }

    /// The page James pressed + on; nil when it isn't an https website. A user name and password in the address are dropped.
    static func page(title: String, address: String) -> Favourite? {
        guard var parts = URLComponents(string: address), parts.scheme == "https", SiteName.of(address) != "" else { return nil }
        parts.user = nil
        parts.password = nil
        guard let clean = parts.string, clean.count < 2000 else { return nil }
        return Favourite(title.isEmpty ? SiteName.of(address) : String(title.prefix(120)), clean)
    }

    /// The name comes from the page itself and could pretend; the site can't.
    var label: String { name + "\n" + SiteName.of(address) }

    // MARK: - His list, kept in the app's own folder on the Mac (also saved: the panel's width, and what he chose behind the gear)

    private static let key = "favourites"

    static func saved() -> [Favourite] {
        guard let list = UserDefaults.standard.array(forKey: key) else { return packed }
        // An entry that can't be read is left out; the others stay.
        return list.compactMap { $0 as? [String: String] }.compactMap { page(title: $0["name"] ?? "", address: $0["address"] ?? "") }
    }

    static func save(_ list: [Favourite]) {
        UserDefaults.standard.set(list.map { ["name": $0.name, "address": $0.address] }, forKey: key)
    }

    /// What the list starts with. Used only until he changes the list for the first time.
    static let packed = [
        Favourite("Wikipedia", "https://www.wikipedia.org/"),
        Favourite("YouTube", "https://www.youtube.com/"),
        Favourite("GitHub", "https://github.com/"),
        Favourite("Apple Developer", "https://developer.apple.com/"),
        Favourite("Internet Archive", "https://archive.org/"),
        Favourite("OpenStreetMap", "https://www.openstreetmap.org/"),
    ]
}
