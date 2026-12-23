import CoreGraphics
import Foundation

// The decisions, kept apart from the screen and from Safari so `tests/rules-test.swift` can check them.

/// Where the panel goes and where the pointer has to be, in AppKit coordinates (y grows upwards).
struct Layout: Equatable {
    /// The panel, over the page, just under Safari's bars.
    var panel: CGRect
    /// The thin strip at the window's left edge that calls the panel.
    var strip: CGRect
    /// As wide as James can pull the panel here: the page must stay in sight.
    var most: CGFloat

    /// The panel is never narrower or wider than this, whatever he pulls.
    static let widths: ClosedRange<CGFloat> = 200...500
    /// Safari's toolbar, 52 pt on James's screenshots of 2026-12-22, and a little air. The Favourites bar is not counted:
    /// his favourites are in the panel, which may cover it.
    static let bars: CGFloat = 58
    static let gap: CGFloat = 8

    /// nil when the window is too small to hold a panel. `wanted`: the width James pulled it to; without one, a sixth of the screen.
    static func over(window: CGRect, screen: CGRect, wanted: CGFloat? = nil) -> Layout? {
        let seen = window.intersection(screen)
        guard !seen.isNull, seen.width >= 480, seen.height >= 300 else { return nil }
        let most = min(widths.upperBound, (seen.width * 0.6).rounded(.down))
        let width = min(max(wanted ?? min(max((screen.width / 6).rounded(), 260), 360), widths.lowerBound), most)
        let top = min(window.maxY - bars, seen.maxY)
        let bottom = seen.minY + gap
        guard top - bottom >= 160 else { return nil }
        let panel = CGRect(x: seen.minX + gap, y: bottom, width: width, height: top - bottom)
        let strip = CGRect(x: seen.minX - 2, y: bottom, width: 6, height: top - bottom)
        return Layout(panel: panel, strip: strip, most: most)
    }

    /// Whether the pointer still counts as being at the panel: on it, in the gap beside it, or a little past its edge. To the
    /// left it may slip further: that is where the hand was going when it called the panel.
    func keeps(_ pointer: CGPoint) -> Bool {
        CGRect(x: strip.minX - 40, y: panel.minY - 12, width: panel.maxX + 24 - (strip.minX - 40), height: panel.height + 24).contains(pointer)
    }
}

/// When the panel comes and goes. Times are in seconds, from any steady clock.
struct Reveal: Equatable {
    /// How long the pointer rests on the strip first, so passing over it does nothing.
    static let rest: TimeInterval = 0.05
    /// How long it may be away before the panel leaves, so a small slip does nothing.
    static let grace: TimeInterval = 0.25

    private(set) var isOut = false
    /// Called from the keyboard: it stays, wherever the pointer is, until the pointer has been on it once.
    private(set) var isCalled = false
    /// Sent away with the pointer still at the edge: it comes again only after the pointer has left the edge.
    private var isBarred = false
    private var since: TimeInterval?

    enum Move { case stay, come, leave }

    mutating func pointer(at point: CGPoint, layout: Layout, buttonDown: Bool, now: TimeInterval) -> Move {
        if layout.panel.contains(point) { isCalled = false }
        if !layout.strip.contains(point) { isBarred = false }
        let counts = isOut ? !isCalled && !layout.keeps(point) : !isBarred && layout.strip.contains(point)
        // A held button is a drag (selecting text, moving a window): never come or leave in the middle of one.
        guard counts, !buttonDown else { since = nil; return .stay }
        let start = since ?? now
        since = start
        guard now - start >= (isOut ? Self.grace : Self.rest) else { return .stay }
        since = nil
        isOut.toggle()
        return isOut ? .come : .leave
    }

    /// Whether the next look has to come from a clock, because the pointer may stop moving.
    var isCounting: Bool { since != nil }

    mutating func call() {
        self = Reveal()
        isOut = true
        isCalled = true
    }

    mutating func dismiss() {
        self = Reveal()
        isBarred = true
    }

    mutating func reset() { self = Reveal() }
}

/// What Safari tells about a tab. It gives tabs no number of their own.
struct TabName: Hashable {
    var title: String
    var site: String
}

enum TabFinder {
    /// The tab James clicked, in the list as it is now: the same place if the title still matches, else the nearest
    /// tab with that title. A title nobody has any more, with as many tabs as before (`count`), is a page that renamed
    /// itself ("(1) Inbox" to "(2) Inbox"): still the same place. Otherwise the tab is gone: none.
    static func place(of title: String, near index: Int, of count: Int, in titles: [String]) -> Int? {
        if titles.indices.contains(index), titles[index] == title { return index }
        if let moved = titles.indices.filter({ titles[$0] == title }).min(by: { abs($0 - index) < abs($1 - index) }) { return moved }
        return titles.count == count && titles.indices.contains(index) ? index : nil
    }

    /// The tab James wants closed, in the list as it is now; nil when in doubt, since the wrong tab would be lost. It is the one in the same
    /// place when nothing has changed, or when it alone renamed itself on the same site. When anything else changed, it must be the only one
    /// of its name and site, before and now.
    static func sure(_ index: Int, was: [TabName], now: [TabName]) -> Int? {
        guard was.indices.contains(index) else { return nil }
        if was.count == now.count {
            let changed = was.indices.filter { was[$0] != now[$0] }
            if changed.isEmpty || (changed == [index] && was[index].site == now[index].site) { return index }
        }
        let left = now.indices.filter { now[$0] == was[index] }
        return left.count == 1 && was.filter { $0 == was[index] }.count == 1 ? left[0] : nil
    }
}

