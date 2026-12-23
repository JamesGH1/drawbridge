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
            let size = CGSize(width: 1040, height: 514)
            let back = NSView(frame: CGRect(origin: .zero, size: size))
            back.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            back.wantsLayer = true
            back.layer?.backgroundColor = (dark ? NSColor(white: 0.16, alpha: 1) : NSColor(white: 0.93, alpha: 1)).cgColor
            // Left: the panel, an arrow key having gone one down. Right: each way a row can look.
            let list = TabList(frame: CGRect(x: 24, y: 24, width: 288, height: 466))
            back.addSubview(list)
            list.show(rows, scrolls: true)
            back.layoutSubtreeIfNeeded()
            list.step(1)
            for (n, light) in [TabRow.Light.none, .row, .rowAndClose, .close, .inHand].enumerated() {
                for (m, row) in [rows[4], rows[1]].enumerated() {
                    let view = TabRow(frame: CGRect(x: 360, y: 444 - n * 42 - m * 220, width: 300, height: 36))
                    view.fill(row)
                    view.light = light
                    back.addSubview(view)
                }
            }
            // And tabs with sound: at rest, pointed at, on the speaker, muted, muted and pointed at; the other place for the speaker below.
            for (m, speaker) in [SoundSign.Place.onTheIcon, .beforeTheTitle].enumerated() {
                SoundSign.place = speaker
                for (n, (sound, light)) in [(TabSound.playing, TabRow.Light.none), (.playing, .rowAndClose), (.playing, .speaker(hasClose: true)), (.muted, .none), (.muted, .speaker(hasClose: true))].enumerated() {
                    var row = rows[[2, 6, 2, 5, 8][n]]
                    (row.sound, row.isCurrent) = (sound, n == 3)
                    let view = TabRow(frame: CGRect(x: 690, y: 444 - n * 42 - m * 220, width: 300, height: 36))
                    view.sign.isMoving = false
                    view.fill(row)
                    view.light = light
                    back.addSubview(view)
                    view.layoutSubtreeIfNeeded()
                }
            }
            SoundSign.place = .onTheIcon
            try! png(back).write(to: URL(fileURLWithPath: CommandLine.arguments[1] + (dark ? "/dark.png" : "/light.png")))
            // The gear's page: in his width, in the narrowest with the sound signs off, and in a low window.
            back.subviews.forEach { $0.removeFromSuperview() }
            for (n, place) in [CGRect(x: 24, y: 24, width: 288, height: 466), CGRect(x: 360, y: 24, width: 200, height: 466), CGRect(x: 610, y: 24, width: 288, height: 236)].enumerated() {
                let list = TabList(frame: place)
                list.about = { "0.6  ·  Sees 9 tabs" }
                back.addSubview(list)
                list.show(rows.map { var row = $0; row.sound = [2: .playing, 6: .muted][row.place] ?? .none; return row }, scrolls: false)
                list.page.fill(loudness: [0.6, 0, 1][n])
                list.page.fill(place: n == 1 ? .beforeTheTitle : .onTheIcon)
                list.page.isOff = n == 1
                back.layoutSubtreeIfNeeded()
                list.bring(page: true)
                list.page.isMoving = false
            }
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.4))
            try! png(back).write(to: URL(fileURLWithPath: CommandLine.arguments[1] + (dark ? "/dark-gear.png" : "/light-gear.png")))
        }
    }

    static func png(_ back: NSView) -> Data {
        back.layoutSubtreeIfNeeded()
        let map = back.bitmapImageRepForCachingDisplay(in: back.bounds)!
        back.cacheDisplay(in: back.bounds, to: map)
        return map.representation(using: .png, properties: [:])!
    }
}
