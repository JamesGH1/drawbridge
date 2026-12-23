import AppKit

// Draws the panel with made-up tabs into a PNG, so a model can look at it. Never part of the app.
@main enum Picture {
    static func main() {
        _ = NSApplication.shared
        let tabs = [("Apple", "apple.com"), ("Internet Archive", "archive.org"), ("How a drawbridge works - YouTube", "youtube.com"), ("(2) Inbox | Some Mail", "mail.example.org"),
                    ("A very long page title that will not fit in the panel and has to be cut off - Wikipedia", "en.wikipedia.org"),
                    ("GitHub - someone/something: a project", "github.com"), ("Hacker News", "news.ycombinator.com"), ("", ""), ("The night sky in December · BBC", "bbc.com")]
        let rows = tabs.enumerated().map { TabList.Row(name: TabName(title: $1.0, site: $1.1), place: $0, isCurrent: $0 == 1) }
        for dark in [true, false] {
            let size = CGSize(width: 700, height: 480)
            let back = NSView(frame: CGRect(origin: .zero, size: size))
            back.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            back.wantsLayer = true
            back.layer?.backgroundColor = (dark ? NSColor(white: 0.16, alpha: 1) : NSColor(white: 0.93, alpha: 1)).cgColor
            // Left: the panel, an arrow key having gone one down. Right: each way a row can look.
            let list = TabList(frame: CGRect(x: 24, y: 24, width: 288, height: 432))
            back.addSubview(list)
            list.show(rows, scrolls: true)
            back.layoutSubtreeIfNeeded()
            list.step(1)
            for (n, light) in [TabRow.Light.none, .row, .rowAndClose, .close, .inHand].enumerated() {
                for (m, row) in [rows[4], rows[1]].enumerated() {
                    let view = TabRow(frame: CGRect(x: 360, y: 410 - n * 42 - m * 220, width: 300, height: 36))
                    view.fill(row)
                    view.light = light
                    back.addSubview(view)
                }
            }
            back.layoutSubtreeIfNeeded()
            let map = back.bitmapImageRepForCachingDisplay(in: back.bounds)!
            back.cacheDisplay(in: back.bounds, to: map)
            try! map.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1] + (dark ? "/dark.png" : "/light.png")))
        }
    }
}