/// "github.com" out of a full address: no path, no search words, no login codes.
enum SiteName {
    static func of(_ address: String) -> String {
        guard let parts = URLComponents(string: address), parts.scheme == "https" || parts.scheme == "http",
              let host = parts.host?.lowercased(), host.count < 100,
              host.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "." || $0 == "-") }) else { return "" }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }

    /// The names an icon may be filed under, nearest first: "gist.github.com", then "github.com".
    static func files(for site: String) -> [String] {
        var parts = site.split(separator: ".")
        var names: [String] = []
        while parts.count >= 2 {
            names.append(parts.joined(separator: "_"))
            parts.removeFirst()
        }
        return names
    }
}

/// The coloured letter for a site whose icon isn't packed in.
struct Badge: Equatable {
    var letter: String
    /// A place on the colour wheel, 0 to 359. The same site keeps the same colour.
    var colour: Int

    init(title: String, site: String = "") {
        var name = Substring(title)
        if site.isEmpty {
            // Most titles end in the site's name: "A video - YouTube", "Inbox | Some Mail".
            for mark in [" - ", " – ", " — ", " | ", " · ", " • "] {
                if let last = title.range(of: mark, options: .backwards), title.distance(from: last.upperBound, to: title.endIndex) < name.count {
                    name = title[last.upperBound...]
                }
            }
        } else {
            // "slack.com" out of "app.slack.com": the part that names the site.
            name = Substring(site.split(separator: ".").suffix(2).joined(separator: "."))
        }
        let letters = name.filter { $0.isLetter || $0.isNumber }
        letter = letters.first.map { String($0).uppercased() } ?? "•"
        var mix = letters.lowercased().unicodeScalars.reduce(UInt32(2_166_136_261)) { ($0 ^ $1.value) &* 16_777_619 }
        mix ^= mix >> 15
        colour = Int(mix % 360)
    }
}

/// The one colour a site is known by, for its sound sign: the strongest in its icon. A black and white icon gives a grey.
struct Tone: Equatable {
    /// Both 0 to 1.
    private(set) var hue = 0.0, saturation = 0.0

    init(hue: Double, saturation: Double) { (self.hue, self.saturation) = (hue, saturation) }

    /// `pixels`: red, green, blue, alpha of each, 0 to 255, the colours already multiplied by alpha.
    init(pixels: [UInt8]) {
        var weights = [Double](repeating: 0, count: 24), strengths = weights, x = weights, y = weights, solid = 0.0
        for n in stride(from: 0, to: pixels.count - 3, by: 4) where pixels[n + 3] > 127 {
            solid += 1
            let colour = (0..<3).map { Double(pixels[n + $0]) / Double(pixels[n + 3]) }, most = colour.max()!, range = most - colour.min()!
            // Greys, and what is nearly black, have no colour to speak of.
            guard most > 0.2, range / most > 0.25 else { continue }
            let (r, g, b) = (colour[0], colour[1], colour[2])
            let turn = (most == r ? (g - b) / range : most == g ? 2 + (b - r) / range : 4 + (r - g) / range) / 6, hue = turn - turn.rounded(.down)
            let bin = min(Int(hue * 24), 23), weight = range
            weights[bin] += weight
            strengths[bin] += weight * range / most
            x[bin] += weight * cos(hue * 2 * .pi)
            y[bin] += weight * sin(hue * 2 * .pi)
        }
        // A colour that lies across two bins counts as one.
        func both(_ list: [Double], _ n: Int) -> Double { list[n] + list[(n + 1) % 24] }
        guard let best = (0..<24).max(by: { both(weights, $0) < both(weights, $1) }), both(weights, best) > solid * 0.02 else { return }
        let angle = atan2(both(y, best), both(x, best)) / (2 * .pi)
        hue = angle - angle.rounded(.down)
        saturation = both(strengths, best) / both(weights, best)
    }

    enum Use: Double {
        /// How light it has to be there, 0 to 1 (the relative luminance of WCAG): well seen on the panel, dark or light, or as a tile behind white.
        case onDark = 0.27, onLight = 0.13, behindWhite = 0.16
    }

    /// Red, green and blue, 0 to 1: always this hue, and as light as the place needs.
    func colour(_ use: Use) -> [Double] {
        func mixed(_ saturation: Double, _ brightness: Double) -> [Double] {
            [5.0, 3, 1].map { n in
                let k = (n + hue * 6).truncatingRemainder(dividingBy: 6)
                return brightness * (1 - saturation * max(0, min(k, 4 - k, 1)))
            }
        }
        /// The middle between too dark and too light, found by halving.
        func find(_ make: (Double) -> [Double]) -> [Double] {
            var low = 0.0, high = 1.0
            for _ in 0..<16 { let middle = (low + high) / 2; if Self.luminance(make(middle)) < use.rawValue { low = middle } else { high = middle } }
            return make(low)
        }
        let strong = saturation == 0 ? 0 : min(max(saturation, 0.6), 0.9)
        // Blue is dark even at its brightest: then it gets paler instead.
        return Self.luminance(mixed(strong, 1)) >= use.rawValue ? find { mixed(strong, $0) } : find { mixed(strong * (1 - $0), 1) }
    }

    static func luminance(_ colour: [Double]) -> Double {
        zip(colour, [0.2126, 0.7152, 0.0722]).reduce(0) { $0 + $1.1 * ($1.0 <= 0.04045 ? $1.0 / 12.92 : pow(($1.0 + 0.055) / 1.055, 2.4)) }
    }
}

/// Moving one entry to another place in a list, as a drag does.
func moving<T>(_ list: [T], from: Int, to: Int) -> [T] {
    guard list.indices.contains(from), list.indices.contains(to) else { return list }
    var list = list
    list.insert(list.remove(at: from), at: to)
    return list
}
