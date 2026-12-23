/// The order James dragged the tabs of one window into. Only the panel shows it; Safari is never told, because it would load a moved page
/// again (docs/notes.md). It knows the tabs by fingerprints: numbers made from their titles with a key that changes each time the
/// app starts. No title can be read back from the numbers, so they may stay while Safari is not in front.
struct TabOrder: Equatable {
    /// One for each tab, in Safari's order.
    private var prints: [Int]
    /// The tabs' places in Safari, in James's order.
    private(set) var places: [Int]

    /// nil when it is no order of its own: Safari's, or not one of these tabs.
    init?(_ places: [Int], prints: [Int]) {
        let plain = Array(prints.indices)
        guard places != plain, places.sorted() == plain else { return nil }
        self.places = places
        self.prints = prints
    }

    /// Tabs were opened, closed, renamed or moved in Safari: the others keep the places he gave them.
    mutating func follow(_ now: [Int]) {
        guard now != prints else { return }
        var before = [Int?](repeating: nil, count: now.count)
        var free = Set(prints.indices)
        func pair(_ new: Int, _ old: Int?) {
            guard let old else { return }
            before[new] = old
            free.remove(old)
        }
        // The same tab in the same place; then the same tab elsewhere, the nearest first; then those that turned into another page.
        for n in now.indices where prints.indices.contains(n) && prints[n] == now[n] { pair(n, n) }
        for n in now.indices where before[n] == nil { pair(n, free.filter { prints[$0] == now[n] }.min { abs($0 - n) < abs($1 - n) }) }
        for (n, old) in zip(now.indices.filter { before[$0] == nil }, free.sorted()) { pair(n, old) }

        var order = places.compactMap { old in before.firstIndex(of: old) }
        for n in now.indices where before[n] == nil {
            // A new tab goes below the one it follows in Safari; one opened at Safari's end goes to the end here too.
            let isAtEnd = before[n...].allSatisfy { $0 == nil }
            order.insert(n, at: isAtEnd ? order.count : n == 0 ? 0 : (order.firstIndex(of: n - 1) ?? order.count - 1) + 1)
        }
        prints = now
        places = order
    }
}
